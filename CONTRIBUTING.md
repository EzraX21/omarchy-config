# 贡献指南

这是个**个人**配置项目，但结构按可维护的项目来做。下面是最小必要的约定。

## 环境

- `bash` ≥ 5（用到数组、`[[ ]]`、`${var,,}`）
- `python3`（配置校验与 VS Code 设置合并）
- 可选：`shellcheck`（CI 会跑，本地建议也跑）

## 改动前先跑这两个

```bash
python3 tests/validate-configs.py       # 仓库内所有 .json/.jsonc 能否被解析
bash tests/smoke.sh                     # 隔离 HOME 里跑完整流程
```

`validate-configs.py` 不带参数就扫描整个仓库；以前那个 `config` 参数在改成 4 层结构后已经不存在了，
传了会直接报 `路径不存在: config` 并以 1 退出。

`smoke.sh` 会建一个临时 `HOME`，把 `omarchy` / `gsettings` / `fc-*` 用 stub 替身，
**不会碰你真实的 `~/.config`**。跑完自动清理，最后一行打印 `N 通过, M 失败` 并以失败数决定退出码
（断言数会随改动变，别把数字抄进文档）。

## 目录职责

| 路径 | 职责 | 注意 |
|---|---|---|
| `install.sh` | 唯一入口，子命令分发 | 所有写操作都要能 `--dry-run` |
| `01-fastfetch/` | fastfetch 布局：`config.jsonc` 为默认，`profiles/` 放备选 | 文件名去掉 `.jsonc` 即 profile 名，见下 |
| `02-fontconfig/` | `fonts.conf` 成品 | 字体名写死为 `Maple Mono NF CN`，换字体用 `--family` |
| `03-vscode/` | `settings.json` 片段（会被深合并） | 只放要合并的键 |
| `04-noctalia/` ~ `28-plasma/` | 由 `scripts/gen-layers.py` 生成的树层 | 见下方「树层」一节 |
| `bin/ff` | 运行时工具（每次换图） | 不放配置 |
| `lib/omarchy.sh` | Omarchy 适配层（pkg / update / restart） | 系统操作一律经它，见下 |
| `bootstrap.sh` | 一键安装入口（下载 tarball → 执行 install.sh） | 默认跟随 `main`，别写死版本 |
| `menu.py` | 交互菜单（questionary），只负责选择与调度 | 依赖由 `pyproject.toml` + `uv.lock` 管 |
| `scripts/` | 较重的独立流程（字体、上游脚本） | 可单独执行并有 `--help` |
| `tests/` | 自测与校验 | CI 跑的就是这两个 |

## 加一套新的 fastfetch 布局

1. 把配置放进 `01-fastfetch/profiles/<名字>.jsonc`（默认布局是 `01-fastfetch/config.jsonc`）；
2. 在 `01-fastfetch/apply.sh` 的 `profile_path()` 里加一个 `case` 分支；
3. 更新 `README.md` 的 profile 表格；
4. 跑 `python3 tests/validate-configs.py` 与 `bash tests/smoke.sh`；
5. 如果这份配置来自第三方仓库，**必须在 `THIRD_PARTY.md` 登记来源与许可**。

`logo` 段请遵守两条硬规则（细节见 [`docs/GOTCHAS.md`](docs/GOTCHAS.md)）：

- `logo.type` 是**渲染协议**（`sixel`/`kitty`/`chafa`），不是文件类型；写 `file` 会把图片当文本读；
- **不要同时给 `width` 和 `height`**，图片会被拉伸；`preserveAspectRatio` 只对 iTerm 有效。

## 树层（04 及以后）

`04-noctalia` 及以后的层由 `scripts/gen-layers.py` 从 shorin 仓库生成，结构统一：

```
NN-app/
├── layer.conf     LAYER_NAME / GROUP / DESTS / VARIANT_SETS
├── apply.sh       转发给 lib/apply-tree.sh
└── files/         按「相对 $HOME 的路径」镜像
    └── .config/app/…
    variants/<set>/files/…    内容不同的备选
```

改这些层**不要手改**，改生成器再重跑：

```bash
python3 scripts/gen-layers.py --shorin ../shorin-repo --dry-run   # 先看计划
python3 scripts/gen-layers.py --shorin ../shorin-repo            # 重新生成
```

生成器会先删掉已生成的层目录再重建，所以结果可复现。
新增一个应用：往 `LAYERS` 里加一条 `(层号-名字, 组别, [目标路径…])`，重跑即可。

## Python 与 uv

`menu.py` 是唯一的 Python 入口，依赖用 uv 管理：

- `pyproject.toml`：项目元数据 + `questionary` 依赖，`[tool.uv] package = false`（只当运行环境）
- `uv.lock`：锁文件，**改动依赖后必须重新生成**：`uv lock`
- `menu.py` 头部还有 PEP 723 块，所以 `./menu.py` 能脱离项目环境独立跑

改了 Python 代码后验证：

```bash
uv run --quiet menu.py --list                    # 能列出 28 层
uv run --quiet menu.py --only 05-fish --dry-run   # 非交互预览
uv run --quiet menu.py < /dev/null; echo $?       # 无 TTY 应返回 2
```

约定：

- Python 侧不要调用 `sudo`/`pacman`——`menu.py` 只负责**选择和调度**，系统操作仍走 `install.sh` → `lib/omarchy.sh`。
- 非交互路径必须可用（CI 依赖它），且默认只预览不写入。

## 系统操作约定（重要）

- **所有系统操作必须走 omarchy CLI**，经由 `lib/omarchy.sh`：
  `pkg_add` / `pkg_aur_add` / `pkg_present` / `pkg_drop` / `system_update` / `restart_component`。
- **禁止**在脚本里直接调 `pacman` / `yay` / `paru`。`pacman -Syu` 在 Omarchy 上会被挡住，
  且绕过快照与 migrations；更新只走 `omarchy update`（`./install.sh update`）。
- 纯配置操作（写 `~/.config`）不要依赖 omarchy，这样非 Omarchy 上用 `apply-all.sh` 仍可用。
- 需要 omarchy 的动作前调 `require_omarchy "描述"`，缺命令时报清晰错误而不是继续猜。

## 改脚本的约定

- `set -euo pipefail`；
- **不要在 `set -e` 下用裸 `[ ... ] && 命令` 当语句** —— 条件为假会直接退出脚本，用 `if`；
- `local x` 与 `x=$(命令)` 分开写（避免 SC2155），也不用 `for x in $(seq n)`（用 `while` 或 C 风格循环）；
- 覆盖用户文件前**必须备份**，且只在「本工具第一次接管」时备份，避免把用户原始备份挤掉；
- 新增的写操作要同时支持 `--dry-run` 与回滚（`uninstall`）；
- 面向用户的输出用 `say` / `info` / `warn` / `die`，不要直接 `echo` 混杂。

## 提交信息

`<type>: <一句话>`，正文写「为什么」而不只是「改了什么」。类型用 `feat` / `fix` / `docs` / `test` / `chore`。

```
feat: 新增 minimal-labwc 布局
fix: 重复安装不再覆盖用户原始配置的备份
docs: GOTCHAS 补 system-ui 无法重映射
```

## 许可注意

本项目是 **MIT + AGPL-3.0 混合**：

- `install.sh`、`bin/ff`、`scripts/font-setup.sh`、`tests/` 是 MIT；
- `01-fastfetch/` 与 `04-noctalia/` 下衍生自 shorin-arch-setup 的配置、以及 `scripts/fastfetch-random-wife.sh` 是 **AGPL-3.0-or-later**。

所以：

- 不要给 AGPL 文件加 MIT 头，也不要反向「洗白」出处；
- 新增的衍生配置要写进 `THIRD_PARTY.md`（上游 URL、许可、你改了哪几行）；
- 引入新依赖时同时更新 `THIRD_PARTY.md`。

## 不要提交的东西

`.testhome/`、`*.bak.*`、任何包含个人路径或主机名的调试产物（都已写进 `.gitignore`）。
提交前 `git status --short` 看一眼。

## 首次推送到 GitHub

```bash
# 已安装 gh CLI 的话（推荐）
gh repo create omarchy-config --public --source=. --remote=origin --push

# 没装 gh：网页上新建空仓库，然后
git remote add origin git@github.com:<你的用户名>/omarchy-config.git
git branch -M main
git push -u origin main
```

推完两件小事：

1. 徽章与 CHANGELOG 里的仓库链接已指向 `EzraX21/omarchy-config`，**fork 或改名后记得同步**；
2. 在仓库 Settings → Topics 里填：
   `omarchy` `archlinux` `fastfetch` `dotfiles` `hyprland` `maple-font`

## 发版流程

```bash
# 1) 改 VERSION 与 CHANGELOG（[未发布] → [x.y.z] + 日期）
# 2) 确认干净
git status --short && bash tests/smoke.sh
# 3) 提交、打标签、推送
git commit -am "chore(release): v0.2.0"
git tag -a v0.2.0 -m "v0.2.0"
git push && git push origin v0.2.0
```

`VERSION` 是脚本读取的单一事实来源（`./install.sh status` 会显示它），
所以改版本时**先改 `VERSION`**，再同步 `CHANGELOG.md` 和 `install.sh` 的提交标题。
