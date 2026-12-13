#!/usr/bin/env bash
# ==============================================================================
# lib/omarchy.sh — Omarchy 适配层
#
# 所有涉及系统的操作都走 omarchy CLI，不直接调 pacman / yay / paru：
#   包管理    omarchy pkg add | pkg aur add | pkg drop | pkg present
#   系统更新  omarchy update        ← 绝不用 pacman -Syu / yay -Syu
#   字体      omarchy font set
#   组件重启  omarchy restart shell|terminal|hyprctl
#
# 被 source 使用。纯配置操作（写 ~/.config）不依赖本层，
# 所以非 Omarchy 系统仍可用 01–04 层（apply-all.sh）。
# ==============================================================================

# 调用方通常已定义这些；没有就兜底，便于单独 source 调试。
declare -F say  >/dev/null 2>&1 || say()  { printf '\n==> %s\n' "$*"; }
declare -F info >/dev/null 2>&1 || info() { printf '  %s\n' "$*"; }
declare -F warn >/dev/null 2>&1 || warn() { printf '  ! %s\n' "$*"; }
declare -F die  >/dev/null 2>&1 || die()  { printf '错误: %s\n' "$*" >&2; exit 1; }
declare -F run  >/dev/null 2>&1 || run()  { "$@"; }

# OMARCHY_DISABLE=1 时假装没有 omarchy：用于测试与「只用配置」的场景，
# 也避免误触发真实更新。
omarchy_available() {
    [ "${OMARCHY_DISABLE:-0}" = "1" ] && return 1
    command -v omarchy >/dev/null 2>&1
}

omarchy_version() {
    omarchy version 2>/dev/null | head -1 | tr -d '[:space:]'
}

# 在需要 omarchy 的动作前调用。
#   $1 动作描述；$2 = 1 表示软失败（缺 omarchy 时只警告并返回 1）
require_omarchy() {
    local what="${1:-这个操作}"
    local soft="${2:-0}"

    if omarchy_available; then
        return 0
    fi

    if [ "$soft" = "1" ] || [ "${OMARCHY_FORCE:-0}" = "1" ]; then
        warn "未检测到 omarchy 命令，跳过「$what」"
        return 1
    fi

    die "「$what」需要 Omarchy，但找不到 omarchy 命令。
       本项目面向 Omarchy（https://omarchy.org），系统操作一律走 omarchy CLI。
       只要配置文件：用 ./apply-all.sh（不碰系统）。
       在其它 Arch 上强行跑：OMARCHY_FORCE=1 ./install.sh ..."
}

# --- 包管理 --------------------------------------------------------------------
pkg_present() {
    omarchy_available || return 1
    omarchy pkg present "$@" >/dev/null 2>&1
}

pkg_add() {
    require_omarchy "安装软件包：$*" || return 1
    run omarchy pkg add "$@"
}

pkg_aur_add() {
    require_omarchy "从 AUR 安装：$*" || return 1
    run omarchy pkg aur add "$@"
}

pkg_drop() {
    require_omarchy "卸载软件包：$*" || return 1
    run omarchy pkg drop "$@"
}

# --- 系统更新 ------------------------------------------------------------------
# Omarchy 的更新会先建快照、再升级、最后跑 migrations；直接 pacman -Syu 会被挡。
system_update() {
    require_omarchy "系统更新" || return 1

    if [ "${DRY_RUN:-0}" -eq 1 ]; then
        info "[dry-run] omarchy update -y   （先快照 → 升级 → migrations；不会用 pacman -Syu）"
        return 0
    fi

    info "omarchy update（先建快照；不要用 pacman -Syu / yay -Syu）"
    run omarchy update -y
}

# --- 组件重启 ------------------------------------------------------------------
restart_component() {
    local what="${1:?restart_component 需要组件名}"
    require_omarchy "重启 $what" 1 || return 0
    run omarchy restart "$what" >/dev/null 2>&1 || true
}
