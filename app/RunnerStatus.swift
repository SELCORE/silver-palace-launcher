// Runner: what silverctl status and download-status say, how often they are asked, and what follows when something changed.
import SwiftUI

extension Runner {
    // MARK: 상태 읽기
    var loaded: Bool { !status.isEmpty }
    var runtimeOK: Bool { let v = status["runtime"] ?? "없음"; return !v.isEmpty && v != "없음" }
    var prefixOK: Bool { (status["prefix"] ?? "") == "있음" }
    var wineReady: Bool { runtimeOK && prefixOK }
    /// 가져온 D3DMetal의 큰 버전 ("4.0b4" → 4). 없으면 0
    var d3dmetalMajor: Int { Int((status["d3dmetal"] ?? "").prefix { $0.isNumber }) ?? 0 }
    var gptkOK: Bool { let v = status["d3dmetal"] ?? "없음"; return !v.isEmpty && v != "없음" }
    /// 기본 D3DMetal은 4 (GPTK 4.0 베타, macOS 27부터). 그보다 낮은 판을 가져왔으면 올리기를 권해요
    static let d3dmetal4MinMacOS = 27
    /// 이 저장소 릴리스에서 D3DMetal을 받을 수 있어요 (체크섬이 있고 macOS 27 이상)
    var d3dmetalDLVersions: [String] { (status["d3dmetal_dl"] ?? "").split(separator: ",").map(String.init) }
    var d3dmetalDL: Bool { !d3dmetalDLVersions.isEmpty }
    var d3dmetalOld: Bool {
        gptkOK && d3dmetalMajor < 4 && status["d3dmetal_chosen"] != "1" && ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= Runner.d3dmetal4MinMacOS
    }
    var game: String { status["game"] ?? "" }
    var launcher: String { status["launcher"] ?? "" }
    var hasGame: Bool { !game.isEmpty || !launcher.isEmpty }
    var installer: String { status["installer"] ?? "" }
    var running: Bool { status["running"] == "1" }
    var aceBuiltin: Bool { (status["ace"] ?? "").hasPrefix("내장") }
    /// The launcher uses one Wine, Silver Wine. A newer one is due when silverctl says so (runtime_update=1);
    /// a Wine installed with `install-runtime --from` is the user's own build and is never replaced on its own.
    var runtimeUpdate: Bool { status["runtime_update"] == "1" }
    var runtimeCustom: Bool { status["runtime_custom"] == "1" }
    var arm64Wine: Bool { status["runtime_flavor"] == "arm64" }   // 고른 값 (실험의 스위치)
    var runtimeLatest: String { status["runtime_latest"] ?? "" }
    var gameRunning: Bool { status["game_running"] == "1" }
    var hung: Bool { gameRunning && status["game_hung"] == "1" }
    /// macOS가 게임의 GPU 작업을 계속 버리고 있어요: 소리는 나도 화면은 더 바뀌지 않아요 (silverctl gpu_live_check)
    var gpuStalled: Bool { gameRunning && status["gpu_stall"] == "1" }
    /// 판 시작 뒤 이만큼(초) 안에 멈추면 저절로 다시 켜요 (게임 창까지 20-100초, 그 뒤 타이틀과 로그인)
    static let gpuRestartWithin = 300
    var homeMissing: Bool { status["home_missing"] == "1" }
    /// 빠진 디스크 이름 (없으면 데이터 폴더 경로)
    var homeDisk: String { status["home_disk"] ?? status["home_real"] ?? "" }
    var launcherRunning: Bool { (dl["launcher"] ?? (status["launcher_running"] == "1" ? "running" : "off")) == "running" }
    var launcherShown: Bool { dl["window"] == "shown" }
    /// The official launcher was pre-started for a quick Game Start (setting launcher_warm) and, once its update check
    /// was done, paused so it uses no CPU.
    var launcherPaused: Bool { launcherRunning && status["launcher_paused"] == "1" }
    /// Wine is in use for something that maintenance (Wine swap, cleanup, update, uninstall) must wait for. silverctl
    /// decides: a hidden official launcher that only waits (pre-started, done with a patch check, left after the game)
    /// doesn't count, it quits that one first and the app pre-starts it again afterwards.
    var wineBusy: Bool { status["wine_busy"] == "1" }
    var maintenanceBlocked: Bool { busy || updateHolds || wineBusy || movingElsewhere }
    /// Updates and going back close Wine themselves (closingWine), so only a download of the game keeps them waiting.
    var updateBlocked: Bool { busy || updateHolds || movingElsewhere || downloading }
    var dlState: String { dl["state"] ?? "" }
    var downloading: Bool { ["downloading", "installing", "stalled", "scheduled"].contains(dlState) }
    /// 정해 둔 시간(설정 dl_hours)이 아니라서 런처가 받기를 멈춰 뒀어요
    var dlScheduled: Bool { dlState == "scheduled" }
    /// ‘지금 받기’: 이번에는 예약 시간을 무시하고 받아요 (공식 실행기가 꺼질 때까지)
    func downloadNow() { run(["dl-now"], quiet: true) { _, _ in self.poll() } }
    /// 받다 멈춘 받기 (일시정지했거나 실행기를 중간에 껐어요): ‘이어 받기’로 다시 시작해요
    var dlResumable: Bool { dlState == "stalled" || dlState == "paused" }
    /// 새 버전 패치를 받는 중이면 그 버전 (Downloading/<지금>_<새 버전>)
    var dlTarget: String { dl["target"] ?? "" }
    /// For the log only: which version the official launcher updates, " · 1.0.0.0 → 1.0.1.0". Also when the same version, or a
    /// whole game before there is one, comes again (issue #25). Empty when it doesn't say.
    var dlVersions: String { dlTarget.isEmpty ? "" : " · \(dl["from"] ?? "") → \(dlTarget)" }
    var dlBytes: Int64 { Int64(dl["bytes"] ?? "") ?? 0 }
    /// 게임을 처음 받는 중이면 어디까지 왔는지 (0~1, 어림). 패치는 전체 크기를 몰라서 nil이에요
    var dlFraction: Double? { game.isEmpty && dlTarget.isEmpty && dlState != "installing" ? FirstDownload.fraction(dlBytes) : nil }
    func resumeDownload() { warmBlocked = false; run(["download-resume"]) { _, _ in self.poll() } }
    var canPlay: Bool { loaded && wineReady && !game.isEmpty && !gameRunning && !downloading && !busy && !updateHolds && !movingElsewhere }
    var playedToday: Int { Int(status["playtime_today"] ?? "") ?? 0 }
    var playedTotal: Int { Int(status["playtime_total"] ?? "") ?? 0 }
    var playedWeek: Int { Int(status["playtime_week"] ?? "") ?? 0 }
    var playedGames: Int { Int(status["playtime_sessions"] ?? "") ?? 0 }
    /// 최근 5판의 평균 FPS와 판마다 가장 낮은 1초의 평균 (기록이 없으면 nil)
    var fpsGames: Int { Int(status["fps_games"] ?? "") ?? 0 }
    var fpsAvg: Int? { fpsGames > 0 ? Int(status["fps_avg"] ?? "") : nil }
    var fpsLow: Int? { fpsGames > 0 ? Int(status["fps_low"] ?? "") : nil }
    /// 최근 5판의 평균 전력(W)과 판마다 가장 높았던 온도의 평균(°C) (spsensors, 0.4.4부터; 기록이 없으면 nil)
    var powerCPU: Double? { Double(status["power_cpu_w"] ?? "") }
    var powerGPU: Double? { Double(status["power_gpu_w"] ?? "") }
    var tempCPU: Int? { Int(status["temp_cpu_c"] ?? "") }
    var tempGPU: Int? { Int(status["temp_gpu_c"] ?? "") }
    var sensorGames: Int { Int(status["sensor_games"] ?? "") ?? 0 }

    /// 게임 중 지금 값 (silverctl status의 live=, 감시꾼이 10초마다): FPS, 게임 메모리(MB), CPU·GPU 온도(°C). 못 읽은 값은 nil
    var live: (fps: Int?, memMB: Int64?, cpuC: Int?, gpuC: Int?)? {
        guard gameRunning else { return nil }
        let f = (status["live"] ?? "").split(separator: " ").map(String.init)
        guard f.count >= 4 else { return nil }
        return (Int(f[0]), Int64(f[1]), Int(f[2]), Int(f[3]))
    }
    static let menuBarStatsKey = "menuBarStats"
    var menuBarStats: Bool { UserDefaults.standard.object(forKey: Self.menuBarStatsKey) as? Bool ?? true }
    /// 메뉴 막대 아이콘 옆 짧은 글: "72 FPS  68°C  9.8 GB" (게임 중이고 설정을 켜 두었을 때만)
    var liveShort: String? {
        guard menuBarStats, let l = live else { return nil }
        var parts: [String] = []
        if let f = l.fps { parts.append("\(f) FPS") }
        if let t = [l.cpuC, l.gpuC].compactMap({ $0 }).max() { parts.append("\(t)°C") }
        if let m = l.memMB { parts.append(Fmt.memory(m * 1_048_576)) }
        return parts.isEmpty ? nil : parts.joined(separator: "  ")
    }
    /// 메뉴 안 한 줄: FPS, CPU·GPU 온도, 게임 메모리
    var liveLine: String? {
        guard let l = live else { return nil }
        let dash = "–"
        let fps = l.fps.map(String.init) ?? dash
        let cpu = l.cpuC.map { String($0) + "°C" } ?? dash, gpu = l.gpuC.map { String($0) + "°C" } ?? dash
        let mem = l.memMB.map { Fmt.memory($0 * 1_048_576) } ?? dash
        return String(localized: "FPS \(fps) · CPU \(cpu) · GPU \(gpu) · 메모리 \(mem)")
    }

    /// 메뉴 막대 맨 위 한 줄
    var menuStatusLine: String {
        let state = gameRunning ? String(localized: "게임 실행 중")
            : launcherPaused ? String(localized: "게임시작 준비됨")
            : launcherRunning ? String(localized: "공식 실행기 (뒤에서)")
            : running ? String(localized: "Wine 실행 중") : String(localized: "대기 중")
        return String(localized: "\(state) · 오늘 \(Fmt.duration(playedToday)) 플레이")
    }

    /// Nothing is going on that the background status commands could show a change in soon: no task, game, Game
    /// Start, download or shader warm-up, and the official launcher is off or kept paused. Then they run less often.
    private var atRest: Bool { quiet && !gameRunning && !wineBusy }
    /// The same with a game open.
    private var justPlaying: Bool { quiet && gameRunning }
    private var quiet: Bool {
        statusLoaded && !dl.isEmpty && !busy && !fixing && !downloading
            && (!launcherRunning || launcherPaused) && !shaderWarming && playRetry == nil
    }
    /// The timer's turn, every 3 s: starts whichever of the two status commands is due. Active they run every 3 s
    /// (download-status) and 6 s (status) as before, at rest and during a game less often (PollPace), and never a second one while
    /// the first is still going (PollGate). During a game the files of the watcher say when there is something to read.
    func pollDue() {
        let signs = justPlaying ? PlaySigns(folder: playFolder) : nil
        let pace = PollPace(atRest: atRest, windowOpen: windowOpen, playing: justPlaying, watched: signs?.watched ?? false)
        if dlGate.begin(every: pace.download) { readDownload() }
        if !busy {
            let news = signs != nil && signs != playSigns
            playSigns = signs
            if news ? statusGate.beginNow() : statusGate.begin(every: pace.status) { readStatus() }
        }
        if signs != nil {
            let now = PlaySigns.live(folder: playFolder)
            if now != status["live"] { status["live"] = now }
        }
        // 창을 닫아 두어도 30분마다 공식 소식을 봐요 (새 점검·업데이트 공지 알림). 창이 열려 있으면 메인 화면이 받아서 넘겨줘요
        if !windowOpen && GameAlerts.enabled && newsSeen.timeIntervalSinceNow < -Self.newsInterval {
            newsSeen = Date()
            Task { let n = OfficialNews(); await n.load(); self.noteNews(n.items) }
        }
    }
    private var playFolder: String { (status["home"] ?? "") + "/playtime" }
    private func readStatus() {
        run(["status"], quiet: true) { out, _ in
            let more = self.statusGate.finished()
            self.applyStatus(Runner.parse(out))
            if more && !self.busy && self.statusGate.beginNow() { self.readStatus() }
        }
    }
    static let newsInterval: TimeInterval = 30 * 60
    /// Reads the download state now: called right after anything that changes it, such as starting or quitting the
    /// official launcher. If a read is still going, one more follows it.
    func poll() { if dlGate.beginNow() { readDownload() } }
    /// 받기 상태를 읽어요. 받기가 끝나면 게임 실행 파일을 다시 찾아요.
    private func readDownload() {
        let before = dlState
        run(["download-status"], quiet: true) { out, _ in
            let more = self.dlGate.finished()
            let now = Runner.parse(out)
            self.dlSpeed.saw(now["state"] == "downloading" ? Int64(now["bytes"] ?? "") : nil)
            self.dl = now
            self.noteDownloadEnd(from: before)
            self.logDownload()
            self.watchGameUpdate()
            if self.dlState == "done" && (before != "done" || self.game.isEmpty) && !before.isEmpty {
                self.run(["find-exes"], quiet: true) { _, _ in self.refresh() }
            }
            self.tryWarm()
            self.tryPatchCheck()
            self.tryUpdateCheck()
            self.tryAutoUpdate()
            if more { self.poll() }
        }
    }

    // MARK: 게임 업데이트·점검 알림
    static let maintWatchKey = "maintWatchUntil"
    /// 새 점검·업데이트 공지를 본 뒤 12시간 동안은 패치 확인을 15분마다 해요 (점검이 끝나고 나온 패치를 빨리 받게)
    var maintWatching: Bool { UserDefaults.standard.double(forKey: Self.maintWatchKey) > Date().timeIntervalSince1970 }
    /// 공식 실행기가 받던 업데이트가 끝나면 (받는 중/설치 중 → 다 받음) 맥 알림을 띄워요. 처음 설치도 같아요.
    private func noteDownloadEnd(from before: String) {
        if !dlTarget.isEmpty && !game.isEmpty { dlTargetSeen = dlTarget }   // 게임이 아직 없으면 업데이트가 아니에요
        guard ["downloading", "installing"].contains(before), dlState == "done" else { return }
        let v = dlTargetSeen; dlTargetSeen = ""
        let afterMaint = maintWatching
        UserDefaults.standard.removeObject(forKey: Self.maintWatchKey)
        guard GameAlerts.enabled else { return }
        let title = afterMaint ? String(localized: "점검이 끝나고 업데이트를 다 받았어요")
            : v.isEmpty ? String(localized: "게임을 다 받았어요") : String(localized: "게임 업데이트를 다 받았어요 (\(v))")
        GameAlerts.post("game-update", title: title, body: String(localized: "이제 게임시작을 누르면 돼요."))
    }
    /// 공식 소식에서 새 점검·업데이트 공지(패치 노트 칸의 글)를 찾으면 한 번 알려요. 처음 볼 때는 지금까지의 글을 본 것으로만 적어요.
    func noteNews(_ items: [NewsItem]) {
        newsSeen = Date()
        let d = UserDefaults.standard
        let patches = items.filter(OfficialNews.isPatch)
        guard let newest = patches.map(\.time).max(), newest > 0 else { return }
        let seen = d.double(forKey: "patchNoticeSeen")
        d.set(max(seen, newest), forKey: "patchNoticeSeen")
        guard seen > 0, let n = patches.filter({ $0.time > seen }).max(by: { $0.time < $1.time }) else { return }
        // 너무 오래된 글(일주일 넘게 지난 글이 늦게 목록에 잡힌 경우)은 알리지 않아요
        guard Date().timeIntervalSince1970 - n.time < 7 * 86400 else { return }
        d.set(Date().timeIntervalSince1970 + 12 * 3600, forKey: Self.maintWatchKey)
        guard GameAlerts.enabled else { return }
        GameAlerts.post("game-notice", title: String(localized: "새 점검·업데이트 공지가 올라왔어요"),
                        body: n.title + "\n" + String(localized: "점검이 끝나고 업데이트를 다 받으면 다시 알려 줄게요."))
    }

    // MARK: 전원이 바뀌면 (배터리 ↔ 전원 어댑터)
    func powerChanged() {
        let ac = Power.onAC
        defer { lastOnAC = ac }
        guard let was = lastOnAC, was != ac, settings["power_preset"] == "1" else { return }
        run(["power-switch"], quiet: true) { out, _ in
            let m = Runner.parse(out)
            var text: String?
            switch m["power_switch"] ?? "" {
            case "battery": text = String(localized: "배터리로 바뀌어서 게임 그래픽을 ‘조용히’로 바꿨어요. 전원을 연결하면 원래대로 돌아가요.")
            case "ac": text = String(localized: "전원이 연결되어 게임 그래픽을 원래대로 되돌렸어요.")
            case "game" where m["on_battery"] == "1":
                text = String(localized: "배터리로 바뀌었어요. 게임 중에는 그래픽 설정을 바꿀 수 없어서, 게임을 다시 켜면 ‘조용히’로 켜져요.")
            default: break
            }
            guard let text else { return }
            self.logLine(text)
            if GameAlerts.enabled { GameAlerts.post("power", title: String(localized: "전원이 바뀌었어요"), body: text) }
        }
    }

    // MARK: 상태가 바뀌면
    /// 새 상태를 받을 때마다: 게임이 켜지고 꺼진 순간, 자동 종료 알림, 자동 게임시작
    func applyStatus(_ s: [String: String]) {
        guard !s.isEmpty else { return }
        let was = gameRunning, first = !statusLoaded, wasMissing = homeMissing
        status = s
        // 데이터 폴더를 옮겨 둔 외장 디스크가 빠져 있으면 한 번 알려요 (다시 연결하면 상태 확인에서 저절로 이어져요)
        if homeMissing && !wasMissing {
            showNotice(String(localized: "‘\(homeDisk)’ 디스크가 연결되어 있지 않아요. 게임과 Wine이 이 디스크에 있어서, 연결하기 전에는 게임을 켜거나 받을 수 없어요. 디스크를 연결하면 런처가 저절로 알아채고 이어서 쓸 수 있어요."), actions: [])
        }
        statusLoaded = true
        if !first {
            if !was && gameRunning { gameStarted() }
            if was && !gameRunning { gameEnded() }
        }
        syncDiscord()
        // 타이틀·로그인 단계(판 시작 GPU_RESTART_WITHIN초 안)에서 그래픽이 멈추면 저절로 끄고 다시 켜요: 아직 잃을 진행이 없고,
        // 다시 켜면 풀려요 (12/20 제보: 경고 화면에서 소리만 나고 멈춤). 되풀이되지 않게 10분에 한 번만 해요.
        if gameRunning, s["gpu_stall"] == "1", s["shader_warm_running"] != "1", let after = Int(s["gpu_stall_after"] ?? ""), after >= 0, after <= Self.gpuRestartWithin,
           Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: "gpuAutoRestartAt") > 600 {
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "gpuAutoRestartAt")
            var text = String(localized: "게임 화면이 그래픽 멈춤(GPU 응답 없음)으로 멈춰서, 게임을 껐다가 다시 켜요.")
            logLine(text)
            let fixes = gpuStallFixes()
            if !fixes.isEmpty { text += " " + String(localized: "또 멈추면 아래 설정을 꺼 보세요. 다음 게임시작부터 적용돼요.") }
            tellOnce("gpu.restart", text, fixes)
            // 끈 뒤 감시꾼이 남기는 GPU 멈춤 기록(gpu_crash)으로 같은 알림을 또 띄우지 않게 해요
            UserDefaults.standard.set(Date().timeIntervalSince1970 + 120, forKey: "gpuCrashSeen")
            warmBlocked = true
            run(["stop"]) { _, _ in self.play() }
        }
        if let t = Double(s["auto_quit_at"] ?? ""), t > UserDefaults.standard.double(forKey: "autoQuitSeen") {
            UserDefaults.standard.set(t, forKey: "autoQuitSeen")
            if !first {
                let text = String(localized: "게임이 멈춰서 자동으로 껐어요. 문제 보고를 보내 주면 원인을 찾는 데 도움이 돼요.")
                logLine(text)
                tellOnce("hang", text, [(title: String(localized: "문제 보고…"), run: { self.makeReport() })])
            }
        }
        // 창 없이 메모리가 너무 커진 게임을 감시꾼이 껐으면 한 번 알려요 (mem_quit="<때> <Wine 전체 MB>"). 런처가 닫혀 있던
        // 동안의 일도 다음에 열 때 알려요. 다시 시도는 하지 않아요 (같은 일이 되풀이될 뿐이에요).
        let mq = (s["mem_quit"] ?? "").split(separator: " ")
        if mq.count == 2, let t = Double(mq[0]), let mb = Int64(mq[1]), t > UserDefaults.standard.double(forKey: "memQuitSeen") {
            UserDefaults.standard.set(t, forKey: "memQuitSeen")
            cancelPlayRetry()
            let size = Fmt.memory(mb * 1_048_576)
            var text = String(localized: "게임 창이 뜨기 전에 게임이 메모리를 \(size) 넘게 써서, 맥이 멈추기 전에 껐어요. 문제 보고를 보내 주면 원인을 찾는 데 도움이 돼요.")
            var actions: [(title: String, run: () -> Void)] = [(title: String(localized: "문제 보고…"), run: { self.makeReport() })]
            if MacNotice.tooOld {   // 이 증상은 macOS 26.2에서 보고됐어요: 업데이트를 먼저 권해요
                text += " " + MacNotice.text
                actions.insert((title: String(localized: "소프트웨어 업데이트 열기"), run: { MacNotice.openSoftwareUpdate() }), at: 0)
            }
            logLine(text)
            showNotice(text, actions: actions)
        }
        // 원인이 잡힌 판은 그 원인을 먼저 알려요 (레이 트레이싱 같은): 아래 두 알림(GPU 멈춤, 갑자기 꺼짐)을 대신해요
        noteCrashCause(s)
        noteSafeResult(s)
        noteShaderPrep()
        RecordingMode.sync(on: gameRunning && recMode && !shaderWarming && !safeRunning)   // 런처를 나중에 열어도 맞춰요
        // 게임이 GPU 멈춤으로 꺼졌으면 한 번 알려요 (gpu_crash="<때> <그때 MetalFX 0/1> <그때 Metal 4 0/1>"). 그때 켜져 있었고
        // 지금도 켜져 있는 것을 끄는 버튼을 같이 보여요: 멈춤 기록이 모두 Metal 4였어서 Metal 4가 먼저예요. 끌지는 사용자가 골라요.
        let gc = (s["gpu_crash"] ?? "").split(separator: " ")
        if gc.count >= 2, let t = Double(gc[0]), t > UserDefaults.standard.double(forKey: "gpuCrashSeen") {
            UserDefaults.standard.set(t, forKey: "gpuCrashSeen")
            cancelPlayRetry()
            var actions: [(title: String, run: () -> Void)] = [(title: String(localized: "문제 보고…"), run: { self.makeReport() })]
            var text = String(localized: "게임이 그래픽 멈춤(GPU 응답 없음)으로 꺼졌어요.")
            let mtl4 = gc.count >= 3 && gc[2] == "1" && settings["metal4"] != "0"
            let mfx = gc[1] == "1" && settings["metalfx"] != "0"
            if mtl4 {
                text += " " + String(localized: "지금까지 확인된 GPU 멈춤은 모두 Metal 4로 그릴 때였어요. Metal 4를 끄면 나아질 가능성이 커요.")
                actions.insert((title: String(localized: "Metal 4 끄기"), run: { self.turnOff("metal4", String(localized: "Metal 4를 껐어요. 다음 게임시작부터 Metal 3 방식으로 그려요.")) }), at: 0)
            }
            if mfx {
                text += " " + String(localized: "MetalFX(DLSS)를 켠 채 높은 그래픽 설정에서 멈췄다는 보고도 있어요. 그래도 멈추면 MetalFX를 끄고 게임 안 안티에일리어싱을 TSR이나 FSR로 바꿔 보세요.")
                actions.insert((title: String(localized: "MetalFX 끄기"), run: { self.turnOff("metalfx", String(localized: "MetalFX를 껐어요. 다음에 게임을 켜면 게임 설정에서 안티에일리어싱을 TSR이나 FSR로 골라 주세요.")) }), at: mtl4 ? 1 : 0)
            }
            if !mtl4 && !mfx {
                text += " " + String(localized: "게임 안 그래픽 설정(해상도, 볼류메트릭 안개와 조명 품질)을 낮추면 나아질 수 있어요. 문제 보고를 보내 주면 원인을 찾는 데 도움이 돼요.")
            }
            if let fix = memoryFix {
                text += " " + String(localized: "그 판에서 맥 메모리도 거의 찼어요. 게임에 알려 주는 그래픽 메모리를 줄이면 여유가 생길 수 있어요.")
                actions.insert(fix, at: actions.count - 1)
            }
            addRollbackOffer(&text, &actions)
            logLine(text)
            tellOnce("gpu", text, actions)
        }
        noteMemLow(s)
        noteMemBig(s)
        // 게임이 튕겼으면 (macOS 크래시 보고서나 UE 크래시 폴더) 한 번 알려요. 멈춘 순간의 보고서는 런처가 이미 떠 뒀어요
        if let t = Double(s["crash"] ?? ""), t > UserDefaults.standard.double(forKey: "crashSeen") {
            UserDefaults.standard.set(t, forKey: "crashSeen")
            // GPU 멈춤이나 자동 종료 알림을 방금 띄웠으면 같은 판이라 또 띄우지 않아요
            let d = UserDefaults.standard
            if !first, abs(t - d.double(forKey: "gpuCrashSeen")) > 300, abs(t - d.double(forKey: "autoQuitSeen")) > 300 {
                var text = String(localized: "게임이 갑자기 꺼졌어요. 그 순간의 보고서와 로그를 런처가 떠 뒀어요. 진단 보내기로 바로 올릴 수 있어요.")
                var actions: [(title: String, run: () -> Void)] = [(title: String(localized: "진단 보내기…"), run: { self.makeReport() })]
                addRollbackOffer(&text, &actions)
                logLine(text)
                tellOnce("crash", text, actions)
            }
        }
        tryShaderWarm()
        if !autoPlayChecked {
            autoPlayChecked = true
            // opened again by an update: the player pressed that, not Game Start
            if UserDefaults.standard.bool(forKey: "autoPlay") && canPlay && !updatingAll { play() }
        }
        // A new Silver Wine replaces the old one in place, but only while nothing needs Wine: no task, game, game
        // start, download or official launcher window. An idle hidden launcher is closed for it and pre-started again
        // right after. Tried once per app launch; Settings > Wine can retry.
        if runtimeUpdate && !runtimeUpdateTried && !updatingAll && !busy && !wineBusy && !downloading {
            runtimeUpdateTried = true
            updateRuntime(auto: true)
        }
        tryWarm()
    }
}
