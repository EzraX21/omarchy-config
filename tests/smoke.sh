#!/usr/bin/env bash
# ==============================================================================
# tests/smoke.sh — 隔离环境自测
#
# 在临时 HOME 里跑完整的 4 层替换 / 安装 / 字体 / 卸载流程，
# 真实 ~/.config 一行都不动。omarchy / gsettings / fc-* 用 stub 替身。
#
# 用法：bash tests/smoke.sh
# 退出码：0 全部通过
# ==============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/omarchy-config-test.XXXXXX")"
HOME_DIR="$TMP/home"
STUB="$TMP/bin"
PASS=0
FAIL=0

trap 'rm -rf "$TMP"' EXIT

ok()  { PASS=$((PASS + 1)); printf '  \033[32mPASS\033[0m %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  \033[31mFAIL\033[0m %s\n' "$*"; }

assert_file()    { if [ -f "$1" ]; then ok "$2"; else bad "$2（文件不存在: $1）"; fi; }
assert_no_file() { if [ ! -e "$1" ]; then ok "$2"; else bad "$2（仍存在: $1）"; fi; }
assert_exec()    { if [ -x "$1" ]; then ok "$2"; else bad "$2（不可执行: $1）"; fi; }
assert_grep()    { if grep -qF -- "$2" "$1" 2>/dev/null; then ok "$3"; else bad "$3"; fi; }
assert_no_grep() { if ! grep -qF -- "$2" "$1" 2>/dev/null; then ok "$3"; else bad "$3"; fi; }
assert_same()    { if cmp -s "$1" "$2"; then ok "$3"; else bad "$3"; fi; }
assert_eq()      { if [ "$1" -eq "$2" ]; then ok "$3"; else bad "$3（期望 $2，实际 $1）"; fi; }

run() {
    env HOME="$HOME_DIR" \
        XDG_CONFIG_HOME="$HOME_DIR/.config" \
        PATH="$STUB:$PATH" \
        "$@"
}

# --- 环境准备 ------------------------------------------------------------------
mkdir -p "$HOME_DIR/.config" "$STUB"
: > "$HOME_DIR/.bashrc"

# 预置 VS Code 与 Noctalia 目录，让 03/04 层不会因为"没装"而跳过
mkdir -p "$HOME_DIR/.config/Code/User" "$HOME_DIR/.config/noctalia/templates"
printf '{\n  "workbench.colorTheme": "Ristretto"\n}\n' > "$HOME_DIR/.config/Code/User/settings.json"

# fc-list 假装什么都没装；omarchy/gsettings/fc-cache 只吞掉调用
for stub in gsettings fc-cache fc-list fc-match; do
    printf '#!/usr/bin/env bash\nexit 0\n' > "$STUB/$stub"
    chmod 755 "$STUB/$stub"
done

# omarchy 替身：只需模拟本项目用到的子命令
cat > "$STUB/omarchy" <<'EOS'
#!/usr/bin/env bash
case "$1" in
    version) echo "4.6.1-1" ;;
    channel) echo "stable" ;;
    pkg)
        case "$2" in
            present) exit 1 ;;          # 假装未安装，走安装分支
            add|aur|drop) exit 0 ;;
        esac
        ;;
    font)    exit 0 ;;
    restart) exit 0 ;;
    update)  echo "[stub] omarchy update $*" ;;
esac
exit 0
EOS
chmod 755 "$STUB/omarchy"

FF="$HOME_DIR/.config/fastfetch/config.jsonc"
MARKER="$HOME_DIR/.config/fastfetch/.omarchy-config-profile"
FC="$HOME_DIR/.config/fontconfig/fonts.conf"
VS="$HOME_DIR/.config/Code/User/settings.json"
NT="$HOME_DIR/.config/noctalia/templates/fastfetch-config.jsonc"
NTL="$HOME_DIR/.config/noctalia/user-templates.toml"
FF_BIN="$HOME_DIR/.local/bin/ff"

printf '\n\033[1m1. status（干净环境）\033[0m\n'
if run "$ROOT/install.sh" status >/dev/null 2>&1; then ok "status 退出码 0"; else bad "status 退出码非 0"; fi

printf '\n\033[1m2. dry-run 不落盘\033[0m\n'
if run "$ROOT/apply-all.sh" --dry-run >/dev/null 2>&1; then ok "apply-all --dry-run 退出码 0"; else bad "apply-all --dry-run 退出码非 0"; fi
assert_no_file "$FF" "dry-run 未写入 fastfetch 配置"
assert_no_file "$FC" "dry-run 未写入 fonts.conf"

printf '\n\033[1m3. install all（4 层 + ff）\033[0m\n'
if run "$ROOT/install.sh" all >/dev/null 2>&1; then ok "install all 退出码 0"; else bad "install all 退出码非 0"; fi
assert_same "$ROOT/01-fastfetch/config.jsonc" "$FF" "01 fastfetch 落盘且内容一致"
assert_grep "$MARKER" "omarchy" "profile 标记"
assert_same "$ROOT/02-fontconfig/fonts.conf" "$FC" "02 fontconfig 落盘且内容一致"
assert_grep "$VS" "fontFamily" "03 vscode 已合并字体键"
assert_grep "$VS" "Ristretto" "03 vscode 保留了原有设置"
assert_same "$ROOT/04-noctalia/files/.config/noctalia/templates/fastfetch-config.jsonc" "$NT" "04 noctalia 模板"
assert_same "$ROOT/04-noctalia/files/.config/noctalia/user-templates.toml" "$NTL" "04 noctalia 注册片段"
assert_exec "$FF_BIN" "ff 已安装且可执行"
assert_grep "$HOME_DIR/.bashrc" "omarchy-config" "shell 集成已写入"

printf '\n\033[1m4. 幂等性（重复执行不叠加）\033[0m\n'
run "$ROOT/install.sh" all >/dev/null 2>&1
assert_eq "$(grep -cF 'fastfetch() {' "$HOME_DIR/.bashrc")" 1 "shell 集成不重复"
assert_eq "$(find "$HOME_DIR/.config/fastfetch" -maxdepth 1 -name '*.bak.*' | wc -l)" 0 "重复替换不产生多余备份"

printf '\n\033[1m5. 字体（含 02/03 两层联动）\033[0m\n'
if run env MAPLE_FAMILY="Maple Mono NF CN" "$ROOT/install.sh" font >/dev/null 2>&1; then ok "install font 退出码 0"; else bad "install font 退出码非 0"; fi
assert_same "$ROOT/02-fontconfig/fonts.conf" "$FC" "02 层内容保持一致（字体已是默认）"
assert_grep "$VS" "Maple Mono NF CN" "03 层已写入字体键"

printf '\n\033[1m6. status 反映已替换状态\033[0m\n'
status_out="$(run "$ROOT/install.sh" status 2>&1 || true)"
case "$status_out" in
    *"已替换"*) ok "status 报告层已替换" ;;
    *)          bad "status 未报告层已替换" ;;
esac

printf '\n\033[1m7. uninstall（回滚/删除）\033[0m\n'
if run "$ROOT/install.sh" uninstall --yes >/dev/null 2>&1; then ok "uninstall 退出码 0"; else bad "uninstall 退出码非 0"; fi
assert_no_file "$FF" "fastfetch 配置已移除"
assert_no_file "$FC" "fonts.conf 已移除"
assert_no_file "$NT" "noctalia 模板已移除"
assert_no_file "$NTL" "noctalia 片段已移除"
assert_no_grep "$VS" "fontFamily" "vscode 字体键已回滚"
assert_grep "$VS" "Ristretto" "vscode 原有设置仍在"
assert_no_file "$FF_BIN" "ff 已移除"
assert_no_grep "$HOME_DIR/.bashrc" "omarchy-config" "shell 集成已清理"

printf '\n\033[1m8. 每层可独立替换\033[0m\n'
if run bash "$ROOT/01-fastfetch/apply.sh" --profile shorin >/dev/null 2>&1; then ok "01 层可单独执行"; else bad "01 层单独执行失败"; fi
assert_same "$ROOT/01-fastfetch/profiles/shorin-tree.jsonc" "$FF" "01 层 --profile shorin 生效"
if run bash "$ROOT/02-fontconfig/apply.sh" --family "Test Mono" >/dev/null 2>&1; then ok "02 层可单独执行"; else bad "02 层单独执行失败"; fi
assert_grep "$FC" "Test Mono" "02 层 --family 替换生效"
assert_no_grep "$FC" "Maple Mono NF CN" "02 层默认字体名已被替换"

printf '\n\033[1m9. 配置合法性\033[0m\n'
if python3 "$ROOT/tests/validate-configs.py" >/dev/null 2>&1; then
    ok "仓库内所有 .json/.jsonc 可解析"
else
    bad "有配置解析失败（单独运行 tests/validate-configs.py 查看）"
fi

printf '\n\033[1m10. --help 只打印文件头注释\033[0m\n'
# 曾经每个脚本用 sed -n '2,Np' 写死行号，文档一改就漏出 `set -euo pipefail`
# 或截断说明。这里逐个跑一遍，挡住这类回归。
for help_script in apply-all.sh install.sh 01-fastfetch/apply.sh \
                   02-fontconfig/apply.sh 03-vscode/apply.sh 04-noctalia/apply.sh \
                   scripts/font-setup.sh; do
    if help_out=$(bash "$ROOT/$help_script" --help 2>&1); then
        ok "$help_script --help 退出码 0"
    else
        bad "$help_script --help 退出码非 0"
    fi
    if printf '%s\n' "$help_out" | grep -qE '^(set -|=+$)'; then
        bad "$help_script --help 漏出了代码行或分隔线"
    else
        ok "$help_script --help 只有说明文字"
    fi
    if [ -n "$help_out" ]; then
        ok "$help_script --help 非空"
    else
        bad "$help_script --help 没有任何输出"
    fi
done

printf '\n\033[1m11. 03 层遇到 jsonc 时跳过而不中断\033[0m\n'
# VS Code 的 settings.json 允许注释和尾逗号，json.load 读不了。曾经的实现是
# 「备份 → 解析失败 → exit 1」，后果有两个：留下一份永远用不上的 .bak，
# 以及 install.sh all 整体中断、连 ff 和 shell 集成都不装。
JSONC_HOME="$TMP/home-jsonc"
mkdir -p "$JSONC_HOME/.config/Code/User"
: > "$JSONC_HOME/.bashrc"
printf '{\n  // 用户自己的注释\n  "workbench.colorTheme": "Ristretto"\n}\n' \
    > "$JSONC_HOME/.config/Code/User/settings.json"
JSONC_SETTINGS="$JSONC_HOME/.config/Code/User/settings.json"
cp "$JSONC_SETTINGS" "$TMP/jsonc-orig.json"

if env HOME="$JSONC_HOME" XDG_CONFIG_HOME="$JSONC_HOME/.config" PATH="$STUB:$PATH" \
       bash "$ROOT/03-vscode/apply.sh" >/dev/null 2>&1; then
    ok "03 层遇 jsonc 退出码 0（不再中断安装流程）"
else
    bad "03 层遇 jsonc 退出码非 0"
fi
assert_same "$TMP/jsonc-orig.json" "$JSONC_SETTINGS" "jsonc 原文件一行未改"
assert_eq "$(find "$JSONC_HOME/.config/Code/User" -maxdepth 1 -name '*.bak.*' | wc -l)" 0 \
    "跳过时不留下无用备份"

if env HOME="$JSONC_HOME" XDG_CONFIG_HOME="$JSONC_HOME/.config" PATH="$STUB:$PATH" \
       bash "$ROOT/install.sh" all --yes >/dev/null 2>&1; then
    ok "install.sh all 在 03 层跳过时仍退出 0"
else
    bad "install.sh all 因 03 层跳过而失败"
fi
assert_exec "$JSONC_HOME/.local/bin/ff" "install.sh all 仍装上了 ff"
assert_grep "$JSONC_HOME/.bashrc" "omarchy-config" "install.sh all 仍写入 shell 集成"

# 反方向：能解析的 settings.json 必须照常深合并，别把「跳过」做成「永不生效」
PLAIN_HOME="$TMP/home-plain"
mkdir -p "$PLAIN_HOME/.config/Code/User"
printf '{\n  "workbench.colorTheme": "Ristretto"\n}\n' \
    > "$PLAIN_HOME/.config/Code/User/settings.json"
if env HOME="$PLAIN_HOME" XDG_CONFIG_HOME="$PLAIN_HOME/.config" PATH="$STUB:$PATH" \
       bash "$ROOT/03-vscode/apply.sh" >/dev/null 2>&1; then
    ok "03 层遇纯 JSON 退出码 0"
else
    bad "03 层遇纯 JSON 失败"
fi
assert_grep "$PLAIN_HOME/.config/Code/User/settings.json" "fontFamily" "纯 JSON 仍合并进字体键"
assert_grep "$PLAIN_HOME/.config/Code/User/settings.json" "Ristretto" "合并保留用户原有键"

printf '\n\033[1m12. Omarchy 适配\033[0m\n'
doctor_out="$(run "$ROOT/install.sh" doctor 2>&1 || true)"
case "$doctor_out" in
    *"4.6.1-1"*) ok "doctor 读到 Omarchy 版本" ;;
    *)           bad "doctor 未读到 Omarchy 版本" ;;
esac
case "$doctor_out" in
    *"omarchy update"*) ok "doctor 说明更新走 omarchy update" ;;
    *)                  bad "doctor 未说明更新方式" ;;
esac

if run "$ROOT/install.sh" update --dry-run >"$TMP/upd.txt" 2>&1; then
    ok "update --dry-run 退出码 0"
else
    bad "update --dry-run 退出码非 0"
fi
if grep -q "omarchy update" "$TMP/upd.txt"; then ok "update 调的是 omarchy update"; else bad "update 未调用 omarchy update"; fi
# 断言「真正要执行的命令是 omarchy」：dry-run 行以包管理器开头的都算违规
if grep -qE '^[[:space:]]*\[dry-run\][[:space:]]+(sudo[[:space:]]+)?(pacman|yay|paru)' "$TMP/upd.txt"; then
    bad "update 会直接调用 pacman/yay/paru"
else
    ok "update 不会直接调用 pacman/yay/paru"
fi

# 非交互且未加 --yes 时应取消，而不是直接升级
run "$ROOT/install.sh" update >"$TMP/upd2.txt" 2>&1
if [ $? -ne 0 ] && grep -q "已取消" "$TMP/upd2.txt"; then
    ok "update 未加 --yes 时会取消"
else
    bad "update 未加 --yes 时没有取消"
fi

# 模拟非 Omarchy：系统操作必须拒绝，纯配置操作仍可用
OMARCHY_DISABLE=1 run "$ROOT/install.sh" update --yes >"$TMP/upd3.txt" 2>&1
if [ $? -ne 0 ] && grep -q "需要 Omarchy" "$TMP/upd3.txt"; then
    ok "非 Omarchy 下 update 被拒绝"
else
    bad "非 Omarchy 下 update 未被拒绝"
fi
if OMARCHY_DISABLE=1 run "$ROOT/apply-all.sh" --dry-run >/dev/null 2>&1; then
    ok "非 Omarchy 下 apply-all 仍可用（纯配置）"
else
    bad "非 Omarchy 下 apply-all 不可用"
fi

printf '\n\033[1m13. 全部层的可执行性与 fish 落地\033[0m\n'
layer_count=0
layer_fail=0
for layer_dir in "$ROOT"/[0-9][0-9]-*/; do
    [ -f "$layer_dir/apply.sh" ] || continue
    layer_count=$((layer_count + 1))
    if ! bash "$layer_dir/apply.sh" --dry-run >/dev/null 2>&1; then
        bad "$(basename "$layer_dir") --dry-run 失败"
        layer_fail=$((layer_fail + 1))
    fi
done
[ "$layer_fail" -eq 0 ] && ok "全部 $layer_count 层 --dry-run 都通过"

FISH_HOME="$TMP/home-fish"
mkdir -p "$FISH_HOME/.config"
: > "$FISH_HOME/.bashrc"
if env HOME="$FISH_HOME" XDG_CONFIG_HOME="$FISH_HOME/.config" PATH="$STUB:$PATH" \
       bash "$ROOT/05-fish/apply.sh" >/dev/null 2>&1; then
    ok "05 fish 落地退出码 0"
else
    bad "05 fish 落地失败"
fi
assert_file "$FISH_HOME/.config/fish/config.fish" "fish config.fish"
assert_file "$FISH_HOME/.config/fish/functions/f.fish" "fish functions"
assert_no_grep "$FISH_HOME/.config/fish/config.fish" "/home/shorin" "fish 配置不含作者绝对路径"

# 幂等：再跑一次不应产生备份
env HOME="$FISH_HOME" XDG_CONFIG_HOME="$FISH_HOME/.config" PATH="$STUB:$PATH" \
    bash "$ROOT/05-fish/apply.sh" >/dev/null 2>&1
assert_eq "$(find "$FISH_HOME/.config/fish" -maxdepth 1 -name '*.bak.*' | wc -l)" 0 \
    "fish 重复应用不产生备份"

printf '\n\033[1m14. 菜单分类与样式\033[0m\n'
MenuDir="$ROOT"
if menu_out="$(cd "$MenuDir" && python3 menu.py --list 2>&1)"; then
    ok "menu.py --list 退出码 0"
else
    bad "menu.py --list 失败"
fi
for expect in "KDE Plasma" "GNOME" "Shorin Noctalia Niri" "Minimal Niri" "Minimal Labwc" \
              "通用（多套共有）" "(推荐)"; do
    if printf '%s' "$menu_out" | grep -qF -- "$expect"; then
        ok "菜单包含分类/标记：$expect"
    else
        bad "菜单缺少：$expect"
    fi
done
if printf '%s' "$menu_out" | grep -q '^\[' 2>/dev/null; then
    bad "非 TTY 输出不应含 ANSI 色码"
else
    ok "非 TTY 输出无 ANSI 色码"
fi

printf '\n\033[1m结果\033[0m\n'
printf '  %d 通过, %d 失败\n\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
