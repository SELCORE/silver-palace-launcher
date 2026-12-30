// Runner: runs silverctl.sh and keeps what the screens show. Every stored value is here; what it does is in Runner*.swift by subject.
import SwiftUI

/// 한 번의 silverctl 실행에서 나온 출력을 줄 단위로 모아요. 백그라운드 읽기와 종료 처리에서 함께 써서 잠가요.
final class LineBuf: @unchecked Sendable {
    private var pending = Data()
    private let lock = NSLock()
    var text = ""   // 메인 스레드에서만 써요

    func feed(_ d: Data) -> [String] {
        lock.lock(); defer { lock.unlock() }
        pending.append(d)
        var out: [String] = []
        while let i = pending.firstIndex(of: 0x0A) {
            out.append(String(decoding: pending[pending.startIndex..<i], as: UTF8.self))
            pending.removeSubrange(pending.startIndex...i)
        }
        return out
    }
    func flush() -> [String] {
        lock.lock(); defer { lock.unlock() }
        guard !pending.isEmpty else { return [] }
        let s = String(decoding: pending, as: UTF8.self)
        pending = Data()
        return [s]
    }
}

@MainActor
final class Runner: ObservableObject {
    @Published var log = "" {   // 오래 켜 두어도 커지지 않게 뒤쪽 200KB쯤만 남겨요
        didSet { if log.utf8.count > 300_000 { log = LogCopy.tail(log, 200_000) } }
    }
    @Published var busy = false
    @Published var stage = ""              // 마지막 '==> ' 줄
    @Published var stageDetail = ""        // progress 줄의 설명
    @Published var progress: Double?       // 0...1, 모르면 nil
    @Published var askExe = false          // 설치는 끝났는데 실행 파일을 못 찾았어요: 직접 고르게 물어요
    @Published var installStep: String?    // 단추 한 번 설치(install-all)의 지금 단계 "2/3", 아니면 nil
    @Published var fixing = false          // 자동으로 고치기(autoFix)가 점검과 고치기를 이어서 하는 중
    @Published var lastError: String?
    var lastErrorKey: String?              // 오류 문장의 틀(번역 전 한국어): 해결 단추를 고르는 데 써요
    private var lastRun: (args: [String], then: ((String, Bool) -> Void)?)?   // 마지막으로 보이게 돌린 명령과 그 뒤처리
    var runStarted = Date.distantPast
    @Published var settingsTabRequest: SettingsTab?   // 이 칸으로 설정 창을 열어 달라는 요청 (알림·오류 단추에서)
    @Published var status: [String: String] = [:]
    @Published var settings: [String: String] = [:]
    @Published var newVersion: String?     // GitHub 릴리스에 있는 새 런처 버전
    @Published var notice: String? {       // 알림 창에 띄울 한 줄
        didSet { if notice == nil, !waitingNotices.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { MainActor.assumeIsolated { Runner.shared.nextNotice() } } } }
    }
    private var waitingNotices: [(text: String, actions: [(title: String, run: () -> Void)])] = []
    @Published var noticeActions: [(title: String, run: () -> Void)] = []
    /// 공식 실행기가 뒤에서 받는 상태 (download-status)
    @Published var dl: [String: String] = [:]
    @Published var homeInfo: [String: String] = [:]
    @Published var diagnosis: [DiagItem] = []   // 한 번에 점검 결과 (silverctl diagnose)
    @Published var diagnosing = false
    @Published var configBackups: [String] = []   // 게임 설정 백업 id, 새것부터 ("20261212-095600-auto")
    @Published var cleanItems: [CleanItem] = []
    @Published var snapshots: [SnapshotItem] = []   // Windows 환경 스냅샷, 새것부터 (silverctl snapshots)
    @Published var moveCheck: MoveCheck?   // 데이터 폴더를 옮길 자리를 검사한 결과 (MoveSheet)
    @Published var rollbackVersion: String?
    @Published var report: ReportDraft?
    @Published var releaseNotes: String?
    @Published var releaseURL: String?
    @Published var releaseVersion: String?   // 변경 사항을 불러온 릴리스의 버전 (태그에서 v를 뗀 것)
    @Published var showUpdate = false      // 새 버전 변경 사항 창

    /// 런처 창 (게임이 켜지면 내려 두고, 끝나면 다시 띄워요)
    weak var window: NSWindow?
    var openMainWindow: (() -> Void)?

    // MARK: 시작과 주기적인 확인
    private var timer: Timer?
    var dlGate = PollGate(), statusGate = PollGate()   // one each for download-status and status (Poll.swift)
    var newsSeen = Date.distantPast
    var statusLoaded = false
    var autoPlayChecked = false
    var runtimeUpdateTried = false
    var runtimeUpdateRetried = false   // 자동 시도가 막 켜진 공식 실행기에 막히면 한 번만 조용히 다시 해요

    // MARK: 런처 자동 업데이트
    var lastUpdateCheck = Date.distantPast
    var dismissedUpdate: String?   // 배너에서 ‘나중에’를 누른 버전 (이번 실행 동안 배너를 다시 띄우지 않아요)
    var latestUpdate: String?      // 찾은 새 버전 (배너를 숨겨도 남아요)
    var latestQuiet = false        // 그 버전이 끝자리만 오른 작은 패치 (silverctl version_quiet)
    /// 지난번에 켰을 때 받아 둔 버전: 끌 때 바꾸지 못했다는 뜻이라(강제 종료, 맥 끄기) 이번에는 창을 열 때 바꿔요
    let preparedBefore = UserDefaults.standard.string(forKey: "autoUpdatePrepared")
    @Published var preparedUpdate: String? // 받아서 검사까지 해 둔 새 버전 (바꾸기만 하면 돼요)
    var preparingUpdate = false
    var updating = false           // 새 런처로 바꾸려고 앱을 끄는 중 (끌 때 또 바꾸지 않게)
    var poweringOff = false        // 로그아웃·재시동·시스템 종료로 꺼지는 중 (그때는 바꾸지 않아요)
    /// Reopened without a window after a menu bar update (--silver-background): the first window is closed again
    /// until the user opens it.
    let startHidden = CommandLine.arguments.contains("--silver-background")
    var keepWindowClosed = CommandLine.arguments.contains("--silver-background")
    private(set) var userOpenedWindow = false
    var windowOpenedAt = Date.distantPast

    // MARK: silverctl 실행
    let script: String = {
        if let p = Bundle.main.path(forResource: "silverctl", ofType: "sh") { return p }
        return FileManager.default.currentDirectoryPath + "/silverctl.sh"
    }()

    // MARK: 상태 읽기
    var dlSpeed = DownloadSpeed()   // Download.swift

    // MARK: 게임 업데이트·점검 알림
    var dlTargetSeen = ""

    // MARK: 전원이 바뀌면 (배터리 ↔ 전원 어댑터)
    var lastOnAC: Bool?

    // MARK: 맥 사양 진단과 추천 설정
    @Published var macSpec: [String: String] = [:]

    // MARK: 공식 실행기 미리 켜 두기
    var windowOpen = false
    /// The user is looking at the official launcher (they may close it with its own button), quit it, or stopped
    /// Wine: no pre-start, so it doesn't come back behind their back. Hiding it again, Game Start or reopening the
    /// window lifts this.
    var warmBlocked = false
    var warmTried = Date.distantPast
    // 창을 닫은 때 (메뉴 막대에만 있는 동안의 패치 확인, 업데이트에 써요). 업데이트 뒤 창 없이 열렸으면 켠 때부터.
    var windowClosedAt: Date? = CommandLine.arguments.contains("--silver-background") ? Date() : nil

    // MARK: 꺼진 원인, 안전 모드, 녹화 모드, 셰이더 준비, 판별 비교
    var shaderPrepNoted = 0   // 0 아직, 1 시작을 알림, 2 잦아든 것도 알림 (판마다 다시 0)
    /// 판별 비교 (silverctl compare): Wine 판마다 묶은 줄과 최근 판들
    @Published var compareGroups: [CompareRow] = []
    @Published var compareGames: [CompareRow] = []
    @Published var showCompare = false

    // MARK: 셰이더 미리 데우기
    /// 셰이더를 데우는 동안 (게임이 잠깐 켜졌다 꺼져요): 창을 내리거나 다시 띄우지 않아요
    @Published var shaderWarming = false
    var shaderWarmAsked = false

    // MARK: 실시간 로그 (받기와 게임시작이 어디까지 갔는지)
    var dlLogged = (state: "", at: Date.distantPast)
    /// Watching the game after Game Start: some Macs report the bar reaching 100 % with no game on screen. The first
    /// start can spend minutes building shaders (memory slowly grows), or the window can open on another Space. Every 5 s
    /// (pgrep and the window list run off the main thread) it notes where the game window is; every 15 s it logs that with
    /// the game's memory and CPU. Without a window on screen after 60 s it explains what may be going on, once. It ends
    /// 60 s after the window is on screen, when the game quits, or after 10 minutes.
    @Published var gameWatch = false
    var gameWatchTimer: Timer?
    var gameWatchGen = 0   // 끝난 감시의 늦은 결과는 버려요
    var gameWatchBusy = false
    var gameWatchStart = Date(), gameWatchLine = Date(), gameWatchSeen: Date?, gameWatchHinted = false
    let gameWatchQueue = DispatchQueue(label: "silver.gamewatch")

    // MARK: 공식 실행기 검증 진행 (게임시작 중)
    /// While Game Start waits for the game, the official launcher may first verify the game files ("검증 중" on its own
    /// button, which we can't read: its window is hidden and draws its own text). Every 2 s it samples how much the
    /// official launcher has read from disk; reading faster than 50 MB/s with no game yet counts as verifying, and the
    /// amount read since Game Start against the game folder size (silverctl game_kb) gives a rough percentage.
    @Published var verifyPercent: Int?   // 검증 중이면 어림한 %, 아니면 nil
    var verifyTotal: UInt64 = 0
    var verifyTimer: Timer?
    var verifyGen = 0
    var verifyBase: UInt64?, verifyLast: UInt64 = 0

    // MARK: 게임시작 자동 재시도
    /// 다음 다시 시도까지 남은 초와 몇 번째인지 (기다리는 중일 때만)
    @Published var playRetry: (left: Int, attempt: Int)?
    var playRetryTimer: Timer?

    // MARK: 계정 전환 (실험)
    @Published var accounts: [Account] = []

    // MARK: 셰이더 캐시 (D3DMetal, DXMT가 번역해 둔 게임 셰이더, macOS 캐시 폴더)
    @Published var shaderBytes: Int64 = 0
    @Published var shaderBackupBytes: Int64 = 0   // 백업과 내보내기에 들어가는 몫 (arm64 DX12 저장분은 빼요: 크고, 드라이버가 바뀌면 못 써요)
    @Published var shaderBackup: String?   // 런처 안에 있는 가장 최근 백업 파일 이름
    var shaderTag = ""               // 내보낼 파일 이름에 붙는 게임 버전과 칩 (v1.0.0.17_M5Pro)

    /// One runner for the whole app: the window, the menu bar icon and the hotkeys share it.
    static let shared = Runner()

    var lastCommand: String? { lastRun?.args.first }
    /// ‘다시 시도’: 마지막 명령을 그 뒤처리(업데이트 뒤 다시 열기, 공간 부족 알림 같은)까지 그대로 다시 해요
    func retryLast() { if let l = lastRun { run(l.args, then: l.then) } }
    var appPath: String { Bundle.main.bundlePath }
    var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }

    // MARK: 시작과 주기적인 확인
    /// 앱이 켜질 때 한 번: 상태를 읽고, 그 뒤로 3초마다 받기 상태, 6초마다 전체 상태를 봐요 (창을 닫아도 메뉴 막대를 위해 계속).
    /// 아무 일도 없을 때는 덜 자주 봐요 (pollDue).
    func start() {
        guard timer == nil else { return }
        refresh(); readUpdateResult { self.checkUpdate() }; poll()   // 되돌린 결과를 읽은 뒤에 확인해요 (되돌린 버전을 다시 깔지 않게)
        run(["logs-prune"], quiet: true)   // 오래된 로그와 보고서 지우기 (설정 > 고급)
        checkRollback()   // 멈춤 알림의 ‘되돌리기’ 단추가 써요
        timer = Timer.scheduledTimer(withTimeInterval: PollPace.tick, repeats: true) { _ in
            MainActor.assumeIsolated { Runner.shared.pollDue() }
        }
        timer?.tolerance = PollGate.slack
        HotKeys.shared.apply()
        Power.watch()
    }

    // MARK: silverctl 실행
    func run(_ args: [String], quiet: Bool = false, then: ((String, Bool) -> Void)? = nil) {
        if !quiet {
            busy = true; stage = ""; stageDetail = ""; progress = nil; installStep = nil; lastError = nil; lastErrorKey = nil; lastRun = (args, then); runStarted = Date()
            log += "\n$ silverctl \(args.joined(separator: " "))\n"
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script] + args
        // 메시지를 틀과 인자로 따로 받아 이 앱의 언어로 바꿔 보여 줘요 (L10n.message)
        var env = ProcessInfo.processInfo.environment
        env["SILVER_UI"] = "1"
        // 주 화면(메뉴 막대가 있는 화면)의 크기와 배율: 1배 화면에서는 Retina 모드를 저절로 꺼요 (silverctl retina_yn)
        if let s = NSScreen.screens.first {
            env["SILVER_DISPLAY"] = "\(Int(s.frame.width))x\(Int(s.frame.height))@\(Int(s.backingScaleFactor.rounded()))"
            env["SILVER_REFRESH"] = "\(Power.refreshRate(s))"   // DX11 프레임 제한 auto, 화면 맞춤 (silverctl dxmt_fps_value, display_auto_apply)
        }
        if let b = BrowserNotice.defaultBrowserID { env["SILVER_BROWSER"] = b }   // 보고서에 적어요 (게임 로그인이 기본 브라우저에서 열려요)
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe; p.standardError = pipe
        let buf = LineBuf()
        pipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            guard !d.isEmpty else { return }
            let lines = buf.feed(d)
            guard !lines.isEmpty else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.take(lines, quiet: quiet, buf: buf) } }
        }
        p.terminationHandler = { proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            let lines = buf.feed(pipe.fileHandleForReading.readDataToEndOfFile()) + buf.flush()
            let code = proc.terminationStatus
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.take(lines, quiet: quiet, buf: buf)
                    if !quiet {
                        self.busy = false; self.progress = nil
                        if code != 0 { self.log += String(localized: "(끝: 오류 \(String(code)))") + "\n" }
                        // 오류 줄 없이 실패하면(스크립트가 시작조차 못 했거나 갑자기 끊김) 그래도 무엇이 잘못됐는지 알려요.
                        // 3은 공간 부족(따로 알려요), 128 이상은 멈추기(신호)라서 빼요.
                        if code != 0 && code != 3 && code < 128 && self.lastError == nil {
                            self.lastError = FileManager.default.fileExists(atPath: self.script)
                                ? String(localized: "예상하지 못한 문제로 멈췄어요 (코드 \(String(code))). 다시 해 보거나 ‘자동으로 고치기’를 눌러 주세요.")
                                : String(localized: "런처 파일 일부가 없어요. 런처를 다시 설치해 주세요.")
                        }
                        self.refresh()
                    }
                    then?(buf.text, code == 0)
                }
            }
        }
        do { try p.run() } catch {
            log += String(localized: "실행 실패: \(error.localizedDescription)") + "\n"
            if !quiet { busy = false; lastError = String(localized: "실행 실패: \(error.localizedDescription)") }
            then?("", false)
        }
    }

    private func take(_ lines: [String], quiet: Bool, buf: LineBuf) {
        for l in lines {
            buf.text += l + "\n"
            if l.hasPrefix("progress=") {
                guard !quiet else { continue }
                let parts = l.dropFirst("progress=".count).split(separator: " ", maxSplits: 1)
                if let first = parts.first, let n = Double(first) { progress = min(max(n / 100, 0), 1) }
                if parts.count > 1 {
                    let d = L10n.message(String(parts[1]))
                    // 단계 설명이 바뀔 때마다 로그에도 한 줄 (실시간 로그에서 어디까지 갔는지 보여요)
                    if d != stageDetail { log += "  · " + d + "\n" }
                    stageDetail = d
                }
                continue
            }
            guard !quiet, !l.hasPrefix("runtime_name=") else { continue }
            if l.hasPrefix("game_kb=") { verifyTotal = (UInt64(l.dropFirst(8)) ?? 0) * 1024; continue }
            if l.hasPrefix("install_step=") { installStep = String(l.dropFirst(13)); continue }
            var shown = L10n.message(l)
            if l.hasPrefix("==> ") {
                stage = L10n.message(String(l.dropFirst(4))); stageDetail = ""; progress = nil
                shown = "==> " + stage
            } else if l.hasPrefix("오류: ") {
                let raw = String(l.dropFirst(4))
                let m = L10n.message(raw)
                lastError = m
                lastErrorKey = raw.hasPrefix("@") ? String(raw.dropFirst().prefix { $0 != "\u{1F}" }) : raw
                shown = String(localized: "오류: \(m)")
            } else if l.hasPrefix("주의: ") {
                shown = String(localized: "주의: \(L10n.message(String(l.dropFirst(4))))")
            }
            log += shown + "\n"
        }
    }

    static func parse(_ s: String) -> [String: String] {
        var m: [String: String] = [:]
        for line in s.split(separator: "\n") {
            guard let i = line.firstIndex(of: "=") else { continue }
            m[String(line[..<i])] = String(line[line.index(after: i)...])
        }
        return m
    }

    func refresh(done: (() -> Void)? = nil) {
        statusGate.ranElsewhere()
        run(["status"], quiet: true) { out, _ in self.applyStatus(Runner.parse(out)); done?() }
        run(["settings"], quiet: true) { out, _ in self.settings = Runner.parse(out); self.syncGameLang() }
    }
    /// 게임 글자 언어(silverctl game_lang)를 런처 언어에 맞춰요. 끄면 비워서 게임이 고른 언어를 그대로 둬요.
    /// 언어를 바꾸면 앱이 다시 열리고 이 refresh에서 맞춰져요 (silverctl은 게임이 꺼져 있을 때 바로, 아니면 다음 게임시작 때 바꿔요).
    func syncGameLang() {
        let want = AppLanguage.followsGame ? AppLanguage.current.officialCode : ""
        guard settings["game_lang"] != want else { return }
        settings["game_lang"] = want
        run(["set", "game_lang", want], quiet: true)
    }

    // MARK: 창과 알림
    func showMainWindow() {
        keepWindowClosed = false; userOpenedWindow = true
        NSApp.unhide(nil)   // 업데이트 뒤 숨긴 채 다시 열렸으면
        if let w = window, w.isVisible || w.isMiniaturized {
            if w.isMiniaturized { w.deminiaturize(nil) }
            w.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
        NSApp.activate()
    }

    func showNotice(_ text: String, action: String? = nil, perform: (() -> Void)? = nil) {
        var actions: [(title: String, run: () -> Void)] = []
        if let action, let perform { actions = [(action, perform)] }
        showNotice(text, actions: actions)
    }
    /// What crash and stall notices are about: with another Wine or D3DMetal they may be told once more.
    var noticeAbout: String { (status["runtime"] ?? "") + "|" + (status["d3dmetal"] ?? "") }
    /// 같은 일이 되풀이되면 첫 번째만 창으로 알려요. 나머지는 부르는 쪽이 기록에 남긴 줄로 충분해요 (AskOnce).
    func tellOnce(_ id: String, about: String? = nil, _ text: String, _ actions: [(title: String, run: () -> Void)]) {
        if AskOnce.first(id, about ?? noticeAbout) { showNotice(text, actions: actions) }
    }
    func showNotice(_ text: String, actions: [(title: String, run: () -> Void)]) {
        // 창은 하나뿐이에요: 떠 있는 것을 덮지 않고, 닫히면 이어서 띄워요 (한 번만 알리는 것이 못 본 채 사라지지 않게)
        guard notice == nil else {
            if notice != text && !waitingNotices.contains(where: { $0.text == text }) { waitingNotices.append((text, actions)) }
            return
        }
        noticeActions = actions
        notice = text
    }
    private func nextNotice() {
        guard notice == nil, !waitingNotices.isEmpty else { return }
        let n = waitingNotices.removeFirst()
        showNotice(n.text, actions: n.actions)
    }
}

func short(_ p: String) -> String { p.isEmpty ? String(localized: "없음") : (p as NSString).lastPathComponent }
