#!/usr/bin/env bash
# ==============================================================================
# bootstrap.sh — 一键安装：拉取仓库快照、校验内容、执行 install.sh
#
# 用法：
#   curl -fsSL https://raw.githubusercontent.com/EzraX21/omarchy-config/main/bootstrap.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/EzraX21/omarchy-config/main/bootstrap.sh | bash -s -- --dry-run
#   curl -fsSL https://raw.githubusercontent.com/EzraX21/omarchy-config/main/bootstrap.sh | bash -s -- --profile shorin
#
# 固定版本：
#   curl -fsSL https://raw.githubusercontent.com/EzraX21/omarchy-config/main/bootstrap.sh \
#     | OMARCHY_CONFIG_REF=v0.1.1 bash
#
# 只替换配置、不装 ff：把下面的 install.sh 换成 apply-all.sh 的 URL 即可，见 README。
#
# 校验：
#   解压后按「内容哈希」比对 checksums.txt（同一份清单也在本文件末尾内嵌了一份，
#   这样校验器不依赖被校验的内容）。清单里没有的 ref（如 main 的滚动快照）
#   只提示不拦截；有值但对不上则中止。
#   用 OMARCHY_SKIP_VERIFY=1 可跳过，自担风险。
#
# 行为：
#   - 只下载仓库 tarball 到临时目录，运行完自动删除
#   - 不需要 root（例外：--with-font / font 子命令会调 omarchy pkg add，需要管理员密码）
#   - 写入 ~/.config 前会自动备份；不做任何提权、不改系统文件
# ==============================================================================
set -euo pipefail

REPO="EzraX21/omarchy-config"
REF="${OMARCHY_CONFIG_REF:-main}"
SKIP_VERIFY="${OMARCHY_SKIP_VERIFY:-0}"

case "$REF" in
    v[0-9]*) URL="https://github.com/${REPO}/archive/refs/tags/${REF}.tar.gz" ;;
    *)       URL="https://github.com/${REPO}/archive/refs/heads/${REF}.tar.gz" ;;
esac

printf '\033[1;36m==> omarchy-config（%s）\033[0m\n' "$REF"
printf '  下载: %s\n' "$URL"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/omarchy-config.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

# 先落盘再解压：管道进 tar 时无法得知下载是否完整，也可能被截断后静默解出半个仓库。
tgz="$tmp/archive.tar.gz"
curl -fsSL "$URL" -o "$tgz"
tar -xzf "$tgz" -C "$tmp"

src="$(find "$tmp" -maxdepth 1 -type d -name 'omarchy-config-*' | head -1 || true)"
if [ -z "$src" ]; then
    printf '错误: 解压后找不到 omarchy-config-* 目录\n' >&2
    exit 1
fi

# --- 内容哈希（与 scripts/tree-hash.sh 同一算法，此处内嵌以免依赖被校验的内容）---
# 权限位只记「可执行 / 不可执行」，不记完整 mode：解包权限受 umask 影响，
# 同一份内容在 umask 0002 是 775、0022 是 755。记完整 mode 会让「umask 不同」
# 被误报成「内容被篡改」，而文件内容一个字节都没变，用户根本无从下手。
tree_hash() {
    local dir="$1"
    (
        cd "$dir"
        find . -mindepth 1 \( -type f -o -type l \) \
                ! -path './checksums.txt' ! -path './bootstrap.sh' -print0 \
            | LC_ALL=C sort -z \
            | while IFS= read -r -d '' f; do
                if [ -L "$f" ]; then
                    printf 'L %s -> %s\n' "${f#./}" "$(readlink "$f")"
                else
                    if [ -x "$f" ]; then x="x"; else x="-"; fi
                    printf 'F %s %s %s\n' \
                        "$x" \
                        "$(sha256sum "$f" | cut -d' ' -f1)" \
                        "${f#./}"
                fi
              done \
            | sha256sum | cut -d' ' -f1
    )
}

# 内嵌清单：与仓库里的 checksums.txt 保持一致（scripts/update-checksums.sh 会同时更新两处）
embedded_checksum() {
    case "$1" in
        # BEGIN CHECKSUMS
        v0.1.0) echo "4485bc948f4ad27fe839eaf381c1e0fbd9122502c08731a1c4bf6ae5f3fb6643" ;;
        v0.1.1) echo "b36bcfec90b56acd6dfac78cd67ce7c1ec3bf55aa98ebb73719fe652434dbdae" ;;
        # END CHECKSUMS
        *)      echo "" ;;
    esac
}

if [ "$SKIP_VERIFY" = "1" ]; then
    printf '  \033[1;33m校验\033[0m   : 已按 OMARCHY_SKIP_VERIFY=1 跳过\n'
else
    # 缺 GNU coreutils 时不能硬算——会得到一个「和清单不同」的错误哈希，
    # 然后报「内容被篡改」，把用户引向完全错误的方向。
    for tool in sha256sum sort stat find; do
        command -v "$tool" >/dev/null 2>&1 || {
            printf '错误: 缺少 %s，无法校验（依赖 GNU coreutils）\n' "$tool" >&2
            printf '      可加 OMARCHY_SKIP_VERIFY=1 跳过校验，自担风险。\n' >&2
            exit 1
        }
    done
    stat -c '%a' "$tmp" >/dev/null 2>&1 || {
        printf '错误: stat 不支持 -c（BSD/macOS？），无法校验\n' >&2
        printf '      可加 OMARCHY_SKIP_VERIFY=1 跳过校验，自担风险。\n' >&2
        exit 1
    }

    expected="$(embedded_checksum "$REF")"
    actual="$(tree_hash "$src")"
    if [ -z "$expected" ]; then
        printf '  \033[1;33m校验\033[0m   : 清单里没有 %s（滚动快照？）只记录不拦截\n' "$REF"
        printf '           内容哈希 %s\n' "$actual"
    elif [ "$expected" = "$actual" ]; then
        printf '  \033[1;32m校验\033[0m   : 内容哈希一致\n'
    else
        printf '\n\033[1;31m错误: 内容哈希不一致，已中止\033[0m\n' >&2
        printf '  期望: %s\n' "$expected" >&2
        printf '  实际: %s\n' "$actual" >&2
        printf '  下载到的内容与 %s 的清单不符。可能是：\n' "$REF" >&2
        printf '    - 该 tag 被移动或重打过（本仓库约定 tag 不动，若发生请提 issue）\n' >&2
        printf '    - 中间有代理/镜像改写了内容\n' >&2
        printf '  确认无误后仍要安装，可加 OMARCHY_SKIP_VERIFY=1 重跑。\n' >&2
        exit 1
    fi
fi

printf '  执行: install.sh %s\n\n' "${*:-}"
bash "$src/install.sh" "$@"
