#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.9"
# dependencies = ["questionary>=2.0,<3"]
# ///
"""omarchy-config 交互菜单 —— 样式与分类对齐 shorin 原脚本。

视觉语言取自 shorin-arch-setup 的 scripts/00-utils.sh：
  · banner：青色方块字 + `:: tagline ::`
  · section：紫色圆角框（标题白粗体、副标题青色）
  · hr：灰色横线
  · log：`   ➜ 文本`；success：`   ✔ 绿色文本`；warn：`   ⚠ 黄色文本`
  · 菜单项带 `[n]` 序号，推荐项标黄色 `(推荐)`，指针为 `>`

依赖由 uv 管理（PEP 723 内联在本文件头部）：

    ./menu.py                 # uv 现场解析依赖并运行（首次会拉 questionary）
    uv run menu.py            # 等价

用法：
    ./menu.py                       交互选择（TTY）
    ./menu.py --list                只列出所有层
    ./menu.py --only 05-fish,07-gtk --dry-run
    ./menu.py --all --variant kde
    ./menu.py --action doctor       执行 install.sh 的某个子命令

非交互场景（CI、无 TTY）必须给 --only/--all/--group，否则拒绝运行（退出码 2）。
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
import unicodedata
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent

# ------------------------------------------------------------------------------
# 配色与符号：与 shorin scripts/00-utils.sh 一致
# ------------------------------------------------------------------------------
NC = "\033[0m"
BOLD = "\033[1m"
DIM = "\033[2m"
H_RED = "\033[1;31m"
H_GREEN = "\033[1;32m"
H_YELLOW = "\033[1;33m"
H_BLUE = "\033[1;34m"
H_PURPLE = "\033[1;35m"
H_CYAN = "\033[1;36m"
H_WHITE = "\033[1;37m"
H_GRAY = "\033[1;90m"

TICK = f"{H_GREEN}✔{NC}"
CROSS = f"{H_RED}✘{NC}"
INFO = f"{H_BLUE}ℹ{NC}"
WARN = f"{H_YELLOW}⚠{NC}"
ARROW = f"{H_CYAN}➜{NC}"

_use_color = sys.stdout.isatty() and os.environ.get("NO_COLOR") is None


def _c(code: str) -> str:
    return code if _use_color else ""


def _w(text: str) -> int:
    """终端显示宽度：CJK / 全角算 2。"""
    return sum(2 if unicodedata.east_asian_width(ch) in "WF" else 1 for ch in text)


def _pad(text: str, width: int) -> str:
    return text + " " * max(0, width - _w(text))


def log(msg: str) -> None:
    print(f"   {_c(H_CYAN)}➜{_c(NC)} {msg}")


def success(msg: str) -> None:
    print(f"   {_c(H_GREEN)}✔{_c(NC)} {_c(H_GREEN)}{msg}{_c(NC)}")


def warn(msg: str) -> None:
    print(f"   {_c(H_YELLOW)}⚠{_c(NC)} {_c(H_YELLOW)}{msg}{_c(NC)}")


def error(msg: str) -> None:
    print(f"   {_c(H_RED)}✘{_c(NC)} {_c(H_RED)}{msg}{_c(NC)}", file=sys.stderr)


def hr(width: int = 78) -> None:
    print(f"{_c(H_GRAY)}{'─' * width}{_c(NC)}")


def section(title: str, subtitle: str = "") -> None:
    """紫色圆角框，格式与 shorin 的 section() 相同。"""
    c, b, w, cy, nc = _c(H_PURPLE), _c(BOLD), _c(H_WHITE), _c(H_CYAN), _c(NC)
    print()
    print(f"{c}╭{'─' * 78}╮{nc}")
    print(f"{c}│{nc} {b}{w}{title}{nc}")
    if subtitle:
        print(f"{c}│{nc} {cy}{subtitle}{nc}")
    print(f"{c}╰{'─' * 78}╯{nc}")


BANNER = r"""
  ██████  ███    ███  █████  ██████   ██████ ██   ██ ██    ██
 ██    ██ ████  ████ ██   ██ ██   ██ ██      ██   ██  ██  ██
 ██    ██ ██ ████ ██ ███████ ██████  ██      ███████   ████
 ██    ██ ██  ██  ██ ██   ██ ██   ██ ██      ██   ██    ██
  ██████  ██      ██ ██   ██ ██   ██  ██████ ██   ██    ██
"""


def banner() -> None:
    print(f"{_c(H_CYAN)}{BANNER}{_c(NC)}")
    print(f"{_c(DIM)}   :: Omarchy Config Layers ::{_c(NC)}")
    print()


# ------------------------------------------------------------------------------
# 分类：沿用 shorin 的 5 套 dotfiles 名（它原脚本菜单里的桌面划分）
#
# 每层按其内容「来自哪一套」归组；SOURCE=project 的是本项目自有层。
# 同一层被多套共用（内容一致）时仍按 canonical 那套归类，并在行尾标 [通用]。
# ------------------------------------------------------------------------------
SET_LABELS = {
    "kde": "KDE Plasma",
    "gnome": "GNOME",
    "noctalia": "Shorin Noctalia Niri",
    "minimal-niri": "Minimal Niri",
    "minimal-labwc": "Minimal Labwc",
    "project": "本项目自有",
    "shared": "通用（多套共有）",
}

# 显示顺序：与原脚本菜单里的排列一致（KDE → GNOME → Niri 系列 → Labwc）
CATEGORY_ORDER = ["kde", "gnome", "noctalia", "minimal-niri", "minimal-labwc", "project", "shared"]

DESCRIPTIONS = {
    "01-fastfetch": "fastfetch 信息面板",
    "02-fontconfig": "fontconfig 字体别名",
    "03-vscode": "VS Code 字体设置",
    "04-noctalia": "Noctalia（配置 + 图标 + 脚本）",
    "05-fish": "fish shell",
    "06-fcitx5": "fcitx5 输入法 + rime",
    "07-gtk": "GTK 3/4 主题与输入法",
    "08-mpv": "mpv 播放器",
    "09-foot": "foot 终端",
    "10-kitty": "kitty 终端",
    "11-ghostty": "ghostty 终端",
    "12-mako": "mako 通知",
    "13-fuzzel": "fuzzel 启动器",
    "14-satty": "satty 截图标注",
    "15-thunar": "Thunar 文件管理器",
    "16-waybar": "waybar 状态栏",
    "17-starship": "starship 提示符",
    "18-mimeapps": "默认应用关联",
    "19-qq-flags": "QQ Wayland 参数",
    "20-environment-d": "桌面环境变量",
    "21-scripts": "辅助脚本",
    "22-xsettingsd": "xsettingsd",
    "23-vimrc": ".vimrc",
    "24-niri": "niri 配置",
    "25-labwc": "labwc 配置",
    "26-xfce4": "xfce4 配置",
    "27-xdg-portal": "xdg-desktop-portal",
    "28-plasma": "Plasma 配置",
}

# Omarchy 上最常用的一批，列表里标 (推荐)
RECOMMENDED = {"01-fastfetch", "02-fontconfig", "05-fish", "06-fcitx5", "07-gtk", "09-foot"}


@dataclass
class Layer:
    name: str
    path: Path
    group: str = "common"
    source: str = "project"
    shared: bool = False
    providers: list[str] = field(default_factory=list)
    desc: str = ""
    dests: list[str] = field(default_factory=list)
    variants: list[str] = field(default_factory=list)
    files: int = 0

    @property
    def is_tree(self) -> bool:
        return (self.path / "layer.conf").is_file()

    @property
    def recommended(self) -> bool:
        return self.name in RECOMMENDED


def read_conf(path: Path) -> dict[str, str]:
    conf: dict[str, str] = {}
    if not path.is_file():
        return conf
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        conf[key.strip()] = value.strip().strip('"')
    return conf


def count_files(layer: Layer) -> int:
    base = layer.path / "files"
    if base.is_dir():
        return sum(1 for p in base.rglob("*") if p.is_file())
    skip = {"apply.sh", "layer.conf"}
    return sum(
        1
        for p in layer.path.rglob("*")
        if p.is_file() and p.name not in skip
        and p.suffix in {".jsonc", ".json", ".conf", ".tpl", ".toml"}
    )


def discover() -> list[Layer]:
    layers: list[Layer] = []
    for path in sorted(ROOT.glob("[0-9][0-9]-*")):
        if not path.is_dir() or not (path / "apply.sh").is_file():
            continue
        conf = read_conf(path / "layer.conf")
        layer = Layer(
            name=path.name,
            path=path,
            group=conf.get("GROUP", "common"),
            source=conf.get("SOURCE", "project"),
            shared=conf.get("SHARED") == "1",
            providers=[x for x in conf.get("PROVIDERS", "").split(",") if x],
            desc=DESCRIPTIONS.get(path.name, conf.get("LAYER_NAME", path.name)),
            dests=conf.get("DESTS", "").split(),
            variants=conf.get("VARIANT_SETS", "").split(),
        )
        layer.files = count_files(layer)
        layers.append(layer)
    return layers


def apply_one(layer: Layer, variant: str | None, dry: bool) -> tuple[bool, str]:
    args = ["bash", str(layer.path / "apply.sh")]
    if dry:
        args.append("--dry-run")
    if variant and layer.is_tree:
        args += ["--variant", variant]
    proc = subprocess.run(args, capture_output=True, text=True)
    return proc.returncode == 0, ((proc.stdout or "") + (proc.stderr or "")).strip()


def load_questionary():
    try:
        import questionary  # noqa: PLC0415
    except ImportError:
        return None
    return questionary


def style(questionary):
    from prompt_toolkit.styles import Style  # noqa: PLC0415

    return Style([
        ("qmark", "fg:#00ffff bold"),
        ("question", "bold"),
        ("pointer", "fg:#00ffff bold"),
        ("highlighted", "fg:#00ffff bold"),
        ("selected", "fg:#00ff00"),
        ("separator", "fg:#666666"),
        ("instruction", "fg:#888888"),
        ("checkbox", "fg:#00ffff"),
    ])


def list_row(index: int, layer: Layer, color: bool = True) -> str:
    """`[n] 名字  说明  变体数  推荐` —— 对齐 fzf 列表的编号与标记风格。"""
    num = _pad(f"[{index}]", 5)
    name = _pad(layer.name, 18)
    desc = _pad(layer.desc, 26)
    tags = []
    if layer.variants:
        tags.append(f"[{len(layer.variants)} 变体]")
    if layer.shared:
        tags.append("[通用]")
    var = _pad(" ".join(tags), 16)
    rec = f"{_c(H_YELLOW)}(推荐){_c(NC)}" if (layer.recommended and color) else \
          ("(推荐)" if layer.recommended else "")
    return f"{num} {name} {desc}{var}{rec}".rstrip()


def group_layers(layers: list[Layer]) -> list[tuple[str, list[Layer]]]:
    """按 shorin 的 5 套 dotfiles 分组；各套内容一致的层归「通用」。"""
    buckets: dict[str, list[Layer]] = {}
    for layer in layers:
        # 只被某一套提供 → 归那一套；多套共有 → 通用
        if len(layer.providers) == 1:
            key = layer.providers[0]
        elif len(layer.providers) > 1:
            key = "shared"
        else:
            key = "project"
        buckets.setdefault(key, []).append(layer)
    order = [k for k in CATEGORY_ORDER if k != "shared"] + ["shared"]
    return [(SET_LABELS.get(key, key), buckets.get(key, [])) for key in order]


def print_layers(layers: list[Layer]) -> None:
    banner()
    for label, group in group_layers(layers):
        if not group:
            section(label, "无独占层（该套的配置已并入「通用」）")
            continue
        section(label, f"{len(group)} 个层")
        for idx, layer in enumerate(group, 1):
            print(f"   {list_row(idx, layer)}")
    print()
    hr()
    print(f"   共 {len(layers)} 层")


def interactive(layers: list[Layer], dry: bool) -> int:
    q = load_questionary()
    if q is None:
        error("没有 questionary")
        print("   uv run menu.py                       # 自动装依赖（推荐）", file=sys.stderr)
        print("   uv sync && uv run menu.py            # 用项目锁文件", file=sys.stderr)
        print("   omarchy pkg aur add python-questionary", file=sys.stderr)
        return 2

    st = style(q)
    banner()

    action = q.select(
        "选择操作",
        qmark="➜",
        pointer=">",
        style=st,
        instruction="(J/K 或 ↑↓ 移动, 回车 确认)",
        choices=[
            q.Choice("应用配置层", value="apply"),
            q.Choice("查看所有层", value="list"),
            q.Choice("字体（Maple Mono NF）", value="font"),
            q.Choice("fish 一键配置", value="fish"),
            q.Choice("环境体检", value="doctor"),
            q.Choice("系统更新（omarchy update）", value="update"),
            q.Choice("退出", value="quit"),
        ],
    ).ask()

    if action in (None, "quit"):
        return 0
    if action == "list":
        print_layers(layers)
        return 0
    if action in {"font", "fish", "doctor", "update"}:
        args = [str(ROOT / "install.sh"), action]
        if dry:
            args.append("--dry-run")
        return subprocess.call(args)

    choices = []
    for label, group in group_layers(layers):
        if not group:
            continue
        choices.append(q.Separator(f"── {label} ──"))
        for idx, layer in enumerate(group, 1):
            choices.append(
                q.Choice(
                    list_row(idx, layer, color=False),
                    value=layer.name,
                    checked=layer.group == "common",
                )
            )

    section("选择要应用的层", "空格 勾选 · a 全选 · i 反选 · 回车 确认")
    picked = q.checkbox(
        "",
        qmark="",
        pointer=">",
        style=st,
        choices=choices,
        instruction="(↑↓ 移动, 空格 勾选, a 全选, i 反选, 回车 确认)",
    ).ask()
    if not picked:
        warn("没有选中任何层")
        return 0

    selected = [layer for layer in layers if layer.name in picked]

    variants: dict[str, str] = {}
    for layer in selected:
        if not layer.variants:
            continue
        variant = q.select(
            f"{layer.name} 用哪个变体",
            qmark="➜",
            pointer=">",
            style=st,
            choices=["canonical（默认）"] + layer.variants,
            default="canonical（默认）",
            instruction="(回车 确认)",
        ).ask()
        if variant is None:
            warn("已取消")
            return 0
        if not variant.startswith("canonical"):
            variants[layer.name] = variant

    section("即将应用", f"{len(selected)} 层")
    for layer in selected:
        suffix = f"（变体 {variants[layer.name]}）" if layer.name in variants else ""
        print(f"   {ARROW if _use_color else '➜'} {layer.name:<18} {layer.desc}{suffix}")

    if q.confirm("先跑一次预览（--dry-run）？", qmark="➜", style=st, default=True).ask():
        section("预览", "--dry-run，不写文件")
        for layer in selected:
            _, out = apply_one(layer, variants.get(layer.name), True)
            print(out)
            print()

    if not q.confirm(f"确认写入 {len(selected)} 层到 ~/.config？", qmark="➜", style=st,
                     default=False).ask():
        warn("已取消，没有写入")
        return 0

    section("应用", f"{len(selected)} 层")
    failed: list[str] = []
    for layer in selected:
        ok, out = apply_one(layer, variants.get(layer.name), False)
        print(out)
        print()
        if not ok:
            failed.append(layer.name)

    if failed:
        error(f"失败：{', '.join(failed)}")
        return 1
    success(f"完成：{len(selected)} 层已应用")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="omarchy-config 交互菜单")
    ap.add_argument("--list", action="store_true", help="列出所有层")
    ap.add_argument("--only", help="只应用指定层，逗号分隔")
    ap.add_argument("--all", action="store_true", help="包含 desktop 组")
    ap.add_argument("--group", choices=["common", "desktop"], help="按组应用")
    ap.add_argument("--variant", help="给所有支持该变体的层统一指定变体")
    ap.add_argument("--dry-run", action="store_true", help="只预览，不写入")
    ap.add_argument("--yes", action="store_true", help="非交互时直接写入")
    ap.add_argument("--action", choices=["font", "fish", "doctor", "update"],
                    help="直接执行 install.sh 的某个子命令")
    args = ap.parse_args()

    layers = discover()
    if not layers:
        error("没有找到任何层")
        return 1
    if args.list:
        print_layers(layers)
        return 0

    if args.action:
        cmd = [str(ROOT / "install.sh"), args.action]
        if args.dry_run:
            cmd.append("--dry-run")
        return subprocess.call(cmd)

    if args.only:
        wanted = {x.strip() for x in args.only.split(",") if x.strip()}
        unknown = wanted - {layer.name for layer in layers}
        if unknown:
            error(f"未知层：{', '.join(sorted(unknown))}")
            return 1
        selected = [layer for layer in layers if layer.name in wanted]
    elif args.all:
        selected = layers
    elif args.group:
        selected = [layer for layer in layers if layer.group == args.group]
    else:
        if not sys.stdin.isatty():
            error("非交互环境：请用 --only/--all/--group，或 --list 查看层")
            return 2
        return interactive(layers, args.dry_run)

    dry = args.dry_run or not args.yes
    failed: list[str] = []
    for layer in selected:
        variant = args.variant if layer.variants and args.variant in layer.variants else None
        ok, out = apply_one(layer, variant, dry)
        print(out)
        print()
        if not ok:
            failed.append(layer.name)

    if failed:
        error(f"失败：{', '.join(failed)}")
        return 1
    if dry and not args.dry_run:
        warn("只做了预览；加 --yes 才会写入")
    return 0


if __name__ == "__main__":
    sys.exit(main())
