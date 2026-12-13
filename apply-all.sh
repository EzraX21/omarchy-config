#!/usr/bin/env bash
# ==============================================================================
# apply-all.sh — 按顺序应用各层配置
#
# 用法:
#   ./apply-all.sh                 应用 common 组（默认）
#   ./apply-all.sh --all           全部（含 desktop 组：niri/waybar/plasma/…）
#   ./apply-all.sh --group desktop 只应用某一组
#   ./apply-all.sh --only 05-fish 只应用指定层（逗号分隔）
#   ./apply-all.sh --variant kde   给所有「有该变体」的层用该变体
#   ./apply-all.sh --dry-run
#
# 每层覆盖前都会备份成 *.bak.<时间戳>；一层失败不影响其它层，最后汇总。
# ==============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DRY=0
GROUP="common"
ONLY=""
ALL_GROUPS=0
VARIANT=""
PROFILE=""

while [ $# -gt 0 ]; do
    case "$1" in
        --all)       ALL_GROUPS=1 ;;
        --group)     GROUP="${2:?--group 需要参数}"; shift ;;
        --only)      ONLY="${2:?--only 需要参数}"; shift ;;
        --variant)   VARIANT="${2:?--variant 需要参数}"; shift ;;
        --profile)   PROFILE="${2:?--profile 需要参数}"; shift ;;
        --dry-run)   DRY=1 ;;
        -h|--help)   awk 'NR>1 { if (/^#/) { sub(/^# ?/, ""); if ($0 !~ /^=+$/) print; next } exit }' "$0"; exit 0 ;;
        *) printf '未知参数: %s\n' "$1" >&2; exit 1 ;;
    esac
    shift
done

layer_group() {
    local dir="$1" f="$1/layer.conf" g
    if [ -f "$f" ]; then
        # shellcheck source=/dev/null
        g=$(source "$f" && printf '%s' "${GROUP:-common}")
        printf '%s\n' "$g"
    else
        printf 'common\n'
    fi
}

selected() {
    local name="$1"
    if [ -n "$ONLY" ]; then
        printf '%s\n' "$ONLY" | tr ',' '\n' | grep -qxF -- "$name"
        return $?
    fi
    [ "$ALL_GROUPS" -eq 1 ] && return 0
    [ "$(layer_group "$ROOT/$name")" = "$GROUP" ]
}

failed=()
applied=0
skipped=0

for dir in $(find "$ROOT" -maxdepth 1 -type d -name '[0-9][0-9]-*' | sort); do
    name="$(basename "$dir")"
    [ -f "$dir/apply.sh" ] || continue

    if ! selected "$name"; then
        skipped=$((skipped + 1))
        continue
    fi

    args=()
    [ "$DRY" -eq 1 ] && args+=(--dry-run)
    if [ -f "$dir/layer.conf" ] && [ -n "$VARIANT" ]; then
        # 只给确实提供该变体的层传 --variant；没有的层用 canonical，
        # 否则每一层都会因为「没有这个变体」而失败。
        if bash "$dir/apply.sh" --list 2>/dev/null | grep -qE "备选:.*\b${VARIANT}\b"; then
            args+=(--variant "$VARIANT")
        elif ls -d "$dir/variants/$VARIANT" >/dev/null 2>&1; then
            args+=(--variant "$VARIANT")
        fi
    fi
    if [ "$name" = "01-fastfetch" ] && [ -n "$PROFILE" ]; then
        args+=(--profile "$PROFILE")
    fi

    if bash "$dir/apply.sh" "${args[@]}"; then
        applied=$((applied + 1))
    else
        failed+=("$name")
    fi
    printf '\n'
done

printf '==> 汇总\n'
printf '  应用 %d 层, 跳过 %d 层\n' "$applied" "$skipped"
if [ ${#failed[@]} -eq 0 ]; then
    [ "$DRY" -eq 1 ] && printf '  这是 --dry-run，没有写入任何文件\n'
    exit 0
fi

printf '  失败的层: %s\n' "${failed[*]}" >&2
exit 1
