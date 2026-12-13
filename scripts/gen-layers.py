#!/usr/bin/env python3
"""从 shorin 仓库抽取配置，生成「按应用分层」的层目录。

用法：
    python3 scripts/gen-layers.py [--shorin DIR] [--dry-run]

规则：
  - 每个应用一个层目录 NN-name/，含 layer.conf + files/ + apply.sh
  - 各套 dotfiles 内容不同的应用，差异版本放进 variants/<set>/files/
  - canonical 优先级：noctalia > minimal-niri > minimal-labwc > kde > gnome
  - 01–03 由各自维护（fastfetch 有 profiles、fontconfig 有字体替换、vscode 是自有片段）；
    04 与 06 起由本脚本生成；05（fish）单独维护
  - 重复运行会先删掉已生成的层目录，保证结果可复现
"""

from __future__ import annotations

import argparse
import hashlib
import shutil
import sys
from pathlib import Path

SETS = ["noctalia", "minimal-niri", "minimal-labwc", "kde", "gnome"]

# (层号-名字, 组别, 相对 $HOME 的目标路径)
LAYERS = [
    (
        "04-noctalia",
        "common",
        [
            ".config/noctalia",
            ".local/bin",
            ".local/share/icons",
            ".local/share/nwg-look",
        ],
    ),
    ("06-fcitx5", "common", [".config/fcitx5", ".local/share/fcitx5"]),
    ("07-gtk", "common", [".config/gtk-3.0", ".config/gtk-4.0", ".gtkrc-2.0"]),
    ("08-mpv", "common", [".config/mpv"]),
    ("09-foot", "common", [".config/foot"]),
    ("10-kitty", "common", [".config/kitty"]),
    ("11-ghostty", "common", [".config/ghostty"]),
    ("12-mako", "common", [".config/mako"]),
    ("13-fuzzel", "common", [".config/fuzzel"]),
    ("14-satty", "common", [".config/satty"]),
    ("15-thunar", "common", [".config/Thunar"]),
    ("16-waybar", "common", [".config/waybar"]),
    ("17-starship", "common", [".config/starship.toml"]),
    ("18-mimeapps", "common", [".config/mimeapps.list"]),
    ("19-qq-flags", "common", [".config/qq-flags.conf"]),
    ("20-environment-d", "common", [".config/environment.d"]),
    ("21-scripts", "common", [".config/scripts"]),
    ("22-xsettingsd", "common", [".config/xsettingsd"]),
    ("23-vimrc", "common", [".vimrc"]),
    ("24-niri", "desktop", [".config/niri"]),
    ("25-labwc", "desktop", [".config/labwc"]),
    ("26-xfce4", "desktop", [".config/xfce4"]),
    ("27-xdg-portal", "desktop", [".config/xdg-desktop-portal"]),
    (
        "28-plasma",
        "desktop",
        [
            ".config/breezerc",
            ".config/kcminputrc",
            ".config/kdeglobals",
            ".config/kglobalshortcutsrc",
            ".config/konsolerc",
            ".config/krunnerrc",
            ".config/kwinrc",
            ".config/kxkbrc",
            ".config/plasma-localerc",
            ".config/plasma-org.kde.plasma.desktop-appletsrc",
            ".config/plasmarc",
            ".config/plasmashellrc",
            ".config/spectaclerc",
            ".local/share/konsole",
            ".local/share/plasma",
        ],
    ),
]

APPLY_SH = '''#!/usr/bin/env bash
exec bash "$(cd "$(dirname "${BASH_SOURCE[0]}")/../lib" && pwd)/apply-tree.sh" \\
    "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" "$@"
'''


def signature(root: Path, dests: list[str]) -> str:
    """对一组相对路径下的全部文件内容+相对路径做签名。

    该套没有这些路径时返回空串（表示「本套不提供这个应用」），
    不能返回空输入的哈希——那会被误当成一个有内容的版本。
    """
    digest = hashlib.sha256()
    files = 0
    for dest in dests:
        base = root / dest
        if not base.exists():
            continue
        if base.is_file():
            digest.update(f"F {dest} ".encode())
            digest.update(base.read_bytes())
            files += 1
            continue
        for path in sorted(p for p in base.rglob("*") if p.is_file()):
            digest.update(f"F {path.relative_to(root)} ".encode())
            digest.update(path.read_bytes())
            files += 1
    return digest.hexdigest() if files else ""


def copy_dests(src_root: Path, dests: list[str], files_dir: Path) -> int:
    copied = 0
    for dest in dests:
        src = src_root / dest
        if not src.exists():
            continue
        dst = files_dir / dest
        dst.parent.mkdir(parents=True, exist_ok=True)
        if src.is_dir():
            shutil.copytree(src, dst, dirs_exist_ok=True, symlinks=True)
            copied += sum(1 for _ in src.rglob("*") if _.is_file())
        else:
            shutil.copy2(src, dst)
            copied += 1
    return copied


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--shorin", default="shorin-repo", help="shorin 仓库路径")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    repo = Path(__file__).resolve().parent.parent
    shorin = (repo / args.shorin).resolve() if not Path(args.shorin).is_absolute() else Path(args.shorin)
    if not shorin.is_dir():
        print(f"找不到 shorin 仓库: {shorin}", file=sys.stderr)
        return 1

    total_layers = 0
    total_files = 0
    total_variants = 0

    for name, group, dests in LAYERS:
        layer_dir = repo / name
        sources = {}
        for set_name in SETS:
            root = shorin / f"{set_name}-dotfiles"
            if not root.is_dir():
                continue
            sig = signature(root, dests)
            if sig:
                sources[set_name] = (sig, root)

        if not sources:
            print(f"  跳过 {name}: 没有来源")
            continue

        # 按签名分组，保持 SETS 的优先级顺序
        groups: dict[str, list[str]] = {}
        for set_name, (sig, _) in sources.items():
            groups.setdefault(sig, []).append(set_name)

        ordered = sorted(groups.items(), key=lambda kv: SETS.index(kv[1][0]))
        canonical_sets, canonical_root = ordered[0][1], sources[ordered[0][1][0]][1]
        variants = ordered[1:]

        if args.dry_run:
            # 并列的 set 表示内容相同，合成一个变体
            v = ", ".join("+".join(sets) for _, sets in variants) or "无"
            print(f"  {name:<18} {group:<8} canonical={canonical_sets[0]:<12} variants={v}")
            total_layers += 1
            total_variants += len(variants)
            continue

        if layer_dir.exists():
            shutil.rmtree(layer_dir)

        n = copy_dests(canonical_root, dests, layer_dir / "files")

        variant_names = []
        for _, sets in variants:
            # 同签名的多套内容完全一致，只存一份；目录名取主 set，
            # 其余 set 名写进同目录的 ALIASES 文件，apply 时也能按别名选到。
            vname = sets[0]
            variant_names.append(vname)
            vdir = layer_dir / "variants" / vname
            copy_dests(sources[vname][1], dests, vdir / "files")
            if len(sets) > 1:
                (vdir / "ALIASES").write_text("\n".join(sets[1:]) + "\n", encoding="utf-8")

        shared = "1" if (not variants and len(canonical_sets) > 1) else "0"
        providers = ",".join(sorted(sources, key=SETS.index))
        (layer_dir / "layer.conf").write_text(
            f'LAYER_NAME="{name.split("-", 1)[1]}"\n'
            f'GROUP="{group}"\n'
            f'SOURCE="{canonical_sets[0]}"\n'
            f'SHARED="{shared}"\n'
            f'PROVIDERS="{providers}"\n'
            f'DESTS="{" ".join(dests)}"\n'
            f'VARIANT_SETS="{" ".join(variant_names)}"\n',
            encoding="utf-8",
        )
        apply_sh = layer_dir / "apply.sh"
        apply_sh.write_text(APPLY_SH, encoding="utf-8")
        apply_sh.chmod(0o755)

        print(
            f"  {name:<18} {n:>4} 个文件  canonical={canonical_sets[0]:<12}"
            f" variants={','.join(variant_names) or '无'}"
        )
        total_layers += 1
        total_files += n
        total_variants += len(variant_names)

    print(f"\n{total_layers} 层, {total_files} 个文件, {total_variants} 个变体")
    if args.dry_run:
        print("（--dry-run：没有写入任何文件）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
