# omarchy-config

把 Omarchy 桌面上「好看的那一套」整理成可复现、可回滚的项目：fastfetch 信息面板（带随机立绘 logo）、
终端/应用的全局字体，以及它们背后所有的坑与验证记录。

[![check](https://github.com/EzraX21/omarchy-config/actions/workflows/check.yml/badge.svg)](https://github.com/EzraX21/omarchy-config/actions/workflows/check.yml)
![platform](https://img.shields.io/badge/platform-Omarchy%20%7C%20Arch-1793d1)
![shell](https://img.shields.io/badge/shell-bash%205-4eaa25)
![smoke](https://img.shields.io/badge/smoke-passing-brightgreen)
![license](https://img.shields.io/badge/license-MIT%20%2B%20AGPL--3.0-blue)


> 面向 **Omarchy（Arch + Hyprland）** 的桌面级配置，不是系统安装脚本。
> 不碰 `/usr/share/omarchy/`，不改包管理器源，不装来路不明的二进制。

```
┌─────────────────────────────────────────────────────────┐
│  fastfetch：Omarchy 原布局 + 随机下载图当 logo            │
│  字体   ：Maple Mono NF 全局替换（终端 + GTK + VS Code）  │
└─────────────────────────────────────────────────────────┘
```

## 一键安装

```bash
curl -fsSL https://raw.githubusercontent.com/EzraX21/omarchy-config/main/bootstrap.sh | bash
```

带参数（会透传给 `install.sh`）：

```bash
# 只看会改哪些文件，不写盘
curl -fsSL https://raw.githubusercontent.com/EzraX21/omarchy-config/main/bootstrap.sh | bash -s -- --dry-run

# 顺带换 fastfetch 布局
curl -fsSL https://raw.githubusercontent.com/EzraX21/omarchy-config/main/bootstrap.sh | bash -s -- --profile shorin

# 固定版本（默认跟随 main）
curl -fsSL https://raw.githubusercontent.com/EzraX21/omarchy-config/main/bootstrap.sh | OMARCHY_CONFIG_REF=v0.1.1 bash
```

`bootstrap.sh` 只做三件事：下载对应版本的 tarball 到临时目录 → **校验内容哈希** → 执行 `install.sh`。
不需要 root（`font` 子命令除外，它会调 `omarchy pkg add`），写入 `~/.config` 之前都会自动备份。

### 校验

下载后、执行前，`bootstrap.sh` 会算一遍解压内容的规范化哈希，和脚本里内嵌的清单比对：

- **对得上**：继续安装。
- **对不上**：直接中止，不执行任何仓库里的脚本，并打印期望值与实际值。
- **清单里没有这个 ref**（如默认的 `main` 滚动快照）：只打印哈希，不拦截——`main` 每推一次提交
  内容就变，无法预先登记。想获得校验保护，请用 tag：`OMARCHY_CONFIG_REF=v0.1.1`。
- 确认无误仍要装：`OMARCHY_SKIP_VERIFY=1`，自担风险。

校验的是**解压后的内容**（路径、权限、符号链接目标、每个文件的 sha256），不是 tarball 字节——
GitHub 不保证 archive 的字节稳定（换过压缩实现），字节 hash 会在某天无故失配。
`checksums.txt` 与 `bootstrap.sh` 里内嵌的清单由 `scripts/update-checksums.sh` 同时生成，CI 会检查两边一致。

这挡的是「下载到的内容和预期的版本不一致」（tag 被移动、镜像或代理改写了内容），
**不挡**「raw.githubusercontent 上的 bootstrap.sh 本身被替换」——脚本是 curl 直接取来执行的，
信任起点在 GitHub。要更强保证就 `git clone` 后跑 `./apply-all.sh`。

想先看清楚再跑：直接打开 [`bootstrap.sh`](bootstrap.sh)。

> 只想要配置、不想装 `ff`、不想改 `.bashrc`：别用这个一键命令，`git clone` 之后跑 `./apply-all.sh`（见下）。

## 手动安装

```bash
git clone https://github.com/EzraX21/omarchy-config.git
cd omarchy-config

./apply-all.sh               # 只替换配置（最直接，不装 ff）
./install.sh menu            # 交互菜单：勾选要应用的层与变体
./install.sh fish            # fish 一键装好（含装包 + 设为登录 shell）
./install.sh                 # 全部 common 层 + ff 包装器 + shell 集成
./install.sh font            # 可选：换字体（需要 sudo）
./install.sh status          # 看每一层装没装
```

装完新开一个终端：

```bash
fastfetch        # 第一次会自动补 5 张图，之后每次换一张
```

## 预览

`omarchy` profile（默认）—— 保留系统原三栏框，只把左侧 logo 换成随机下载图：

```text


  ██████████████████████████████████████████████████████      ┌──────────────────────Hardware──────────────────────┐
  ██████████████████████████████████████████████████████      │ ├: Intel(R) Core(TM) i5-6500 (4) @ 3.60 GHz
  ████                     ████                     ████      │ ├: HD Graphics 530
  ████                     ████                     ████      │ ├󱄄: 1920x1080 in 24", 60 Hz [External]
  ████    █████████████████████         ████████    ████      │ ├󱄄: 1920x1080 @ 1.25x in 31", 60 Hz [External]
  ████    █████████████████████         ████████    ████      │ ├󰋊: 77.69 GiB / 236.46 GiB (33%) - btrfs [Read-only]
  ████    ████                              ████    ████      │ ├: 6.24 GiB / 15.48 GiB (40%)
  ████    ████                              ████    ████      └ └󰓡: 0 B / 30.96 GiB (0%)
  ████    ████                              ████    ████      └────────────────────────────────────────────────────┘
  ████    ████                              ████    ████
  ████    ████                              ████    ████      ┌──────────────────────Software──────────────────────┐
  ████    ████                              ████    ████       OS: Omarchy 4.5.0-3
  ████████████                              ████    ████      │ ├󰔫: unknown / stable
  ████████████                              ████    ████      │ ├: Linux 7.2.15-1-omarchy
  ████    ████                              ████    ████      │ ├: Hyprland 0.57.2 (Wayland)
  ████    ████                              ████    ████      │ ├: dumb
```

`shorin` profile —— 三段式树形（OS/KER/PAK/AGE/USR · WM · 硬件）：

```text

  ██████████████████████████████████  OS Omarchy x86_64
  ██              ██              ██   ├   KER  Linux 7.2.15-1-omarchy
  ██   █████████████       ████   ██   ├   PAK  1180
  ██   ██                    ██   ██   ├   AGE  10 days
  ██   ██                    ██   ██   └   USR  user@host
  ██   ██                    ██   ██
  ██   ██                    ██   ██
  ███████                    ██   ██  WM Hyprland 0.57.2 (Wayland)
  ██   ██                    ██   ██   ├   SHE  bash 5.3.20
  ██   ██                    ██   ██   ├   TER  dumb
  ██   ██                    ██   ██
  ██   ██                    ██   ██
  ██   ████████████████████████   ██   ├   CPU  Intel(R) Core(TM) i5-6500 (4) @ 3.60 GHz
  ██              ██              ██   ├   MEM  6.24 GiB / 15.48 GiB (40%)
  ██████████████████   █████████████   ├   SWP  0 B / 30.96 GiB (0%)
```

> 上面是 `fastfetch --pipe` 的纯文本渲染，所以终端名显示 `dumb`（真实终端里是 `foot`），
> 图形 logo 也只能退化成方块。完整效果运行 `./install.sh` 后自己看。
> 想补真截图：在 foot 里跑 `fastfetch`，用 `omarchy capture screenshot` 存到 `docs/images/` 即可。

## Omarchy 适配

这个项目只在 Omarchy（Arch + Hyprland）上做系统操作，并且**一律通过 omarchy CLI**，
不直接调 `pacman` / `yay` / `paru`：

| 用途 | 本项目的做法 | 不会用 |
|---|---|---|
| 装字体包 | `omarchy pkg add maplemono-nf-cn` | ~~`pacman -S`~~ / ~~`yay -S`~~ |
| 装 AUR 包 | `omarchy pkg aur add <pkg>` | ~~`yay -S`~~ |
| 查包状态 | `omarchy pkg present <pkg>` | ~~`pacman -Q`~~ |
| 卸包 | `omarchy pkg drop <pkg>` | ~~`pacman -Rns`~~ |
| **系统更新** | **`omarchy update`** | **~~`pacman -Syu`~~ / ~~`yay -Syu`~~** |
| 设字体 | `omarchy font set <family>` | ~~手改各终端配置~~ |
| 重启组件 | `omarchy restart shell\|terminal` | ~~`pkill`~~ |

### 更新系统

```bash
./install.sh update          # 等价于 omarchy update（会先建快照）
./install.sh update --yes    # 跳过确认
./install.sh update --dry-run
```

**不要**用 `pacman -Syu` 或 `yay -Syu`。Omarchy 的更新会在升级前建快照、升级后跑 migrations 和配置更新，
并且它会**主动挡住**直接的系统升级；绕过它等于跳过快照与迁移，出问题无法回滚。

### 在非 Omarchy 系统上

配置本身是纯文件替换，不依赖 Omarchy：

```bash
./apply-all.sh          # 各层照常工作（纯配置）
```

需要系统操作（`font` / `update`）时会明确报错并给出指引。两个逃生开关：

| 变量 | 作用 |
|---|---|
| `OMARCHY_FORCE=1` | 缺 omarchy 时也继续（仅对纯配置操作有意义） |
| `OMARCHY_DISABLE=1` | 假装没有 omarchy（测试用，也避免误触发真实更新） |

### 体检

```bash
./install.sh doctor
```

打印 Omarchy 版本与更新渠道、依赖命令（`curl` `python3` `fc-list` `fc-cache`）、更新方式，以及各层的落地状态。

## 交互菜单

```bash
./install.sh menu        # 或 ./menu.py
```

用 [questionary](https://github.com/tmbo/questionary) 做的终端菜单，**视觉与分组沿用 shorin 原脚本**
（`scripts/00-utils.sh` 那套）：

| 元素 | 样式 |
|---|---|
| banner | 青色方块字 + `:: Omarchy Config Layers ::` 灰字 |
| 分组标题 | 紫色圆角框 `╭─╮│ 标题 │ 副标题 ╰─╯` |
| 分隔线 | 灰色 `─` |
| 菜单项 | `[n] 名字  说明  [变体数]  (推荐)`，`(推荐)` 为黄色 |
| 指针 | `>`（青色高亮） |
| 提示 | `(J/K 或 ↑↓ 移动, 空格 勾选, 回车 确认)` |

**分组沿用 shorin 原脚本的桌面划分**（它 `MENU_ITEMS` 里那几条）：

| 分组 | 含义 |
|---|---|
| `KDE Plasma` / `GNOME` | 只被该套 dotfiles 提供的层 |
| `Shorin Noctalia Niri` / `Minimal Niri` / `Minimal Labwc` | 同上，按各自的套归类 |
| `本项目自有` | 不是从 shorin 抽的（fastfetch 多布局、fontconfig、VS Code） |
| `通用（多套共有）` | 多套 dotfiles 都提供，内容一致或带变体 |

判据是 `layer.conf` 里的 `PROVIDERS`：只被一套提供就归那一套，否则归「通用」。
某一套没有独占层时，列表里会显示「无独占层（已并入通用）」，不隐藏。

流程：

1. 先选动作（应用层 / 看层列表 / 字体 / fish / 体检 / 更新）；
2. 多选框按上述分类展示，默认只勾 `common` 组，`a` 全选、`i` 反选；
3. 对**有变体**的层逐个问用哪个版本（默认 canonical）；
4. 先跑一遍 `--dry-run` 给你看会写哪些文件，再确认是否真的写入。

依赖由 **uv** 管理，不需要手动装：

```bash
./menu.py                # 文件头有 PEP 723 元数据，uv 按需装 questionary
uv run menu.py           # 等价写法
uv sync && uv run menu.py  # 用仓库里的 uv.lock，版本可复现
```

没有 uv 时：`omarchy pkg aur add python-questionary` 然后 `python3 menu.py`。

**非交互也能用**（CI / 脚本里）：

```bash
./menu.py --list                              # 列出全部 28 层
./menu.py --only 05-fish,07-gtk --dry-run     # 只预览这两层
./menu.py --all --variant kde                 # 全部层，用 kde 变体
./menu.py --group desktop --dry-run           # 只看桌面组
```

无 TTY 且没给 `--only/--all/--group` 时会**拒绝运行**并提示，不会瞎猜。

## 分层结构

配置按**应用**分层：一个应用一个目录，目录里放**可直接复制的成品** + 一个 `apply.sh`。
`NN-` 前缀决定应用顺序（数字小的先应用）。

| 层 | 应用 | 目标 | 变体 |
|---|---|---|---|
| `01-fastfetch` | fastfetch | `~/.config/fastfetch/config.jsonc` | 7 套布局 |
| `02-fontconfig` | fontconfig | `~/.config/fontconfig/fonts.conf` | — |
| `03-vscode` | VS Code | `~/.config/Code/User/settings.json` | — |
| `04-noctalia` | Noctalia | `~/.config/noctalia/` + `.local/{bin,share/icons,share/nwg-look}` | — |
| `05-fish` | fish | `~/.config/fish/` | minimal-niri / minimal-labwc / kde |
| `06-fcitx5` | 输入法 | `~/.config/fcitx5/` + `~/.local/share/fcitx5/` | minimal-niri / minimal-labwc / kde / gnome |
| `07-gtk` | GTK | `~/.config/gtk-{3,4}.0/` + `.gtkrc-2.0` | minimal-niri / kde / gnome |
| `08-mpv` | mpv | `~/.config/mpv/` | minimal-niri |
| `09-foot` | foot | `~/.config/foot/` | — |
| `10-kitty` | kitty | `~/.config/kitty/` | — |
| `11-ghostty` | ghostty | `~/.config/ghostty/` | — |
| `12-mako` | mako | `~/.config/mako/` | — |
| `13-fuzzel` | fuzzel | `~/.config/fuzzel/` | minimal-niri / minimal-labwc |
| `14-satty` | satty | `~/.config/satty/` | — |
| `15-thunar` | Thunar | `~/.config/Thunar/` | minimal-niri |
| `16-waybar` | waybar | `~/.config/waybar/` | minimal-labwc |
| `17-starship` | starship | `~/.config/starship.toml` | kde / gnome |
| `18-mimeapps` | 默认应用 | `~/.config/mimeapps.list` | kde |
| `19-qq-flags` | QQ | `~/.config/qq-flags.conf` | — |
| `20-environment-d` | 环境变量 | `~/.config/environment.d/` | — |
| `21-scripts` | 脚本 | `~/.config/scripts/` | — |
| `22-xsettingsd` | xsettingsd | `~/.config/xsettingsd/` | — |
| `23-vimrc` | vim | `~/.vimrc` | — |
| `24-niri` | niri（桌面） | `~/.config/niri/` | minimal-niri |
| `25-labwc` | labwc（桌面） | `~/.config/labwc/` | — |
| `26-xfce4` | xfce4（桌面） | `~/.config/xfce4/` | minimal-niri |
| `27-xdg-portal` | 门户（桌面） | `~/.config/xdg-desktop-portal/` | — |
| `28-plasma` | Plasma（桌面） | `~/.config/*kde*`、`~/.local/share/plasma/` 等 15 个 | — |

**分组**：`common`（通用应用，默认应用）与 `desktop`（桌面专属）两组。
`apply-all.sh` 默认只应用 `common`，加 `--all` 才连桌面组一起上。

```bash
./apply-all.sh                 # common 组（23 层）
./apply-all.sh --all           # 全部 28 层
./apply-all.sh --group desktop 只应用桌面组
./apply-all.sh --only 05-fish 只应用某一层
./apply-all.sh --variant kde   给有该变体的层用该变体
```

**变体**：内容在 shorin 的 5 套 dotfiles 间有差异的应用，会把不同版本收进 `variants/<set>/`。
canonical（`files/`）按 `noctalia > minimal-niri > minimal-labwc > kde > gnome` 优先级取第一个存在的。

**行为**：只覆盖内容有变化的文件；目标已有同内容则跳过；覆盖前备份成 `*.bak.<时间戳>`（已有备份不叠加）。
目标里有、而本层没有的文件会列出来但保留，加 `--prune` 才备份后删除。

## 命令一览

| 命令 | 作用 |
|---|---|
| `./install.sh menu` / `./menu.py` | **交互菜单**：勾选层与变体，先预览再写入 |
| `./apply-all.sh` | 应用 common 组各层（只动配置，不装 ff） |
| `./apply-all.sh --all` | 应用全部 28 层（含桌面组） |
| `./apply-all.sh --only 05-fish` | 只应用指定层（逗号分隔） |
| `./apply-all.sh --variant kde` | 给有该变体的层统一用该变体 |
| `./install.sh` / `all` | 全部 common 层 + `ff` 包装器 + `.bashrc` 集成 |
| `./install.sh layers` | 应用所有层（含桌面组，= `apply-all.sh --all`） |
| `./install.sh fastfetch` | 只应用 01 层（可加 `--profile`） |
| `./install.sh fish` | fish 一键装好：装包 → 05 层 → 可选设为登录 shell |
| `./install.sh ff` | 只装 `~/.local/bin/ff` 与 `.bashrc` 集成 |
| `./install.sh font` | 装 Maple Mono NF 并全局应用（`omarchy pkg add`，需 sudo） |
| `./install.sh update` | 系统更新：`omarchy update`（先建快照 + 跑 migrations） |
| `./install.sh doctor` | 检查 Omarchy 版本、依赖命令、各层状态 |
| `./install.sh status` | 打印各层落地状态 |
| `./install.sh uninstall` | 还原：优先回滚备份，其次删除 |
| `./install.sh help` | 用法 |

单层也可以直接跑：`./05-fish/apply.sh`、`./28-plasma/apply.sh --dry-run`。

通用选项：`--profile <name>`、`--dry-run`、`--yes`、`--with-font`。
单层脚本也支持 `--dry-run`（02 还有 `--family`，03 还有 `--family` / `--replace`）。

## fastfetch 布局方案

用 `--profile` 选，默认 `omarchy`：

| profile | 右侧格式 | 来源 |
|---|---|---|
| `omarchy`（默认） | `┌── Hardware ──┐` / `Software` / `Age·Uptime·Update` 三栏框 | 系统 `/etc/fastfetch/config.jsonc`，仅换 logo 块 |
| `shorin` | 三段式树形（OS/KER/PAK/AGE/USR …） | shorin-arch-setup 的 minimal-niri 原件 |
| `plain` | 同 `shorin`，内置 Arch logo | 同上原件 |
| `gnome` / `kde` / `mint` / `mint-labwc` | 其它发行版风格配色与 logo 协议 | 上游四个变体原件 |

```bash
./install.sh fastfetch --profile shorin
```

所有 profile 的 logo 都指向 `~/.cache/fastfetch_waifu/current.jpg`，由 `ff` 维护。

## 图是从哪来的

`bin/ff` 每次运行做三件事：

1. 缓存（`~/.cache/fastfetch_waifu/waifu_*.jpg`）少于 5 张就补货，按 `nekos.best` → `waifu.im` → `waifu.pics` 依次尝试；
2. 随机挑一张拷成 `current.jpg`；
3. `exec fastfetch "$@"` —— **不传 `--logo`**，让配置里的 `type` / `width` 生效。

实测：有缓存时单次 28~31 ms；空缓存首次补 5 张约 9 秒。

`scripts/fastfetch-random-wife.sh` 是上游原版脚本（已修图源与 shebang），保留给「手动跑一次」或 NSFW 场景：

```bash
scripts/fastfetch-random-wife.sh            # 随机一张
scripts/fastfetch-random-wife.sh --nsfw     # NSFW 图源（缓存目录不同）
```

## 字体

`./install.sh font` 会：

1. `omarchy pkg add maplemono-nf-cn`（Omarchy 仓库，NF = Nerd Font 图标，CN = 含中文）；
2. 动态探测真实 family 名；
3. `omarchy font set "<family>"` → foot / alacritty / kitty / ghostty + `monospace`；
4. 调 `02-fontconfig/apply.sh` 写 `~/.config/fontconfig/fonts.conf`（sans/serif/monospace 全指向 Maple，
   中文回退 `Noto Sans CJK SC`；`system-ui` 无法经 fontconfig 重映射，实测无效，故不处理）；
5. 调 `03-vscode/apply.sh` **深合并**字体键进 `~/.config/Code/User/settings.json`（其它设置保留）；
6. `gsettings` 三个 GTK 字体键。

**顺序不能反**：`omarchy font set` 会整份覆写 `fonts.conf`，所以 02 层必须在它之后执行。
**代价**：Maple Mono 是等宽字体，全局当 sans-serif 用会让 GUI 也是等宽观感。
只想改代码/终端字体：`scripts/font-setup.sh --no-gtk` 并跳过第 4 步。

## 它会改哪些文件

安装（全部可回滚）：

```
~/.config/fastfetch/config.jsonc            ← 01 层；覆盖前备份为 *.bak.<时间戳>
~/.config/fastfetch/.omarchy-config-profile ← 记录用的是哪个 profile
~/.config/fontconfig/fonts.conf             ← 02 层
~/.config/Code/User/settings.json           ← 03 层（默认合并）
~/.config/{fish,fcitx5,gtk-3.0,gtk-4.0,mpv,foot,…}/  ← 04–23 各层（common 组）
~/.config/{niri,labwc,xfce4,xdg-desktop-portal}/      ← 24–27（桌面组，--all 才动）
~/.config/*kde*, ~/.local/share/{konsole,plasma}/     ← 28 plasma（桌面组）
~/.local/bin/ff                             ← 可执行
~/.bashrc                                   ← 带 >>> omarchy-config >>> 标记的块
```

字体（`./install.sh font`）：

```
/usr/share/fonts/…                         ← 由 omarchy pkg add 安装（系统级）
~/.config/fontconfig/fonts.conf            ← 02 层
~/.config/{foot,alacritty,kitty,ghostty}/   ← omarchy font set 写字体行
dconf (gsettings)                          ← GTK 字体键
~/.config/Code/User/settings.json          ← 03 层深合并（仅当该文件是纯 JSON）
```

## 卸载

```bash
./install.sh uninstall
```

- 各层配置：有新备份就回滚，没有就删除（删掉后系统默认配置自动接管）；
- `ff` 与 `.bashrc` 集成块：删除；
- 字体：单独确认。删 `fonts.conf`、把 `omarchy font set` 切回 JetBrainsMono、gsettings 回 Adwaita。
  **字体包本身不删除**（需要时：`omarchy pkg drop maplemono-nf-cn`）。

## 自测与 CI

```bash
python3 tests/validate-configs.py          # 仓库内所有 .json/.jsonc 可解析
bash tests/smoke.sh                        # 隔离 HOME 跑完整流程，末尾打印通过数
bash scripts/tree-hash.sh .                # 当前目录的内容哈希（校验用）
```

`smoke.sh` 用临时 `HOME` + stub 掉的 `omarchy`/`gsettings`/`fc-*`，**不碰真实 `~/.config`**。
CI（`.github/workflows/check.yml`）跑五件事：`bash -n` 全量、`shellcheck -S warning`、
配置解析、`tests/smoke.sh`，以及**校验清单一致性**（`checksums.txt` 与 `bootstrap.sh`
内嵌清单必须相同，且每个登记过的 tag 都能重算出相同哈希）。

## 发版

打完 tag 后必须重新生成校验清单，否则 `bootstrap.sh` 会因为「清单里没有这个版本」而只警告不校验：

```bash
scripts/update-checksums.sh --all-tags     # 重算所有 tag，同时更新 checksums.txt 与 bootstrap.sh
git add checksums.txt bootstrap.sh && git commit -m "chore: 更新校验清单"
```

**约定：tag 一旦推送就不再移动。** 校验清单按 tag 登记内容哈希，移动 tag 会让所有已发布的
`bootstrap.sh` 拒绝安装那个版本——这是有意的，宁可拦住也不要静默装上不一样的东西。

## 文档

- [`docs/GOTCHAS.md`](docs/GOTCHAS.md) —— 16 条实测踩坑：`logo.type` 语义、`preserveAspectRatio` 只支持 iTerm、
  `--pipe` 忽略尺寸、图源可达性、`omarchy font set` 覆写 fonts.conf …
- [`docs/SHORIN-ANALYSIS.md`](docs/SHORIN-ANALYSIS.md) —— 对 `curl -L shorin.xyz/archsetup | bash` 那套一键脚本的完整审计
  （本项目的 fastfetch 素材与部分认知来自该审计）。
- [`THIRD_PARTY.md`](THIRD_PARTY.md) —— 来源、许可与修改点。
- [`CONTRIBUTING.md`](CONTRIBUTING.md) —— 加新布局的步骤、脚本约定、许可注意。
- [`CHANGELOG.md`](CHANGELOG.md) —— 版本变更记录。

## 许可

本项目自身脚本（`install.sh`、`bin/ff`、`scripts/font-setup.sh`）为 MIT；
`04-noctalia/` ~ `28-plasma/` 各层下衍生自 shorin-arch-setup 的配置与 `scripts/fastfetch-random-wife.sh` 为 **AGPL-3.0-or-later**。
分发时请以更严格者为准，详见 [THIRD_PARTY.md](THIRD_PARTY.md)。
