<div align="center">

# 🖼️ LianWall GUI

Qt6/QML 图形前端 — [lianwall](https://github.com/Yueosa/lianwall) 动态壁纸管理器的控制面板

[![Version](https://img.shields.io/badge/version-3.0.0-blue.svg)](https://github.com/Yueosa/lianwall-gui/releases)
[![License](https://img.shields.io/badge/license-LianWall-green.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-Wayland-blueviolet.svg)](https://wayland.freedesktop.org/)
[![Qt](https://img.shields.io/badge/Qt-6.x-41CD52?logo=qt)](https://www.qt.io/)

</div>

> **lianwalld v7.0.0 多屏守护进程的图形化客户端** 🎯
> - 通过 **Unix Socket** 直连 daemon，实时事件驱动（含 `output_changed` 多屏事件）
> - **桌面（Screens）** — 按 Wayland 逻辑坐标等比呈现的多屏可视化舞台 + 焦点屏幕悬浮控制栏
> - **画廊（Gallery）** — 无框沉浸壁纸网格、目标屏幕同步投送、横竖屏智能适配与右侧详情抽屉
> - **设置（Settings）** — 五分区设置中心：外观目录、多屏与渲染后端、显存保护/手动覆盖、Hooks 作用域与各屏渲染诊断日志
> - **系统托盘** — 后台驻留，关闭窗口 ≠ 退出
> - **中/英双语** — 329 条完整翻译，运行时切换即时生效

**关于版本更新日志，请查看 [CHANGELOG](./CHANGELOG.md)**

---

## 3.0 界面

GUI 3.0.0 配套 `lianwalld 7.0.0`。顶部三空间分段导航收敛为 **桌面（Screens）**、**画廊（Gallery）** 与 **设置（Settings）**（`Alt+1..3` 切换）。默认窗口为 `1160 × 720`（最小 `820 × 560`），尺寸可随合成器调整。下方 1.6 截图仅供历史参考。

- **多屏可视化控制**：桌面舞台读取 `GetOutputs` 逻辑坐标，将横竖屏按真实相对位置等比排布；单击显示器即聚焦控制栏，可独立切图、暂停/恢复、切换视频/图片、设置轮换间隔与单屏 `fit` / `decode` / 启动模式覆盖，多屏时支持「全部上一张 / 全部下一张」。外部后端（`mpvpaper` / `awww`）下自动回退为单屏统一舞台。
- **沉浸画廊与直投**：顶部目标屏幕胶囊与桌面焦点联动，支持「适配当前屏」与横/竖屏筛选（竖屏浏览自动切换 3:4 卡片），悬停即可一键投送至目标或任意屏幕，单击展开右侧详情抽屉查看分辨率、归属屏幕、排班时段、收藏与统计。
- **五分区设置与诊断**：整合常规目录、外观语言、显示与渲染后端、显存保护与手动覆盖（降级/恢复/重置）及只读探测、带屏幕作用域徽标的 Hooks 列表，以及各屏实时渲染统计与守护进程日志查看/导出。

时段外的壁纸也可以点击投送或双击立即设置；目录时段只约束自动候选。收藏与排除轮换相互独立，资料由 daemon 保存到 XDG 数据目录，清理 GUI 缩略图不会丢失。

桌面菜单通过 `lianwall-gui --show` 打开窗口；直接运行默认进入托盘。安装将 PNG 图标放在 `share/pixmaps`，许可证放在 `share/licenses/lianwall-gui`。

## 📸 1.6 界面预览

| 仪表盘 | 壁纸库 |
|:------:|:------:|
| ![Dashboard](image/dashboard.png) | ![Library](image/library.png) |

| 设置 | 关于 |
|:----:|:----:|
| ![Settings](image/settings.png) | ![About](image/about.png) |

---

## 📦 安装

### Arch Linux (AUR)

```bash
# 使用 AUR helper
paru -S lianwall-gui
# 或
yay -S lianwall-gui
```

### 手动编译

```bash
git clone https://github.com/Yueosa/lianwall-gui.git
cd lianwall-gui

cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build

# 安装（可选）
sudo cmake --install build
```

### 依赖

#### 运行依赖

| 包 | 说明 |
|----|------|
| Qt 6 (Core, Gui, Widgets, Quick, QuickControls2, Network) | GUI 框架；当前本机构建二进制要求Qt 6.12 |
| ffmpeg | 视频缩略图提取 |
| [lianwall](https://github.com/Yueosa/lianwall) ≥ 7.0.0 | 守护进程 (lianwalld) |

#### 编译依赖

| 包 | 说明 |
|----|------|
| CMake ≥ 3.16 | 构建系统 |
| Qt6 ≥ 6.10 开发包 | 含 LinguistTools；过滤器使用Qt 6.10 API |
| C++17 编译器 | GCC ≥ 9 / Clang ≥ 10 |

---

## 🚀 使用

```bash
# 后台托盘启动
lianwall-gui

# 启动并显示主窗口
lianwall-gui --show

# 或从编译目录
./build/lianwall-gui
```

启动后 GUI 会自动连接 `lianwalld` 守护进程。如果 daemon 未运行，会自动查找并拉起（搜索顺序：`/usr/bin/lianwalld` → `~/.local/bin/lianwalld` → 同目录）。

---

## 🏠 界面

| 页面 | 功能 |
|------|------|
| **桌面 (Screens)** | Wayland 真实逻辑坐标多屏拓扑舞台、焦点屏幕控制栏（切图/模式/间隔/Fit/Decode）、全部屏幕批量步进与状态耳语条 |
| **画廊 (Gallery)** | 无框壁纸网格、目标屏幕联动投送、横竖屏智能适配、搜索/筛选/排序、悬停快捷投送与右侧详情抽屉 |
| **设置 (Settings)** | 五分区设置中心：常规与目录、显示与渲染、显存保护与手动覆盖、Hooks 多屏作用域列表、各屏诊断与实时日志 |

顶部居中三空间分段导航可用 `Alt+1..3` 切换；“关于”与服务操作位于右上角圆角应用菜单。窗口关闭后继续驻留托盘，“退出 GUI 与服务”才会关闭两者。

---

## 🏗️ 架构

```
lianwall-gui (Qt6/QML)
    │
    ├── DaemonClient ──── Unix Socket ──── lianwalld (Rust)
    │     (QLocalSocket)    JSON V3         (/tmp/lianwall.sock)
    │
    ├── DaemonState ────── 事件订阅 ────── WallpaperChanged
    │                                       ConfigChanged
    │                                       TimeInfo
    │
    ├── ConfigManager ──── GetConfig/SetConfig
    │     (Q_PROPERTY)      + QSettings (本地 GUI 设置)
    │
    └── WallpaperListModel + ThumbnailProvider
          (QAbstractListModel)  (ffmpeg + 磁盘缓存)
```

---

## ⚙️ 配置

### Daemon 配置

通过设置页或 `lianwall config` 命令管理，存储在 `~/.config/lianwall/config.toml`。

### GUI 本地设置

存储在 QSettings 默认位置：

| 设置 | 说明 | 默认值 |
|------|------|--------|
| `app/theme` | 界面主题 (`lian` / `lian-dark`) | `lian` |
| `app/language` | 界面语言 (`zh_CN` / `en`) | `zh_CN` |

---

## 🎨 主题色

提供浅色/深色主题及三种强调色，设置后立即生效：

| 强调色 | 浅色主题 | 深色主题 |
|--------|----------|----------|
| 鸢尾（默认） | `#79558f` | `#d3b4ea` |
| 樱粉 | `#a45f78` | `#f0b3ca` |
| 天空 | `#46758e` | `#a5d1e9` |

---

## 📄 许可证

LianWall License — 详见 [LICENSE](LICENSE) 文件

自由使用、修改、分发，但未经作者同意不得用于商业盈利。

## 👤 作者

**Lian** ([Yueosa](https://github.com/Yueosa))

## 开发回归测试

Qt Test 为可选构建依赖，正常构建无需安装。启用测试后，可使用临时模拟 Unix socket
验证超时、重连、请求匹配、操作状态和图库快照；测试不启动壁纸引擎。
`settings`测试使用离屏Qt Quick真实控件，验证Enter/Esc与焦点、输入验证、小数和规范化目录显示、参数原样传递/失败草稿，以及翻译完整性与占位符。默认三套CTest均在临时目录运行。

```sh
cmake -S . -B build-tests -DLIANWALL_BUILD_TESTS=ON -DCMAKE_BUILD_TYPE=Debug
cmake --build build-tests -j
ctest --test-dir build-tests --output-on-failure
```


首次连接找不到 daemon 时，GUI 会尝试拉起一次；成功连接过之后，断线仅尝试重连，不会自动重启已停止的 daemon。

## 本地设置与缩略图缓存

GUI 设置存放于 `$XDG_CONFIG_HOME/lianwall/gui.conf`（默认 `~/.config/lianwall/gui.conf`）。
自定义 XDG 路径且新文件不存在时，自动原子复制旧 HOME 路径的设置，保留原文件；复制失败则继续使用旧文件并记录警告。
缩略图位于 `$XDG_CACHE_HOME/lianwall/thumbnails`（默认 `~/.cache/lianwall/thumbnails`），设置页显示同一路径。

新版缓存键包含源文件路径、大小与修改/元数据时间；刷新后重新检查源文件，损坏缓存自动重新生成。
同键并发请求共享生成结果，JPEG 原子保存；磁盘写入失败记录警告，仍显示内存中的图片。
新版 `v2_*.jpg` 缓存按最旧写入时间清理，软上限 512 MiB / 4096 项；首次访问、每 64 次访问或间隔 60 秒检查，允许短时超限。
旧 Qt 应用缓存目录暂不自动清理，不删除原始壁纸、权重或用户设置。
测试还覆盖取消等待、运行中视频任务退出及缓存写入失败；大图库滚动观感仍需图形会话实测。

静态引擎配置统一使用 `image_engine.awww_args`；本版 GUI 需与支持该键的 daemon 配套升级，
不再发送旧 `swww_args`。旧 TOML 的备份与迁移由 daemon/core 负责，详见主仓库 README。

### 自定义 daemon socket 与重启

配置了自定义 `daemon.socket_path` 时，以相同路径启动 GUI：

```bash
lianwall-gui --socket /run/user/1000/lianwall.sock
```

默认路径仍为 `/tmp/lianwall.sock`；`--socket` 支持绝对/相对路径与 `~/`，按端点区分 GUI 单实例。
托盘重启先取得 Shutdown 回执，再等待旧 socket 释放（最多 15 秒）后启动新 daemon；启动成功表示进程已发起，连接状态随后确认就绪。
设置查询会合并并丢弃被新事件淘汰的旧快照，断线后重置加载状态；销毁配置对象不会接收迟到回调。
通信请求每帧最多 1 MiB，超过时本地拒绝；响应每帧最多 64 MiB，超过时断线重同步。

本版 GUI 3.0.0 请配套 daemon/CLI 7.0.0，旧配置键按既有规则迁移。主要维护作者本机 Linux/Hyprland（已验证多输出横竖屏混排），其他桌面环境未经完整验证；内置引擎支持范围与系统库要求见 daemon 7.0.0 发行说明。

开发或便携运行时可用`lianwall-gui --show --daemon-executable /absolute/path/to/lianwalld`固定自动启动及菜单重启所使用的daemon；也支持`LIANWALL_DAEMON_EXECUTABLE`环境变量。指定路径无效时失败，不静默回退到系统旧版本。此选项不替换已经运行的服务，升级预览前需先停止旧服务。SIGTERM/SIGINT仅退出GUI，壁纸服务继续运行；菜单“退出GUI与服务”才显式停止两者。
