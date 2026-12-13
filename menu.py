#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.9"
# dependencies = ["questionary>=2.0,<3"]
# ///
"""omarchy-config 交互菜单 —— 用 questionary 选择要应用的层与变体。

依赖由 uv 管理（PEP 723 内联在本文件头部）：

    ./menu.py                 # uv 现场解析依赖并运行（首次会拉 questionary）
    uv run menu.py            # 等价

用法：
    ./menu.py                       交互选择（TTY）
    ./menu.py --list                只列出所有层
    ./menu.py --only 05-fish,07-gtk --dry-run
    ./menu.py --all --variant kde
    ./menu.py --action doctor       执行 install.sh 的某个子命令

非交互场景（CI、无 TTY、没装 questionary）必须给 --only/--all，并自动按
「预览 → 不写入」的方式跑，除非显式加 --yes。

没有 uv 时的退路：pip install questionary，然后 python3 menu.py。
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent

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
    "24-niri": "niri 配置（桌面）",
    "25-labwc": "labwc 配置（桌面）",
    "26-xfce4": "xfce4 配置（桌面）",
    "27-xdg-portal": "xdg-desktop-portal（桌面）",
    "28-plasma": "Plasma 配置（桌面）",
}


@dataclass
class Layer:
    name: str
    path: Path
    group: str = "common"
    desc: str = ""
    dests: list[str] = field(default_factory=list)
    variants: list[str] = field(default_factory=list)
    files: int = 0

    @property
    def is_tree(self) -> bool:
        return (self.path / "layer.conf").is_file()


def read_conf(path: Path) -> dict[str, str]:
    """解析 layer.conf 里的 KEY="VALUE" 行，不执行 shell。"""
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
    """树层数 files/；自有布局的层（01–03）数目录里的配置文件。"""
    base = layer.path / "files"
    if base.is_dir():
        return sum(1 for p in base.rglob("*") if p.is_file())
    skip = {"apply.sh", "layer.conf"}
    return sum(
        1
        for p in layer.path.rglob("*")
        if p.is_file() and p.name not in skip and p.suffix in {".jsonc", ".json", ".conf", ".tpl", ".toml"}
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
    out = (proc.stdout or "") + (proc.stderr or "")
    return proc.returncode == 0, out.strip()


def load_questionary():
    try:
        import questionary  # noqa: PLC0415
    except ImportError:
        return None
    return questionary


def print_layers(layers: list[Layer]) -> None:
    common = [layer for layer in layers if layer.group == "common"]
    desktop = [layer for layer in layers if layer.group != "common"]
    for title, group in (("common（默认应用）", common), ("desktop（桌面专属）", desktop)):
        print(f"\n{title}")
        for layer in group:
            variants = f"  变体: {', '.join(layer.variants)}" if layer.variants else ""
            print(f"  {layer.name:<18} {layer.files:>4} 文件  {layer.desc}{variants}")
    print(f"\n共 {len(layers)} 层")


def interactive(layers: list[Layer], dry: bool) -> int:
    q = load_questionary()
    if q is None:
        print("没有 questionary。任选其一：", file=sys.stderr)
        print("  uv run menu.py                       # 自动装依赖（推荐）", file=sys.stderr)
        print("  uv sync && uv run menu.py            # 用项目锁文件", file=sys.stderr)
        print("  omarchy pkg aur add python-questionary", file=sys.stderr)
        print("不用菜单：./menu.py --list / --only <层> / --all", file=sys.stderr)
        return 2

    action = q.select(
        "要做什么？",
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
    for layer in layers:
        variants = f"  [{len(layer.variants)} 变体]" if layer.variants else ""
        choices.append(
            q.Choice(
                f"{layer.name:<18} {layer.desc}{variants}",
                value=layer.name,
                checked=layer.group == "common",
            )
        )
    picked = q.checkbox(
        "选择要应用的层（空格选择，回车确认）",
        choices=choices,
        instruction="(↑↓ 移动，空格 勾选，a 全选，i 反选，回车 确认)",
    ).ask()
    if not picked:
        print("没有选中任何层。")
        return 0

    selected = [layer for layer in layers if layer.name in picked]

    variants: dict[str, str] = {}
    for layer in selected:
        if not layer.variants:
            continue
        variant = q.select(
            f"{layer.name} 用哪个变体？",
            choices=["canonical（默认）"] + layer.variants,
            default="canonical（默认）",
        ).ask()
        if variant is None:
            print("已取消。")
            return 0
        if not variant.startswith("canonical"):
            variants[layer.name] = variant

    print("\n将要应用：")
    for layer in selected:
        suffix = f"（{variants[layer.name]}）" if layer.name in variants else ""
        print(f"  {layer.name:<18} {layer.desc}{suffix}")

    if not q.confirm("先跑一次预览（--dry-run）？", default=True).ask():
        preview = False
    else:
        preview = True

    if preview:
        print()
        for layer in selected:
            ok, out = apply_one(layer, variants.get(layer.name), True)
            print(out)
            print()

    if not q.confirm(f"确认写入 {len(selected)} 层到 ~/.config？", default=False).ask():
        print("已取消，没有写入。")
        return 0

    print()
    failed: list[str] = []
    for layer in selected:
        ok, out = apply_one(layer, variants.get(layer.name), False)
        print(out)
        print()
        if not ok:
            failed.append(layer.name)

    if failed:
        print(f"失败：{', '.join(failed)}", file=sys.stderr)
        return 1
    print(f"完成：{len(selected)} 层已应用。")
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
        print("没有找到任何层", file=sys.stderr)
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
            print(f"未知层：{', '.join(sorted(unknown))}", file=sys.stderr)
            return 1
        selected = [layer for layer in layers if layer.name in wanted]
    elif args.all:
        selected = layers
    elif args.group:
        selected = [layer for layer in layers if layer.group == args.group]
    else:
        if not sys.stdin.isatty():
            print("非交互环境：请用 --only/--all/--group，或 --list 查看层。", file=sys.stderr)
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
        print(f"失败：{', '.join(failed)}", file=sys.stderr)
        return 1
    if dry and not args.dry_run:
        print("（只做了预览；加 --yes 才会写入）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
