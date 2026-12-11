# Silver Palace Mac 啟動器（非官方，實驗性）

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · **繁體中文** · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

這是在 Apple 晶片 Mac 上以 Wine 和 D3DMetal（Apple GPTK）執行 Silver Palace PC 版的啟動器。
本專案為非官方專案，與 Elementa Games、Apple、CodeWeavers 無關。遊戲帳號發生的任何問題需自行負責。

## 需要什麼

| | |
|---|---|
| 晶片 | Apple 晶片（M1 或更新）。不支援 Intel Mac |
| macOS | 14 Sonoma 或更新版本 |
| Rosetta 2 | 必要。在「終端機」執行 `softwareupdate --install-rosetta --agree-to-license` |
| 儲存空間 | 遊戲需 115 GB（官方 PC 規格需求，依 macOS 的算法約 124 GB），Wine 約 1 GB。下載遊戲前啟動器會檢查剩餘空間 |
| Apple GPTK | 建議安裝（請見下方 [D3DMetal](#d3dmetal-apple-gptk)） |

## 安裝

1. 從 [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest) 下載 `SilverPalaceLauncher.dmg`。
2. 打開磁碟映像檔，將 **Silver Palace Launcher** 拖到「應用程式」資料夾。
3. 從「應用程式」打開。這個 App 未經公證，第一次打開時 macOS 會阻擋。請到 **系統設定 > 隱私權與安全性** 按一次 **強制打開**。

## 開始使用

第一次打開時會詢問啟動器的語言。可從遊戲支援的 12 種語言中選擇，之後也能在 **設定 > 啟動器** 中變更。

右下角的大按鈕會顯示下一步要做的事，依序按下即可。

1. **開始準備**：下載為 Silver Palace 建置的 Wine（Silver Wine），並建立 Windows 環境。
2. **下載**：從[官方網站](https://silverpalace.elementagames.com)下載 PC 安裝程式，在 Wine 中執行以安裝官方啟動器，接著直接進入第 3 步。如果「下載項目」資料夾中已有安裝程式，就使用它，這時按鈕會顯示 **安裝遊戲**。安裝程式的步驟與條款同意請自行完成。
3. **下載遊戲**：官方啟動器會隱藏視窗，在背景下載遊戲（約 42 GB）。進度會顯示在左側卡片上。
4. **開始遊戲**：隱藏的官方啟動器會啟動遊戲。遊戲必須由官方啟動器啟動才能執行，所以本啟動器會代你按下官方啟動器的開始按鈕。帳號登入在遊戲內進行。

遊戲更新也由官方啟動器在背景完成。想看官方啟動器的畫面時，請按 **顯示啟動器**。

## D3DMetal (Apple GPTK)

Silver Palace 是虛幻引擎 5 遊戲，因此預設圖形引擎是支援 DirectX 12 的 D3DMetal。D3DMetal 無法再散布，需要自行下載：在 [developer.apple.com](https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games) 以 Apple 帳號下載「Evaluation environment for Windows games」，放在「下載項目」資料夾，啟動器就會找到並匯入。如果是之後才下載，可以在 **設定 > 圖形** 中匯入。沒有的話，會使用 DXMT 以 DirectX 11 模式啟動。

## 設定（⌘,）

- **遊戲**：已安裝的遊戲和官方啟動器、遊戲資料夾檢查、DirectX（自動/DX11/DX12）、遊戲參數
- **Wine**：使用中的 Wine、winecfg、Wine 終端機、C 槽
- **圖形**：D3DMetal/DXMT、MetalFX、匯入 D3DMetal、Retina、Metal HUD、macOS 遊戲模式
- **啟動器**：語言、遊戲結束後的動作、選單列圖像與快速鍵、遊戲時數、背景、更新
- **進階**：輸入、疑難排解、反作弊、資料存放位置、清理、解除安裝

**進階 > 反作弊** 中的 **tpshell 相容處理** 預設為開啟。它會向騰訊保護殼提供兩個 ntdll 函式的替代函式；若反作弊將此視為竄改，帳號可能會被停權。

## 便利功能

- **選單列圖像**：狀態與今天的遊戲時數、開始遊戲、截圖、強制結束、回報問題
- **快速鍵**：⌘⇧9 擷取遊戲視窗（儲存到「圖片 > Silver Palace」），⌃⌥⌘G 強制結束遊戲、官方啟動器與 Wine
- **遊戲期間**：啟動器視窗會縮到 Dock，遊戲結束後再出現（可以更改）
- **遊戲時數**：今天、最近 7 天、總計。只記錄在這台 Mac 上
- **卡住偵測**：遊戲視窗超過 30 秒沒有回應時會提醒你，也可以設定再等 1 分鐘後自動關閉
- **回報問題**：產生隱藏個人資訊的英文報告，並可作為 GitHub Issue 送出
- **文字輸入修正**：避免遊戲內的中文、日文、韓文輸入被拆散
- **儲存空間**：可以把資料夾（Wine、Windows 環境、遊戲）移到外接 SSD，也可以清理或解除安裝

## 啟動器更新

啟動時會檢查新版本，有新版本時會先顯示更新內容再更新。會核對下載檔案的總和檢查碼與簽名，並保留替換前的版本，可在 **設定 > 啟動器** 中還原。

## 遇到問題時

- 遊戲畫面變黑或看似卡住時，請按一下遊戲視窗，把它移到最前面。被其他視窗遮住時，遊戲會停止繪製。
- 若仍無法解決，請透過 **設定 > 進階 > 回報問題…** 傳送報告。
- 命令列、建置、Wine 執行環境等技術內容請見[英文 README](../README.md)。
