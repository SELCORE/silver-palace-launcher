# Silver Palace Mac 啟動器（非官方，實驗性）

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · **繁體中文** · [ไทย](README.th.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

👉 **[新手從這裡開始](START.zh-Hant.md)** · [4 步完成安裝](START.zh-Hant.md) · [遊戲打不開？](START.zh-Hant.md#遊戲打不開) · [FAQ](FAQ.zh-Hant.md)

提問和解決問題：歡迎加入 [Discord 社群](https://discord.gg/y9mxJv2ctT)。

這是在 Apple 晶片 Mac 上以 Wine 和 D3DMetal（Apple GPTK）執行 Silver Palace PC 版的啟動器。
本專案為非官方專案，與 Elementa Games、Apple、CodeWeavers 無關。遊戲帳號發生的任何問題需自行負責。

## 需要什麼

| | |
|---|---|
| 晶片 | Apple 晶片（M1 或更新）。不支援 Intel Mac |
| macOS | 建議 27。已確認 26.6 或以上版本可以啟動遊戲。在 macOS 26.2 上遊戲視窗不會出現，只有記憶體不斷增加（[#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)）。同一台 Mac 更新到 macOS 27 後可以啟動。26.3 到 26.5 尚未測試。啟動器本身可在 14 Sonoma 以上打開，低於 27 時會在開始遊戲前提示一次更新 |
| Rosetta 2 | 必要。在「終端機」執行 `softwareupdate --install-rosetta --agree-to-license` |
| 儲存空間 | 遊戲需 115 GB（官方 PC 規格需求，依 macOS 的算法約 124 GB），Wine 約 1 GB。下載遊戲前啟動器會檢查剩餘空間 |
| Apple GPTK | 啟動器會自動下載並安裝 D3DMetal（請見下方 [D3DMetal](#d3dmetal-apple-gptk)） |

### Mac 預估規格（估計）

這些是估計值，不是測試出的極限。它們依據下面 [Mac 相容性](#mac-相容性目前收到的回報) 表中的回報，野外和戰鬥的數據會隨回報陸續補上。遊戲是 Windows PC 遊戲，透過 Wine 和 Rosetta 2 執行，所以 Mac 需要比官方 Windows 配備（最低 GTX 1060 和 12 GB 記憶體，建議 RTX 3060 和 16 GB）更寬裕。

| | 最低（估計） | 建議（估計） | 已測試 |
|---|---|---|---|
| 晶片 | M1 Pro、M2 Pro、M3、M4 | M3 Max、M4 Pro、M5 Pro 或更新 | M5 Pro（16 核心 GPU） |
| 記憶體 | 16 GB（8 GB 很難正常玩，有人用 M2 只有 1~10 FPS 左右） | 24 GB 或以上 | |
| macOS | 26.6 | 27 或更新 | 27 |
| 剩餘空間 | 遊戲 115 GB + Wine 約 1 GB | 同左，並留出修補檔空間 | |
| Silver Wine | 低規格版（下載約 56 MB，磁碟少佔約 1 GB；不會更快） | 標準版 | 兩者 |
| 遊戲設定 | 低畫質、開啟超解析度、限制 30 FPS | 高畫質、DLSS（MetalFX）、60 FPS | 標題畫面，3600x2338，高畫質：60 Hz 下 60 FPS（GPU 每幀約 12 ms）；120 Hz 下用 DLSS（MetalFX）107-120 FPS。60 FPS 時遊戲使用約 2.2-2.8 GB 記憶體和 1.5-2.5 個 CPU 核心 |

### Mac 相容性（目前收到的回報）

玩家和開發者在自己的 Mac 上看到的結果。每列一份回報。表中沒有的 Mac 也可能可以執行。

| Mac | 晶片 | 記憶體 | macOS | 圖形 | 結果 | 說明 | 來源 |
|---|---|---|---|---|---|---|---|
| MacBook Pro (Mac17,9) | M5 Pro, 16-core GPU | 24 GB | 27.0.1 | DXMT | ✅ 可以玩 | 12/14 實際遊玩，用 Metal HUD 測量（未記錄場景，幀率封頂 60）：平均 50-58 FPS；較長的幾局裡最低的一秒為 10-36 FPS。Metal HUD 的程序記憶體最高約 16 GB | 開發者 |
| Mac17,2 | M5 | 16 GB | 27.2.1 | D3DMetal 4.0 beta 4 | ✅ 可以玩 | 與 26.2 那一列是同一台 Mac，升級 macOS 後可以啟動。遊戲內網頁（使用者中心）在 DX11 下會讓遊戲關閉，v0.3.32 已修正 | [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6), [#12](https://github.com/SELCORE/silver-palace-launcher/issues/12) |
| Mac mini | M6 (as reported) | 16 GB | 27.2 | D3DMetal 4.0 beta 4 | ✅ 可以玩 | 4K 螢幕（1 倍）：從 v0.3.21 起搭配 MetalFX 以 3840x2160 繪製 | [#8](https://github.com/SELCORE/silver-palace-launcher/issues/8) |
| Mac16,9 | M4 Max | 64 GB | 27.2.1, 26.6.2 | DXMT, D3DMetal 3.0 | ⚠️ 可以玩，有問題 | 兩個版本都能開啟遊戲視窗。把預設瀏覽器從 Safari 換成 Chrome 後才能登入 | [#7](https://github.com/SELCORE/silver-palace-launcher/issues/7) |
| MacBook Pro | M5 Max, 32-core GPU | — | 27.2.1 | D3DMetal 3.0 | ⚠️ 可以玩，有問題 | 4K 極高 + DLSS 品質：約 15 分鐘後在對話場景中 GPU 當住。關閉 MetalFX、體積霧和光照調到中後正常 | Reddit |
| — | M4 Pro | — | 27.2.1 | D3DMetal, DX11 | ⚠️ 可以玩，有問題 | DX11 下遊戲內登入頁面是黑的。DirectX 設為自動或 DX12 後正常 | Discord |
| Mac17,3 | M5 | 16 GB | 26.6.2 | DXMT | ✅ 可以玩 | 回報者玩過，說執行流暢 | [#11](https://github.com/SELCORE/silver-palace-launcher/issues/11) |
| MacBook Pro 16" (MacBookPro18,1) | M1 Pro, 16-core GPU | 16 GB | 26.6.2 | D3DMetal 3.0, MetalFX | ✅ 可以玩 | 平衡設定，開啟超解析，1728x1117，60 FPS 上限：在開頭區域自由移動約 30 FPS（回報者）。啟動器記錄：前 5 分鐘平均 51 FPS，之後平均 41 FPS（GPU 每幀約 23 ms），遊戲記憶體最高 12 GB | [#15](https://github.com/SELCORE/silver-palace-launcher/issues/15) |
| Mac17,2 | M5 | 16 GB | 26.2 | DXMT, D3DMetal | ❌ 遊戲視窗不出現 | 兩種引擎下記憶體都以每秒約 125 MB 增加，視窗始終不出現 | [#5](https://github.com/SELCORE/silver-palace-launcher/issues/5), [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6) |
| Mac16,6 | M4 Max | 36 GB | 15.5 | D3DMetal 3.0 | ❌ 遊戲視窗不出現 | 記憶體以每秒約 100 MB 增加到 27 GB，視窗不出現 | [#9](https://github.com/SELCORE/silver-palace-launcher/issues/9) |

尚無回報：macOS 26.3 到 26.5、16 GB 的標準版 M1 和 M2 晶片，以及野外和戰鬥中的 FPS 與記憶體。**加入你的 Mac：** 開啟 **設定 > 圖形 > Metal HUD**，讓遊戲保持在最前面玩一陣子，然後選擇 **回報問題 > 運作正常：分享我的 Mac 的結果**。回報會包含你的 Mac、macOS 和設定，以及上一局每分鐘的記憶體、CPU 和 FPS（視窗出現後的前 5 分鐘，通常是標題和登入，會分開計算）。不開 Metal HUD 時只有記憶體和 CPU。

## 安裝

1. 從 [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest) 下載 `SilverPalaceLauncher.dmg`。
2. 打開磁碟映像檔，將 **Silver Palace Launcher** 拖到「應用程式」資料夾。
3. 從「應用程式」打開。這個 App 未經公證，第一次打開時 macOS 會阻擋。請到 **系統設定 > 隱私權與安全性** 按一次 **強制打開**。

## 開始使用

啟動器會以 Mac 的語言開啟。可以在第一個畫面的上方，或之後在 **設定 > 一般** 中，改成遊戲支援的 12 種語言之一。遊戲內文字語言也可以一起變更。

按一次 **開始安裝**，就會用適合這台 Mac 的推薦設定，連續完成第 1 到第 3 步。如果中途停下，右下角的大按鈕會顯示下一步要做什麼。

1. **開始準備**：下載為 Silver Palace 編譯的 Wine（Silver Wine，約 295 MB），並建立 Windows 環境。
2. **下載**：從[官方網站](https://silverpalace.elementagames.com)下載 PC 安裝程式，在 Wine 中執行以安裝官方啟動器，接著直接進入第 3 步。安裝視窗中的指示和條款同意請自行完成。
3. **下載遊戲**：官方啟動器在隱藏視窗的狀態下於背景下載遊戲（約 42 GB），進度顯示在左側卡片上。
4. **開始遊戲**：隱藏的官方啟動器啟動遊戲。遊戲只能由官方啟動器啟動，所以本啟動器會代為按下官方啟動器的開始按鈕。如果官方啟動器或遊戲沒有出現，會在 5 秒、10 秒、20 秒後再按一次。帳號登入在遊戲內進行。

遊戲更新也由官方啟動器在背景完成。想直接查看官方啟動器畫面時，請按 **顯示啟動器**。

首頁會顯示官方 **公告** 與 **更新說明**、在這台 Mac 上的 **遊戲時數**，以及上一場的 **平均 FPS**。背景是官方啟動器的圖片，可在 **設定 > 一般** 中換成官網影片。圖片和影片只儲存在這台 Mac 上。

## D3DMetal (Apple GPTK)

Silver Palace 是使用 DX11 和 DX12 的虛幻引擎 5 遊戲。預設圖形引擎是兩者都支援的 Apple GPTK 中的 D3DMetal，DXMT 只支援 DX11。

- 在 **設定 > 圖形 > 取得 D3DMetal…** 中同意 Apple 的授權後，啟動器會下載並安裝。macOS 27 安裝 D3DMetal 4（GPTK 4.0 測試版），較舊的版本安裝 3.0。安裝前會檢查校驗碼與 Apple 簽章。
- 如果 4.0 測試版畫面卡住或遊戲無法啟動，請在同一處切換到 3.0。
- 也可以從 developer.apple.com 自行下載「Evaluation environment for Windows games」並匯入。
- 沒有 D3DMetal 時，會用 DXMT 以 DX11 模式啟動。

## 設定（⌘,）

平常使用的分頁：

- **一般**：語言、遊戲結束後的動作、啟動器視窗與選單列圖示、背景影片、啟動器更新與還原、快速鍵
- **圖形**：圖形引擎（D3DMetal/DXMT）、DirectX、取得 D3DMetal、MetalFX（DLSS）、遊戲畫質段位（**安靜**、**平衡**、**效能**）與備份、使用電池時安靜、Retina、Metal HUD、DX11 影格限制、顯示器更新率
- **遊戲**：已安裝的遊戲與官方啟動器、匯入遊戲資料夾、資料資料夾（移到外接磁碟）、清理、文字輸入、控制器

**疑難排解用** 分頁（平常不需要更改）：

- **進階**：自動關閉當掉的遊戲、診斷記錄、修復啟動器、回報問題、檢查、Wine（標準/低配）、尋找遊戲、著色器快取、環境變數與代理伺服器、遊戲啟動與官方啟動器、macOS 遊戲模式、16 GB Mac 顯示記憶體限制、記錄自動刪除、解除安裝啟動器
- **實驗性**：驗證不足或可能導致帳號停權的功能：tpshell 相容處理、Metal 4、光線追蹤、用 MetalFX 進行 FSR 影格生成、arm64 Wine（不用 Rosetta）、帳號切換。只有在清楚其作用時才開啟。

## 便利功能

- **選單列圖示**：狀態和今日遊玩時間、開始遊戲、截圖、強制結束、回報問題。開啟圖示後，關閉視窗啟動器也會留在選單列
- **快速鍵**（遊戲在最前面時）：⌘⇧9 擷取遊戲視窗（儲存到 圖片 > Silver Palace），⌃⌥⌘G 強制結束遊戲、官方啟動器和 Wine
- **遊戲期間**：啟動器視窗收進 Dock，遊戲結束後再出現（可更改）
- **遊玩時間**：今天、最近 7 天、總計。只記錄在這台 Mac 上
- **遊戲畫質段位**：只更改遊戲設定檔中的影格限制與畫質。更改前的設定會備份，使用電池時切到「安靜」後，接上電源會恢復原本設定
- **當機偵測**：遊戲視窗超過 30 秒沒有回應時提醒你，需要的話再等 1 分鐘後關閉遊戲
- **記憶體守護**：遊戲視窗出現之前，若 Wine 程序超過 Mac 記憶體的 70%（記憶體壓力為「嚴重」時為 40%），會留下記憶體紀錄並關閉遊戲。視窗出現過的遊戲不會因為記憶體被關閉
- **官方啟動器管理**：啟動器視窗開著時，會先在隱藏狀態下啟動官方啟動器並暫停，讓開始遊戲更快。遊戲視窗出現 2 分鐘後，會關閉持續佔用 CPU 的官方啟動器（**進階 > 開始遊戲與官方啟動器**）
- **控制器按鍵圖示**：遊戲會把 DualSense 也辨識為 Xbox 控制器。在 **遊戲 > 手把** 選擇 PlayStation，就會顯示 PS5 按鍵圖示
- **遊戲內網頁**：為了避免使用者中心或登入視窗讓遊戲關閉，會在遊戲設定檔（Engine.ini）中關閉這些頁面的 GPU 加速。不會更動遊戲檔案
- **文字輸入修正**：避免遊戲內的中文、日文、韓文被拆開
- **macOS 遊戲模式**：可以在遊戲期間保持開啟遊戲模式（需要 Xcode 附帶的 `gamepolicyctl`）
- **儲存空間**：可以把資料資料夾（Wine、Windows 環境、遊戲）移到外接 SSD、清理記錄與暫存檔，或保留遊戲／全部刪除

## Silver Wine

啟動器只使用一個為 Silver Palace 專門編譯的 Wine（CrossOver 26.3 原始碼 + DXMT，含 ACE 修補）。有新版本時，會在遊戲和官方啟動器都關閉的時候就地替換。在 **進階 > Wine** 中可以在標準版和低配版（下載更小，佔用磁碟更少）之間選擇。不用 Rosetta 執行的 arm64 Wine 是 **實驗性** 中的測試版（需要 macOS 27 以上）。

## 啟動器更新

啟動時和每 30 分鐘檢查一次新版本。如果開啟了 **設定 > 一般 > 自動更新啟動器**（預設），會提前下載，並在視窗關閉期間或結束啟動器時自動替換。小更新（0.4.5 → 0.4.6）不會提示，更新內容請見[發行頁面](https://github.com/SELCORE/silver-palace-launcher/releases)。大更新會在橫幅上顯示 **更新** 和 **檢視更新內容**。遊戲中、正在開始遊戲或下載時會等待。會檢查下載檔案的校驗碼與簽章，並保留替換前的版本，可在 **設定 > 一般** 中還原。遊戲更新由官方啟動器負責。

## 遇到問題時

- 遊戲畫面發黑或看起來卡住時，請點擊遊戲視窗讓它位於最前面。被其他視窗擋住時，遊戲會停止繪製。
- **進階 > 檢查 > 一鍵檢查** 只檢查 Wine、Windows 環境、遊戲檔案、剩餘空間、官方啟動器和網路連線，能修的會顯示修復按鈕。
- 仍然不行的話，試試 **進階 > 修復啟動器**。它會關閉殘留的 Wine 程序，並重新整理 Wine、Windows 環境和圖形檔案（不會更動遊戲檔案）。
- 過場動畫卡住或畫面錯亂時，試試開啟 **圖形 > 效能模式 > 低配**。
- 還是無法解決，請透過 **回報問題…** 把隱藏了個人資訊的英文報告作為 GitHub Issue 送出。說明可以用中文寫。執行順利的話，請用 **運作正常：分享我的 Mac 的結果** 告訴我們。
- 常見問題請見 [FAQ](FAQ.zh-Hant.md)，命令列、建置、Wine 執行環境等技術內容請見[英文 README](../README.md)。
