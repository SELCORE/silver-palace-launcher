# Silver Palace Mac 启动器（非官方，实验性）

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · **简体中文** · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

这是一个在 Apple 芯片 Mac 上用 Wine 和 D3DMetal（Apple GPTK）运行 Silver Palace PC 版的启动器。
本项目为非官方项目，与 Elementa Games、Apple、CodeWeavers 无关。游戏账号出现的任何问题需自行承担。

## 需要什么

| | |
|---|---|
| 芯片 | Apple 芯片（M1 或更新）。不支持 Intel Mac |
| macOS | 14 Sonoma 或更新版本 |
| Rosetta 2 | 必需。在“终端”中运行 `softwareupdate --install-rosetta --agree-to-license` |
| 存储空间 | 游戏需 115 GB（官方 PC 配置要求，按 macOS 的算法约 124 GB），Wine 约 1 GB。下载游戏前启动器会检查剩余空间 |
| Apple GPTK | 推荐（见下方 [D3DMetal](#d3dmetal-apple-gptk)） |

## 安装

1. 从 [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest) 下载 `SilverPalaceLauncher.dmg`。
2. 打开磁盘映像，把 **Silver Palace Launcher** 拖到“应用程序”文件夹。
3. 从“应用程序”中打开。该 App 未经公证，所以第一次打开时 macOS 会阻止它。请在 **系统设置 > 隐私与安全性** 中点按一次 **仍要打开**。

## 开始使用

第一次打开时会询问启动器的语言。可以从游戏支持的 12 种语言中选择，之后也可以在 **设置 > 启动器** 中更改。

右下角的大按钮会显示下一步要做的事，按顺序点按即可。

1. **开始准备**：下载为 Silver Palace 编译的 Wine（Silver Wine），并创建 Windows 环境。
2. **下载**：从[官方网站](https://silverpalace.elementagames.com)下载 PC 安装程序，在 Wine 中运行以安装官方启动器，然后直接进入第 3 步。如果“下载”文件夹中已有安装程序，就使用它，这时按钮显示为 **安装游戏**。安装程序的步骤和条款同意请自己完成。
3. **下载游戏**：官方启动器会隐藏窗口，在后台下载游戏（约 42 GB）。进度显示在左侧卡片上。
4. **开始游戏**：隐藏的官方启动器会启动游戏。游戏只有由官方启动器启动才能运行，所以本启动器会替你按下官方启动器的开始按钮。账号登录在游戏内进行。

游戏更新也由官方启动器在后台完成。想查看官方启动器的界面时，请按 **显示启动器**。

## D3DMetal (Apple GPTK)

Silver Palace 是虚幻引擎 5 游戏，所以默认图形引擎是支持 DirectX 12 的 D3DMetal。D3DMetal 不能再分发，需要自己下载：在 [developer.apple.com](https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games) 用 Apple 账户下载“Evaluation environment for Windows games”，放在“下载”文件夹中，启动器就会找到并导入。如果是之后才下载的，可以在 **设置 > 图形** 中导入。如果没有，则使用 DXMT 以 DirectX 11 模式启动。

## 设置（⌘,）

- **游戏**：已安装的游戏和官方启动器、游戏文件夹检查、DirectX（自动/DX11/DX12）、游戏参数
- **Wine**：正在使用的 Wine、winecfg、Wine 终端、C 盘
- **图形**：D3DMetal/DXMT、MetalFX、导入 D3DMetal、Retina、Metal HUD、macOS 游戏模式
- **启动器**：语言、游戏结束后的操作、菜单栏图标和快捷键、游戏时长、背景、更新
- **高级**：输入、故障排除、反作弊、数据文件夹、清理、卸载

**高级 > 反作弊** 中的 **tpshell 兼容处理** 默认开启。它会向腾讯保护壳提供两个 ntdll 函数的替代函数；如果反作弊将此视为篡改，账号可能会被封禁。

## 便捷功能

- **菜单栏图标**：状态和今天的游戏时长、开始游戏、截图、强制退出、报告问题
- **快捷键**：⌘⇧9 截取游戏窗口（保存到“图片 > Silver Palace”），⌃⌥⌘G 强制退出游戏、官方启动器和 Wine
- **游戏期间**：启动器窗口会收进程序坞，游戏结束后重新出现（可以更改）
- **游戏时长**：今天、最近 7 天、总计。只记录在这台 Mac 上
- **卡死检测**：游戏窗口超过 30 秒没有响应时会提醒你，也可以设置为再等 1 分钟后自动关闭
- **报告问题**：生成隐藏了个人信息的英文报告，并可作为 GitHub Issue 提交
- **文字输入修正**：防止游戏内的中文、日文、韩文输入被拆散
- **存储空间**：可以把数据文件夹（Wine、Windows 环境、游戏）移到外置 SSD，也可以清理或卸载

## 启动器更新

启动时会检查新版本，有新版本时会先显示更新内容再更新。会核对下载文件的校验和与签名，并保留替换前的版本，可以在 **设置 > 启动器** 中回退。

## 遇到问题时

- 游戏画面发黑或看起来卡住时，请点按游戏窗口，把它移到最前面。被其他窗口遮挡时，游戏会停止绘制。
- 如果仍然不行，请通过 **设置 > 高级 > 报告问题…** 发送报告。
- 命令行、构建、Wine 运行环境等技术内容请见[英文 README](../README.md)。
