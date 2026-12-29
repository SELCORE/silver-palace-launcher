# Silver Palace Mac 启动器（非官方，实验性）

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · **简体中文** · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

👉 **[新手从这里开始](START.zh-Hans.md)** · [4 步完成安装](START.zh-Hans.md) · [游戏打不开？](START.zh-Hans.md#游戏打不开) · [FAQ](FAQ.zh-Hans.md)

提问和解决问题：欢迎加入 [Discord 社区](https://discord.gg/y9mxJv2ctT)。

这是一个在 Apple 芯片 Mac 上用 Wine 和 D3DMetal（Apple GPTK）运行 Silver Palace PC 版的启动器。
本项目为非官方项目，与 Elementa Games、Apple、CodeWeavers 无关。游戏账号出现的任何问题需自行承担。

## 需要什么

| | |
|---|---|
| 芯片 | Apple 芯片（M1 或更新）。不支持 Intel Mac |
| macOS | 推荐 27。已确认 26.6 或更高版本可以启动游戏。在 macOS 26.2 上游戏窗口不会出现，只有内存不断增长（[#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)）。同一台 Mac 更新到 macOS 27 后可以启动。26.3 到 26.5 尚未测试。启动器本身可在 14 Sonoma 及以上打开，低于 27 时会在开始游戏前提示一次更新 |
| Rosetta 2 | 必需。在“终端”中运行 `softwareupdate --install-rosetta --agree-to-license` |
| 存储空间 | 游戏需 115 GB（官方 PC 配置要求，按 macOS 的算法约 124 GB），Wine 约 1 GB。下载游戏前启动器会检查剩余空间 |
| Apple GPTK | 启动器会自动下载并安装 D3DMetal（见下方 [D3DMetal](#d3dmetal-apple-gptk)） |

### Mac 预估配置（估计）

这些是估计值，不是测试出的极限。它们依据下面 [Mac 兼容性](#mac-兼容性目前收到的报告) 表中的报告，野外和战斗的数据会随报告陆续补上。游戏是 Windows PC 游戏，通过 Wine 和 Rosetta 2 运行，所以 Mac 需要比官方 Windows 配置（最低 GTX 1060 和 12 GB 内存，推荐 RTX 3060 和 16 GB）更宽裕。

| | 最低（估计） | 推荐（估计） | 已测试 |
|---|---|---|---|
| 芯片 | M1 Pro、M2 Pro、M3、M4 | M3 Max、M4 Pro、M5 Pro 或更新 | M5 Pro（16 核 GPU） |
| 内存 | 16 GB（8 GB 很难正常玩，有人用 M2 只有 1~10 FPS 左右） | 24 GB 或以上 | |
| macOS | 26.6 | 27 或更新 | 27 |
| 剩余空间 | 游戏 115 GB + Wine 约 1 GB | 同左，并留出补丁空间 | |
| Silver Wine | 低配版（下载约 56 MB，磁盘少占约 1 GB；不会更快） | 标准版 | 两者 |
| 游戏设置 | 低画质、开启超分辨率、限制 30 FPS | 高画质、DLSS（MetalFX）、60 FPS | 标题画面，3600x2338，高画质：60 Hz 下 60 FPS（GPU 每帧约 12 ms）；120 Hz 下用 DLSS（MetalFX）107-120 FPS。60 FPS 时游戏占用约 2.2-2.8 GB 内存和 1.5-2.5 个 CPU 核心 |

### Mac 兼容性（目前收到的报告）

玩家和开发者在自己的 Mac 上看到的结果。每行一份报告。表里没有的 Mac 也可能可以运行。

| Mac | 芯片 | 内存 | macOS | 图形 | 结果 | 说明 | 来源 |
|---|---|---|---|---|---|---|---|
| MacBook Pro (Mac17,9) | M5 Pro, 16-core GPU | 24 GB | 27.0.1 | DXMT | ✅ 可以玩 | 12/14 实际游玩，用 Metal HUD 测量（未记录场景，帧率封顶 60）：平均 50-58 FPS；较长的几局里最低的一秒为 10-36 FPS。Metal HUD 的进程内存最高约 16 GB | 开发者 |
| Mac17,2 | M5 | 16 GB | 27.2.1 | D3DMetal 4.0 beta 4 | ✅ 可以玩 | 与 26.2 那一行是同一台 Mac，升级 macOS 后可以启动。游戏内网页（用户中心）在 DX11 下会让游戏退出，v0.3.32 已修复 | [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6), [#12](https://github.com/SELCORE/silver-palace-launcher/issues/12) |
| Mac mini | M6 (as reported) | 16 GB | 27.2 | D3DMetal 4.0 beta 4 | ✅ 可以玩 | 4K 显示器（1 倍）：从 v0.3.21 起配合 MetalFX 以 3840x2160 渲染 | [#8](https://github.com/SELCORE/silver-palace-launcher/issues/8) |
| Mac16,9 | M4 Max | 64 GB | 27.2.1, 26.6.2 | DXMT, D3DMetal 3.0 | ⚠️ 可以玩，有问题 | 两个版本都能打开游戏窗口。把默认浏览器从 Safari 换成 Chrome 后才能登录 | [#7](https://github.com/SELCORE/silver-palace-launcher/issues/7) |
| MacBook Pro | M5 Max, 32-core GPU | — | 27.2.1 | D3DMetal 3.0 | ⚠️ 可以玩，有问题 | 4K 极高 + DLSS 质量：约 15 分钟后在对话场景中 GPU 卡死。关闭 MetalFX、体积雾和光照调到中后正常 | Reddit |
| — | M4 Pro | — | 27.2.1 | D3DMetal, DX11 | ⚠️ 可以玩，有问题 | DX11 下游戏内登录页面是黑的。DirectX 设为自动或 DX12 后正常 | Discord |
| Mac17,3 | M5 | 16 GB | 26.6.2 | DXMT | ✅ 可以玩 | 报告者玩过，说运行流畅 | [#11](https://github.com/SELCORE/silver-palace-launcher/issues/11) |
| MacBook Pro 16" (MacBookPro18,1) | M1 Pro, 16-core GPU | 16 GB | 26.6.2 | D3DMetal 3.0, MetalFX | ✅ 可以玩 | 均衡设置，开启超分，1728x1117，60 FPS 上限：在开头区域自由移动约 30 FPS（报告者）。启动器记录：前 5 分钟平均 51 FPS，之后平均 41 FPS（GPU 每帧约 23 ms），游戏内存最高 12 GB | [#15](https://github.com/SELCORE/silver-palace-launcher/issues/15) |
| Mac17,2 | M5 | 16 GB | 26.2 | DXMT, D3DMetal | ❌ 游戏窗口不出现 | 两种引擎下内存都以每秒约 125 MB 增长，窗口始终不出现 | [#5](https://github.com/SELCORE/silver-palace-launcher/issues/5), [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6) |
| Mac16,6 | M4 Max | 36 GB | 15.5 | D3DMetal 3.0 | ❌ 游戏窗口不出现 | 内存以每秒约 100 MB 增长到 27 GB，窗口不出现 | [#9](https://github.com/SELCORE/silver-palace-launcher/issues/9) |

尚无报告：macOS 26.3 到 26.5、16 GB 的标准版 M1 和 M2 芯片，以及野外和战斗中的 FPS 与内存。**添加你的 Mac：** 打开 **设置 > 图形 > Metal HUD**，让游戏保持在最前面玩一段时间，然后选择 **报告问题 > 运行正常：分享我的 Mac 的结果**。报告会包含你的 Mac、macOS 和设置，以及上一局每分钟的内存、CPU 和 FPS（窗口出现后的前 5 分钟，通常是标题和登录，会单独统计）。不开 Metal HUD 时只有内存和 CPU。

## 安装

1. 从 [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest) 下载 `SilverPalaceLauncher.dmg`。
2. 打开磁盘映像，把 **Silver Palace Launcher** 拖到“应用程序”文件夹。
3. 从“应用程序”中打开。该 App 未经公证，所以第一次打开时 macOS 会阻止它。请在 **系统设置 > 隐私与安全性** 中点按一次 **仍要打开**。

## 开始使用

启动器会以 Mac 的语言打开。可以在第一个界面的上方，或之后在 **设置 > 常规** 中，改成游戏支持的 12 种语言之一。游戏内文字语言也可以一起更改。

点一次 **开始安装**，就会用适合这台 Mac 的推荐设置，连续完成第 1 到第 3 步。如果中途停下，右下角的大按钮会显示下一步要做什么。

1. **开始准备**：下载为 Silver Palace 编译的 Wine（Silver Wine，约 295 MB），并创建 Windows 环境。
2. **下载**：从[官方网站](https://silverpalace.elementagames.com)下载 PC 安装程序，在 Wine 中运行以安装官方启动器，然后直接进入第 3 步。安装窗口中的提示和条款同意请自行完成。
3. **下载游戏**：官方启动器在隐藏窗口的状态下于后台下载游戏（约 42 GB），进度显示在左侧卡片上。
4. **开始游戏**：隐藏的官方启动器启动游戏。游戏只能由官方启动器启动，所以本启动器会代为点击官方启动器的开始按钮。如果官方启动器或游戏没有出现，会在 5 秒、10 秒、20 秒后再按一次。账号登录在游戏内进行。

游戏更新也由官方启动器在后台完成。想直接查看官方启动器界面时，点击 **显示启动器**。

首页会显示官方 **公告** 和 **更新说明**、在这台 Mac 上的 **游戏时长**，以及上一局的 **平均 FPS**。背景是官方启动器的图片，可在 **设置 > 常规** 中换成官网视频。图片和视频只保存在这台 Mac 上。

## D3DMetal (Apple GPTK)

Silver Palace 是使用 DX11 和 DX12 的虚幻引擎 5 游戏。默认图形引擎是两者都支持的 Apple GPTK 中的 D3DMetal，DXMT 只支持 DX11。

- 在 **设置 > 图形 > 获取 D3DMetal…** 中同意 Apple 的许可后，启动器会下载并安装。macOS 27 安装 D3DMetal 4（GPTK 4.0 测试版），更早的版本安装 3.0。安装前会校验校验和与 Apple 签名。
- 如果 4.0 测试版画面卡住或游戏无法启动，请在同一位置切换到 3.0。
- 也可以从 developer.apple.com 自行下载“Evaluation environment for Windows games”并导入。
- 没有 D3DMetal 时，会用 DXMT 以 DX11 模式启动。

## 设置（⌘,）

平时用的标签页：

- **常规**：语言、游戏结束后的操作、启动器窗口和菜单栏图标、背景视频、启动器更新与回退、快捷键
- **图形**：图形引擎（D3DMetal/DXMT）、DirectX、获取 D3DMetal、MetalFX（DLSS）、游戏画质档位（**安静**、**均衡**、**性能**）与备份、使用电池时安静、Retina、Metal HUD、DX11 帧率限制、显示器刷新率
- **游戏**：已安装的游戏和官方启动器、导入游戏文件夹、数据文件夹（移到外置磁盘）、清理、文字输入、手柄

**故障排除用** 标签页（平时无需更改）：

- **高级**：低配兼容、自动关闭卡死的游戏、诊断日志、修复启动器、报告问题、检查、Wine（标准/低配）、查找游戏、着色器缓存、环境变量与代理、游戏启动与官方启动器、macOS 游戏模式、16 GB Mac 显存限制、日志自动删除、卸载启动器
- **实验性**：验证不足或可能导致账号封禁的功能：tpshell 兼容处理、Metal 4、光线追踪、用 MetalFX 进行 FSR 帧生成、arm64 Wine（不用 Rosetta）、账号切换。只有在清楚其作用时才开启。

## 便捷功能

- **菜单栏图标**：状态和今日游戏时间、开始游戏、截图、强制退出、报告问题。开启图标后，关闭窗口启动器也会留在菜单栏
- **快捷键**（游戏在最前面时）：⌘⇧9 截取游戏窗口（保存到 图片 > Silver Palace），⌃⌥⌘G 强制退出游戏、官方启动器和 Wine
- **游戏期间**：启动器窗口收进 Dock，游戏结束后再出现（可更改）
- **游戏时间**：今天、最近 7 天、总计。只记录在这台 Mac 上
- **游戏画质档位**：只更改游戏设置文件中的帧率限制和画质。更改前的设置会备份，使用电池时切到“安静”后，接上电源会恢复原设置
- **卡死检测**：游戏窗口超过 30 秒无响应时提醒你，需要的话再等 1 分钟后关闭游戏
- **内存守护**：游戏窗口出现之前，如果 Wine 进程超过 Mac 内存的 70%（内存压力为“严重”时为 40%），会记录内存信息并关闭游戏。窗口出现过的游戏不会因为内存被关闭
- **官方启动器管理**：启动器窗口打开时，会先在隐藏状态下启动官方启动器并暂停，让开始游戏更快。游戏窗口出现 2 分钟后，会关闭持续占用 CPU 的官方启动器（**高级 > 开始游戏与官方启动器**）
- **手柄按键图标**：游戏会把 DualSense 也识别为 Xbox 手柄。在 **游戏 > 手柄** 中选择 PlayStation，就会显示 PS5 按键图标
- **游戏内网页**：为防止用户中心或登录窗口导致游戏关闭，会在游戏设置文件（Engine.ini）中关闭这些页面的 GPU 加速。不会改动游戏文件
- **文字输入修正**：防止游戏内的中文、日文、韩文被拆散
- **macOS 游戏模式**：可以在游戏期间保持开启游戏模式（需要 Xcode 自带的 `gamepolicyctl`）
- **存储空间**：可以把数据文件夹（Wine、Windows 环境、游戏）移到外置 SSD，清理日志和临时文件，或保留游戏/全部删除

## Silver Wine

启动器只使用一个为 Silver Palace 专门编译的 Wine（CrossOver 26.3 源码 + DXMT，含 ACE 补丁）。有新版本时，会在游戏和官方启动器都关闭的时候原地替换。在 **高级 > Wine** 中可以在标准版和低配版（下载更小，占用磁盘更少）之间选择。不用 Rosetta 运行的 arm64 Wine 是 **实验性** 中的测试版（需要 macOS 27 及以上）。

## 启动器更新

启动时和每 30 分钟检查一次新版本。如果开启了 **设置 > 常规 > 自动更新启动器**（默认），会提前下载，并在窗口关闭期间或退出启动器时自动替换。小更新（0.4.5 → 0.4.6）不会提示，更新内容见[发布页面](https://github.com/SELCORE/silver-palace-launcher/releases)。大更新会在横幅上显示 **更新** 和 **查看更新内容**。游戏中、正在开始游戏或下载时会等待。会校验下载文件的校验和与签名，并保留替换前的版本，可在 **设置 > 常规** 中回退。游戏更新由官方启动器负责。

## 遇到问题时

- 游戏画面发黑或看起来卡住时，请点击游戏窗口使其位于最前面。被其他窗口遮住时，游戏会停止绘制。
- **高级 > 检查 > 一键检查** 只检查 Wine、Windows 环境、游戏文件、剩余空间、官方启动器和网络连接，能修的会显示修复按钮。
- 仍然不行的话，试试 **高级 > 修复启动器**。它会关闭残留的 Wine 进程，并重新整理 Wine、Windows 环境和图形文件（不会改动游戏文件）。
- 过场动画卡住或画面错乱时，试试开启 **高级 > 低配兼容**。
- 还是解决不了，请通过 **报告问题…** 把隐藏了个人信息的英文报告作为 GitHub Issue 发送。说明可以用中文写。运行顺利的话，请用 **运行正常：分享我的 Mac 的结果** 告诉我们。
- 常见问题见 [FAQ](FAQ.zh-Hans.md)，命令行、构建、Wine 运行环境等技术内容见[英文 README](../README.md)。
