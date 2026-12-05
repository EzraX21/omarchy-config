#!/usr/bin/env bash
# ==============================================================================
# tree-hash.sh — 计算目录内容的规范化哈希（用于校验下载到的快照）
#
# 用法:
#   scripts/tree-hash.sh <目录>
#
# 为什么不用 tarball 的 sha256：GitHub 明确不保证 archive 的字节稳定
# （换过压缩实现、改过文件顺序），字节 hash 会在某天无故失配。这里校验的是
# **解压后的内容**——路径、权限、符号链接目标、每个文件的 sha256，
# 与 tarball 怎么打包无关，验的也正好是将要执行的代码。
#
# 输出：64 位十六进制，一行。
# ==============================================================================
set -euo pipefail

usage() {
    awk 'NR>1 { if (/^#/) { sub(/^# ?/, ""); if ($0 !~ /^=+$/) print; next } exit }' "$0"
}

[ $# -eq 1 ] || { usage >&2; exit 2; }
DIR="$1"
[ -d "$DIR" ] || { printf '不是目录: %s\n' "$DIR" >&2; exit 2; }

# 算法依赖 GNU coreutils（stat -c、sort -z、find -print0）。缺了就明确报错——
# 静默退化会算出「看起来正常但和别人不一样」的哈希，比直接失败更危险。
for tool in sha256sum sort stat find; do
    command -v "$tool" >/dev/null 2>&1 || {
        printf '缺少 %s（本脚本依赖 GNU coreutils）\n' "$tool" >&2; exit 2; }
done
stat -c '%a' "$DIR" >/dev/null 2>&1 || {
    printf 'stat 不支持 -c（这是 BSD/macOS 的 stat？本项目只支持 GNU coreutils）\n' >&2
    exit 2; }

cd "$DIR"

# 只取普通文件与符号链接；目录本身由文件路径隐含。
# 每行格式固定，字段之间用单空格，避免不同 shell 的 glob 展开差异影响结果。
find . -mindepth 1 \( -type f -o -type l \) \
        ! -path './checksums.txt' ! -path './bootstrap.sh' -print0 \
    | LC_ALL=C sort -z \
    | while IFS= read -r -d '' f; do
        if [ -L "$f" ]; then
            printf 'L %s -> %s\n' "${f#./}" "$(readlink "$f")"
        else
            printf 'F %s %s %s\n' \
                "$(stat -c '%a' "$f")" \
                "$(sha256sum "$f" | cut -d' ' -f1)" \
                "${f#./}"
        fi
      done \
    | sha256sum | cut -d' ' -f1
