#!/usr/bin/env bash
# ==============================================================================
# lib/apply-tree.sh — 通用「配置树」应用器
#
# 供 XX-app/apply.sh 复用。一个层 = 一个 layer.conf + files/<相对 $HOME 的树>/
#
# layer.conf（被 source）：
#   LAYER_NAME="fish"          # 显示名
#   GROUP="common"             # common | desktop
#   DESTS=".config/fish"       # 空格分隔，相对 $HOME
#   VARIANT_SETS="noctalia"    # 可选：variants/<set>/ 里的备选
#
# 变体别名：variants/<set>/ALIASES 里可以逐行写「内容相同但没单独存放」的别名，
# 这样 --variant gnome 也能命中由 kde 代表的那份内容。
#
# 用法（由层脚本转发）：
#   apply.sh [--variant <set>] [--dry-run] [--prune] [--list] [--target <home>]
#
# 行为：
#   - 只覆盖内容有变化的文件；目标已有同内容则跳过
#   - 覆盖前备份成 *.bak.<时间戳>；同一目标已有 .bak 就不再叠
#   - 目标目录里存在、而本层没有的文件：列出但保留；加 --prune 才备份后删除
# ==============================================================================
set -euo pipefail

LAYER_DIR="${1:?apply-tree.sh 需要层目录}"
shift || true

[ -f "$LAYER_DIR/layer.conf" ] || { printf '缺少 %s/layer.conf\n' "$LAYER_DIR" >&2; exit 1; }
# shellcheck source=/dev/null
source "$LAYER_DIR/layer.conf"

HOME_DIR="${HOME}"
VARIANT=""
DRY=0
PRUNE=0

resolve_variant() {
    local want="$1" dir
    dir="$LAYER_DIR/variants/$want"
    if [ -d "$dir/files" ]; then
        printf '%s\n' "$dir"
        return 0
    fi
    # 别名：某个已存在的变体声明了「我也代表 want」
    for dir in "$LAYER_DIR"/variants/*/; do
        [ -f "$dir/ALIASES" ] || continue
        if grep -qxF -- "$want" "$dir/ALIASES"; then
            printf '%s\n' "${dir%/}"
            return 0
        fi
    done
    return 1
}

while [ $# -gt 0 ]; do
    case "$1" in
        --variant) VARIANT="${2:?--variant 需要参数}"; shift ;;
        --dry-run) DRY=1 ;;
        --prune)   PRUNE=1 ;;
        --target)  HOME_DIR="${2:?--target 需要参数}"; shift ;;
        --list)
            printf '%s（%s）\n' "${LAYER_NAME:-$LAYER_DIR}" "${GROUP:-common}"
            printf '  目标: %s\n' "${DESTS:-}"
            if [ -n "${VARIANT_SETS:-}" ]; then
                printf '  备选: %s\n' "$VARIANT_SETS"
            fi
            exit 0
            ;;
        -h|--help)
            printf '用法: %s [--variant <set>] [--dry-run] [--prune] [--list] [--target <home>]\n' \
                "$(basename "$LAYER_DIR")/apply.sh"
            exit 0
            ;;
        *) printf '未知参数: %s\n' "$1" >&2; exit 1 ;;
    esac
    shift
done

BASE="$LAYER_DIR/files"
if [ -n "$VARIANT" ]; then
    if ! vdir="$(resolve_variant "$VARIANT")"; then
        printf '没有变体：%s（可选：%s）\n' "$VARIANT" "${VARIANT_SETS:-无}" >&2
        exit 1
    fi
    BASE="$vdir/files"
fi
[ -d "$BASE" ] || { printf '缺少 %s\n' "$BASE" >&2; exit 1; }

run() {
    if [ "$DRY" -eq 1 ]; then printf '  [dry-run] %s\n' "$*"; else "$@"; fi
}

backup_once() {
    local target="$1" src="${2:-}"
    [ -f "$target" ] || return 0
    if [ -n "$src" ] && cmp -s "$target" "$src"; then
        return 0
    fi
    if ls "$target".bak.* >/dev/null 2>&1; then
        return 0
    fi
    local bak
    bak="$target.bak.$(date +%Y%m%d%H%M%S)"
    run cp -a "$target" "$bak"
    printf '  备份   : %s\n' "$(basename "$bak")"
}

printf '==> %s（%s%s）\n' "${LAYER_NAME:-$(basename "$LAYER_DIR")}" \
    "${GROUP:-common}" "${VARIANT:+ / $VARIANT}"

for dest in $DESTS; do
    src="$BASE/$dest"
    target="$HOME_DIR/$dest"

    if [ ! -e "$src" ]; then
        printf '  跳过   : %s（本层没有这个路径）\n' "$dest"
        continue
    fi

    if [ -f "$src" ]; then
        run mkdir -p "$(dirname "$target")"
        if [ -f "$target" ] && cmp -s "$src" "$target"; then
            printf '  未变   : %s\n' "$dest"
            continue
        fi
        backup_once "$target" "$src"
        run cp "$src" "$target"
        printf '  写入   : %s\n' "$dest"
        continue
    fi

    changed=0
    unchanged=0
    while IFS= read -r -d '' srcfile; do
        rel="${srcfile#"$src"/}"
        file_target="$target/$rel"
        if [ -f "$file_target" ] && cmp -s "$srcfile" "$file_target"; then
            unchanged=$((unchanged + 1))
            continue
        fi
        backup_once "$file_target" "$srcfile"
        run mkdir -p "$(dirname "$file_target")"
        run cp "$srcfile" "$file_target"
        changed=$((changed + 1))
    done < <(find "$src" -type f -print0)

    # 目标里多出来、本层没有的文件
    stale=0
    if [ -d "$target" ]; then
        while IFS= read -r -d '' tfile; do
            rel="${tfile#"$target"/}"
            case "$rel" in *.bak.*) continue ;; esac
            if [ ! -e "$src/$rel" ]; then
                if [ "$stale" -eq 0 ]; then
                    printf '  残留   : %s 里有本层没有的文件\n' "$dest"
                fi
                printf '           %s%s\n' "$rel" "$([ "$PRUNE" -eq 1 ] && echo '（已删除）' || echo '')"
                if [ "$PRUNE" -eq 1 ]; then
                    bak="$tfile.bak.$(date +%Y%m%d%H%M%S)"
                    run cp -a "$tfile" "$bak"
                    run rm -f "$tfile"
                fi
                stale=$((stale + 1))
            fi
        done < <(find "$target" -type f -print0)
        if [ "$stale" -gt 0 ] && [ "$PRUNE" -eq 0 ]; then
            printf '           加 --prune 可备份后删除这些残留\n'
        fi
    fi

    printf '  写入   : %s（%d 个更新，%d 个未变）\n' "$dest" "$changed" "$unchanged"
done
