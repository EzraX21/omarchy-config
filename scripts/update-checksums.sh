#!/usr/bin/env bash
# ==============================================================================
# update-checksums.sh — 重新生成 checksums.txt，并同步内嵌进 bootstrap.sh
#
# 用法:
#   scripts/update-checksums.sh                # 用当前 HEAD 对应的 tag（无 tag 则分支名）
#   scripts/update-checksums.sh v0.1.1         # 指定 ref
#   scripts/update-checksums.sh --all-tags     # 重算仓库里所有 tag
#
# 什么时候跑：发版打完 tag 之后、推送之前。bootstrap.sh 下载快照后会用清单校验，
# 清单里没有的 ref（如 main 的滚动快照）只警告不拦截，有值但对不上则中止安装。
#
# 为什么同时写两处：bootstrap.sh 是用户从 raw.githubusercontent 单独取的，
# 它必须自带校验值——否则「单独下载的清单」和「被校验的 tarball」信任级别相同，
# 中间人两边一起改就绕过了。所以清单内嵌进脚本，checksums.txt 只作可读副本。
#
# 为什么排除自身：checksums.txt 与 bootstrap.sh 都在被哈希的内容里，把它们的
# 内容算进去就变成「哈希包含自己的哈希」，没有固定点。scripts/tree-hash.sh 里
# 排除这两个路径。
# ==============================================================================
set -euo pipefail

usage() {
    awk 'NR>1 { if (/^#/) { sub(/^# ?/, ""); if ($0 !~ /^=+$/) print; next } exit }' "$0"
}

case "${1:-}" in
    -h|--help) usage; exit 0 ;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="$ROOT/checksums.txt"
BOOTSTRAP="$ROOT/bootstrap.sh"

if [ "${1:-}" = "--all-tags" ]; then
    mapfile -t REFS < <(git -C "$ROOT" tag --sort=v:refname)
    [ ${#REFS[@]} -gt 0 ] || { printf '仓库里没有任何 tag\n' >&2; exit 1; }
elif [ $# -ge 1 ]; then
    REFS=("$1")
else
    REFS=("$(git -C "$ROOT" describe --tags --exact-match 2>/dev/null \
             || git -C "$ROOT" rev-parse --abbrev-ref HEAD)")
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/omarchy-checksum.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

declare -A HASHES=()
for ref in "${REFS[@]}"; do
    git -C "$ROOT" rev-parse --verify --quiet "$ref^{commit}" >/dev/null \
        || { printf 'ref 不存在: %s\n' "$ref" >&2; exit 1; }

    # 导出该 ref 的纯净内容（不含 .git、不含未提交改动），与 bootstrap 解压后看到的一致
    rm -rf "${tmp:?}/export"
    mkdir -p "$tmp/export"
    git -C "$ROOT" archive --format=tar "$ref" | tar -x -C "$tmp/export"

    hash="$("$ROOT/scripts/tree-hash.sh" "$tmp/export")"
    HASHES["$ref"]="$hash"
    printf '  %s → %s\n' "$ref" "$hash"
done

# 1) checksums.txt（人类可读副本）
{
    for ref in "${!HASHES[@]}"; do
        printf '%s  %s\n' "${HASHES[$ref]}" "$ref"
    done
} | LC_ALL=C sort -k2 > "$MANIFEST"
printf '  已写入 %s（%d 条）\n' "${MANIFEST#$ROOT/}" "${#HASHES[@]}"

# 2) bootstrap.sh 的内嵌清单
python3 - "$BOOTSTRAP" "$MANIFEST" <<'PY'
import pathlib, sys

bootstrap = pathlib.Path(sys.argv[1])
manifest = pathlib.Path(sys.argv[2])
lines = [
    f'        {ref}) echo "{digest}" ;;'
    for digest, ref in (line.split() for line in manifest.read_text().splitlines() if line.strip())
]
block = "\n".join(lines)

text = bootstrap.read_text(encoding="utf-8")
begin, end = "        # BEGIN CHECKSUMS", "        # END CHECKSUMS"
if begin not in text or end not in text:
    sys.exit("bootstrap.sh 里找不到 CHECKSUMS 标记块")
head, rest = text.split(begin, 1)
_, tail = rest.split(end, 1)
new = f"{head}{begin}\n{block}\n{end}{tail}"
bootstrap.write_text(new, encoding="utf-8")
print(f"  已同步 {len(lines)} 条到 bootstrap.sh 的内嵌清单")
PY
