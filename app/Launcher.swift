// 실버 팰리스 런처 (맥용, 비공식): silverctl.sh를 감싸는 SwiftUI 창.
// 화면은 아주르 프로밀리아 런처와 같은 배치예요: 위는 공식 사이트 첫 화면 영상, 아래는 색 막대(상태 카드, 제목, 큰 단추, 설정).
import SwiftUI
import CryptoKit
import AppKit
import UniformTypeIdentifiers
import AVFoundation
import IOKit.ps

// MARK: - silverctl 실행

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
    /// One runner for the whole app: the window, the menu bar icon and the hotkeys share it.
    static let shared = Runner()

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
    var lastCommand: String? { lastRun?.args.first }
    private var runStarted = Date.distantPast
    /// ‘다시 시도’: 마지막 명령을 그 뒤처리(업데이트 뒤 다시 열기, 공간 부족 알림 같은)까지 그대로 다시 해요
    func retryLast() { if let l = lastRun { run(l.args, then: l.then) } }
    @Published var settingsTabRequest: Int?   // 이 칸으로 설정 창을 열어 달라는 요청 (알림·오류 단추에서)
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

    var appPath: String { Bundle.main.bundlePath }
    var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }

    // MARK: 시작과 주기적인 확인
    private var timer: Timer?
    private var dlGate = PollGate(), statusGate = PollGate()   // one each for download-status and status (Poll.swift)
    private var newsSeen = Date.distantPast
    private var statusLoaded = false
    private var autoPlayChecked = false
    private var runtimeUpdateTried = false
    private var runtimeUpdateRetried = false   // 자동 시도가 막 켜진 공식 실행기에 막히면 한 번만 조용히 다시 해요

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

    /// 켤 때마다 GitHub 릴리스에 새 런처가 있는지 봐요 (설정에서 끌 수 있어요). force면 결과를 알려 줘요.
    func checkUpdate(force: Bool = false) {
        if !force && !autoUpdateOn { return }
        lastUpdateCheck = Date()
        run(["check-update", "--app", appPath], quiet: true) { out, _ in
            let info = Runner.parse(out)
            let u = info["update"] ?? "unknown"
            // 확인하지 못했으면(네트워크, GitHub 제한) 보이던 배너를 그대로 둬요
            if u != "unknown" {
                var v: String? = u == "none" ? nil : u
                // 되돌린 버전은 저절로 다시 권하지 않아요 (설정에서 직접 확인하면 보여요)
                if !force, let x = v, x == UserDefaults.standard.string(forKey: "skippedUpdate") { v = nil }
                self.latestUpdate = v
                self.latestQuiet = v != nil && info["update_quiet"] == "1"
                if force { self.newVersion = v } else { self.showUpdateBanner() }
                if !force { self.prepareUpdate() }
            }
            if force {
                if u == "none" { self.showNotice(String(localized: "최신 버전이에요 (v\(self.appVersion)).")) }
                else if u == "unknown" { self.showNotice(String(localized: "업데이트를 확인하지 못했어요. 잠시 뒤에 다시 해 보세요.")) }
            }
        }
    }
    // MARK: 런처 자동 업데이트
    static let autoInstallKey = "autoUpdateInstall"
    /// Hotfixes should reach people without a click, so look often (one small GitHub API call).
    static let updateCheckInterval: TimeInterval = 30 * 60
    static let autoUpdateMaxTries = 3
    private var lastUpdateCheck = Date.distantPast
    private var dismissedUpdate: String?   // 배너에서 ‘나중에’를 누른 버전 (이번 실행 동안 배너를 다시 띄우지 않아요)
    private var latestUpdate: String?      // 찾은 새 버전 (배너를 숨겨도 남아요)
    private var latestQuiet = false        // 그 버전이 끝자리만 오른 작은 패치 (silverctl version_quiet)
    /// 지난번에 켰을 때 받아 둔 버전: 끌 때 바꾸지 못했다는 뜻이라(강제 종료, 맥 끄기) 이번에는 창을 열 때 바꿔요
    private let preparedBefore = UserDefaults.standard.string(forKey: "autoUpdatePrepared")
    @Published var preparedUpdate: String? // 받아서 검사까지 해 둔 새 버전 (바꾸기만 하면 돼요)
    private var preparingUpdate = false
    private var updating = false           // 새 런처로 바꾸려고 앱을 끄는 중 (끌 때 또 바꾸지 않게)
    private(set) var poweringOff = false        // 로그아웃·재시동·시스템 종료로 꺼지는 중 (그때는 바꾸지 않아요)
    /// Reopened without a window after a menu bar update (--silver-background): the first window is closed again
    /// until the user opens it.
    let startHidden = CommandLine.arguments.contains("--silver-background")
    var keepWindowClosed = CommandLine.arguments.contains("--silver-background")
    private(set) var userOpenedWindow = false
    func dismissUpdate() { dismissedUpdate = newVersion; newVersion = nil }
    private var windowOpenedAt = Date.distantPast
    var autoUpdateOn: Bool {
        let d = UserDefaults.standard
        return (d.object(forKey: "autoUpdateCheck") as? Bool ?? true) && (d.object(forKey: Self.autoInstallKey) as? Bool ?? true)
    }
    private func autoTries(_ v: String) -> Int {
        let d = UserDefaults.standard
        return d.string(forKey: "autoUpdateTried") == v ? d.integer(forKey: "autoUpdateTries") : 0
    }
    /// Downloading it, or swapping it in, failed 3 times: it won't get in by itself any more.
    func autoUpdateStuck(_ v: String) -> Bool {
        let d = UserDefaults.standard
        let fails = d.string(forKey: "autoUpdateFetchTried") == v ? d.integer(forKey: "autoUpdateFetchFails") : 0
        return autoTries(v) >= Self.autoUpdateMaxTries || fails >= Self.autoUpdateMaxTries
    }
    /// Banner for the new version. Small patches (0.4.5 -> 0.4.6) go in without one, unless auto update is off or
    /// stuck, because then nobody would get them. "Later" only hides the banner; the swap still happens.
    private func showUpdateBanner() {
        guard let v = latestUpdate, v != dismissedUpdate, !(latestQuiet && autoUpdateOn && !autoUpdateStuck(v)) else {
            newVersion = nil; return
        }
        newVersion = v
    }
    /// Remembers that the swap about to happen is a small patch, so the relaunched app doesn't talk about it.
    private func noteQuietSwap(_ v: String) {
        if latestQuiet { UserDefaults.standard.set(v, forKey: "autoUpdateQuiet") }
        else { UserDefaults.standard.removeObject(forKey: "autoUpdateQuiet") }
    }
    /// As soon as a new launcher is found, download and check it in the background (a few MB, fine during play), so
    /// the swap later takes a second and needs no network.
    private func prepareUpdate() {
        guard autoUpdateOn, let v = latestUpdate, v != preparedUpdate, !preparingUpdate, !updating else { return }
        preparingUpdate = true
        run(["self-update", "--app", appPath, "--prepare"], quiet: true) { out, _ in
            self.preparingUpdate = false
            let d = UserDefaults.standard
            if let p = Runner.parse(out)["update-prepared"] {
                d.removeObject(forKey: "autoUpdateFetchTried")
                if p == self.latestUpdate { self.preparedUpdate = p; d.set(p, forKey: "autoUpdatePrepared") }
            } else {
                d.set((d.string(forKey: "autoUpdateFetchTried") == v ? d.integer(forKey: "autoUpdateFetchFails") : 0) + 1, forKey: "autoUpdateFetchFails")
                d.set(v, forKey: "autoUpdateFetchTried")
                if self.newVersion == nil { self.showUpdateBanner() }
            }
            self.tryAutoUpdate()
        }
    }
    /// Swaps in a downloaded launcher by itself, only at moments it can't get in the way and only while nothing runs
    /// (no game, Game Start, download, launcher window, command):
    /// - right after the window opens (app start, or opened from the menu bar): restart with the window. Small patches
    ///   only do this when the last run already had it downloaded and couldn't swap it when it quit
    /// - while the window has been closed for a minute and the app only sits in the menu bar: restart without a window
    /// - when the app quits (installOnQuit): swap after it's gone, no restart
    /// The window is never restarted under the user's hands; then the banner says it swaps when closed.
    /// Each version is tried at most 3 times, 10 minutes apart, so a broken update doesn't loop.
    private func tryAutoUpdate() {
        let d = UserDefaults.standard
        guard autoUpdateOn, let v = latestUpdate, v == preparedUpdate, v != d.string(forKey: "skippedUpdate"), !updating,
              !busy, !gameRunning, !downloading, !launcherShown, playRetry == nil else { return }
        let tries = autoTries(v)
        guard tries < Self.autoUpdateMaxTries, Date().timeIntervalSince1970 - d.double(forKey: "autoUpdateLastTry") > 600 else { return }
        let justOpened = windowOpen && windowOpenedAt.timeIntervalSinceNow > -60 && (!latestQuiet || preparedBefore == v)
        let menuBarOnly = !windowOpen && (windowClosedAt?.timeIntervalSinceNow ?? 0) < -60 && !launcherRunning && !wineBusy
            && (d.object(forKey: "menuBarIcon") as? Bool ?? true)
        guard justOpened || menuBarOnly else { return }
        d.set(v, forKey: "autoUpdateTried"); d.set(tries + 1, forKey: "autoUpdateTries")
        d.set(Date().timeIntervalSince1970, forKey: "autoUpdateLastTry")
        startUpdate(background: menuBarOnly, auto: true)
    }
    /// Every 30 minutes (poll): look for a new launcher again, so a fix released while the app stays open shows up.
    private func tryUpdateCheck() {
        guard lastUpdateCheck.timeIntervalSinceNow < -Self.updateCheckInterval, !busy, !gameRunning else { return }
        checkUpdate()
    }

    /// 새 런처를 받아 검사하고, 이 런처가 꺼지면 바꿔서 다시 열어요. background면 창 없이 다시 열어요.
    func startUpdate(background: Bool = false, auto: Bool = false) {
        let pid = String(ProcessInfo.processInfo.processIdentifier)
        UserDefaults.standard.removeObject(forKey: "skippedUpdate")
        if auto, let v = latestUpdate { noteQuietSwap(v) } else { UserDefaults.standard.removeObject(forKey: "autoUpdateQuiet") }
        run(["self-update", "--app", appPath, "--wait-pid", pid] + (background ? ["--background"] : []), quiet: background) { out, _ in
            guard out.contains("update-ready=") else { return }
            // 준비하는 몇 초 사이에 사람이 창을 열었거나 게임을 켰으면 끄지 않고 다음으로 미뤄요
            if background, self.windowOpen || self.busy || self.gameRunning || self.downloading || self.launcherShown || self.playRetry != nil {
                self.run(["update-cancel"], quiet: true)
                let d = UserDefaults.standard
                d.set(max(0, d.integer(forKey: "autoUpdateTries") - 1), forKey: "autoUpdateTries")   // 실패가 아니니 세지 않아요
                return
            }
            self.updating = true; NSApp.terminate(nil)
        }
    }
    /// App quitting (Quit in the menu, Cmd-Q, window closed without the menu bar icon) with a downloaded launcher
    /// waiting: hand the swap to silverctl, which waits until this app is gone, swaps, and doesn't reopen it. Not
    /// at logout or shutdown, where macOS could stop the swap halfway.
    func installOnQuit() {
        guard autoUpdateOn, !updating, !poweringOff, let v = latestUpdate, v == preparedUpdate,
              v != UserDefaults.standard.string(forKey: "skippedUpdate"), autoTries(v) < Self.autoUpdateMaxTries,
              !gameRunning, !downloading else { return }
        updating = true
        noteQuietSwap(v)
        UserDefaults.standard.set(v, forKey: "autoUpdateOnQuit")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script, "self-update", "--app", appPath, "--wait-pid", String(ProcessInfo.processInfo.processIdentifier), "--on-quit"]
        // 이 앱이 먼저 꺼져도 계속 돌게 출력은 버려요 (읽는 쪽이 없으면 쓰다가 멈춰요)
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try? p.run()
    }
    func noteWillPowerOff() { poweringOff = true }
    /// 지난 업데이트나 되돌리기 결과 (새로 켜진 런처가 읽어요)
    func readUpdateResult(then: (() -> Void)? = nil) {
        run(["update-result"], quiet: true) { out, _ in
            StartGuard().ready()
            defer { then?() }
            guard let r = Runner.parse(out)["update_result"] else { return }
            let f = r.split(separator: " ", maxSplits: 2).map(String.init)
            let d = UserDefaults.standard
            let quiet = d.string(forKey: "autoUpdateQuiet"), onQuit = d.string(forKey: "autoUpdateOnQuit")
            d.removeObject(forKey: "autoUpdateQuiet"); d.removeObject(forKey: "autoUpdateOnQuit")
            if f.first == "fail", let v = onQuit {   // 끌 때 바꾸다 실패한 것도 세요 (3번이면 배너로 알려요)
                d.set(self.autoTries(v) + 1, forKey: "autoUpdateTries"); d.set(v, forKey: "autoUpdateTried")
            }
            switch f.first {
            // 알리지 않고 바꾼 작은 패치는 결과도 말하지 않아요
            case "ok":
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "launcherUpdatedAt")
                if f.count < 2 || f[1] != quiet { self.showNotice(String(localized: "v\(f.count > 1 ? f[1] : "?") 으로 업데이트했어요.")) }
            case "back":
                if f.count > 2 { UserDefaults.standard.set(f[2], forKey: "skippedUpdate") }
                self.showNotice(String(localized: "v\(f.count > 1 ? f[1] : "?")로 되돌렸어요. 새 버전은 설정 > 일반에서 다시 받을 수 있어요."))
            case "fail":
                if quiet != nil { return }
                let why = r.dropFirst(5).trimmingCharacters(in: .whitespaces)
                self.showNotice(String(localized: "업데이트하지 못했어요: \(L10n.lookup(why))"))
            default: break
            }
        }
    }
    /// 업데이트 전 런처가 남아 있으면 그 버전 (설정의 되돌리기 단추)
    func checkRollback() {
        run(["self-rollback", "--check"], quiet: true) { out, _ in
            let v = Runner.parse(out)["rollback"] ?? "none"
            self.rollbackVersion = v == "none" || v.isEmpty ? nil : v
        }
    }
    func rollback() {
        let pid = String(ProcessInfo.processInfo.processIdentifier)
        run(["self-rollback", "--app", appPath, "--wait-pid", pid]) { out, _ in
            if out.contains("update-ready=") { self.updating = true; NSApp.terminate(nil) }
        }
    }
    /// GitHub 릴리스의 변경 사항 (업데이트 창)
    func loadReleaseNotes() async {
        if AppChannel.isBeta { await loadBetaNotes(); return }
        guard let url = URL(string: "https://api.github.com/repos/SELCORE/silver-palace-launcher/releases/latest") else { return }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (d, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else {
            releaseNotes = String(localized: "변경 사항을 불러오지 못했어요.")
            return
        }
        let body = (j["body"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        releaseNotes = body.isEmpty ? String(localized: "변경 사항이 적혀 있지 않아요.") : body
        releaseURL = j["html_url"] as? String
        releaseVersion = (j["tag_name"] as? String).map { $0.hasPrefix("v") ? String($0.dropFirst()) : $0 }
    }
    /// 베타 앱: 베타 서버 목록(silverctl beta-code가 cache/beta-manifest.json에 받아 둬요)의 app.version과 app.notes
    func loadBetaNotes() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in run(["beta-code"], quiet: true) { _, _ in c.resume() } }
        let f = AppChannel.home.appendingPathComponent("cache/beta-manifest.json")
        guard let d = try? Data(contentsOf: f), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let app = j["app"] as? [String: Any] else {
            releaseNotes = String(localized: "변경 사항을 불러오지 못했어요.")
            return
        }
        let body = (app["notes"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        releaseNotes = body.isEmpty ? String(localized: "변경 사항이 적혀 있지 않아요.") : body
        releaseURL = nil
        releaseVersion = app["version"] as? String
    }

    let script: String = {
        if let p = Bundle.main.path(forResource: "silverctl", ofType: "sh") { return p }
        return FileManager.default.currentDirectoryPath + "/silverctl.sh"
    }()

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
    var maintenanceBlocked: Bool { busy || wineBusy || movingElsewhere }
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
    var dlSpeed = DownloadSpeed()   // Download.swift
    private var dlBytes: Int64 { Int64(dl["bytes"] ?? "") ?? 0 }
    /// 게임을 처음 받는 중이면 어디까지 왔는지 (0~1, 어림). 패치는 전체 크기를 몰라서 nil이에요
    var dlFraction: Double? { game.isEmpty && dlTarget.isEmpty && dlState != "installing" ? FirstDownload.fraction(dlBytes) : nil }
    func resumeDownload() { warmBlocked = false; run(["download-resume"]) { _, _ in self.poll() } }
    var canPlay: Bool { loaded && wineReady && !game.isEmpty && !gameRunning && !downloading && !busy && !movingElsewhere }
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
    private var atRest: Bool {
        statusLoaded && !dl.isEmpty && !busy && !fixing && !gameRunning && !wineBusy && !downloading
            && (!launcherRunning || launcherPaused) && !shaderWarming && playRetry == nil
    }
    /// The timer's turn, every 3 s: starts whichever of the two status commands is due. Active they run every 3 s
    /// (download-status) and 6 s (status) as before, at rest less often (PollPace), and never a second one while
    /// the first is still going (PollGate).
    private func pollDue() {
        let pace = PollPace(atRest: atRest, windowOpen: windowOpen)
        if dlGate.begin(every: pace.download) { readDownload() }
        if !busy, statusGate.begin(every: pace.status) {
            run(["status"], quiet: true) { out, _ in
                _ = self.statusGate.finished()
                self.applyStatus(Runner.parse(out))
            }
        }
        // 창을 닫아 두어도 30분마다 공식 소식을 봐요 (새 점검·업데이트 공지 알림). 창이 열려 있으면 메인 화면이 받아서 넘겨줘요
        if !windowOpen && GameAlerts.enabled && newsSeen.timeIntervalSinceNow < -Self.newsInterval {
            newsSeen = Date()
            Task { let n = OfficialNews(); await n.load(); self.noteNews(n.items) }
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
    private var dlTargetSeen = ""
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
    private var lastOnAC: Bool?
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

    // MARK: 게임 파일 검사 (읽기만 해요. 고치기는 공식 실행기의 복구)
    func gameCheck() {
        run(["game-check"]) { out, _ in
            var lines: [String] = []
            var result = "ok"
            for l in out.split(separator: "\n") where l.hasPrefix("gc=") || l.hasPrefix("gc_result=") {
                if l.hasPrefix("gc_result=") { result = String(l.dropFirst(10)); continue }
                let f = l.dropFirst(3).split(separator: "|", maxSplits: 2).map(String.init)
                guard f.count == 3, f[1] != "ok" else { continue }
                lines.append("• " + Runner.gameCheckText(f[0], f[2]))
            }
            let repair: (title: String, run: () -> Void) = (title: String(localized: "공식 실행기에서 복구"), run: { self.openOfficialRepair() })
            if result == "ok" {
                self.showNotice(String(localized: "겉으로 보이는 문제는 없어요. 그래도 게임이 튕기거나 화면이 깨지면 공식 실행기의 복구로 파일을 하나하나 검사해서 깨진 것만 다시 받을 수 있어요."),
                                actions: [repair, (title: String(localized: "닫기"), run: {})])
            } else {
                self.showNotice(String(localized: "게임 파일에서 문제를 찾았어요:") + "\n" + lines.joined(separator: "\n") + "\n\n"
                                + String(localized: "공식 실행기의 복구로 깨진 파일만 다시 받을 수 있어요. 런처는 게임 파일을 직접 지우거나 받지 않아요."),
                                actions: [repair, (title: String(localized: "닫기"), run: {})])
            }
        }
    }
    static func gameCheckText(_ item: String, _ v: String) -> String {
        switch item {
        case "exe": return String(localized: "게임 실행 파일이 없어요")
        case "paks": return String(localized: "게임 데이터(Paks) 폴더가 없거나 비어 있어요")
        case "empty": return String(localized: "크기가 0인 게임 데이터 파일: \(v)")
        case "partial": return String(localized: "받다 만 업데이트 조각이 남아 있어요 (\(v)개). ‘이어 받기’나 공식 실행기의 복구로 마저 받아요.")
        case "space": return String(localized: "디스크 자리가 \(v) GB밖에 안 남았어요. 업데이트를 받으려면 더 비워 주세요.")
        default: return item + " " + v
        }
    }
    /// 공식 실행기 창을 열어 그 실행기의 복구(파일 검사)를 쓰게 해요. 우리는 누르지 않아요: 단추 자리가 판마다 다를 수 있어요
    func openOfficialRepair() {
        warmBlocked = false
        run(["game-update", "--show", "--force"]) { _, ok in
            self.poll()
            guard ok else { return }
            self.showNotice(String(localized: "공식 실행기 창을 열었어요. 실행기의 설정 메뉴에서 ‘복구’(파일 검사)를 눌러 주세요. 파일을 모두 검사하고 깨진 파일만 다시 받아요. 게임 타이틀 화면의 ‘복구’ 단추도 같은 일을 해요."))
        }
    }

    // MARK: 맥 사양 진단과 추천 설정
    @Published var macSpec: [String: String] = [:]
    func macCheck(then: (() -> Void)? = nil) {
        run(["mac-check"], quiet: true) { out, _ in self.macSpec = Runner.parse(out); then?() }
    }
    /// then은 넣기가 끝난 뒤에(실패해도) 불러요. Wine 종류를 바꿔 끼우게 되면 그것까지 끝난 뒤예요
    func applyMacCheck(quietly: Bool = false, then: (() -> Void)? = nil) {
        run(["mac-check", "--apply"], quiet: quietly) { out, ok in
            guard ok else { self.refresh(); then?(); return }
            let m = Runner.parse(out)
            if let f = m["runtime_suggest"], f != (self.status["runtime_flavor"] ?? "standard"), self.wineReady {
                self.setRuntimeFlavor(f, then: then)
            } else {
                self.refresh()
                then?()
            }
            if !quietly { self.showNotice(String(localized: "이 맥에 맞춘 추천 설정을 넣었어요. 설정에서 하나씩 다시 바꿀 수 있어요.")) }
        }
    }

    /// 새 상태를 받을 때마다: 게임이 켜지고 꺼진 순간, 자동 종료 알림, 자동 게임시작
    private func applyStatus(_ s: [String: String]) {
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
            if UserDefaults.standard.bool(forKey: "autoPlay") && canPlay { play() }
        }
        // A new Silver Wine replaces the old one in place, but only while nothing needs Wine: no task, game, game
        // start, download or official launcher window. An idle hidden launcher is closed for it and pre-started again
        // right after. Tried once per app launch; Settings > Wine can retry.
        if runtimeUpdate && !runtimeUpdateTried && !busy && !wineBusy && !downloading {
            runtimeUpdateTried = true
            updateRuntime(auto: true)
        }
        tryWarm()
    }

    // MARK: 공식 실행기 미리 켜 두기
    private var windowOpen = false
    /// The user is looking at the official launcher (they may close it with its own button), quit it, or stopped
    /// Wine: no pre-start, so it doesn't come back behind their back. Hiding it again, Game Start or reopening the
    /// window lifts this.
    var warmBlocked = false
    var warmTried = Date.distantPast
    /// While the window is open, keeps the hidden official launcher pre-started so Game Start only has to press its
    /// Start button (setting launcher_warm). Checked on every poll: it starts one when none runs and the game could
    /// start right now, at most once a minute. silverctl pauses it once its update check is done, and quits it when
    /// the window closes or this app quits (it watches the app's pid).
    private func tryWarm() {
        // Only with the game fully there ("done"): a half-finished download left behind would keep the launcher busy
        // and Game Start greyed out.
        guard windowOpen, !warmBlocked, playRetry == nil, canPlay, !launcherRunning, dlState == "done", settings["launcher_warm"] != "0",
              !(runtimeUpdate && !runtimeUpdateTried), warmTried.timeIntervalSinceNow < -60 else { return }
        warmTried = Date()
        run(["launcher-warm", String(ProcessInfo.processInfo.processIdentifier)], quiet: true) { _, _ in self.poll() }
    }
    func windowOpened() {
        windowOpen = true; windowOpenedAt = Date(); warmBlocked = false; tryWarm(); tryAutoUpdate()
        pollDue()   // closed, the state may be up to 30 s old
    }
    // 창을 닫은 때 (메뉴 막대에만 있는 동안의 패치 확인, 업데이트에 써요). 업데이트 뒤 창 없이 열렸으면 켠 때부터.
    private var windowClosedAt: Date? = CommandLine.arguments.contains("--silver-background") ? Date() : nil

    // MARK: 게임 패치 자동 확인
    static let patchCheckKey = "autoPatchCheck"
    static let patchCheckInterval: TimeInterval = 6 * 3600
    static let maintPatchCheckInterval: TimeInterval = 15 * 60   // 새 점검 공지를 본 뒤 12시간 동안
    /// Window closed but the app still running (menu bar icon): every 6 hours, on AC power, opens the hidden official
    /// launcher once so it downloads a patch if there is one (it quits by itself after 5 minutes when there is
    /// nothing to get). With the window open the pre-started launcher already checks.
    private func tryPatchCheck() {
        let d = UserDefaults.standard
        guard !windowOpen, let closed = windowClosedAt, closed.timeIntervalSinceNow < -60,
              d.object(forKey: Self.patchCheckKey) as? Bool ?? true, canPlay, !launcherRunning,
              dlState == "done", !wineBusy, Power.onAC,
              Date().timeIntervalSince1970 - d.double(forKey: "lastPatchCheck") > (maintWatching ? Self.maintPatchCheckInterval : Self.patchCheckInterval) else { return }
        d.set(Date().timeIntervalSince1970, forKey: "lastPatchCheck")
        run(["game-update"], quiet: true) { _, _ in self.poll() }
    }
    /// Closing the launcher window without a game quits a pre-started official launcher too.
    func windowClosed() {
        windowOpen = false; windowClosedAt = Date()
        run(["launcher-quit", "--warm"], quiet: true) { _, _ in self.poll() }
    }
    /// Stops every Wine process, the game too. No pre-start until the window opens again.
    /// 처음 준비가 도는 동안에는 끄지 않아요: Windows 환경을 만들다 끊기면 망가져요 (이슈 #17). 걸렸을 때는 끌 수 있게 15분까지만 막아요
    func stopWine() {
        if busy, lastCommand == "setup" || (lastCommand == "install-all" && installStep?.hasPrefix("1/") == true), Date().timeIntervalSince(runStarted) < 900 {
            showNotice(String(localized: "Windows 환경을 만드는 중이에요. 중간에 끊으면 망가질 수 있어서, 끝날 때까지 1~2분 기다려 주세요."), actions: [])
            return
        }
        warmBlocked = true; run(["stop"])
    }
    /// 고치기: 남은 Wine 프로세스를 끄고 Wine, Windows 환경 설정, 그래픽 파일을 다시 맞춰요 (게임 파일은 그대로)
    func repair() {
        warmBlocked = true
        run(["repair"]) { _, ok in
            self.warmBlocked = false
            if ok { self.showNotice(String(localized: "다 고쳤어요. 하던 걸 다시 해 보세요. 그래도 안 되면 ‘문제 보고…’로 알려 주세요.")) }
        }
    }

    /// 기본/저사양/arm64 Wine을 고르면 설정을 바꾸고 그 Wine으로 그 자리에서 바꿔요 (받은 압축 파일이 있으면 그걸 써요).
    /// 새 Wine을 못 받으면 쓰던 Wine이 그대로 남아서, 고른 값도 원래대로 돌려요.
    /// 저사양 호환: 문제가 잦은 그래픽 기능을 끄고 가벼운 값으로 한 번에 바꿔요. 끄면 켜기 전 값으로 돌려요.
    /// 저사양 Wine이 준비돼 있으면 그것도 바꿔 끼워요 (내려받기가 있어서 silverctl이 알려 주면 여기서 해요).
    func setLowSpec(_ on: Bool) {
        status["low_spec"] = on ? "1" : "0"
        run(["low-spec", on ? "on" : "off"]) { out, ok in
            guard ok else { self.refresh(); return }
            let m = Runner.parse(out)
            if let f = m["runtime_suggest"], f != (self.status["runtime_flavor"] ?? "standard") {
                self.setRuntimeFlavor(f)
            } else {
                self.refresh()
            }
            self.showNotice(on ? (m["preset"] == "quiet"
                                  ? String(localized: "저사양 호환을 켰어요. 게임 그래픽도 ‘조용히’로 바꿨어요.")
                                  : String(localized: "저사양 호환을 켰어요. 게임 그래픽은 게임을 한 번 켰다 끈 뒤에 ‘조용히’로 바꿀 수 있어요."))
                               : String(localized: "저사양 호환을 끄고 전에 쓰던 설정으로 돌렸어요."))
        }
    }
    func setRuntimeFlavor(_ f: String, then: (() -> Void)? = nil) {
        let old = status["runtime_flavor"] ?? "standard"
        guard f != old else { then?(); return }
        status["runtime_flavor"] = f
        run(["set", "runtime_flavor", f]) { _, ok in
            guard ok else { self.refresh(); then?(); return }
            self.updateRuntime { done in
                if !done { self.run(["set", "runtime_flavor", old], quiet: true) { _, _ in self.refresh() } }
                then?()
            }
        }
    }
    /// Installs this version's Silver Wine in place of the current Wine (download, checksum, swap).
    func updateRuntime(auto: Bool = false, then: ((Bool) -> Void)? = nil) {
        let expected = runtimeLatest
        run(["install-runtime"]) { out, ok in
            // 실행기가 막 켜지던 참이라 못 바꿨으면(12/20 베타 앱): 자동 시도는 알리지 않고 다음 새로고침 때 한 번 더 해요
            if !ok, auto, !self.runtimeUpdateRetried, self.lastErrorKey == "게임과 공식 실행기를 끈 뒤에 Wine을 바꿔 주세요." {
                self.runtimeUpdateRetried = true; self.runtimeUpdateTried = false; self.lastError = nil; self.lastErrorKey = nil
                then?(false); return
            }
            // 종류를 막 바꿨으면 상태의 이름이 아직 예전 것이라, 실제로 깔린 이름(runtime_name=)을 읽어요
            let line = out.split(separator: "\n").last { $0.hasPrefix("runtime_name=") }
            let latest = line.map { String($0.dropFirst("runtime_name=".count)) } ?? expected
            self.warmTried = .distantPast   // 바꾸려고 꺼 둔 공식 실행기를 바로 다시 미리 켜요
            // 실패하면 silverctl이 말한 진짜 이유를 같이 보여 줘요 (받기 말고도 실행기가 켜져 있거나 체크섬이 틀려도 실패해요)
            let why = self.lastError.map { String(localized: "Wine을 바꾸지 못했어요: \($0)") + " " + String(localized: "설정 > 고급에서 다시 해 볼 수 있어요.") }
            let text = ok ? String(localized: "Wine을 새 실버 와인으로 바꿨어요: \(latest)")
                          : why ?? String(localized: "새 Wine을 받지 못했어요. 설정 > 고급에서 다시 해 볼 수 있어요.")
            // 저절로 바꾼 건 잘 됐으면 기록에만 남겨요. 안 됐으면 그 판에 한 번만 알려요 (켤 때마다 다시 해 보거든요)
            if !auto { self.showNotice(text) } else {
                self.logLine(text)
                if !ok {
                    if AskOnce.first("wineUpdate", expected) { self.showNotice(text) } else { self.lastError = nil; self.lastErrorKey = nil }
                }
            }
            then?(ok)
        }
    }

    // MARK: 게임 전후
    /// 숨긴 공식 실행기가 게임을 켜요 (게임이 실행기의 일회용 실행 확인 값을 요구해서). silverctl이 게임 창이 뜰 때까지
    /// 단계를 보내서 카드에 진행이 보여요. 실행기가 게임 대신 업데이트를 받기 시작하면 알려요.
    func play() {
        // 처음에 알려 줄 것은 한 창에 모아서 한 번만 보여 줘요 (예전에는 최대 네 창이 차례로 떴어요)
        if let first = firstPlayNotice() {
            first.seen()   // 닫기를 누르거나 설정을 열어도 본 거예요 (예전에는 ‘그래도 게임시작’만 쳐서, 닫으면 누를 때마다 다시 떴어요)
            showNotice(first.text, actions: first.fixes + [
                (title: String(localized: "그래도 게임시작"), run: { self.play() }),
            ])
            return
        }
        // MetalFX나 Metal 4를 켠 판에서 GPU 멈춤이 두 번 쌓였으면 한 번 눌러 끄고 시작하게 해요 (지난번에 고른 뒤로 센 것만)
        // 안전 모드 권유와 한 번에 하나만: 이걸 보여 준 판에는 안전 모드도 권한 걸로 쳐요
        if let offer = gpuHangOffer() {
            let now = Date().timeIntervalSince1970
            UserDefaults.standard.set(now, forKey: "gpuHangAck"); AskOnce.mark("gpuHangs", offer.about)
            UserDefaults.standard.set(now, forKey: "safeOfferAck")
            showNotice(offer.text, actions: [
                (title: String(localized: "끄고 게임시작"), run: { self.turnOffForHangs(offer.keys) { self.play() } }),
                (title: String(localized: "그대로 게임시작"), run: { self.play() }),
            ])
            return
        }
        // 최근 하루 동안 두 번 넘게 잘못 꺼졌으면 안전 모드를 한 번 권해요
        if let n = safeOfferCount {
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "safeOfferAck"); AskOnce.mark("safeOffer", noticeAbout)
            showNotice(String(localized: "최근 하루 동안 게임이 \(String(n))번 잘못 꺼졌어요. 안전 모드로 한 번 켜 볼까요? 이번 한 판만 Metal 4, 레이 트레이싱, MetalFX, FSR 프레임 생성, 직접 넣은 환경 변수 없이 켜요. 설정은 바뀌지 않아요."), actions: [
                (title: String(localized: "안전 모드로 게임시작"), run: { self.playSafe() }),
                (title: String(localized: "그대로 게임시작"), run: { self.play() }),
            ])
            return
        }
        cancelPlayRetry()
        playAttempt(0)
    }
    /// 게임시작 전에 한 번만 알려 줄 것들 (macOS 27보다 낮음, 메모리 16GB보다 적음, 기본 브라우저가 사파리). 없으면 nil.
    /// macOS와 메모리는 처음 설정 화면(Setup.swift)에서 이미 보여 줬으면 빠져요.
    func firstPlayNotice() -> (text: String, fixes: [(title: String, run: () -> Void)], seen: () -> Void)? {
        let d = UserDefaults.standard
        var texts = MacNotice.unseen, fixes: [(title: String, run: () -> Void)] = []
        if MacNotice.osUnseen { fixes.append((title: String(localized: "소프트웨어 업데이트 열기"), run: { MacNotice.openSoftwareUpdate() })) }
        // 게임 로그인이 사파리에서 실패했어요 (이슈 #7)
        let safari = BrowserNotice.isSafari && !d.bool(forKey: "safariAck")
        if safari {
            texts.append(BrowserNotice.text)
            fixes.append((title: String(localized: "기본 브라우저 설정 열기"), run: { BrowserNotice.openSettings() }))
        }
        if texts.isEmpty { return nil }
        return (texts.joined(separator: "\n\n"), fixes, {
            MacNotice.markSeen()
            if safari { d.set(true, forKey: "safariAck") }
        })
    }
    /// 최근 2주 GPU 멈춤 가운데 지난번에 고른 뒤의 것, MetalFX나 Metal 4를 켠 판만 (status gpu_hangs "<때>:<MetalFX>:<Metal 4>,…")
    /// 같은 Wine과 같은 설정으로는 한 번만 물어요.
    func gpuHangOffer() -> (text: String, keys: [String], about: String)? {
        let ack = UserDefaults.standard.double(forKey: "gpuHangAck")
        let hangs = (status["gpu_hangs"] ?? "").split(separator: ",").compactMap { e -> (Double, Bool, Bool)? in
            let f = e.split(separator: ":"); guard f.count == 3, let t = Double(f[0]) else { return nil }
            return (t, f[1] == "1", f[2] == "1")
        }.filter { $0.0 > ack && ($0.1 || $0.2) }
        guard hangs.count >= 2 else { return nil }
        var keys: [String] = []
        if settings["metalfx"] == "1" { keys.append("metalfx") }
        if settings["metal4"] == "1" { keys.append("metal4") }
        let about = noticeAbout + "|" + keys.joined(separator: "+")
        guard !keys.isEmpty, AskOnce.isNew("gpuHangs", about) else { return nil }
        let names = keys.map { $0 == "metalfx" ? "MetalFX" : "Metal 4" }.joined(separator: ", ")
        return (String(localized: "최근 게임에서 그래픽 멈춤(GPU 응답 없음)이 \(String(hangs.count))번 있었어요. 멈춘 판은 모두 MetalFX나 Metal 4를 켠 상태였어요. 끄고 시작할까요? (\(names), 설정에서 언제든 다시 켤 수 있어요)"), keys, about)
    }
    private func turnOffForHangs(_ keys: [String], then: @escaping () -> Void) {
        guard let k = keys.first else { then(); return }
        settings[k] = "0"
        run(["set", k, "0"], quiet: true) { _, _ in self.turnOffForHangs(Array(keys.dropFirst()), then: then) }
    }

    // MARK: 꺼진 원인, 안전 모드, 녹화 모드, 셰이더 준비, 판별 비교
    /// 지난 판이 꺼진 원인 (silverctl crash_cause "<때> <원인>")을 한 번 알리고, 고칠 수 있으면 단추 하나로 고치게 해요.
    /// 런처가 닫혀 있던 동안의 일도 다음에 열 때 알려요 (사흘 안의 것만).
    private func noteCrashCause(_ s: [String: String]) {
        let f = (s["crash_cause"] ?? "").split(separator: " ").map(String.init)
        let d = UserDefaults.standard
        guard f.count == 2, let t = Double(f[0]), t > d.double(forKey: "crashCauseSeen") else { return }
        d.set(t, forKey: "crashCauseSeen")
        // 같은 판을 두고 예전 알림(갑자기 꺼졌어요, GPU 멈춤)이 또 뜨지 않게 해요
        d.set(max(t, d.double(forKey: "crashSeen")), forKey: "crashSeen")
        d.set(max(t, d.double(forKey: "gpuCrashSeen")), forKey: "gpuCrashSeen")
        guard Date().timeIntervalSince1970 - t < 3 * 86400 else { return }
        cancelPlayRetry()
        var text: String
        var actions: [(title: String, run: () -> Void)] = []
        let report: (title: String, run: () -> Void) = (title: String(localized: "진단 보내기…"), run: { self.makeReport() })
        switch f[1] {
        case "rt":
            text = String(localized: "지난 게임은 레이 트레이싱 때문에 꺼졌어요. 그래픽 변환기(D3DMetal)가 레이 트레이싱 장면을 그리지 못하고 멈췄어요. 레이 트레이싱을 끌까요? 런처 설정과 게임 설정 파일에서 같이 꺼요.")
            actions = [(title: String(localized: "레이 트레이싱 끄기"), run: { self.crashFix("rt") }), report]
        case "oom":
            text = String(localized: "지난 게임은 메모리가 모자라서 꺼진 것 같아요. 다른 앱을 닫고 켜거나, 게임 안 그래픽 설정에서 해상도와 텍스처 품질을 낮춰 보세요.")
            actions = [(title: String(localized: "그래픽 설정 열기"), run: { self.settingsTabRequest = SettingsPanel.graphics }), report]
        default:
            text = String(localized: "지난 게임이 갑자기 꺼졌어요. 남은 기록만으로는 원인을 알 수 없었어요. 또 꺼지면 안전 모드로 한 번 켜 보세요. 그 순간의 보고서는 런처가 떠 뒀어요.")
            actions = [(title: String(localized: "안전 모드로 게임시작"), run: { self.playSafe() }), report]
            addRollbackOffer(&text, &actions)
        }
        logLine(text)
        tellOnce(["rt", "oom"].contains(f[1]) ? "crash." + f[1] : "crash", text, actions)
    }
    /// 원인을 한 번에 고쳐요 (silverctl crash-fix)
    func crashFix(_ cause: String) {
        run(["crash-fix", cause], quiet: true) { out, ok in
            self.refresh()
            guard ok else { return }
            AskOnce.forget("crash." + cause)
            let later = (Runner.parse(out)["crash_fix"] ?? "").hasSuffix("later")   // 게임이 켜져 있어서 게임 설정 파일은 다음 게임시작 때 꺼요
            self.showNotice(later ? String(localized: "레이 트레이싱을 껐어요. 다음 게임시작부터 적용돼요.")
                                  : String(localized: "레이 트레이싱을 런처 설정과 게임 설정 파일에서 껐어요. 이제 게임시작을 눌러도 돼요."))
        }
    }
    /// 안전 모드가 평소와 다르게 끄는 것 가운데 지금 켜져 있는 것의 이름 (없으면 빈 목록: 안전 모드로 켜도 달라질 게 거의 없어요)
    var safeModeDiff: [String] {
        var a: [String] = []
        if settings["metal4"] == "1" && d3dmetalMajor >= 4 { a.append("Metal 4") }
        if settings["raytracing"] == "1" { a.append(String(localized: "레이 트레이싱")) }
        if (settings["metalfx"] ?? "1") != "0" { a.append("MetalFX") }
        if settings["fsr_metalfx"] == "1" { a.append(String(localized: "FSR 프레임 생성")) }
        if arm64Wine && settings["arm64_apple"] == "1" { a.append(String(localized: "Apple 번역기")) }
        if !(settings["env_vars"] ?? "").isEmpty { a.append(String(localized: "직접 넣은 환경 변수")) }
        return a
    }
    var safeRunning: Bool { gameRunning && status["safe_run"] == "1" }
    /// 안전 모드로 게임시작: 이번 한 판만 Metal 4, 레이 트레이싱, MetalFX, FSR 프레임 생성, 직접 넣은 환경 변수 없이 켜요 (설정은 그대로)
    func playSafe() {
        guard canPlay else { return }
        cancelPlayRetry()
        warmBlocked = false
        run(["play", "--safe"]) { out, ok in
            let res = Runner.parse(out)["play_result"] ?? ""
            if ok && (res == "ok" || res == "nogamewin") { self.startGameWatch() }
            self.refresh()
        }
    }
    /// 최근 하루 동안 보통 판이 두 번 넘게 잘못 끝났으면 (지난번에 고른 뒤로 센 것만) 그 횟수. 게임시작 때 안전 모드를 한 번 권해요
    var safeOfferCount: Int? {
        guard AskOnce.isNew("safeOffer", noticeAbout) else { return nil }   // 같은 Wine으로는 한 번만 권해요
        let ack = UserDefaults.standard.double(forKey: "safeOfferAck")
        let n = (status["bad_ends"] ?? "").split(separator: ",").filter { e in
            let f = e.split(separator: ":")
            guard f.count == 3, let t = Double(f[0]) else { return false }
            return t > ack && f[2] == "0"
        }.count
        return n >= 2 ? n : nil
    }
    /// 안전 모드 판이 끝났으면 한 번: 괜찮았으면 끈 채로 계속 쓸지 묻고, 그래도 꺼졌으면 그래픽 옵션 탓이 아닐 수 있다고 알려요
    private func noteSafeResult(_ s: [String: String]) {
        let f = (s["safe_result"] ?? "").split(separator: " ").map(String.init)
        let d = UserDefaults.standard
        guard f.count == 3, let t = Double(f[0]), let secs = Int(f[1]), t > d.double(forKey: "safeResultSeen") else { return }
        d.set(t, forKey: "safeResultSeen")
        guard Date().timeIntervalSince1970 - t < 86400 else { return }
        if f[2] == "bad" {
            // 같은 판의 꺼진 원인 알림이 이미 떴을 수 있어서 덮지 않고 기록에만 남겨요
            let text = String(localized: "안전 모드에서도 게임이 잘못 꺼졌어요. 그래픽 옵션(Metal 4, 레이 트레이싱, MetalFX) 때문이 아닐 가능성이 커요. 진단을 보내 주면 원인을 찾는 데 도움이 돼요.")
            logLine(text)
            if notice == nil { tellOnce("safeBad", text, [(title: String(localized: "진단 보내기…"), run: { self.makeReport() })]) }
            return
        }
        let diff = safeModeDiff
        guard secs >= 180, !diff.isEmpty else { return }
        let names = diff.joined(separator: ", ")
        let text = String(localized: "안전 모드로는 \(Fmt.duration(secs)) 동안 문제없이 됐어요. 평소에 켜 둔 것(\(names)) 가운데 하나가 원인일 수 있어요. 이것들을 끈 채로 계속 쓸까요? 설정에서 언제든 다시 켤 수 있어요.")
        logLine(text)
        tellOnce("safeGood", about: noticeAbout + "|" + names, text, [
            (title: String(localized: "끈 채로 쓰기"), run: {
                self.run(["safe-keep"], quiet: true) { _, ok in
                    self.refresh()
                    if ok { self.showNotice(String(localized: "안전 모드의 그래픽 값을 설정에 넣었어요. 직접 넣은 환경 변수는 그대로 뒀어요.")) }
                }
            }),
            (title: String(localized: "원래대로 쓰기"), run: {}),
        ])
    }

    /// 셰이더를 새로 만드는 판 (처음, 업데이트 뒤 첫 판): silverctl이 10초마다 재는 저장분 크기 (status shader_prep)
    var shaderPrep: (settled: Bool, totalMB: Int, grownMB: Int, lastMinMB: Int, long: Bool)? {
        guard gameRunning else { return nil }
        let f = (status["shader_prep"] ?? "").split(separator: " ").map(String.init)
        guard f.count == 5, let kb = Int(f[1]), let g = Int(f[2]), let m = Int(f[3]) else { return nil }
        return (f[0] == "settled", kb / 1024, max(0, g) / 1024, max(0, m) / 1024, f[4] == "1")
    }
    var shaderPrepLine: String? {
        guard let p = shaderPrep else { return nil }
        return p.settled ? String(localized: "셰이더 준비가 잦아들었어요 (이번 판에 \(String(p.grownMB)) MB)")
                         : String(localized: "셰이더 만드는 중 · 이번 판에 \(String(p.grownMB)) MB, 지난 1분 \(String(p.lastMinMB)) MB")
    }
    private var shaderPrepNoted = 0   // 0 아직, 1 시작을 알림, 2 잦아든 것도 알림 (판마다 다시 0)
    private func noteShaderPrep() {
        guard let p = shaderPrep else { if !gameRunning { shaderPrepNoted = 0 }; return }
        if shaderPrepNoted == 0 {
            shaderPrepNoted = 1
            let body = p.long ? String(localized: "ARM64 Wine은 첫 준비가 20분 넘게 걸릴 수 있고, 그동안 많이 끊겨요. 고장이 아니에요. 타이틀 화면에 켜 두면 돼요. 한 번 만들어 두면 다음부터는 덜 끊겨요.")
                              : String(localized: "처음 몇 분은 화면이 끊길 수 있어요. 고장이 아니에요. 한 번 만들어 두면 다음부터는 덜 끊겨요.")
            logLine(String(localized: "셰이더를 만드는 중이에요") + ": " + body)
            if !RecordingMode.quietNow { GameAlerts.post("shader-prep", title: String(localized: "셰이더를 만드는 중이에요"), body: body) }
        }
        if p.settled && shaderPrepNoted == 1 {
            shaderPrepNoted = 2
            let body = String(localized: "지난 1분 동안 새로 만든 셰이더가 거의 없어요. 이제 덜 끊길 거예요. 새 지역에 가면 잠깐 다시 끊길 수 있어요.")
            logLine(String(localized: "셰이더 준비가 잦아들었어요") + ": " + body)
            if !RecordingMode.quietNow { GameAlerts.post("shader-prep", title: String(localized: "셰이더 준비가 잦아들었어요"), body: body) }
        }
    }

    /// 녹화 모드 (설정 rec_mode): 게임을 켤 때 HUD와 프레임 고정은 silverctl이, 커서 숨기기와 알림은 앱이 해요
    var recMode: Bool { settings["rec_mode"] == "1" }
    var recSummary: String {
        var a: [String] = []
        if let f = Int(settings["rec_fps"] ?? "60") { a.append(String(localized: "\(String(f)) FPS 고정")) }
        if (settings["rec_hud"] ?? "1") == "1" { a.append(String(localized: "HUD 보임")) }
        if RecordingMode.hideCursor { a.append(String(localized: "커서 숨김")) }
        if RecordingMode.quiet { a.append(String(localized: "알림 끔")) }
        return a.joined(separator: " · ")
    }

    /// 판별 비교 (silverctl compare): Wine 판마다 묶은 줄과 최근 판들
    @Published var compareGroups: [CompareRow] = []
    @Published var compareGames: [CompareRow] = []
    @Published var showCompare = false
    func loadCompare() {
        run(["compare"], quiet: true) { out, _ in
            var g: [CompareRow] = [], s: [CompareRow] = []
            for line in out.split(separator: "\n") {
                if line.hasPrefix("cmp="), let r = CompareRow(group: String(line.dropFirst(4))) { g.append(r) }
                if line.hasPrefix("game="), let r = CompareRow(game: String(line.dropFirst(5))) { s.append(r) }
            }
            self.compareGroups = g; self.compareGames = s
        }
    }

    // MARK: 셰이더 미리 데우기
    /// 셰이더를 데우는 동안 (게임이 잠깐 켜졌다 꺼져요): 창을 내리거나 다시 띄우지 않아요
    @Published var shaderWarming = false
    private var shaderWarmAsked = false
    /// After an update (game patch, Wine, D3DMetal, macOS) silverctl says shader_warm_due=1. Setting shader_warm: ask
    /// (default) asks once per update, auto starts it by itself on AC power, off never. Only while the window is open
    /// and nothing else runs, so it never starts the game behind the user's back unless they chose auto.
    private func tryShaderWarm() {
        let mode = settings["shader_warm"] ?? "ask"
        guard status["shader_warm_due"] == "1", playedGames > 0, mode != "off", !shaderWarmAsked, windowOpen, canPlay, !wineBusy,
              playRetry == nil, dlState == "done", notice == nil, newVersion == nil else { return }
        shaderWarmAsked = true
        if mode == "auto" { if Power.onAC { startShaderWarm() }; return }   // 배터리면 묻지 않고, 다음에 런처를 켤 때 다시 봐요
        run(["shader-warm", "--skip"], quiet: true)   // 업데이트마다 한 번만 물어요: 닫기를 눌러도 물어본 거예요
        showNotice(String(localized: "업데이트가 있었어요. 첫 게임이 끊기지 않게 게임을 타이틀까지만 한 번 켰다가 닫아서 셰이더를 미리 만들어 둘까요? 2분쯤 걸리고, 그동안 게임 창이 잠깐 떠요. 로그인은 하지 않아요."), actions: [
            (title: String(localized: "미리 데우기"), run: { self.startShaderWarm() }),
            (title: String(localized: "이번엔 넘기기"), run: {}),
        ])
    }
    func startShaderWarm() {
        shaderWarming = true; warmBlocked = false
        run(["shader-warm"]) { out, ok in
            // 게임이 닫힌 걸 상태가 알아챌 때까지 (gameEnded가 런처 창을 건드리지 않게) 조금 더 둬요
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { MainActor.assumeIsolated { Runner.shared.shaderWarming = false } }
            if ok && out.contains("shader_warm=done") {
                self.showNotice(String(localized: "셰이더를 미리 데워 뒀어요. 이제 게임시작을 눌러도 돼요."))
            }
        }
    }

    // MARK: 업데이트 되돌리기 (런처, Wine)
    var runtimeRollbackName: String? { let v = status["runtime_rollback"] ?? ""; return v.isEmpty ? nil : v }
    func rollbackRuntime() {
        warmBlocked = true
        run(["runtime-rollback"]) { out, ok in
            self.warmBlocked = false; self.warmTried = .distantPast
            if ok, let n = Runner.parse(out)["runtime_rolled"] {
                self.showNotice(String(localized: "Wine을 \(n)(으)로 되돌렸어요. 이 판은 런처가 알아서 다시 바꾸지 않아요. 새 판이 나오면 다시 알려 줘요."))
            }
        }
    }
    /// 업데이트한 지 사흘이 안 됐으면 멈춤·크래시 알림에 되돌리기 단추를 더해요
    func addRollbackOffer(_ text: inout String, _ actions: inout [(title: String, run: () -> Void)]) {
        let now = Date().timeIntervalSince1970, recent = 3 * 86400.0
        var any = false
        if let n = runtimeRollbackName, now - (Double(status["runtime_updated_at"] ?? "") ?? 0) < recent {
            actions.append((title: String(localized: "Wine 되돌리기 (\(n))"), run: { self.rollbackRuntime() })); any = true
        }
        if let v = rollbackVersion, now - UserDefaults.standard.double(forKey: "launcherUpdatedAt") < recent {
            actions.append((title: String(localized: "런처 v\(v)로 되돌리기"), run: { self.rollback() })); any = true
        }
        if let s = snapshotBefore, now - s.when.timeIntervalSince1970 < recent {
            actions.append((title: String(localized: "업데이트 전 Windows 환경으로 되돌리기"), run: { self.askRestoreSnapshot(s.id, s.when) })); any = true
        }
        if any { text += " " + String(localized: "최근 업데이트 뒤에 생긴 일이면 이전 버전으로 되돌려 볼 수 있어요.") }
    }

    // MARK: 설정 프로필 (코드 하나로 나누기)
    func exportProfile() {
        run(["profile", "export"], quiet: true) { out, _ in
            guard let c = Runner.parse(out)["profile"] else { self.showNotice(String(localized: "설정 코드를 만들지 못했어요.")); return }
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(c, forType: .string)
            self.showNotice(String(localized: "지금 설정을 코드로 복사했어요. 디스코드 같은 곳에 붙여 넣어 나눠 주세요. 칩과 메모리, macOS 버전이 함께 들어가고 계정이나 경로는 들어가지 않아요."))
        }
    }
    func previewProfile(_ code: String, done: @escaping ([(String, String)]?, String?) -> Void) {
        run(["profile", "show", code], quiet: true) { out, ok in
            if !ok {
                let msg = out.split(separator: "\n").last(where: { $0.hasPrefix("오류: ") }).map { L10n.message(String($0.dropFirst(4))) }
                done(nil, msg ?? String(localized: "코드를 읽지 못했어요.")); return
            }
            let items = out.split(separator: "\n").compactMap { l -> (String, String)? in
                guard l.hasPrefix("profile_item=") else { return nil }
                let kv = l.dropFirst("profile_item=".count); guard let i = kv.firstIndex(of: "=") else { return nil }
                return (String(kv[..<i]), String(kv[kv.index(after: i)...]))
            }
            done(items, nil)
        }
    }
    func importProfile(_ code: String, done: @escaping (Bool) -> Void) {
        run(["profile", "import", code]) { out, ok in
            let p = Runner.parse(out)
            if ok { self.showNotice(String(localized: "설정 \(p["profile_applied"] ?? "0")개를 불러왔어요. 다음 게임시작부터 적용돼요. 게임 그래픽은 그 전에 백업해 뒀어요.")) }
            self.refresh(); done(ok)
        }
    }

    // MARK: 실시간 로그 (받기와 게임시작이 어디까지 갔는지)
    /// 시각을 붙여 로그에 한 줄 더해요
    func logLine(_ text: String) {
        log += "[" + Date().formatted(date: .omitted, time: .standard) + "] " + text + "\n"
    }
    /// 기록을 개인 정보를 가리고 복사해요. 가리지 못하면 복사하지 않고, 클립보드에 있던 것도 그대로 둬요.
    func copyLog(to board: NSPasteboard = .general, done: @escaping (Bool) -> Void) {
        let text = log.trimmingCharacters(in: .newlines), script = script
        Task {
            let masked = await Task.detached { LogCopy.masked(text, script: script) }.value
            guard let masked else { done(false); return }
            board.clearContents()
            done(board.setString(masked, forType: .string))
        }
    }
    /// 받기 카드의 제목
    var downloadTitle: String {
        switch dlState {
        case "installing": return String(localized: "게임 파일을 푸는 중")
        case "stalled", "paused": return String(localized: "받기가 멈췄어요")
        case "scheduled": return String(localized: "받기 예약됨")
        default: return dlTarget.isEmpty || game.isEmpty ? String(localized: "게임 받는 중") : String(localized: "새 버전 \(dlTarget) 받는 중")
        }
    }
    /// 받기 카드의 설명 (받은 크기, 속도, 남은 시간)
    var downloadDetail: String {
        let gb = dl["gb"] ?? "0"
        switch dlState {
        case "stalled", "paused": return String(localized: "\(gb)GB에서 멈춰 있어요. 이어 받기를 누르면 공식 실행기에서 계속 받아요.")
        case "scheduled":
            let h = (dl["dl_hours"] ?? "").split(separator: "-").first.map(String.init) ?? "?"
            return String(localized: "정해 둔 시간에만 받아요. \(h)시가 되면 이어서 받아요 · \(gb)GB 받음")
        case "installing" where dl["bytes"] == "0":   // 받은 조각은 다 없어졌고 마무리하는 중이에요
            return String(localized: "공식 실행기가 받은 파일을 풀고 있어요. 끝날 때까지 기다려 주세요.")
        case "installing": return String(localized: "받은 파일을 게임 폴더에 풀고 있어요 · \(gb)GB 남음")
        default:
            var parts = [dlFraction == nil ? String(localized: "\(gb)GB 받음")
                : String(localized: "약 \(String(FirstDownload.gigabytes))GB 중 \(gb)GB 받음")]
            if dlSpeed.isQuiet { parts.append(String(localized: "새로 들어오는 게 없어서 기다리는 중")) }
            if let speed = dlSpeed.bytesPerSecond {
                let mb = max(0.1, speed / 1_048_576), mbText = String(format: mb < 9.95 ? "%.1f" : "%.0f", mb)
                parts.append(String(localized: "초당 \(mbText)MB"))
                if dlFraction != nil, let left = FirstDownload.left(dlBytes, bytesPerSecond: speed) {
                    parts.append(String(localized: "약 \(Fmt.duration(left)) 남음"))
                }
            }
            return parts.joined(separator: " · ")
        }
    }
    private var dlLogged = (state: "", at: Date.distantPast)
    /// Download progress goes into the log as well: on every state change, and every 30 s while it downloads.
    private func logDownload() {
        let st = dlState
        guard ["downloading", "installing", "stalled", "paused", "done"].contains(st), !(st == "done" && dlLogged.state.isEmpty) else {
            dlLogged.state = st; return
        }
        // 상태가 바뀔 때마다, 받는 중에는 30초마다 한 줄
        guard st != dlLogged.state || (st == "downloading" && dlLogged.at.timeIntervalSinceNow < -30) else { return }
        logLine(st == "done" ? String(localized: "게임을 다 받았어요") : st == "downloading" ? downloadTitle + " · " + downloadDetail : downloadDetail)
        dlLogged = (st, Date())
    }

    /// Watching the game after Game Start: some Macs report the bar reaching 100 % with no game on screen. The first
    /// start can spend minutes building shaders (memory slowly grows), or the window can open on another Space. Every 5 s
    /// (pgrep and the window list run off the main thread) it notes where the game window is; every 15 s it logs that with
    /// the game's memory and CPU. Without a window on screen after 60 s it explains what may be going on, once. It ends
    /// 60 s after the window is on screen, when the game quits, or after 10 minutes.
    @Published var gameWatch = false
    private var gameWatchTimer: Timer?
    private var gameWatchGen = 0   // 끝난 감시의 늦은 결과는 버려요
    private var gameWatchBusy = false
    private var gameWatchStart = Date(), gameWatchLine = Date(), gameWatchSeen: Date?, gameWatchHinted = false
    private let gameWatchQueue = DispatchQueue(label: "silver.gamewatch")
    private func startGameWatch() {
        stopGameWatch()
        gameWatch = true
        gameWatchStart = Date(); gameWatchLine = Date(); gameWatchSeen = nil; gameWatchHinted = false
        let gen = gameWatchGen, usage = GameUsage()
        gameWatchTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            MainActor.assumeIsolated {
                let r = Runner.shared
                guard !r.gameWatchBusy else { return }
                r.gameWatchBusy = true
                r.gameWatchQueue.async {
                    let pids = Screenshot.gamePIDs()
                    let place = Screenshot.gameWindowPlace(pids)
                    let use = usage.sample(pids)   // 5초마다 재서 CPU는 지난 5초 몫이에요
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            Runner.shared.gameWatchBusy = false
                            Runner.shared.gameWatchTick(gen: gen, running: !pids.isEmpty, place: place, use: use)
                        }
                    }
                }
            }
        }
    }
    private func gameWatchTick(gen: Int, running: Bool, place: (onScreen: Bool, elsewhere: Bool), use: (memory: Int64, cpu: Int)) {
        guard gen == gameWatchGen else { return }
        let secs = Int(-gameWatchStart.timeIntervalSinceNow)
        guard running else {
            logLine(String(localized: "게임이 꺼졌어요 (\(String(secs))초)")); stopGameWatch(); return
        }
        if place.onScreen && gameWatchSeen == nil {
            gameWatchSeen = Date()
            logLine(String(localized: "게임 창이 화면에 떴어요 (\(String(secs))초)"))
        }
        if gameWatchLine.timeIntervalSinceNow < -14 {   // 첫 줄은 15초 뒤 (그때까지 CPU를 재 둬요)
            gameWatchLine = Date()
            let mem = Fmt.memory(use.memory), cpu = String(use.cpu) + "%"
            logLine(place.onScreen
                ? String(localized: "게임 창이 화면에 있어요 · 메모리 \(mem) · CPU \(cpu)")
                : place.elsewhere
                ? String(localized: "게임 창이 다른 데스크톱이나 전체 화면에 있거나 Dock에 내려가 있어요 · 메모리 \(mem) · CPU \(cpu)")
                : String(localized: "게임은 켜져 있고 창을 준비하는 중이에요 · 메모리 \(mem) · CPU \(cpu)"))
        }
        if secs >= 60 && !place.onScreen && !gameWatchHinted {
            gameWatchHinted = true
            logLine(place.elsewhere
                ? String(localized: "Mission Control(F3)이나 Dock의 게임 아이콘으로 게임 창을 찾을 수 있어요.")
                : String(localized: "처음 켤 때는 그래픽 셰이더를 만드느라 몇 분 걸릴 수 있어요. 메모리나 CPU가 움직이고 있으면 조금 더 기다려 주세요."))
        }
        if secs >= 600 || (gameWatchSeen.map { $0.timeIntervalSinceNow < -60 } ?? false) { stopGameWatch() }
    }
    func stopGameWatch() {
        gameWatchTimer?.invalidate(); gameWatchTimer = nil
        gameWatchGen += 1; gameWatchBusy = false; gameWatch = false
    }

    // MARK: 공식 실행기 검증 진행 (게임시작 중)
    /// While Game Start waits for the game, the official launcher may first verify the game files ("검증 중" on its own
    /// button, which we can't read: its window is hidden and draws its own text). Every 2 s it samples how much the
    /// official launcher has read from disk; reading faster than 50 MB/s with no game yet counts as verifying, and the
    /// amount read since Game Start against the game folder size (silverctl game_kb) gives a rough percentage.
    @Published var verifyPercent: Int?   // 검증 중이면 어림한 %, 아니면 nil
    private var verifyTotal: UInt64 = 0
    private var verifyTimer: Timer?
    private var verifyGen = 0
    private func startVerifyWatch() {
        stopVerifyWatch()
        let gen = verifyGen, queue = gameWatchQueue   // 첫 표본은 기준만 잡아요 (verifySample)
        verifyTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            queue.async {
                let read = LauncherIO.bytesRead()
                DispatchQueue.main.async { MainActor.assumeIsolated { Runner.shared.verifySample(gen: gen, read: read) } }
            }
        }
    }
    private var verifyBase: UInt64?, verifyLast: UInt64 = 0
    private func verifySample(gen: Int, read: UInt64) {
        guard gen == verifyGen else { return }
        guard let base = verifyBase else { verifyBase = read; verifyLast = read; return }
        let rate = read >= verifyLast ? (read - verifyLast) / 2 : 0   // 바이트/초
        verifyLast = read
        if gameRunning { stopVerifyWatch(); return }
        if rate > 50_000_000 {
            let pct = verifyTotal > 0 ? min(99, Int((read - min(read, base)) * 100 / verifyTotal)) : 0
            if verifyPercent == nil { logLine(String(localized: "공식 실행기가 게임 파일을 검증하는 중이에요")) }
            verifyPercent = pct
        } else if verifyPercent != nil && rate < 5_000_000 {
            verifyPercent = nil
            logLine(String(localized: "공식 실행기가 검증을 마쳤어요. 게임 시작을 누르는 중이에요"))
        }
    }
    private func stopVerifyWatch() {
        verifyTimer?.invalidate(); verifyTimer = nil
        verifyGen += 1; verifyBase = nil; verifyPercent = nil
    }

    // MARK: 게임시작 자동 재시도
    static let playRetryKey = "autoPlayRetry"
    static let playRetryDelays = [5, 10, 20]   // 1, 2, 3번째 다시 시도 전에 기다리는 초
    /// 다음 다시 시도까지 남은 초와 몇 번째인지 (기다리는 중일 때만)
    @Published var playRetry: (left: Int, attempt: Int)?
    private var playRetryTimer: Timer?

    /// When Game Start fails because the official launcher's window or the game didn't come up (busy servers, a slow
    /// first start), it tries again by itself after 5, 10 and 20 s. It doesn't retry when the launcher is downloading
    /// an update, when the user opened the launcher window, or when the setting is off. It only presses Game Start
    /// again: a queue inside the game is the game's.
    private func playAttempt(_ n: Int) {
        warmBlocked = false
        verifyTotal = 0
        startVerifyWatch()
        run(["play"]) { out, ok in
            self.stopVerifyWatch()
            let res = Runner.parse(out)["play_result"] ?? ""
            if ok && (res == "ok" || res == "nogamewin") { self.startGameWatch() }
            if res == "download" {
                self.showNotice(String(localized: "업데이트를 받는 중이에요. 다 받으면 게임시작을 다시 눌러 주세요."))
                return
            }
            guard !ok, ["gameexit", "nowindow", "nogame", "none"].contains(res), n < Self.playRetryDelays.count,
                  UserDefaults.standard.object(forKey: Self.playRetryKey) as? Bool ?? true,
                  !self.gameRunning, !self.launcherShown else { return }
            self.playRetry = (Self.playRetryDelays[n], n + 1)
            let countdown = {
                guard self.playRetry != nil else { return }   // 그사이 ‘그만’
                self.playRetryTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                    MainActor.assumeIsolated { Runner.shared.playRetryTick() }
                }
            }
            // 실행기 창이 뜨지 않았으면 멈춘 실행기일 수 있어서, 다 끈 뒤에 세기 시작해요 (그동안 미리 켜기도 쉬어요)
            if res == "nowindow" { self.run(["launcher-quit"], quiet: true) { _, _ in countdown() } } else { countdown() }
        }
    }
    private func playRetryTick() {
        guard let p = playRetry else { cancelPlayRetry(); return }
        // 그동안 게임이 켜졌거나, 다른 일을 시작했거나, 실행기 창을 열었으면 그만둬요
        if gameRunning || busy || launcherShown || downloading { cancelPlayRetry(); return }
        if p.left > 1 { playRetry = (p.left - 1, p.attempt); return }
        retryPlayNow()
    }
    func retryPlayNow() {
        guard let p = playRetry else { return }
        cancelPlayRetry()
        playAttempt(p.attempt)
    }
    func cancelPlayRetry() {
        playRetryTimer?.invalidate(); playRetryTimer = nil
        playRetry = nil
    }

    /// The game on the player's Discord profile. Warming up shaders runs the game too, but nobody plays then.
    func syncDiscord() {
        DiscordPresence.shared.update(playing: gameRunning && !shaderWarming, enabled: DiscordPresence.enabled) { Screenshot.gamePIDs().first }
    }
    private func gameStarted() {
        if !shaderWarming { bringGameForward(tries: 45) }
    }
    /// The hidden official launcher starts the game, so macOS may open the game window behind other windows, where
    /// the game stops drawing and looks black or frozen. While the launcher is the active app, it hands the focus
    /// to the game once the game window is on screen (checks every second, about 45 s), and only then moves its own
    /// window to the Dock (setting "afterGame"). Minimizing first could pass the focus to the next app, such as a
    /// browser, and the game would open behind it. It never takes the focus from another app the user switched to;
    /// then it only moves its window out of the way. A game window on another Space (full screen) is not "on screen",
    /// so after three tries it also takes a game window on any Space. A game process without a window can't take the
    /// focus (it isn't a regular app until it shows one), so it waits for the window.
    private func bringGameForward(tries: Int) {
        guard gameRunning else { return }
        guard tries > 0, NSApp.isActive else { moveWindowAsideForGame(); return }
        if let pid = Screenshot.gameWindowAndOwner(anySpace: tries <= 42)?.pid,
           let game = NSRunningApplication(processIdentifier: pid), game.activationPolicy == .regular {
            NSApp.yieldActivation(to: game)
            _ = game.activate(from: NSRunningApplication.current, options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                MainActor.assumeIsolated { Runner.shared.moveWindowAsideForGame() }
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated { Runner.shared.bringGameForward(tries: tries - 1) }
        }
    }
    private func moveWindowAsideForGame() {
        guard gameRunning, (UserDefaults.standard.string(forKey: "afterGame") ?? "restore") != "none",
              let w = window, w.isVisible, !w.isMiniaturized else { return }
        w.miniaturize(nil)
    }
    private func gameEnded() {
        if shaderWarming { return }   // 셰이더 미리 데우기가 닫은 게임이에요: 런처를 끄거나 창을 바꾸지 않아요
        switch UserDefaults.standard.string(forKey: "afterGame") ?? "restore" {
        case "quit": NSApp.terminate(nil)
        case "restore": showMainWindow()
        default: break
        }
    }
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

    // MARK: 문제 보고, 플레이 시간
    /// 멈추거나 튕긴 순간 런처가 떠 둔 보고서 (2시간 안의 것): "<때> <종류> <zip>"
    var recentIncident: (at: Date, kind: String, zip: String)? {
        let f = (status["incident"] ?? "").split(separator: " ", maxSplits: 2).map(String.init)
        guard f.count == 3, let t = Double(f[0]), Date().timeIntervalSince1970 - t < 7200,
              FileManager.default.fileExists(atPath: f[2]) else { return nil }
        return (Date(timeIntervalSince1970: t), f[1], f[2])
    }
    /// 문제 보고 창: 2시간 안에 멈춤·크래시 순간을 떠 둔 보고서가 있으면 그걸 써요 (그 뒤 로그가 바뀌거나 지워져도 그때 것이 남아요)
    func makeReport(fresh: Bool = false) {
        if !fresh, let inc = recentIncident {
            let txt = String(inc.zip.dropLast(4)) + ".txt"
            if let text = try? String(contentsOfFile: txt, encoding: .utf8) {
                report = ReportDraft(title: "Problem report (v\(appVersion))", text: text, path: txt, zip: inc.zip, incidentAt: inc.at)
                return
            }
        }
        run(["report", "--app", appPath], quiet: true) { out, _ in
            guard let path = Runner.parse(out)["report"],
                  let text = try? String(contentsOfFile: path, encoding: .utf8) else {
                self.showNotice(String(localized: "문제 보고서를 만들지 못했어요."))
                return
            }
            let zip = Runner.parse(out)["report_zip"].flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
            self.report = ReportDraft(title: "Problem report (v\(self.appVersion))", text: text, path: path, zip: zip)
        }
    }

    /// 보고서 zip을 베타 서버를 거쳐 디스코드 보고 채널에 올려요 (베타 앱, 누를 때만). done(보고서 번호 또는 nil, 오류)
    func uploadReport(_ zip: String, note: String, done: @escaping (String?, String?) -> Void) {
        run(["report-upload", zip, note], quiet: true) { out, ok in
            if ok, let r = Runner.parse(out)["report_upload"], r.hasPrefix("ok") {
                done(String(r.dropFirst(2)).trimmingCharacters(in: .whitespaces), nil); return
            }
            let msg = out.split(separator: "\n").last(where: { $0.hasPrefix("오류: ") }).map { L10n.message(String($0.dropFirst(4))) }
            done(nil, msg ?? String(localized: "보고서를 보내지 못했어요."))
        }
    }

    // MARK: 저장 공간
    // MARK: 게임 그래픽 프리셋, 설정 백업
    func applyPreset(_ p: String) {
        run(["preset", p]) { _, ok in
            self.loadBackups()
            if ok { self.showNotice(String(localized: "그래픽 설정을 바꿨어요. 다음에 게임을 켜면 적용돼요. 이전 설정은 백업해 뒀어요.")) }
        }
    }
    func loadBackups() {
        run(["config-backups"], quiet: true) { out, _ in
            self.configBackups = out.split(separator: "\n").compactMap { l in l.hasPrefix("backup=") ? String(l.dropFirst(7)) : nil }
        }
    }
    func backupConfig() { run(["config-backup"]) { _, _ in self.loadBackups() } }
    func restoreConfig(_ id: String) {
        run(["config-restore", id]) { _, ok in
            self.loadBackups()
            if ok { self.showNotice(String(localized: "게임 설정을 \(Runner.backupLabel(id)) 백업으로 되돌렸어요.")) }
        }
    }
    /// "20261212-095600-auto" → "12월 12일 09:56 · 자동" (이 앱의 언어로)
    static func backupLabel(_ id: String) -> String {
        let parts = id.split(separator: "-", maxSplits: 2).map(String.init)
        guard parts.count == 3 else { return id }
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; f.locale = Locale(identifier: "en_US_POSIX")
        let when = f.date(from: parts[0] + "-" + parts[1])?.formatted(.dateTime.month(.abbreviated).day().hour().minute()) ?? id
        let kind: String
        switch parts[2] {
        case "auto": kind = String(localized: "바꾸기 전 자동")
        case "battery": kind = String(localized: "배터리 전환 전")
        default: kind = String(localized: "직접")
        }
        return when + " · " + kind
    }

    func loadStorage() {
        run(["home-info"], quiet: true) { out, _ in self.homeInfo = Runner.parse(out) }
        loadCleanItems()
    }
    /// 한 번에 점검: Wine, 게임 파일, 남은 공간, 공식 실행기 상태를 읽기만 해요
    func diagnose() {
        diagnosing = true
        run(["diagnose"], quiet: true) { out, _ in
            self.diagnosis = out.split(separator: "\n").compactMap { DiagItem(line: String($0)) }
            self.diagnosing = false
        }
    }
    /// 정리 항목 크기만 다시 읽어요 (데이터 폴더 전체 크기는 무거워서 따로)
    func loadCleanItems() {
        run(["cleanup"], quiet: true) { out, _ in
            self.cleanItems = out.split(separator: "\n").compactMap { line in
                guard line.hasPrefix("cleanup=") else { return nil }
                let f = line.dropFirst(8).split(separator: "|").map(String.init)
                guard f.count == 2 else { return nil }
                return CleanItem(name: f[0], bytes: Int64(f[1]) ?? 0)
            }
        }
    }
    func cleanup(_ names: [String]) {
        guard !names.isEmpty else { return }
        run(["cleanup", "--apply", names.sorted().joined(separator: ",")]) { out, ok in
            if ok { self.showNotice(String(localized: "\(Fmt.bytes(Runner.parse(out)["freed"])) 비웠어요.")) }
            self.loadStorage()
            self.warmTried = .distantPast   // 그동안 꺼 둔 공식 실행기를 바로 다시 미리 켜요
        }
    }
    /// 고른 자리의 포맷, 남은 공간, SSD인지를 먼저 봐요 (읽기만 해요). 결과는 MoveSheet가 보여 줘요
    func checkMove(_ path: String) {
        run(["move-check", path], quiet: true) { out, _ in self.moveCheck = MoveCheck(path: path, v: Runner.parse(out)) }
    }
    func moveHome(_ target: String) {
        warmBlocked = true
        run(["move-home", target]) { _, ok in
            self.warmBlocked = false
            if ok {
                self.showNotice(target == "--internal" ? String(localized: "데이터 폴더를 이 맥으로 되돌렸어요.")
                    : String(localized: "데이터 폴더를 옮겼어요. 게임할 때는 이 디스크를 연결해 두고, 뺄 때는 게임과 런처를 끈 뒤에 추출해 주세요."))
            }
            self.loadStorage()
            self.warmTried = .distantPast   // 그동안 꺼 둔 공식 실행기를 바로 다시 미리 켜요
        }
    }
    /// 런처 데이터를 지우고 앱을 휴지통으로 옮긴 뒤 꺼요.
    func uninstall(keepGame: Bool) {
        run(["uninstall", keepGame ? "--keep-game" : "--all"]) { _, ok in
            guard ok else { return }
            if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
            NSWorkspace.shared.recycle([URL(fileURLWithPath: self.appPath)]) { _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { NSApp.terminate(nil) } }
            }
        }
    }

    /// 받기를 시작하는 명령(get-game, game-update)을 돌려요. silverctl이 남은 공간이 공식 PC 요구 사양보다 모자라다고 하면
    /// (space_short=남은|필요|요구 사양 GiB) 알리고, ‘그래도 받기’를 누르면 공간 검사 없이(--force) 다시 해요.
    private func runDownload(_ args: [String], then: @escaping (String, Bool) -> Void) {
        run(args) { out, ok in
            then(out, ok)
            let n = (Runner.parse(out)["space_short"] ?? "").split(separator: "|").map(String.init)
            guard n.count == 3 else { return }
            self.showNotice(String(localized: "저장 공간이 모자라요. 남은 공간은 \(Fmt.bytes(n[0]))인데 게임을 받으려면 \(Fmt.bytes(n[1]))가 필요해요 (공식 PC 요구 사양 \(n[2])GiB). 공간을 비우거나 설정 > 저장 공간에서 외장 디스크로 옮겨 주세요.") + self.heldSpaceText(snapshots: Int(Runner.parse(out)["space_snapshots"] ?? "") ?? 0),
                            actions: [(String(localized: "외장 SSD로 옮기기…"), { self.settingsTabRequest = SettingsPanel.storage }),
                                      (String(localized: "그래도 받기"), { self.runDownload(args + ["--force"], then: then) })])
        }
    }
    /// 공식 실행기를 창 없이 띄워 게임을 받거나 패치해요
    func gameUpdate() {
        runDownload(["game-update"]) { out, ok in
            self.firstDownloadNotice(out, ok)
            self.poll()
        }
    }
    /// 받기가 바로 시작되지 않았으면 silverctl이 실행기 창을 열어 뒀어요. 사용자가 거기서 마저 진행해요
    private func firstDownloadNotice(_ out: String, _ ok: Bool) {
        guard ok && out.contains("first_download=manual") else { return }
        showNotice(String(localized: "공식 실행기 창을 열었어요. 거기서 설치 위치를 확인하고 게임 다운로드를 마저 진행해 주세요."),
                   action: String(localized: "실행기 보기")) { self.launcherWindow(true) }
    }
    /// 다운로드 단추: 공식 실행기가 없으면 설치 파일(다운로드 폴더에 없으면 공식 사이트에서 받아요)로 설치하고, 이어서
    /// 공식 실행기가 뒤에서 게임을 받아요. 설치는 끝났는데 실행 파일을 못 찾았으면 직접 고르게 물어요 (askExe).
    func getGame() {
        runDownload(["get-game"]) { out, ok in
            self.refresh { if ok && out.contains("launcher_missing=1") && !self.hasGame { self.askExe = true } }
            self.firstDownloadNotice(out, ok)
            self.poll()
        }
    }
    /// 단추 한 번 설치: 게임 실행 도구 준비 → 공식 실행기 설치 → 게임 받기를 이어서 해요 (silverctl install-all).
    /// 끝난 단계는 건너뛰고, 결과는 getGame과 같이 다뤄요 (공간 부족 알림, 실행 파일을 못 찾으면 askExe, 첫 받기 안내).
    /// 게임이 이미 있으면 준비만 하고 끝나요. Apple 사용권에 동의했으면 D3DMetal까지 받아요.
    func installAll() {
        runDownload(["install-all"] + licenseArgs) { out, ok in
            self.refresh { if ok && out.contains("launcher_missing=1") && !self.hasGame { self.askExe = true } }
            self.firstDownloadNotice(out, ok)
            self.poll()
        }
    }
    func installRosetta(then: ((Bool) -> Void)? = nil) {
        run(["install-rosetta"]) { _, ok in then?(ok) }
    }

    /// 자동으로 고치기: 점검(diagnose)하고, 고칠 수 있는 건 알맞은 순서로 이어서 고친 뒤 다시 점검해서 결과를 알려요.
    /// 순서: Rosetta → (없으면) 게임 실행 도구 준비 또는 (오래됐으면) 새 실버 와인 → 런처 고치기(남은 프로그램 끄기, 설정과
    /// 그래픽 파일 다시 맞추기) → 멈춘 받기 이어 받기. 하나라도 실패하면 거기서 멈추고, 그 오류의 해결 단추가 남아요.
    /// 직접 해야 하는 것(디스크 연결, 인터넷, 공간, macOS 업데이트)은 마지막 알림에 적어요. 게임 파일은 건드리지 않아요.
    func autoFix() {
        guard !busy, !fixing else { return }
        if gameRunning { showNotice(String(localized: "게임을 끈 뒤에 다시 눌러 주세요.")); return }
        fixing = true
        warmBlocked = true   // 고치는 동안 공식 실행기를 미리 켜지 않아요 (Wine 바꾸기와 고치기를 막아요)
        diagnosing = true
        run(["diagnose"], quiet: true) { out, _ in
            let items = out.split(separator: "\n").compactMap { DiagItem(line: String($0)) }
            self.diagnosis = items; self.diagnosing = false
            func bad(_ id: String) -> DiagItem? { items.first { $0.id == id && $0.state != "ok" } }
            if bad("disk") != nil {
                self.fixing = false; self.warmBlocked = false
                self.showNotice(String(localized: "데이터 폴더가 있는 디스크가 연결되어 있지 않아요. 디스크를 연결한 뒤 다시 눌러 주세요."))
                return
            }
            var steps: [(@escaping (Bool) -> Void) -> Void] = []
            if bad("rosetta") != nil { steps.append { done in self.installRosetta(then: done) } }
            let needSetup = bad("runtime")?.state == "fail" || bad("prefix") != nil
            if needSetup {
                steps.append { done in self.run(["setup"] + self.licenseArgs) { _, ok in done(ok) } }
            } else {
                // 받는 중(멈췄거나 예약을 기다리는 중도)에는 silverctl이 고치기와 Wine 바꾸기를 막아요. 건너뛰고 이어 받기로 넘어가요.
                // 고치기가 공식 실행기를 꺼 두어서 그다음 새 실버 와인으로 바꾸기가 막히지 않아요
                if !self.downloading {
                    steps.append { done in self.run(["repair"]) { _, ok in done(ok) } }
                    if bad("runtime")?.state == "warn" && !self.runtimeCustom {
                        steps.append { done in self.updateRuntime(then: done) }
                    }
                }
            }
            if bad("download") != nil { steps.append { done in self.run(["download-resume"]) { _, ok in self.poll(); done(ok) } } }
            var manual: [String] = []
            if bad("network") != nil { manual.append(String(localized: "인터넷 연결을 확인해 주세요.")) }
            if bad("space")?.state == "fail" { manual.append(String(localized: "저장 공간을 비우거나 설정 > 저장 공간에서 외장 디스크로 옮겨 주세요.") + self.heldSpaceText()) }
            if bad("macos") != nil { manual.append(String(localized: "macOS를 최신으로 업데이트하면 더 잘 돌아요.")) }
            let noGame = bad("game") != nil && bad("launcher") != nil
            let finish = {
                self.diagnose()
                self.fixing = false; self.warmBlocked = false
                self.warmTried = .distantPast   // 고치느라 꺼 둔 공식 실행기를 바로 다시 미리 켜요
                var text = steps.isEmpty ? String(localized: "점검해 보니 고칠 게 없어요.") : String(localized: "다 고쳤어요. 하던 걸 다시 해 보세요.")
                if !manual.isEmpty { text += " " + String(localized: "직접 해 주세요:") + " " + manual.joined(separator: " ") }
                if noGame {
                    self.showNotice(text + " " + String(localized: "게임은 아직 설치되어 있지 않아요."),
                                    action: String(localized: "설치 시작")) { self.startInstall() }
                } else {
                    self.showNotice(text + " " + String(localized: "그래도 안 되면 ‘문제 보고…’로 알려 주세요."))
                }
            }
            self.autoFixStep(steps, 0, finish: finish)
        }
    }
    /// 자동으로 고치기의 단계를 차례로 돌려요. 하나가 실패하면 멈춰요 (그 오류 줄과 해결 단추가 남아요)
    private func autoFixStep(_ steps: [(@escaping (Bool) -> Void) -> Void], _ i: Int, finish: @escaping () -> Void) {
        guard i < steps.count else { return finish() }
        let step = steps[i]
        step { ok in
            if ok { self.autoFixStep(steps, i + 1, finish: finish) } else { self.fixing = false; self.warmBlocked = false }
        }
    }
    /// 게임을 처음 받는 데 더 필요한 공간과 게임이 놓일 볼륨의 남은 공간 (바이트, silverctl status). 게임이 깔려 있거나
    /// 공식 실행기가 떠 있으면 필요한 공간은 0이고, 남은 공간은 재지 않아요 (nil).
    var diskNeed: Int64 { Int64(status["disk_need"] ?? "") ?? 0 }
    var diskFree: Int64? { Int64(status["disk_free"] ?? "") }
    func launcherWindow(_ show: Bool) {
        warmBlocked = show
        run(["launcher-window", show ? "show" : "hide"], quiet: true) { _, _ in self.poll() }
    }
    func launcherQuit() { warmBlocked = true; run(["launcher-quit"], quiet: true) { _, _ in self.poll(); self.refresh() } }
    var driveC: String { (status["home"] ?? "") + "/prefix/drive_c" }

    // MARK: 파일 고르기와 동작
    func pick(folder: Bool, types: [UTType] = [], prompt: String, start: String? = nil) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = folder
        panel.canChooseFiles = !folder
        if !types.isEmpty { panel.allowedContentTypes = types }
        panel.message = prompt
        if let start, FileManager.default.fileExists(atPath: start) { panel.directoryURL = URL(fileURLWithPath: start) }
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
    static let exeType = UTType(filenameExtension: "exe") ?? .data

    /// 설치 파일을 돌리고, 끝나고도 실행 파일을 못 찾았으면 직접 고르게 물어요 (askExe).
    func install(_ path: String?) {
        var exe = path
        if exe == nil || exe!.isEmpty {
            exe = pick(folder: false, types: [Runner.exeType], prompt: String(localized: "받아 둔 실버 팰리스 설치 파일(.exe)"),
                       start: NSHomeDirectory() + "/Downloads")
        }
        guard let exe else { return }
        run(["install", exe]) { _, _ in self.refresh { if !self.hasGame { self.askExe = true } } }
    }
    func linkGame() {
        if let p = pick(folder: true, prompt: String(localized: "윈도우에서 받아 둔 실버 팰리스 폴더")) { importGame(p) }
    }
    func pickExe(_ kind: String) {
        let prompt = kind == "game" ? String(localized: "게임 실행 파일(.exe)") : String(localized: "공식 실행기(.exe)")
        if let p = pick(folder: false, types: [Runner.exeType], prompt: prompt, start: driveC) { run(["set-exe", kind, p]) }
    }
    /// Apple 개발자 사이트의 내려받기 목록에서 GPTK(Evaluation environment for Windows games)를 찾아 줘요
    static let gptkPage = URL(string: "https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games")!
    func importGPTK() {
        // 처음 가져올 때 받은 디스크 이미지를 이미 열어 두었으면 고를 것 없이 거기서 가져와요
        // (다시 가져올 때는 새로 받은 파일을 고를 수 있게 늘 물어요)
        if !gptkOK, let v = (try? FileManager.default.contentsOfDirectory(atPath: "/Volumes"))?
            .first(where: { $0.hasPrefix("Evaluation environment for Windows games") }) {
            run(["gptk-import", "/Volumes/" + v])
            return
        }
        if let p = pick(folder: false, types: [UTType(filenameExtension: "dmg") ?? .diskImage],
                        prompt: String(localized: "Evaluation environment for Windows games 디스크 이미지"), start: NSHomeDirectory() + "/Downloads") {
            run(["gptk-import", p])
        }
    }
    /// quiet면 바쁨 표시 없이 바꾸고, 실패하면 설정을 다시 읽어요. then은 끝난 뒤에 불러요
    func binding(_ k: String, quiet: Bool = false, then: (() -> Void)? = nil) -> Binding<String> {
        Binding(get: { self.settings[k] ?? "" },
                set: { v in
                    self.settings[k] = v
                    self.run(k == "engine" ? ["engine", v] : ["set", k, v], quiet: quiet) { _, ok in
                        if quiet && !ok { self.refresh() }
                        then?()
                    }
                })
    }
    /// 그래픽 멈춤 뒤에 권하는 설정 끄기 단추: 지금 켜져 있는 것만, 멈춤과 엮인 순서대로 (Metal 4, MetalFX, FSR→MetalFX)
    func gpuStallFixes() -> [(title: String, run: () -> Void)] {
        var a: [(title: String, run: () -> Void)] = []
        if settings["metal4"] == "1" {
            a.append((title: String(localized: "Metal 4 끄기"), run: { self.turnOff("metal4", String(localized: "Metal 4를 껐어요. 다음 게임시작부터 Metal 3 방식으로 그려요.")) }))
        }
        if settings["metalfx"] != "0" {
            a.append((title: String(localized: "MetalFX 끄기"), run: { self.turnOff("metalfx", String(localized: "MetalFX를 껐어요. 다음에 게임을 켜면 게임 설정에서 안티에일리어싱을 TSR이나 FSR로 골라 주세요.")) }))
        }
        if settings["raytracing"] == "1" {   // 12/20 16:35 멈춤: 레이 트레이싱 판에서 D3DMetal이 "Unknown geometry type"으로 멈췄어요
            a.append((title: String(localized: "레이 트레이싱 끄기"), run: { self.turnOff("raytracing", String(localized: "레이 트레이싱을 껐어요. 다음 게임시작부터 적용돼요.")) }))
        }
        if settings["fsr_metalfx"] == "1" {
            a.append((title: String(localized: "FSR→MetalFX 끄기"), run: { self.turnOff("fsr_metalfx", String(localized: "FSR→MetalFX를 껐어요. 다음 게임시작부터 적용돼요.")) }))
        }
        return a
    }
    /// 설정 하나를 끄고, 되면 알려요 (GPU 멈춤 알림의 단추)
    func turnOff(_ k: String, _ done: String) { change(k, to: "0", done) }
    private func change(_ k: String, to v: String, _ done: String) {
        settings[k] = v
        run(["set", k, v], quiet: true) { _, ok in
            if !ok { self.refresh(); return }
            self.showNotice(done)
        }
    }
    /// 마지막 판에서 맥 메모리가 거의 찼고 ‘그래픽 메모리 줄이기’가 꺼져 있으면 그걸 켜는 단추
    var memoryFix: (title: String, run: () -> Void)? {
        guard settings["vram_cap"] == "0", MemLow.parse(status["mem_low"]) != nil else { return nil }
        return (title: String(localized: "그래픽 메모리 줄이기 켜기"), run: {
            self.change("vram_cap", to: "1", String(localized: "그래픽 메모리 줄이기를 켰어요. 다음 게임시작부터 적용돼요. 설정 > 그래픽에서 다시 끌 수 있어요."))
        })
    }
    /// 노는 동안 맥 메모리가 거의 찼으면 한 번 알려요. 켤지는 사용자가 골라요. 그래픽 멈춤 띠나 알림이 이미 같은 단추를
    /// 보여 주는 판이면 따로 띄우지 않고, 다른 알림이 떠 있으면 그게 닫힌 뒤에 띄워요.
    private func noteMemLow(_ s: [String: String]) {
        let d = UserDefaults.standard, now = Date().timeIntervalSince1970
        guard let fix = memoryFix,
              let low = MemLow.due(s["mem_low"], cap: settings["vram_cap"], seen: d.double(forKey: "memLowSeen"),
                                   shown: d.double(forKey: "memLowShown"), muted: d.bool(forKey: "memLowMuted"), now: now) else { return }
        if gpuStalled || (Double((s["gpu_crash"] ?? "").split(separator: " ").first ?? "") ?? 0) >= low.at {
            d.set(low.at, forKey: "memLowSeen")
            return
        }
        guard notice == nil else { return }
        d.set(low.at, forKey: "memLowSeen"); d.set(now, forKey: "memLowShown")
        let text = String(localized: "게임하는 동안 맥 메모리가 거의 찼어요 (게임이 쓴 메모리 \(Fmt.memory(low.mb * 1_048_576))). 브라우저 같은 다른 앱을 닫으면 여유가 생겨요. ‘16GB 맥 그래픽 메모리 줄이기’를 켜면 게임이 메모리를 덜 쓸 수 있어요. 대신 그림이 조금 흐려질 수 있고, 다음 게임시작부터 적용돼요.")
        logLine(text)
        showNotice(text, actions: [fix, (title: String(localized: "다시 알리지 않기"), run: { d.set(true, forKey: "memLowMuted") })])
        if gameRunning, GameAlerts.enabled {   // 게임이 화면을 덮고 있어서 런처 창은 안 보여요
            GameAlerts.post("mem-low", title: String(localized: "맥 메모리가 거의 찼어요"),
                            body: String(localized: "다른 앱을 닫아 보세요. 런처를 열면 그래픽 메모리를 줄이는 설정을 켤 수 있어요."))
        }
    }
    // MARK: 계정 전환 (실험)
    struct Account { let id: String, name: String, saved: String }
    @Published var accounts: [Account] = []
    func loadAccounts() {
        run(["account", "list"], quiet: true) { out, _ in
            self.accounts = out.split(separator: "\n").compactMap { l in
                guard l.hasPrefix("account=") else { return nil }
                let f = l.dropFirst("account=".count).split(separator: "|", omittingEmptySubsequences: false).map(String.init)
                return f.count >= 3 ? Account(id: f[0], name: f[1], saved: f[2]) : nil
            }.sorted { $0.id > $1.id }
        }
    }
    func saveAccount(_ name: String) {
        run(["account", "save", name.trimmingCharacters(in: .whitespaces)]) { _, ok in
            self.loadAccounts(); if ok { self.showNotice(String(localized: "지금 로그인된 계정을 저장했어요.")) }
        }
    }
    func useAccount(_ id: String) {
        warmBlocked = true
        run(["account", "use", id]) { _, ok in
            self.warmBlocked = false
            self.loadAccounts(); if ok { self.showNotice(String(localized: "계정을 바꿨어요. 게임시작을 눌러 확인해 보세요.")) }
        }
    }
    func deleteAccount(_ id: String) { run(["account", "delete", id], quiet: true) { _, _ in self.loadAccounts() } }

    // MARK: 셰이더 캐시 (D3DMetal, DXMT가 번역해 둔 게임 셰이더, macOS 캐시 폴더)
    @Published var shaderBytes: Int64 = 0
    @Published var shaderBackupBytes: Int64 = 0   // 백업과 내보내기에 들어가는 몫 (arm64 DX12 저장분은 빼요: 크고, 드라이버가 바뀌면 못 써요)
    @Published var shaderBackup: String?   // 런처 안에 있는 가장 최근 백업 파일 이름
    private var shaderTag = ""               // 내보낼 파일 이름에 붙는 게임 버전과 칩 (v1.0.0.17_M5Pro)
    func loadShaderInfo() {
        run(["shader-cache", "info"], quiet: true) { out, _ in
            var total: Int64 = 0, base: Int64 = 0, backup: String?
            if let t = Runner.parse(out)["shader_tag"] { self.shaderTag = t }
            for l in out.split(separator: "\n") {
                if l.hasPrefix("shader_cache="), let n = l.split(separator: "|").last.flatMap({ Int64($0) }) { total += n; if !l.hasPrefix("shader_cache=kosmickrisp|") { base += n } }
                if l.hasPrefix("shader_backup=") { backup = l.dropFirst("shader_backup=".count).split(separator: "|").first.map(String.init) }
            }
            self.shaderBytes = total; self.shaderBackupBytes = base; self.shaderBackup = backup
        }
    }
    func shaderCache(_ args: [String], done: String) {
        run(["shader-cache"] + args) { _, ok in
            self.loadShaderInfo()
            if ok { self.showNotice(done) }
        }
    }
    func exportShaders() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "SilverPalace-shaders-\(shaderTag.isEmpty ? "mac" : shaderTag).tar.gz"
        panel.message = String(localized: "셰이더 캐시를 저장할 곳")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        shaderCache(["backup", "--to", url.path], done: String(localized: "셰이더 캐시를 내보냈어요."))
    }
    func importShaders() {
        guard let p = pick(folder: false, prompt: String(localized: "이 런처에서 내보낸 셰이더 캐시 파일 (.tar.gz)")) else { return }
        shaderCache(["import", p], done: String(localized: "셰이더 캐시를 가져왔어요. 다음 게임시작부터 쓰여요."))
    }
    func setProxy(_ v: String, revert: @escaping (String) -> Void) {
        let t = v.trimmingCharacters(in: .whitespaces)
        run(["set", "proxy", t], quiet: true) { out, ok in
            if ok { self.settings["proxy"] = t; revert(t); return }
            let msg = out.split(separator: "\n").last(where: { $0.hasPrefix("오류: ") }).map { L10n.message(String($0.dropFirst(4))) }
            self.showNotice(msg ?? String(localized: "환경 변수를 저장하지 못했어요."))
            revert(self.settings["proxy"] ?? "")
        }
    }
    /// 고급 탭의 환경 변수 칸: silverctl이 이름을 확인해요. 틀리면 알리고 칸을 저장된 값으로 되돌려요.
    func setEnvVars(_ v: String, revert: @escaping (String) -> Void) {
        let t = v.trimmingCharacters(in: .whitespaces)
        run(["set", "env_vars", t], quiet: true) { out, ok in
            if ok { self.settings["env_vars"] = t; revert(t); return }
            let msg = out.split(separator: "\n").last(where: { $0.hasPrefix("오류: ") }).map { L10n.message(String($0.dropFirst(4))) }
            self.showNotice(msg ?? String(localized: "환경 변수를 저장하지 못했어요."))
            revert(self.settings["env_vars"] ?? "")
        }
    }
    var hasAppleTranslator: Bool { !(status["crossarch"] ?? "").isEmpty }
    /// 사용권에 동의한 다음: 받아서 바로 켜요 (못 받으면 꺼진 채로 둬요)
    func getAppleTranslator() {
        run(["get-translator", "--accept"]) { _, ok in
            self.refresh()
            if ok { self.toggle("arm64_apple").wrappedValue = true }
        }
    }
    func toggle(_ k: String) -> Binding<Bool> {
        Binding(get: { self.settings[k] == "1" },
                set: { v in self.settings[k] = v ? "1" : "0"; self.run(["set", k, v ? "1" : "0"], quiet: true) })
    }
}

enum Power {
    /// The Mac runs on the power adapter (or has no battery)
    static var onAC: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return true }
        return (type as String) == kIOPSACPowerValue
    }
    @MainActor private static var source: CFRunLoopSource?
    /// macOS calls back whenever the power source info changes (also battery % steps); Runner.powerChanged keeps only
    /// real adapter <-> battery switches.
    @MainActor static func watch() {
        guard source == nil else { return }
        Runner.shared.powerChanged()   // 지금 상태를 기준으로 잡아요
        guard let src = IOPSNotificationCreateRunLoopSource({ _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { Runner.shared.powerChanged() } }
        }, nil)?.takeRetainedValue() else { return }
        source = src
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
    }
    /// The display's real refresh rate: external monitors can report a wrong maximumFramesPerSecond, the current mode
    /// knows better. ProMotion (variable) reports 0 there, then maximumFramesPerSecond is right.
    static func refreshRate(_ s: NSScreen) -> Int {
        if let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
           let mode = CGDisplayCopyDisplayMode(CGDirectDisplayID(n.uint32Value)), mode.refreshRate >= 24 {
            return Int(mode.refreshRate.rounded())
        }
        return s.maximumFramesPerSecond
    }
}

func short(_ p: String) -> String { p.isEmpty ? String(localized: "없음") : (p as NSString).lastPathComponent }

// MARK: - 실버 팰리스의 밤: 남보라 바탕, 은빛 글자, 오래된 금빛 선.
enum Ink {
    static let ground   = Color(red: 0.071, green: 0.063, blue: 0.11)
    static let panel    = Color(red: 0.102, green: 0.092, blue: 0.15)
    static let well     = Color(red: 0.047, green: 0.042, blue: 0.078)
    static let rule     = Color.white.opacity(0.075)
    static let silver   = Color(red: 0.86, green: 0.875, blue: 0.9)
    static let dim      = Color(red: 0.58, green: 0.61, blue: 0.67)
    static let faint    = Color(red: 0.42, green: 0.45, blue: 0.5)
    static let ready    = Color(red: 0.47, green: 0.84, blue: 0.62)
    static let waiting  = Color(red: 0.96, green: 0.73, blue: 0.38)
    static let danger   = Color(red: 0.95, green: 0.45, blue: 0.42)
    static let off      = Color(red: 0.27, green: 0.29, blue: 0.33)
}

/// 실버 팰리스 분위기의 장식: 금빛 선과 명조 제목
enum Palace {
    static let gold = Color(red: 0.87, green: 0.77, blue: 0.56)
}

/// 제목 글자: 흰 글씨에 옅은 그림자 (그림 위에서도 읽히게)
struct SilverTitle: ViewModifier {
    func body(content: Content) -> some View {
        content.foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: 3, y: 1)
    }
}
extension View { func silverTitle() -> some View { modifier(SilverTitle()) } }

/// 가운데 마름모가 있는 금빛 가는 선
struct Ornament: View {
    var body: some View {
        HStack(spacing: 7) {
            Rectangle().fill(LinearGradient(colors: [Palace.gold.opacity(0), Palace.gold.opacity(0.5)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
            Image(systemName: "diamond.fill").font(.system(size: 6)).foregroundStyle(Palace.gold.opacity(0.85))
            Rectangle().fill(LinearGradient(colors: [Palace.gold.opacity(0.5), Palace.gold.opacity(0)], startPoint: .leading, endPoint: .trailing))
                .frame(height: 1)
        }
        .accessibilityHidden(true)
    }
}

/// silverctl 오류 틀(번역 전 한국어 문장)의 한 조각으로 고르는 해결 방법
enum ErrorFix {
    case stop, showLauncher, log, moveDisk, graphics, retry, repair, setup
    init?(key k: String) {
        if k.hasPrefix("게임 실행 도구가 아직") { self = .setup }                       // l10n: ignore
        else if k.contains("kernel32") || k.hasPrefix("Windows 환경을 만들지") { self = .repair }   // l10n: ignore (이슈 #17)
        else if k.contains("끈 뒤에") { self = .stop }                                        // l10n: ignore
        else if k.contains("‘실행기 보기’") { self = .showLauncher }                      // l10n: ignore
        else if k.contains("‘기록’") { self = .log }                                     // l10n: ignore
        else if k.hasPrefix("공간이 모자라요") || k.hasPrefix("저장 공간이 가득") { self = .moveDisk }                        // l10n: ignore
        else if k.hasPrefix("GPTK") || k.hasPrefix("D3DMetal이 없어요") { self = .graphics } // l10n: ignore
        else if k.contains("인터넷") || k.contains("받지 못했어요") { self = .retry }         // l10n: ignore
        else { return nil }
    }
}

enum LampState { case ready, next, later, warn, bad
    var color: Color {
        switch self { case .ready: Ink.ready; case .next: Ink.waiting; case .later: Ink.off; case .warn: Ink.waiting; case .bad: Ink.danger }
    }
}

struct Lamp: View {
    let state: LampState
    var body: some View {
        ZStack {
            Circle().fill(Ink.well)
            Circle().fill(state.color.opacity(state == .later ? 0.35 : 1)).padding(3)
                .shadow(color: state == .later ? .clear : state.color.opacity(0.55), radius: 5, y: 1)
        }
        .overlay(Circle().strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
        .frame(width: 14, height: 14)
        .accessibilityHidden(true)
    }
}

/// 보조 단추: 테두리만 있는 은색 선.
struct Hairline: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(enabled ? Ink.silver : Ink.faint)
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(configuration.isPressed ? Color.white.opacity(0.12) : Color.black.opacity(enabled ? 0.25 : 0.1)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(enabled ? 0.18 : 0.06), lineWidth: 1))
            .contentShape(Rectangle())
    }
}

/// 게임 그림 대신 쓰는 바탕: 흑연 위에 은빛 번짐과 겹친 아치 선. 게임 로고나 키 아트는 쓰지 않아요.
struct Backdrop: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [Color(red: 0.12, green: 0.10, blue: 0.19), Ink.ground, Color(red: 0.04, green: 0.035, blue: 0.07)]),
                                           startPoint: .zero, endPoint: CGPoint(x: w * 0.4, y: h)))
            ctx.fill(Path(ellipseIn: CGRect(x: w * 0.42, y: -h * 0.35, width: w * 0.9, height: h * 1.1)),
                     with: .radialGradient(Gradient(colors: [Color(red: 0.62, green: 0.68, blue: 0.78).opacity(0.22), .clear]),
                                           center: CGPoint(x: w * 0.87, y: h * 0.2), startRadius: 0, endRadius: w * 0.5))
            ctx.fill(Path(ellipseIn: CGRect(x: -w * 0.2, y: h * 0.4, width: w * 0.7, height: h)),
                     with: .radialGradient(Gradient(colors: [Color(red: 0.45, green: 0.52, blue: 0.66).opacity(0.12), .clear]),
                                           center: CGPoint(x: w * 0.1, y: h * 0.95), startRadius: 0, endRadius: w * 0.4))
            // 오른쪽에 겹겹이 선 아치
            let base = h * 0.98, cx = w * 0.76
            for i in 0..<9 {
                let r = h * (0.22 + Double(i) * 0.075)
                var p = Path()
                p.move(to: CGPoint(x: cx - r * 0.62, y: base))
                p.addLine(to: CGPoint(x: cx - r * 0.62, y: base - r * 0.9))
                p.addArc(center: CGPoint(x: cx, y: base - r * 0.9), radius: r * 0.62, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.addLine(to: CGPoint(x: cx + r * 0.62, y: base))
                ctx.stroke(p, with: .color(Ink.silver.opacity(0.11 - Double(i) * 0.009)), lineWidth: i == 0 ? 1.4 : 1)
            }
            // 가로 띠 몇 줄
            for i in 0..<5 {
                let y = h * (0.62 + Double(i) * 0.035)
                var p = Path(); p.move(to: CGPoint(x: w * 0.48, y: y)); p.addLine(to: CGPoint(x: w, y: y))
                ctx.stroke(p, with: .color(Color.white.opacity(0.025)), lineWidth: 1)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - 공식 실행기 그림 (배경, 배너, 공지)

/// 공식 실행기(SilverPalaceLauncherGlobal)가 받아 두는 화면 묶음(template/manifest.json)을 읽어요. 평문 JSON이고,
/// 그림마다 CDN 주소, 실행기가 받아 둔 로컬 파일, md5가 적혀 있어요. 그림은 실행기가 받아 둔 것을 먼저 쓰고,
/// 없으면 CDN에서 받아 md5를 확인해요. 모두 ~/Library/Application Support/Silver Palace Launcher/cache/art/official에만 둬요
/// (저장소·릴리스에는 넣지 않아요). 아주르 런처가 넥슨 플러그 그림을 쓰던 방식과 같아요.
@MainActor
final class OfficialArt: ObservableObject {
    @Published var background: NSImage?
    @Published var lang = "en_US"

    var home: URL {
        AppChannel.home
    }
    var cache: URL { home.appendingPathComponent("cache/art/official") }

    /// The official manifest's language key for the launcher's current language (see Language.swift).
    static func preferredLang() -> String { AppLanguage.current.officialCode }

    /// 공식 실행기의 template 폴더 (Wine 사용자 이름은 crossover예요. 0.4.2의 arm64 Wine은 맥 계정 이름을 써서 다른 폴더가 남아 있을 수 있어요)
    func templateDir() -> URL? {
        let users = home.appendingPathComponent("prefix/drive_c/users")
        let fm = FileManager.default
        for u in ["crossover"] + ((try? fm.contentsOfDirectory(atPath: users.path)) ?? []) {
            let t = users.appendingPathComponent(u).appendingPathComponent("AppData/Roaming/SilverPalaceLauncherGlobal/template")
            if fm.fileExists(atPath: t.appendingPathComponent("manifest.json").path) { return t }
        }
        return nil
    }

    func load() async {
        lang = Self.preferredLang()
        let fm = FileManager.default
        try? fm.createDirectory(at: cache, withIntermediateDirectories: true)
        let saved = cache.appendingPathComponent("manifest.json")
        let tdir = templateDir()
        // 실행기가 더 새 묶음을 받아 두었으면 복사해 둬요 (실행기를 지워도 런처 그림은 남아요)
        if let t = tdir {
            let src = t.appendingPathComponent("manifest.json")
            let a = (try? fm.attributesOfItem(atPath: src.path)[.modificationDate] as? Date) ?? .distantPast
            let b = (try? fm.attributesOfItem(atPath: saved.path)[.modificationDate] as? Date) ?? .distantPast
            if a > b { try? fm.removeItem(at: saved); try? fm.copyItem(at: src, to: saved) }
        }
        guard let data = try? Data(contentsOf: saved),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let modules = root["modules"] as? [String: Any] else { return }
        let now = Date().timeIntervalSince1970 * 1000

        // 지금 기간에 해당하는 항목의 이 언어 값 (없으면 영어)
        func current(_ key: String) -> [[String: Any]] {
            ((modules[key] as? [[String: Any]]) ?? []).compactMap { e in
                if let st = e["startTime"] as? Double, st > now { return nil }
                if let et = e["endTime"] as? Double, et < now { return nil }
                let langs = e["langs"] as? [String: Any] ?? [:]
                return (langs[lang] ?? langs["en_US"]) as? [String: Any]
            }
        }

        if let bg = current("mainThumbnail").first, let img = await image(bg, tdir) { background = img }
    }

    /// 그림 한 장: 캐시 → 실행기가 받아 둔 파일 → CDN 순서. md5가 맞는 것만 써요.
    private func image(_ e: [String: Any], _ tdir: URL?) async -> NSImage? {
        guard let md5 = (e["md5"] as? String)?.lowercased(), md5.count == 32 else { return nil }
        let ext = ((e["local"] as? String ?? e["cdn"] as? String ?? "") as NSString).pathExtension.lowercased()
        let file = cache.appendingPathComponent(md5 + "." + (ext.isEmpty ? "img" : ext))
        if let d = try? Data(contentsOf: file), Self.md5(d) == md5 { return NSImage(data: d) }
        var data: Data?
        if let t = tdir, let local = e["local"] as? String, let d = try? Data(contentsOf: t.appendingPathComponent(local)),
           Self.md5(d) == md5 { data = d }
        if data == nil, let s = e["cdn"] as? String,
           let u = URL(string: s) ?? s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).flatMap(URL.init(string:)),
           let (d, r) = try? await URLSession.shared.data(from: u), (r as? HTTPURLResponse)?.statusCode == 200,
           Self.md5(d) == md5 { data = d }
        guard let d = data else { return nil }
        try? d.write(to: file, options: .atomic)
        return NSImage(data: d)
    }
    static func md5(_ d: Data) -> String { Insecure.MD5.hash(data: d).map { String(format: "%02x", $0) }.joined() }
}

// MARK: - 공식 사이트 첫 화면 영상

/// 공식 사이트(silverpalace.elementagames.com) 첫 화면 영상. 앱이 처음 켤 때 공식 사이트에서 받아
/// ~/Library/Application Support/Silver Palace Launcher/cache/art/site 에만 둬요 (저장소·릴리스에는 없어요).
/// 일주일에 한 번 사이트 영상이 바뀌었는지(Last-Modified) 보고, 바뀌었으면 새로 받아요.
@MainActor
final class SiteArt: ObservableObject {
    static let videoURL = URL(string: "https://silverpalace.elementagames.com/media/home_kv.mp4")!
    @Published var video: URL?
    @Published var generation = 0      // 파일을 바꿨을 때 플레이어를 새로 만들게 해요

    var dir: URL {
        AppChannel.home.appendingPathComponent("cache/art/site")
    }

    func load() async {
        let fm = FileManager.default
        let v = dir.appendingPathComponent("hero.mp4"), stamp = dir.appendingPathComponent("hero.stamp")
        let had = fm.fileExists(atPath: v.path)
        if had { video = v }
        let d = UserDefaults.standard, now = Date().timeIntervalSince1970
        if had && now - d.double(forKey: "siteVideoChecked") < 7 * 86400 { return }
        var req = URLRequest(url: Self.videoURL, timeoutInterval: 120)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        if had, let old = try? String(contentsOf: stamp, encoding: .utf8), !old.isEmpty {
            req.setValue(old, forHTTPHeaderField: "If-Modified-Since")
        }
        guard let (tmp, resp) = try? await URLSession.shared.download(for: req),
              let http = resp as? HTTPURLResponse else { return }
        d.set(now, forKey: "siteVideoChecked")
        guard http.statusCode == 200, (http.mimeType ?? "").hasPrefix("video/") else { return }   // 304면 그대로
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        video = nil
        try? fm.removeItem(at: v)
        guard (try? fm.moveItem(at: tmp, to: v)) != nil else { return }
        try? (http.value(forHTTPHeaderField: "Last-Modified") ?? "").write(to: stamp, atomically: true, encoding: .utf8)
        generation += 1
        video = v
    }
}

/// 소리 없이 반복 재생해요. 게임 중이거나 창이 가려져 있으면 멈춰서 CPU·GPU를 쓰지 않아요.
struct LoopingVideo: NSViewRepresentable {
    let url: URL
    let playing: Bool

    final class PlayerView: NSView {
        let player = AVQueuePlayer()
        var looper: AVPlayerLooper?
        var url: URL?
        var wantPlay = false
        private var obs: NSObjectProtocol?

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            let l = AVPlayerLayer(player: player)
            l.videoGravity = .resizeAspectFill
            layer = l
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
        }
        required init?(coder: NSCoder) { fatalError() }

        func load(_ u: URL) {
            guard u != url else { return }
            url = u
            player.removeAllItems()
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: u))
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let o = obs { NotificationCenter.default.removeObserver(o); obs = nil }
            guard let w = window else { player.pause(); return }
            obs = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                                         object: w, queue: .main) { [weak self] _ in self?.apply() }
            apply()
        }
        func apply() {
            let visible = window?.occlusionState.contains(.visible) ?? false
            if wantPlay && visible { player.play() } else { player.pause() }
        }
        deinit { if let o = obs { NotificationCenter.default.removeObserver(o) } }
    }

    func makeNSView(context: Context) -> PlayerView { PlayerView(frame: .zero) }
    func updateNSView(_ v: PlayerView, context: Context) {
        v.load(url)
        v.wantPlay = playing
        v.apply()
    }
    static func dismantleNSView(_ v: PlayerView, coordinator: ()) { v.player.pause() }
}

// MARK: - 첫 화면 (아주르 런처 배치: 위 영상 412, 아래 막대 150)

extension Color {
    static let key = Color(red: 0.165, green: 0.145, blue: 0.235)      // 아래 막대 색 (영상의 밤빛에 맞춘 남보라)
}

struct ContentView: View {
    @ObservedObject var r: Runner
    @StateObject var art = SiteArt()
    @State var showSettings = false
    @State var showLog = false
    @State var settingsTab = 0      // 설정 창을 열 때 처음 보여 줄 칸
    @State var serverOpened = Date() >= ServerOpen.date
    @AppStorage(ServerOpen.alertKey) var serverAlert = false
    @AppStorage("liveLog") var liveLog = true   // 받기·게임시작·준비 중에 메인 화면에 실시간 로그
    @AppStorage("countdownExact") var countdownExact = false   // 남은 시간을 시·분·초로 (글자를 눌러 바꿔요)
    @StateObject var official = OfficialArt()
    @StateObject var news = OfficialNews()
    @AppStorage("newsHidden") var newsHidden = false   // 오른쪽 공지 판을 닫아 뒀는지
    /// 배경으로 공식 사이트 영상을 틀지 (기본은 공식 실행기 그림)
    @AppStorage("backgroundVideo") var motionBackground = false
    @Environment(\.openWindow) private var openWindow
    @State var askBetaCode = false
    @State var betaCodeState = ""
    @State var showFindGame = false
    @State var startChecked = false   // 켤 때 한 번: 베타 코드, 앱 위치

    static let width: CGFloat = 960
    /// 창 전체(제목 막대 28pt + 내용)가 그림(960x540)보다 artTop만큼만 길게 맞춘 높이예요. 그림이 창 위아래 끝까지 닿아요.
    static let heroHeight: CGFloat = artTop + 540 - 28 - 150
    /// 그림을 창 맨 위에서 이만큼 내려 그려요: 그림 왼쪽 위의 로고가 창 버튼(빨강·노랑·초록) 아래로 비켜나요.
    /// 그 틈은 그림 윗부분을 거울처럼 비춰 채워서 띠가 보이지 않아요.
    static let artTop: CGFloat = 8
    static let barHeight: CGFloat = 124   // 아래 막대 (빈 줄 없이 낮게; 그만큼 그림 아래쪽 빈 부분이 잘려요)

    enum Primary { case loading, missing, busy, setup, install, download, downloading, resume, play, running }
    var primary: Primary {
        if !r.loaded { return .loading }
        if r.homeMissing { return .missing }
        if r.busy || r.fixing { return .busy }
        if !r.wineReady { return .setup }
        if !r.hasGame { return .install }
        if r.gameRunning { return .running }
        if r.dlResumable || r.dlScheduled { return .resume }
        if r.downloading { return .downloading }
        if r.game.isEmpty { return .download }
        return .play
    }

    var body: some View {
        VStack(spacing: 0) {
            hero
            bottomBar
        }
        // 첫 화면 단추의 파란 초점 테두리는 AppKit이 맨 위에 그려서 설정 창 위로 비쳐요. 첫 화면에서는 그리지 않고,
        // 설정 창이 떠 있는 동안에는 뒤 단추가 초점이나 클릭을 받지 않게 해요.
        .focusEffectDisabled()
        .disabled(showSettings)
        .frame(width: Self.width, height: Self.heroHeight + Self.barHeight)
        .background { heroArt.ignoresSafeArea() }   // 그림은 제목 막대 자리까지 창 전체에 깔고 아래 막대는 그 위에 얹어요
        .background(Color.black.ignoresSafeArea())
        .overlay { settingsOverlay }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .background(WindowAccessor { w in
            guard let w else { return }
            r.window = w
            if r.keepWindowClosed { r.keepWindowClosed = false; w.close() }
        })
        .onAppear {
            r.openMainWindow = { openWindow(id: "main") }; r.start()
            if !r.startHidden || r.userOpenedWindow { r.windowOpened() }   // 업데이트 뒤 창 없이 다시 열렸으면 창은 WindowAccessor가 닫아요
            // 화면 확인용 (SILVER_PREVIEW=update|settings): 업데이트 창이나 설정 패널을 바로 띄워요
            switch ProcessInfo.processInfo.environment["SILVER_PREVIEW"] {
            case "update": r.newVersion = r.newVersion ?? "9.9.9"; r.showUpdate = true
            case "settings": showSettings = true
            case "error":   // 오류 띠와 해결 단추 확인용
                r.lastErrorKey = "게임과 공식 실행기를 끈 뒤에 Wine을 바꿔 주세요."
                r.lastError = L10n.lookup(r.lastErrorKey!)
            default: break
            }
        }
        .onDisappear { r.windowClosed() }
        .task { await official.load() }
        .task {   // 공식 소식: 창을 여는 동안 30분마다 새로
            while !Task.isCancelled {
                await news.load()
                r.noteNews(news.items)   // 새 점검·업데이트 공지면 맥 알림
                try? await Task.sleep(for: .seconds(1800))
            }
        }
        .task { await ServerOpen.reschedule() }
        .task(id: motionBackground) { if motionBackground { await art.load() } }
        .alert("알림", isPresented: Binding(get: { r.notice != nil }, set: { if !$0 { r.notice = nil; r.noticeActions = [] } })) {
            if r.noticeActions.isEmpty {
                Button("확인") { r.notice = nil }
            } else {
                ForEach(r.noticeActions.indices, id: \.self) { i in
                    let a = r.noticeActions[i]
                    Button(a.title) { r.notice = nil; r.noticeActions = []; a.run() }
                }
                Button("닫기", role: .cancel) { r.notice = nil; r.noticeActions = [] }
            }
        } message: { Text(r.notice ?? "") }
        .onChange(of: r.settingsTabRequest) { _, t in
            guard let t else { return }
            r.settingsTabRequest = nil
            openSettings(tab: t)
        }
        .sheet(isPresented: $askBetaCode) { BetaCodeSheet(r: r, isPresented: $askBetaCode, state: betaCodeState) }
        // 데이터 폴더가 준비된 뒤(첫 상태 읽기가 끝난 뒤)에만 물어봐요: 베타 앱은 그때 정식 앱 폴더 복제를 마쳐요
        .onChange(of: r.loaded) { _, loaded in
            guard loaded, !startChecked else { return }
            startChecked = true
            r.offerFoundGame()
            if AppChannel.isBeta {
                BetaCode.check(r) { v in
                    if v == "missing" || v == "bad" { betaCodeState = v; askBetaCode = true }
                    else if AppChannel.translocated { r.showNotice(String(localized: "이 앱이 응용 프로그램 폴더 밖에서 열려 있어요. 앱을 끄고 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요. 이대로면 런처 업데이트가 안 돼요.")) }
                }
            } else if AppChannel.translocated {
                r.showNotice(String(localized: "이 앱이 응용 프로그램 폴더 밖에서 열려 있어요. 앱을 끄고 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요. 이대로면 런처 업데이트가 안 돼요."))
            }
        }
        .sheet(isPresented: $showLog) { LogSheet(r: r) }
        .sheet(isPresented: $showFindGame) { FindGameSheet(r: r) }
        .sheet(isPresented: $r.showCompare) { CompareSheet(r: r) }
        .sheet(isPresented: $r.showUpdate) { UpdateSheet(r: r, art: official.background) }
        .sheet(item: $r.report) { d in ReportSheet(r: r, draft: d) }
        .alert("설치된 실행 파일을 찾지 못했어요", isPresented: $r.askExe) {
            Button("게임 실행 파일 고르기…") { r.pickExe("game") }
            Button("나중에", role: .cancel) {}
        } message: {
            Text("받은 .exe가 설치 프로그램이 아니라 게임 자체라면 그 파일을, 설치가 끝났다면 C 드라이브 안의 게임 .exe를 골라 주세요.")
        }
    }

    // MARK: 위: 영상과 상태
    /// 배경 그림(공식 실행기 그림이나 영상)이 창 전체를 채우고, 아래 막대는 그 위에 얹혀요 (공식 실행기처럼).
    /// 창 전체에 까는 그림. 제목 막대 자리(창 버튼 줄)까지 포함한 실제 창 크기를 재서 채워요.
    /// 내용(위 그림 자리 + 아래 막대)은 제목 막대 아래에 놓이므로, 내용 높이로만 그리면 창 맨 아래에 검은 띠가 남아요.
    var heroArt: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                if motionBackground, let v = art.video {
                    LoopingVideo(url: v, playing: !r.gameRunning && !showSettings)
                        .id(art.generation)
                        .frame(width: w, height: h)
                        .clipped()
                } else if let bg = official.background {
                    // 공식 실행기 배경을 창 너비에 맞춰 창 위아래 끝까지 그려요 (제목 막대 자리도 그림이에요, 띠 없음).
                    let ih = bg.size.width > 0 ? w * bg.size.height / bg.size.width : h
                    ZStack(alignment: .top) {
                        Image(nsImage: bg).resizable()
                            .frame(width: w, height: ih)
                            .scaleEffect(x: 1, y: -1)
                            .offset(y: Self.artTop - ih)   // 맨 위 artTop만큼은 그림 윗부분을 비춘 것
                        Image(nsImage: bg).resizable()
                            .frame(width: w, height: ih)
                            .offset(y: Self.artTop)
                    }
                    .frame(width: w, height: h, alignment: .top)
                    .clipped()
                } else {
                    Backdrop().frame(width: w, height: h)
                }
                // 위는 창 버튼과 글자가 잘 보이게, 아래 막대 자리는 글자가 잘 읽히게 어둡게 (그림은 비쳐 보여요)
                LinearGradient(colors: [.black.opacity(0.3), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.08))
                LinearGradient(stops: [.init(color: .clear, location: 0.62),
                                       .init(color: Color.key.opacity(0.3), location: 0.82),
                                       .init(color: Color.key.opacity(0.5), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(width: w, height: h)
        }
    }

    var stateText: String {
        if r.gameRunning { return String(localized: "게임 실행 중") }
        if r.launcherPaused { return String(localized: "게임시작 준비됨") }
        if r.launcherRunning { return r.launcherShown ? String(localized: "공식 실행기 열림") : String(localized: "공식 실행기 (뒤에서)") }
        if r.running { return String(localized: "Wine 실행 중") }
        return r.wineReady ? String(localized: "대기 중") : String(localized: "준비 전")
    }

    var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                // 공식 그림에는 로고가 있어서 글자 제목은 영상·기본 바탕일 때만 써요
                if official.background == nil || motionBackground {
                    Text(verbatim: "SILVER PALACE LAUNCHER")
                        .font(.system(size: 12, weight: .heavy)).tracking(1.6)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                if newsHidden {
                    Button("공지") { newsHidden = false }
                        .buttonStyle(.plain).focusable(false)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.black.opacity(0.45), in: Capsule())
                        .help("공식 공지와 패치 노트를 다시 열어요")
                }
                Text("비공식").font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.white.opacity(0.14), in: Capsule())
                HStack(spacing: 6) {
                    Circle().fill(r.hung || r.gpuStalled ? Ink.waiting : r.gameRunning ? Color.green : (r.launcherRunning ? Color.blue : (r.running ? Color.green : Color.gray)))
                        .frame(width: 7, height: 7)
                    Text(verbatim: stateText).font(.system(size: 12, weight: .medium))
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.black.opacity(0.45), in: Capsule())
                if r.running {
                    Button("강제 종료") { r.stopWine() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.red.opacity(0.85), in: Capsule())
                        .help("게임, 공식 실행기, Wine을 모두 꺼요. 저장하지 않은 진행은 사라져요.")
                }
            }
            .padding(.leading, 84).padding(.trailing, 16).padding(.top, 8)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    heroBanners
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                // 오른쪽: 공식 공지와 패치 노트 (불러오기 전에도 자리를 지켜서 화면이 흔들리지 않아요)
                if !newsHidden {
                    NewsPanel(news: news)
                        .padding(.top, 10).padding(.trailing, 16)
                }
            }
        }
        .frame(width: Self.width, height: Self.heroHeight)
    }

    /// 그림 왼쪽 아래에 쌓이는 띠들: 멈춤, 서버 오픈, 실시간 로그, 다시 시도, 런처 업데이트, 오류
    @ViewBuilder var heroBanners: some View {
            if r.gpuStalled {
                banner {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Ink.waiting)
                            Text("게임 화면이 그래픽 멈춤(GPU 응답 없음)으로 멈췄어요. 소리는 나도 기다려서는 풀리지 않아요. 강제 종료한 뒤 다시 켜 주세요.")
                                .font(.system(size: 12, weight: .medium))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        // 권하는 설정이 많으면 단추가 여섯 개도 넘어요: 글자를 자르지 않고 다음 줄로 넘겨요
                        ButtonRows {
                            Button("강제 종료") { r.stopWine() }
                            // 또 멈추지 않게 권하는 설정 (다음 게임시작부터 적용)
                            ForEach(Array(r.gpuStallFixes().enumerated()), id: \.offset) { _, f in Button(f.title) { f.run() } }
                            if let f = r.memoryFix { Button(f.title) { f.run() } }
                            Button("문제 보고…") { r.makeReport() }
                        }
                    }
                }
            } else if r.hung {
                banner {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Ink.waiting)
                    Text(r.settings["auto_quit"] == "1"
                         ? "게임이 멈춘 것 같아요. 1분 안에 풀리지 않으면 자동으로 꺼요."
                         : "게임이 멈춘 것 같아요. 조금 기다려도 그대로면 강제 종료해 주세요.")
                        .font(.system(size: 12, weight: .medium))
                    Button("강제 종료") { r.stopWine() }
                    Button("문제 보고…") { r.makeReport() }
                }
            }
            if r.movingElsewhere {
                banner {
                    ProgressView().controlSize(.small)
                    Text("데이터 폴더를 옮기는 중이에요. 끝나면 게임을 켤 수 있어요.").font(.system(size: 12, weight: .medium))
                }
            }
            DXMTBanner(r: r) { openSettings(tab: SettingsPanel.graphics) }
            if r.safeRunning {
                banner {
                    Image(systemName: "cross.case.fill")
                    Text("안전 모드로 켠 게임이에요. 이번 판만 Metal 4, 레이 트레이싱, MetalFX, FSR 프레임 생성 없이 돌아요.")
                        .font(.system(size: 12, weight: .medium))
                }
            }
            if let line = r.shaderPrepLine {
                banner {
                    if r.shaderPrep?.settled == true { Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.ready) }
                    else { ProgressView().controlSize(.small) }
                    Text(verbatim: line).font(.system(size: 12, weight: .medium)).monospacedDigit()
                    if r.shaderPrep?.settled != true {
                        Text(verbatim: r.shaderPrep?.long == true ? String(localized: "20분 넘게 걸릴 수 있어요. 고장이 아니니 타이틀 화면에 켜 두세요.")
                                                                  : String(localized: "처음엔 끊길 수 있어요. 고장이 아니에요."))
                            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            if r.recMode && !r.safeRunning {
                banner {
                    Image(systemName: "record.circle").foregroundStyle(Ink.danger)
                    Text(verbatim: String(localized: "녹화 모드") + (r.recSummary.isEmpty ? "" : " · " + r.recSummary))
                        .font(.system(size: 12, weight: .medium))
                    Button("녹화 모드 끄기") { r.toggle("rec_mode").wrappedValue = false }
                    Button("설정") { openSettings(tab: SettingsPanel.game) }.buttonStyle(.link).tint(.white.opacity(0.8))
                }
            }
            if !serverOpened {
                // 서버 오픈 카운트다운: 30초마다 (시·분·초로 볼 때는 1초마다) 다시 그려요
                TimelineView(.periodic(from: .now, by: countdownExact ? 1 : 30)) { ctx in
                    if ctx.date < ServerOpen.date {
                        banner {
                            Image(systemName: "hourglass")
                            Button { countdownExact.toggle() } label: {
                                Text("서버 오픈까지 \(ServerOpen.left(from: ctx.date, exact: countdownExact))")
                                    .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                            }
                            .buttonStyle(.plain)
                            .help(countdownExact ? LocalizedStringKey("누르면 일과 시간으로 보여요") : LocalizedStringKey("누르면 시·분·초로 보여요"))
                            Text(verbatim: ServerOpen.localTime).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                            Button { toggleServerAlert() } label: {
                                Label(serverAlert ? LocalizedStringKey("알림 켜짐") : LocalizedStringKey("열리면 알림"),
                                      systemImage: serverAlert ? "bell.fill" : "bell")
                            }
                            .help(serverAlert ? LocalizedStringKey("누르면 알림을 꺼요") : LocalizedStringKey("서버가 열리는 시간에 macOS 알림을 보내요"))
                        }
                    } else {
                        Color.clear.frame(height: 0).onAppear { serverOpened = true }
                    }
                }
            }
            if liveLog && liveLogActive {
                LiveLogPanel(r: r, showAll: { showLog = true }, hide: { liveLog = false })
            }
            if let p = r.playRetry {
                banner {
                    Image(systemName: "arrow.clockwise.circle.fill")
                    Text("게임이 켜지지 않아서 \(String(p.left))초 뒤에 다시 시도해요 (\(String(p.attempt))/\(String(Runner.playRetryDelays.count)))")
                        .font(.system(size: 12, weight: .medium)).monospacedDigit()
                    Button("지금 다시") { r.retryPlayNow() }
                    Button("그만") { r.cancelPlayRetry() }.buttonStyle(.link).tint(.white.opacity(0.8))
                }
            }
            if let v = r.newVersion {
                banner {
                    Image(systemName: "arrow.down.circle.fill")
                    if r.preparedUpdate == v && r.autoUpdateOn && !r.autoUpdateStuck(v) {
                        Text("새 런처 v\(v)을 받아 뒀어요. 창을 닫아 두거나 런처를 끄면 저절로 바뀌어요.").font(.system(size: 12, weight: .medium))
                    } else {
                        Text("새 런처 v\(v)이 있어요 (지금 v\(r.appVersion))").font(.system(size: 12, weight: .medium))
                    }
                    Button("업데이트") { r.startUpdate() }.disabled(r.maintenanceBlocked || r.gameRunning)
                    Button("변경 사항 보기") { r.showUpdate = true }
                    Button("나중에") { r.dismissUpdate() }.buttonStyle(.link).tint(.white.opacity(0.8))
                }
            }
            if let e = r.lastError, !r.busy, r.playRetry == nil {
                // 무슨 일인지(오류 문장) + 할 일 하나(해결 단추) + 문제 보고
                HStack(spacing: 10) {
                    Label(e, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12)).lineLimit(2)
                    if let fix = errorFix {
                        Button(fix.title, action: fix.run).buttonStyle(.borderedProminent).tint(.white.opacity(0.25))
                    }
                    Button("문제 보고…") { r.makeReport() }.buttonStyle(.link).tint(.white.opacity(0.85))
                    Button { r.lastError = nil } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                        .buttonStyle(.plain).foregroundStyle(.white.opacity(0.7)).help("닫기")
                }
                .controlSize(.small)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 16).padding(.bottom, 8)
            }
    }

    func toggleServerAlert() {
        let want = !serverAlert
        Task { @MainActor in
            let on = await ServerOpen.setAlert(want)
            if want && !on {   // 켜려고 했는데 macOS가 막았어요
                r.showNotice(String(localized: "알림이 꺼져 있어요. 시스템 설정 > 알림에서 Silver Palace Launcher를 켜 주세요."),
                             action: String(localized: "시스템 설정 열기")) {
                    if let u = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                        NSWorkspace.shared.open(u)
                    }
                }
            }
        }
    }

    /// 오류 틀(번역 전 한국어 문장)에 맞는 해결 단추 하나
    var errorFix: (title: LocalizedStringKey, run: () -> Void)? {
        guard let fix = r.lastErrorKey.flatMap({ ErrorFix(key: $0) }) else {
            // 따로 고칠 길을 모르는 게임시작 오류는 고치기를 권해요
            // 따로 고칠 길을 모르는 오류는 점검하고 고칠 수 있는 걸 다 고치는 자동으로 고치기를 권해요
            if ["diagnose", "move-home", "snapshot"].contains(r.lastCommand ?? "") { return nil }
            return ("자동으로 고치기", { r.autoFix() })
        }
        switch fix {
        case .setup: return (r.hasGame ? "준비 시작" : "설치 시작", { r.startInstall() })
        case .stop: return ("종료", { r.stopWine() })
        case .showLauncher: return ("실행기 보기", { r.launcherWindow(true) })
        case .log: return ("기록", { showLog = true })
        case .moveDisk: return ("외장 SSD로 옮기기…", { openSettings(tab: SettingsPanel.storage) })
        case .graphics: return ("그래픽 설정 열기", { openSettings(tab: SettingsPanel.graphics) })
        case .retry:
            if r.lastCommand == nil { return nil }
            return ("다시 시도", { r.retryLast() })
        case .repair: return ("자동으로 고치기", { r.autoFix() })
        }
    }

    func banner<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 10) { content() }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Ink.well.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 16).padding(.bottom, 8)
    }

    // MARK: 아래 막대
    var bottomBar: some View {
        HStack(spacing: 20) {
            statusCard
            VStack(alignment: .leading, spacing: 3) {
                Text("실버 팰리스").font(.system(size: 28, weight: .bold)).silverTitle()
                Text(verbatim: subtitle)
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2).truncationMode(.middle).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                // 독일어·러시아어처럼 글자가 길면 한 줄에 다 안 들어가요: 남는 자리에서 줄을 바꿔서 막대가 창보다 넓어지지 않게 해요
                WrapRow(spacing: 12, lineSpacing: 2) { launcherLinks; otherLinks }
                    .buttonStyle(.link).font(.system(size: 12.5, weight: .medium)).tint(.white.opacity(0.92))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .shadow(color: .black.opacity(0.5), radius: 3, y: 1)   // 아래 그러데이션이 옅어져서 글자에 그림자를 받쳐요
            HStack(spacing: 8) {
                BigButton(title: primaryTitle, enabled: primaryEnabled, width: 208, fontSize: 21, action: primaryAction)
                Button { openSettings() } label: {
                    // 긴 말("Einstellungen" 등)은 한 줄 안에서 작아져요
                    Text("설정").font(.system(size: 16, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                        .frame(width: 84, height: 58)
                        .background(.white.opacity(showSettings ? 0.26 : 0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain).focusable(false)
                .foregroundStyle(.white.opacity(0.85))
                .keyboardShortcut(",", modifiers: .command)
                .help("설정 (⌘,)")
            }
        }
        .padding(.horizontal, 22)
        .frame(width: Self.width, height: Self.barHeight)
        // 막대에는 따로 바탕을 깔지 않아요: 배경 그림이 창 아래 끝까지 이어지고, heroArt의 어두운 그러데이션이 글자를 받쳐요
    }

    @ViewBuilder var launcherLinks: some View {
        if r.launcherRunning {
            Button(r.launcherShown ? "실행기 숨기기" : "실행기 보기") { r.launcherWindow(!r.launcherShown) }
                .help("확인이 필요할 때 공식 실행기 창을 잠깐 띄워요")
            Button("실행기 끄기") { r.launcherQuit() }
                .help(r.downloading ? "받는 중에 끄면 다음에 이어받아요" : "공식 실행기를 꺼요")
        } else {
            Button("게임 업데이트 확인") { r.gameUpdate() }
                .disabled(r.busy || r.launcher.isEmpty || r.gameRunning)
                .help("공식 실행기를 창 없이 띄워 패치가 있으면 받아요. 받을 게 없으면 5분 뒤에 저절로 꺼져요")
        }
    }
    @ViewBuilder var otherLinks: some View {
        Button("종료") { r.stopWine() }.disabled(r.busy || !r.running)
        // 무엇이 문제인지 몰라도 누르면 돼요: 점검하고 고칠 수 있는 걸 차례로 고친 뒤 결과를 알려요
        Button("문제 해결") { r.autoFix() }.disabled(r.busy || r.fixing || r.gameRunning)
            .help("점검하고, 고칠 수 있는 건 알아서 고쳐요. 게임 파일은 건드리지 않아요.")
        // 게임 폴더는 설정 > 게임으로 옮기고, 커뮤니티(디스코드)를 이 자리에 꺼내 놓아요
        if Community.discordURL != nil {
            Button("커뮤니티") { Community.openDiscord() }
                .help("런처와 게임 이야기, 문제 해결을 디스코드에서 같이 해요.")
        }
        Button("기록") { showLog = true }
    }

    /// 왼쪽 카드가 받기 진행을 보여 주나요
    var showsDownload: Bool { !r.busy && (r.downloading || r.dlResumable) && r.status["shader_warm_running"] != "1" }
    /// 왼쪽 카드: 평소에는 준비 상태 네 줄, 작업 중에는 단계와 진행 막대
    var statusCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showsDownload {
                HStack { Text(verbatim: r.downloadTitle).font(.system(size: 13, weight: .bold)).lineLimit(1); Spacer(); showLogLink }
                Group {
                    if let p = r.dlFraction { ProgressView(value: p) } else { ProgressView() }
                }
                .progressViewStyle(.linear).tint(.white)
                Text(verbatim: r.downloadDetail)
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                Spacer(minLength: 0)
            } else if r.busy || r.fixing {
                HStack {
                    // 단추 한 번 설치는 몇 번째 단계인지, 자동으로 고치기는 점검 중인지 앞에 붙여요
                    if let st = r.installStep {
                        Text(verbatim: String(localized: "설치 \(st)")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).fixedSize()
                    }
                    Text(verbatim: !r.busy ? String(localized: "점검하는 중…") : r.stage.isEmpty ? String(localized: "작업 중") : r.stage).font(.system(size: 13, weight: .bold)).lineLimit(1)
                    Spacer(); showLogLink
                }
                Group {
                    if let p = r.progress { ProgressView(value: p) } else { ProgressView() }
                }
                .progressViewStyle(.linear).tint(.white)
                Text(verbatim: r.verifyPercent.map { String(localized: "공식 실행기가 게임 파일을 검증하는 중 · 약 \(String($0))%") }
                     ?? (r.stageDetail.isEmpty ? String(localized: "자세한 진행은 ‘기록’에서 볼 수 있어요") : r.stageDetail))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                Spacer(minLength: 0)
            } else if r.game.isEmpty {
                firstRunSteps
            } else {
                playCard
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .frame(width: 330, height: 106, alignment: .topLeading)
        .background(Ink.panel.opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))   // 그림이 비쳐 보이게
    }

    /// 왼쪽 카드의 평소 모습 ‘내 플레이’: 오늘, 모두(판 수), 이번 주, 평균 FPS(최근 5판). 준비 상태는 오른쪽 위 한 줄로만:
    /// 모두 되면 ‘모두 준비됨’, 아니면 안 된 것 하나. 자세한 이름(Wine 판, D3DMetal 판, 게임 경로)은 마우스를 올리면 보여요.
    @ViewBuilder var playCard: some View {
        HStack {
            Text("내 플레이").font(.system(size: 14, weight: .bold))
            Spacer()
            showLogLink   // 게임을 켠 뒤 창을 지켜보는 동안에도 숨긴 로그를 다시 열 수 있게
            readiness
        }
        .padding(.bottom, 2)
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
            GridRow {
                stat("오늘", Fmt.duration(r.playedToday))
                stat("모두", Fmt.duration(r.playedTotal),
                     note: r.playedGames > 0 ? String(localized: "\(String(r.playedGames))판") : nil)
            }
            GridRow {
                stat("이번 주", Fmt.duration(r.playedWeek))
                fpsStat
            }
            // 전력과 온도: 평균 FPS와 같은 분(게임이 맨 앞, 타이틀 뒤)에 잰 값. 기록이 생긴 뒤에만 보여요
            if r.sensorGames > 0 {
                GridRow {
                    if let c = r.powerCPU, let g = r.powerGPU {
                        stat("평균 전력", String(format: "%.0f W", c + g), note: String(format: "CPU %.0f · GPU %.0f", c, g))
                            .help("최근 5판에서 게임이 맨 앞에 있던 때의 칩 전력 평균이에요 (CPU + GPU).")
                    } else if let g = r.powerGPU {   // CPU 전력을 못 읽는 맥 (M5 Pro는 CPU 값이 늘 0으로 와요)
                        stat("평균 전력", String(format: "%.0f W", g), note: "GPU")
                            .help("이 맥은 CPU 전력을 읽을 수 없어서 GPU 전력만 보여요.")
                    } else { stat("평균 전력", "—") }
                    if r.tempCPU != nil || r.tempGPU != nil {
                        stat("최고 온도", (r.tempCPU ?? r.tempGPU).map { "\($0)°C" } ?? "—",
                             note: r.tempCPU != nil ? r.tempGPU.map { "GPU \($0)°C" } : nil)
                            .help("최근 5판에서 판마다 가장 뜨거웠던 CPU 온도의 평균이에요. 옆은 GPU예요. 너무 뜨거우면 맥이 스스로 속도를 낮춰요.")
                    } else { stat("최고 온도", "—") }
                }
            }
        }
    }
    var readinessState: (lamp: LampState, text: String, help: String) {
            !r.wineReady ? (.next, String(localized: "실행 환경 준비 전"), r.status["runtime"] ?? "")
            : !r.gptkOK ? (.warn, String(localized: "그래픽: 기본 모드"), "DXMT (DX11)")
            : (.ready, String(localized: "모두 준비됨"), "Wine \(r.status["runtime"] ?? "") · D3DMetal \(r.status["d3dmetal"] ?? "")\n\(r.game)")
    }
    var readiness: some View {
        let st = readinessState
        return HStack(spacing: 5) {
            Circle().fill(st.lamp.color).frame(width: 7, height: 7)
            Text(verbatim: st.text).font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.dim).lineLimit(1)
        }
        .help(st.help)
    }
    func stat(_ label: LocalizedStringKey, _ value: String, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                Text(label)
                if let note { Text(verbatim: "· " + note).foregroundStyle(Ink.faint) }
            }
            .font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1)
            Text(verbatim: value).font(.system(size: 16, weight: .semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(width: 147, alignment: .leading)
    }
    /// 평균 FPS: 게임이 맨 앞이던 분만, 창이 뜨고 몇 분 지난 뒤부터 잰 값 (silverctl fps_history_add)
    var fpsStat: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                Text("평균 FPS")
                if r.fpsGames > 0 { Text(verbatim: "· " + String(localized: "최근 \(String(r.fpsGames))판")).foregroundStyle(Ink.faint) }
            }
            .font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1)
            if let avg = r.fpsAvg {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: String(avg)).font(.system(size: 16, weight: .semibold)).monospacedDigit()
                    if let low = r.fpsLow {
                        Text("가장 낮을 때 \(String(low))").font(.system(size: 11)).foregroundStyle(Ink.dim)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: "—").font(.system(size: 16, weight: .semibold))
                    Text("한 판 하면 보여요")
                        .font(.system(size: 11)).foregroundStyle(Ink.faint)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .frame(width: 147, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { r.showCompare = true }
        .help("누르면 Wine 판마다 FPS와 메모리를 견줘 볼 수 있어요.")
        .help("게임 창이 맨 앞에 있던 때만 재요. 타이틀과 로그인 화면(창이 뜨고 처음 몇 분)은 빼요.")
    }
    /// 실시간 로그를 숨겨 두었으면 다시 켜는 작은 단추
    /// 받기, 준비, 게임시작, 게임 창 지켜보기 가운데 하나가 돌고 있어요 (실시간 로그를 보여 줄 때)
    var liveLogActive: Bool { r.busy || r.downloading || r.gameWatch }
    @ViewBuilder var showLogLink: some View {
        if !liveLog && liveLogActive {
            Button("로그 보기") { liveLog = true }.buttonStyle(.link).tint(.white.opacity(0.8)).font(.system(size: 11))
        }
    }
    /// 게임이 아직 없을 때: 준비 → 공식 실행기 설치 → 게임 받기 세 단계와 지금 할 차례
    @ViewBuilder var firstRunSteps: some View {
        let done = [r.wineReady, !r.launcher.isEmpty, false]
        let current = done.firstIndex(of: false) ?? 2
        let lowSpace = r.diskNeed > 0 && (r.diskFree.map { $0 < r.diskNeed } ?? false)
        let lamp = { (i: Int) -> LampState in done[i] ? .ready : (i == current ? (i == 2 && lowSpace ? .warn : .next) : .later) }
        HStack {
            Text("시작하기").font(.system(size: 14, weight: .bold))
            Spacer()
            if !r.downloading {
                Button("이미 받았어요…") { showFindGame = true }.buttonStyle(.plain).underline()
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).help("다른 앱이나 외장 디스크에 받아 둔 게임을 찾아 가져와요")
            }
            Text(verbatim: "\(current + 1)/3").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
        }
        .padding(.bottom, 1)
        step(lamp(0), "실행 도구", done[0] ? String(localized: "준비됨") : String(localized: "Windows 게임을 맥에서 켜는 도구 · 약 295MB"))
        step(lamp(1), "공식 실행기", done[1] ? String(localized: "설치됨") : String(localized: "설치 창이 뜨면 ‘설치’만 눌러 주세요"))
        if r.diskNeed > 0, let free = r.diskFree {
            step(lamp(2), "게임 받기", String(localized: "남은 \(Fmt.bytes(free)) · 필요 \(Fmt.bytes(r.diskNeed))"))
        } else {
            step(lamp(2), "게임 받기", String(localized: "공식 실행기가 뒤에서 받아요"))
        }
    }
    /// 단계 한 줄: 이름이 긴 언어도 이름은 다 보이고, 설명이 남은 자리에서 잘려요
    func step(_ s: LampState, _ t: LocalizedStringKey, _ d: String) -> some View {
        HStack(spacing: 8) {
            Circle().fill(s.color.opacity(s == .later ? 0.4 : 1)).frame(width: 7, height: 7)
            Text(t).font(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize()
                .foregroundStyle(Color.white.opacity(s == .later ? 0.55 : 1))
            Text(verbatim: d).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).truncationMode(.tail).help(Text(verbatim: d))
        }
    }
    var subtitle: String {
        switch primary {
        case .loading: return String(localized: "확인하는 중…")
        case .missing: return String(localized: "데이터 폴더가 있는 디스크를 연결해 주세요: \(r.homeDisk)")
        case .busy: return r.stage.isEmpty ? String(localized: "작업 중이에요") : r.stage
        case .setup: return r.hasGame
            ? String(localized: "처음 한 번 게임 실행 도구를 준비해요 (약 295MB)")
            : String(localized: "한 번 누르면 끝까지 설치해요: 실행 도구 → 공식 실행기 → 게임")
        case .install: return r.installer.isEmpty
            ? String(localized: "공식 사이트에서 설치 파일을 받아 공식 실행기를 설치하고, 이어서 게임(약 42GB)을 받아요")
            : String(localized: "받아 둔 실버 팰리스 설치 파일(.exe)") + ": " + short(r.installer)
        case .download: return String(localized: "공식 실행기가 창 없이 뒤에서 받아요 (약 42GB). 진행은 여기에 보여요.")
        // 얼마나 받았는지는 왼쪽 카드에 있어요. 같은 말을 되풀이하지 않고, 다음에 무엇을 하면 되는지 알려요
        case .downloading, .resume:
            if !showsDownload { return r.downloadDetail }
            if r.dlScheduled { return String(localized: "기다리지 않으려면 ‘지금 받기’를 누르세요.") }
            return r.dlResumable ? String(localized: "처음부터 다시 받지 않고, 받던 곳부터 이어서 받아요.")
                : String(localized: "공식 실행기가 뒤에서 하고 있어요. 다 되면 ‘게임시작’을 누를 수 있어요.")
        case .play where r.playedGames == 0: return String(localized: "처음 켜면 몇 분 동안 화면이 끊길 수 있어요. 고장이 아니에요.")
        case .play, .running:
            return r.game.isEmpty
                ? String(localized: "공식 실행기에서 게임을 받아요 · 런처 v\(r.appVersion)")
                : String(localized: "탐정 어드벤처 ARPG · 런처 v\(r.appVersion)")
        }
    }

    var primaryTitle: String {
        switch primary {
        case .loading: String(localized: "확인 중…")
        case .missing: String(localized: "디스크 없음")
        case .busy: r.verifyPercent.map { String(localized: "검증 중 \(String($0))%") }
            ?? r.progress.map { String(localized: "작업 중 \(Int($0 * 100))%") } ?? String(localized: "작업 중…")
        case .setup: r.hasGame ? String(localized: "준비 시작") : String(localized: "설치 시작")
        case .install: r.installer.isEmpty ? String(localized: "다운로드") : String(localized: "게임 설치")
        case .download: String(localized: "게임 받기")
        case .downloading: r.dlState == "installing" ? String(localized: "설치 중…")
            : r.dlFraction.map { String(localized: "받는 중 \(String(Int($0 * 100)))%") } ?? String(localized: "받는 중…")
        case .resume: r.dlScheduled ? String(localized: "지금 받기") : String(localized: "이어 받기")
        case .play: String(localized: "게임시작")
        case .running: String(localized: "게임 실행 중")
        }
    }
    var primaryEnabled: Bool { [.setup, .install, .download, .resume, .play].contains(primary) }
    func primaryAction() {
        switch primary {
        case .setup: r.startInstall()
        case .install: r.getGame()
        case .download: r.gameUpdate()
        case .resume: if r.dlScheduled { r.downloadNow() } else { r.resumeDownload() }
        case .play: r.play()
        default: break
        }
    }

    // MARK: 설정 패널 (오른쪽에서 밀려 나와요)
    @ViewBuilder var settingsOverlay: some View {
        // 공식 실행기의 게임 설정 창처럼 그림 위 가운데에 뜨는 창
        ZStack {
            if showSettings {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { closeSettings() }
                    .transition(.opacity)
                SettingsPanel(r: r, motionBackground: $motionBackground, close: closeSettings, tab: $settingsTab)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    func openSettings(tab: Int = 0) { settingsTab = tab; withAnimation(.easeOut(duration: 0.22)) { showSettings = true } }
    func closeSettings() { withAnimation(.easeIn(duration: 0.18)) { showSettings = false } }
}

/// 큰 시작 단추: 공식 사이트의 크림색 단추처럼 밝은 판에 짙은 글씨
struct BigButton: View {
    let title: String
    let enabled: Bool
    var width: CGFloat = 222
    var height: CGFloat = 58
    var fontSize: CGFloat = 19
    let action: () -> Void
    @State private var hover = false

    init(title: String, enabled: Bool, width: CGFloat = 222, height: CGFloat = 58, fontSize: CGFloat = 19, action: @escaping () -> Void) {
        self.title = title; self.enabled = enabled; self.width = width; self.height = height; self.fontSize = fontSize; self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: fontSize, weight: .bold))
                .frame(width: width, height: height)
                .foregroundStyle(.white.opacity(enabled ? 1 : 0.7))
                .background(
                    LinearGradient(colors: enabled
                                   ? [Color(red: 0.60, green: 0.58, blue: hover ? 1.0 : 0.96), Color(red: 0.42, green: 0.39, blue: hover ? 0.86 : 0.80)]
                                   : [Color.white.opacity(0.22), Color.white.opacity(0.14)],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(enabled ? 0.3 : 0), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .keyboardShortcut(.defaultAction)
        .disabled(!enabled)
        .onHover { hover = $0 }
    }
}

// MARK: - 기록 창

/// Main window, above the bottom bar: the last lines of the log while something runs (download, Game Start, setup), so
/// it is clear where it stops. Hidden with ×, back with ‘로그 보기’ on the left card; ‘전체 보기’ opens the whole log.
struct LiveLogPanel: View {
    @ObservedObject var r: Runner
    let showAll: () -> Void
    let hide: () -> Void
    var lines: [String] {
        r.log.suffix(4000).split(separator: "\n").suffix(6).map(String.init)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 12) {
                Label("실시간 로그", systemImage: "text.alignleft").font(.system(size: 11, weight: .semibold))
                Spacer()
                Button("전체 보기", action: showAll).buttonStyle(.link).tint(.white.opacity(0.85)).font(.system(size: 11))
                Button(action: hide) { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                    .buttonStyle(.plain).foregroundStyle(.white.opacity(0.7)).help("숨기기")
            }
            .padding(.bottom, 2)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                Text(verbatim: l).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1).truncationMode(.tail)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .frame(maxWidth: 600, alignment: .leading)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 16).padding(.bottom, 8)
    }
}

struct LogSheet: View {
    @ObservedObject var r: Runner
    @Environment(\.dismiss) var dismiss
    @State var copying = false
    @State var copied: Bool?   // 마지막 복사가 됐는지 (nil: 아직 안 눌렀어요)
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    Text(verbatim: r.log.isEmpty ? String(localized: "아직 한 일이 없어요.") : r.log.trimmingCharacters(in: .newlines))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(r.log.isEmpty ? Ink.faint : Ink.silver.opacity(0.9))
                        .lineSpacing(2).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    Color.clear.frame(height: 1).id("end")
                }
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Ink.well))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Ink.rule))
                .onAppear { proxy.scrollTo("end", anchor: .bottom) }
                .onChange(of: r.log) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }
            if let copied {
                Text(copied ? "복사했어요. 사용자 이름, 이메일, 로그인 키는 가렸어요." : "복사하지 못했어요. 다시 눌러 보세요.")
                    .font(.system(size: 11)).foregroundStyle(copied ? Color.green : Ink.waiting)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(width: 720, height: 460)
        .foregroundStyle(Ink.silver)
        .background(Ink.ground)
    }
    var header: some View {
        HStack {
            Text("기록").font(.system(size: 15, weight: .semibold))
            Spacer()
            Button("복사") {
                copying = true; copied = nil
                r.copyLog { copying = false; copied = $0 }
            }
            .disabled(r.log.isEmpty || copying)
            Button("로그 폴더") { r.run(["logs"], quiet: true) }
            Button("지우기") { r.log = ""; copied = nil }.disabled(r.log.isEmpty)
            Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
        }
    }
}

/// D3DMetal을 받기 전에 Apple 사용권을 보여 주고 동의를 받아요 (Apple 사용권 2A(iii): 돈을 받지 않는 배포만 허락돼요)
struct D3DMetalLicenseSheet: View {
    @ObservedObject var r: Runner
    let ver: String
    var readOnly = false   // 처음 설정 화면: 읽기만 하고, 동의는 그 화면의 단추로 해요
    var translator = false   // 같은 압축(판 4)에서 D3DMetal 대신 arm64 Wine에서 쓸 Apple 번역기를 가져와요
    @Environment(\.dismiss) var dismiss
    @State var text = ""
    @State var failed = false
    @State var agreed = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: (translator ? String(localized: "Apple 사용권 (Apple 번역기)") : String(localized: "Apple 사용권 (D3DMetal)")) + (ver == "4" ? " 4.0 beta" : " 3.0"))
                .font(.system(size: 15, weight: .semibold))
            Text(translator ? "Apple 번역기는 Apple의 Game Porting Toolkit에 든 파일이에요. 이 런처는 Apple 사용권에 따라 고치지 않은 파일을 돈을 받지 않고 나눠 줘요. 받기 전에 아래 사용권을 읽어 주세요."
                            : "D3DMetal은 Apple의 Game Porting Toolkit에 든 파일이에요. 이 런처는 Apple 사용권에 따라 고치지 않은 파일을 돈을 받지 않고 나눠 줘요. 받기 전에 아래 사용권을 읽어 주세요.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text(verbatim: text.isEmpty ? (failed ? String(localized: "Apple 사용권을 받지 못했어요.") : String(localized: "불러오는 중…")) : text)
                    .font(.system(size: 11)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Ink.well))
            if !readOnly { Toggle("Apple 사용권을 읽었고 동의해요", isOn: $agreed).disabled(text.isEmpty) }
            HStack {
                Spacer()
                Button(readOnly ? "닫기" : "취소") { dismiss() }.keyboardShortcut(.cancelAction)
                if !readOnly {
                    Button("동의하고 받기") { if translator { r.getAppleTranslator() } else { r.run(["get-d3dmetal", "--accept", ver]) }; dismiss() }
                        .keyboardShortcut(.defaultAction).disabled(!agreed || text.isEmpty || r.busy)
                }
            }
        }
        .padding(20)
        .frame(width: 640, height: 520)
        .foregroundStyle(Ink.silver)
        .background(Ink.ground)
        .onAppear {
            r.run(["d3dmetal-license", ver], quiet: true) { out, ok in
                if ok, !out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text = out } else { failed = true }
            }
        }
    }
}

// MARK: - 설정 패널 (일반 / 그래픽 / 게임 / 저장 공간, 문제가 있을 때: 문제 해결 / 고급 / 실험)

/// 섹션 아래 긴 설명: 평소에는 '자세히'만 보이고, 누르면 펼쳐져요
struct FoldNote: View {
    let lines: [LocalizedStringKey]
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } } label: {
                HStack(spacing: 3) {
                    Text(open ? "설명 접기" : "자세히")
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .semibold))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).focusable(false)
            if open {
                ForEach(lines.indices, id: \.self) { i in Text(lines[i]) }
            }
        }
        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsPanel: View {
    @ObservedObject var r: Runner
    @State var showFindGame = false
    @Binding var motionBackground: Bool
    let close: () -> Void
    @Binding var tab: Int          // 메인 창이 열 칸을 정해요 (오류·알림의 해결 단추)
    @State var envVars = ""
    @State var proxy = ""
    @State var askRollback = false
    @State var askWineRollback = false
    @State var showProfile = false
    @State var showLicenses = false
    @State var askClearShaders = false
    @State var showD3DMetalLicense = false
    @State var askRaytracing = false
    @State var showTranslatorLicense = false
    @State var accountName = ""
    @State var askAccounts = false
    @State var d3dVer = "4"

    /// 공식 실행기의 게임 설정 창 모양: 위에 톱니와 제목, 왼쪽에 항목 목록, 오른쪽에 둥근 카드들(그룹 폼)
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "gearshape.fill").font(.system(size: 14))
                Text("설정").font(.system(size: 15, weight: .bold))
                Spacer()
                if r.busy {
                    ProgressView().controlSize(.small)
                    Text(verbatim: r.stage.isEmpty ? String(localized: "작업 중") : r.stage)
                        .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Button { close() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .light)).frame(width: 26, height: 26) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction).help("닫기")
            }
            .padding(.leading, 18).padding(.trailing, 12).frame(height: 46)
            HStack(alignment: .top, spacing: 0) {
                // 위는 평소에 쓰는 칸, 아래는 문제가 있을 때만 여는 칸
                VStack(spacing: 4) {
                    sideItem(Self.general, "일반", "gearshape")
                    sideItem(Self.graphics, "그래픽", "sparkles")
                    sideItem(Self.game, "게임", "gamecontroller.fill")
                    sideItem(Self.storage, "저장 공간", "externaldrive")
                    Spacer(minLength: 0)
                    sideHeader("문제가 있을 때")
                    sideItem(Self.fix, "문제 해결", "wrench.and.screwdriver")
                    sideItem(Self.advanced, "고급", "slider.horizontal.3")
                    sideItem(Self.experimental, "실험", "testtube.2")
                }
                .frame(width: 164)
                .padding(.leading, 12).padding(.bottom, 12)
                Group {
                    switch tab {
                    case Self.graphics: graphicsTab.sheet(isPresented: $showD3DMetalLicense) { D3DMetalLicenseSheet(r: r, ver: d3dVer) }
                    case Self.game: gameTab
                    case Self.storage: storageTab
                    case Self.fix: fixTab
                    case Self.advanced: advancedTab
                    case Self.experimental: experimentalTab
                    default: generalTab
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 780, height: 440)
        // 첫 화면이 글자를 흰색으로 정해 두기 때문에, 설정 창에서는 시스템 글자색으로 되돌리고 어두운 모양으로 맞춰요.
        .foregroundStyle(Color(nsColor: .labelColor))
        .environment(\.colorScheme, .dark)
        .scrollContentBackground(.hidden)
        .background(Color(white: 0.115), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.08)))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.5), radius: 24, y: 8)
        .onAppear { envVars = r.settings["env_vars"] ?? ""; proxy = r.settings["proxy"] ?? "" }
        .onChange(of: r.settings["env_vars"]) { _, v in envVars = v ?? "" }   // 추천 설정이 지웠는데 칸에 남은 글을 다시 넣지 않게
    }

    // 칸 번호 (오류·알림의 해결 단추가 이 번호로 열어요)
    static let general = 0, graphics = 1, game = 2, advanced = 3, experimental = 4, storage = 5, fix = 6

    /// 왼쪽 목록의 작은 묶음 이름
    func sideHeader(_ t: LocalizedStringKey) -> some View {
        Text(t).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.4))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 2)
    }

    /// 왼쪽 항목: 고른 것은 밝은 회색 둥근 판
    func sideItem(_ id: Int, _ title: LocalizedStringKey, _ icon: String) -> some View {
        Button { tab = id } label: {
            HStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 12)).frame(width: 16)
                Text(title).font(.system(size: 13, weight: tab == id ? .medium : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(tab == id ? Color.white : Color.white.opacity(0.55))
            .padding(.horizontal, 10).frame(height: 34)
            .background(tab == id ? Color.white.opacity(0.11) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
    }

    // 일반
    @AppStorage(DiscordPresence.enabledKey) var discordPresence = true
    @AppStorage("afterGame") var afterGame = "restore"
    @AppStorage("autoPlay") var autoPlay = false
    @AppStorage("menuBarIcon") var menuBarIcon = true
    @AppStorage("hotkeys") var hotkeys = true
    @AppStorage("autoUpdateCheck") var autoUpdateCheck = true
    @AppStorage("autoUpdateInstall") var autoUpdateInstall = true   // Runner.autoInstallKey
    @AppStorage("autoPlayRetry") var autoPlayRetry = true   // Runner.playRetryKey
    @AppStorage("autoPatchCheck") var autoPatchCheck = true   // Runner.patchCheckKey
    @AppStorage("gameLanguageFollows") var gameLanguageFollows = true   // AppLanguage.followGameKey
    @AppStorage("gameAlerts") var gameAlerts = true   // GameAlerts.enabledKey
    @AppStorage("screenshotAlerts") var screenshotAlerts = true   // GameAlerts.screenshotKey
    @AppStorage("menuBarStats") var menuBarStats = true   // Runner.menuBarStatsKey
    @AppStorage("screenshotFolder") var screenshotFolder = ""   // Screenshot.folderKey
    @State var showMacCheck = false
    /// '새 버전 자동 확인'과 '알아서 설치'를 스위치 하나로: 켜면 둘 다 켜고, 끄면 둘 다 꺼요 (확인만 켠 예전 값은 켜진 것으로 보여요)
    var autoUpdate: Binding<Bool> {
        Binding(get: { autoUpdateCheck }, set: { autoUpdateCheck = $0; autoUpdateInstall = $0 })
    }

    var generalTab: some View {
        Form {
            if AppChannel.isBeta { BetaCodeSection(r: r) }
            Section {
                LanguageSettingRow()
                Toggle("게임 언어도 같이 바꾸기", isOn: $gameLanguageFollows)
                    .onChange(of: gameLanguageFollows) { _, _ in r.syncGameLang() }
            } header: {
                Text("언어")
            } footer: {
                FoldNote(lines: ["바꾸면 런처를 다시 열어요.", "게임 안 글자 언어를 런처 언어에 맞춰요. 게임이 꺼져 있을 때 바뀌고, 음성은 그대로예요."])
            }
            Section {
                Picker("게임이 끝나면", selection: $afterGame) {
                    Text("런처 다시 띄우기").tag("restore")
                    Text("런처 끄기").tag("quit")
                    Text("그대로 두기").tag("none")
                }
                Toggle("런처를 열면 바로 게임시작", isOn: $autoPlay)
                Toggle("디스코드에 ‘플레이 중’ 표시", isOn: $discordPresence)
                    .onChange(of: discordPresence) { _, _ in r.syncDiscord() }
                    .help("디스코드 앱이 켜져 있으면 게임하는 동안 프로필에 실버 팰리스를 하고 있다고 보여 줘요")
            } header: {
                Text("게임할 때")
            } footer: {
                FoldNote(lines: ["게임이 켜지면 런처 창은 Dock으로 내려가요 (‘그대로 두기’를 고르면 그대로 있어요)."])
            }
            Section {
                Toggle("메뉴 막대에 아이콘 보이기", isOn: $menuBarIcon)
                Toggle("게임 중 메뉴 막대에 FPS·온도·메모리 보이기", isOn: $menuBarStats)
                    .disabled(!menuBarIcon)
                Toggle("배경을 공식 사이트 영상으로", isOn: $motionBackground)
            } header: {
                Text("런처 창")
            } footer: {
                FoldNote(lines: ["아이콘이 있으면 창을 닫아도 런처가 메뉴 막대에 남아요.",
                                 "게임 중에는 아이콘 옆에 지금 FPS, 가장 뜨거운 CPU·GPU 온도, 게임이 쓰는 메모리를 10초마다 보여 줘요. FPS는 게임이 맨 앞에 있을 때 재요.",
                                 "끄면 공식 실행기와 같은 배경 그림을 써요. 영상은 켤 때 공식 사이트에서 받아 이 맥에만 저장하고, 게임 중에는 멈춰요."])
            }
            Section {
                Toggle("게임 업데이트·점검이 끝나면 알림", isOn: $gameAlerts)
                    .onChange(of: gameAlerts) { _, on in if on { GameAlerts.askPermission() } }
                Toggle("스크린샷을 찍으면 알림", isOn: $screenshotAlerts)
                    .onChange(of: screenshotAlerts) { _, on in if on { GameAlerts.askPermission() } }
            } header: {
                Text("맥 알림")
            } footer: {
                FoldNote(lines: ["공식 실행기가 게임 업데이트를 다 받으면 알려요. 공식 사이트에 새 점검·업데이트 공지가 올라오면 한 번 알리고, 12시간 동안 15분마다 패치를 확인해서 점검이 끝나고 업데이트까지 받으면 다시 알려요.",
                                 "배터리로 바뀌어 게임 그래픽을 바꿨을 때도 알려요. 처음 한 번 macOS가 알림 권한을 물어봐요."])
            }
            Section {
                Toggle("단축키 쓰기", isOn: $hotkeys)
                    .onChange(of: hotkeys) { _, _ in HotKeys.shared.apply() }
                LabeledContent("게임 스크린샷") { Text(verbatim: "⌘⇧9").foregroundStyle(.secondary) }
                LabeledContent("스크린샷 폴더 열기") { Text(verbatim: "⌘⇧0").foregroundStyle(.secondary) }
                LabeledContent("게임 강제 종료") { Text(verbatim: "⌃⌥⌘G").foregroundStyle(.secondary) }
                LabeledContent("녹화 모드에서 커서 보이기·숨기기") { Text(verbatim: "⌃⌥⌘H").foregroundStyle(.secondary) }
                LabeledContent("저장 폴더") {
                    HStack {
                        Text(verbatim: (Screenshot.folder.path as NSString).abbreviatingWithTildeInPath)
                            .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            .id(screenshotFolder)   // 폴더를 바꾸면 다시 그려요
                        Button("바꾸기…") { Screenshot.chooseFolder(); screenshotFolder = UserDefaults.standard.string(forKey: Screenshot.folderKey) ?? "" }
                        if !screenshotFolder.isEmpty { Button("기본으로") { Screenshot.resetFolder(); screenshotFolder = "" } }
                    }
                }
                Button("스크린샷 폴더 열기") { Screenshot.openFolder() }
            } header: {
                Text("단축키")
            } footer: {
                FoldNote(lines: ["스크린샷은 게임 창만 찍어 사진 > Silver Palace 폴더에 저장해요. 처음 한 번 화면 녹화 권한을 물어봐요.",
                                 "저장 폴더를 바꾸면 다음 스크린샷부터 그 폴더에 저장해요. 찍으면 알림이 뜨고, 누르면 Finder에서 그 파일을 보여 줘요."])
            }
            Section {
                LabeledContent("지금 버전") { Text(verbatim: "v\(r.appVersion)").foregroundStyle(.secondary) }
                Toggle("런처 자동 업데이트", isOn: autoUpdate)
                HStack {
                    Button("지금 확인") { r.checkUpdate(force: true) }.disabled(r.busy)
                    if let v = r.newVersion {
                        Button("v\(v) 으로 업데이트") { r.showUpdate = true }.disabled(r.maintenanceBlocked)
                    }
                }
            } header: {
                Text("런처 업데이트")
            } footer: {
                FoldNote(lines: ["GitHub 릴리스에서 새 런처를 받아 체크섬과 서명을 확인한 뒤 바꾸고 다시 열어요. 바꾸기 전 버전은 하나 남겨 둬서 문제가 생기면 되돌릴 수 있어요. 게임 업데이트는 공식 실행기가 해요.",
                                 "30분마다 확인해서 미리 받아 두고, 창을 닫아 두거나 런처를 끄면 저절로 바꿔요. 작은 업데이트는 알리지 않아요. 바뀐 점은 GitHub 릴리스 페이지에 있어요."])
            }
            Section {
                HStack {
                    Button("내 설정 코드 복사") { r.exportProfile() }.disabled(r.busy)
                    Button("코드 불러오기…") { showProfile = true }.disabled(r.busy || r.gameRunning)
                }
            } header: {
                Text("설정 공유")
            } footer: {
                FoldNote(lines: ["맥에서 잘 되는 그래픽 설정(엔진, DirectX, MetalFX, Metal 4, 게임 그래픽 품질과 프레임 제한)을 코드 한 줄로 나눠요. 칩, 메모리, macOS 버전이 함께 들어가고 계정, 경로, 환경 변수는 들어가지 않아요.",
                                 "불러오기 전에 무엇이 바뀌는지 보여 줘요. 계정 정지 위험이 있는 실험 설정과 Wine 종류는 코드로 바뀌지 않아요."])
            }
            .sheet(isPresented: $showProfile) { ProfileSheet(r: r) }
            Section("정보") {
                Button("오픈 소스 라이선스…") { showLicenses = true }
            }
            .sheet(isPresented: $showLicenses) { LicensesSheet(wine: (r.status["home"] ?? "") + "/wine/share/licenses") }
        }
        .formStyle(.grouped)
        .onAppear { r.checkRollback() }
    }

    // 그래픽
    func presetButton(_ title: LocalizedStringKey, _ p: String) -> some View {
        Button { r.applyPreset(p) } label: { Text(title).frame(maxWidth: .infinity) }
            .controlSize(.large)
            .disabled(r.busy || r.gameRunning || r.game.isEmpty)
            .help(r.gameRunning ? "게임을 끈 뒤에 바꿀 수 있어요" : "")
    }
    var isD3DMetal: Bool { (r.settings["engine"] ?? "d3dmetal") == "d3dmetal" }
    /// D3DMetal 판 고르기: 다른 판을 고르면 사용권을 보여 준 뒤 받아서 바꿔 끼워요
    var d3dmetalVersion: Binding<String> {
        Binding(get: { String(r.d3dmetalMajor) },
                set: { v in if v != String(r.d3dmetalMajor) { d3dVer = v; showD3DMetalLicense = true } })
    }
    var graphicsTab: some View {
        Form {
            Section {
                LabeledContent("엔진") {
                    Picker("엔진", selection: r.binding("engine")) {
                        Text(verbatim: "D3DMetal").tag("d3dmetal"); Text(verbatim: "DXMT").tag("dxmt")
                    }.pickerStyle(.segmented).labelsHidden().fixedSize().disabled(r.busy || !r.wineReady)
                }
                LabeledContent("DirectX") {
                    Picker("DirectX", selection: r.binding("dx")) {
                        Text("자동").tag("auto"); Text(verbatim: "DX11").tag("11"); Text(verbatim: "DX12").tag("12")
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                if !isD3DMetal {
                    Text("DXMT는 DX11만 돼요. DirectX를 DX11로 맞춰 주세요.").font(.caption).foregroundStyle(.secondary)
                } else if r.settings["dx"] == "11" {
                    Text("DX11은 게임 안 로그인 창이 까맣게 나올 수 있어요.").font(.caption).foregroundStyle(Ink.waiting)
                }
                if isD3DMetal || r.arm64Wine { Toggle("MetalFX 업스케일러 (DLSS)", isOn: r.toggle("metalfx")) }   // arm64 Wine은 DXMT로 MetalFX를 써요
                // D3DMetal: 판과 바꾸기 메뉴 한 줄. 아직 없으면 받기 단추를 바로 보여요
                LabeledContent("D3DMetal") {
                    HStack {
                        Text(verbatim: r.gptkOK ? String(localized: "버전 \(r.status["d3dmetal"] ?? "")") : String(localized: "없음"))
                            .foregroundStyle(.secondary)
                        if r.d3dmetalDL && (!r.gptkOK || r.d3dmetalOld) {
                            Button("D3DMetal 받기…") { guard let v = r.d3dmetalDLVersions.first else { return }; d3dVer = v; showD3DMetalLicense = true }.disabled(r.busy)
                        }
                        Menu("바꾸기…") {
                            if r.d3dmetalDLVersions.count > 1 && r.gptkOK {
                                Picker("D3DMetal 판", selection: d3dmetalVersion) {
                                    ForEach(r.d3dmetalDLVersions, id: \.self) { v in
                                        Text(v == "4" ? String(localized: "4.0 베타 (기본)") : String(localized: "3.0")).tag(v)
                                    }
                                    if !r.d3dmetalDLVersions.contains(String(r.d3dmetalMajor)) {
                                        Text(verbatim: r.status["d3dmetal"] ?? "").tag(String(r.d3dmetalMajor))
                                    }
                                }
                                .pickerStyle(.inline)
                                Divider()
                            }
                            Button("Apple에서 받기") { NSWorkspace.shared.open(Runner.gptkPage) }
                            Button(r.gptkOK ? "다시 가져오기…" : "가져오기…") { r.importGPTK() }
                        }
                        .fixedSize().disabled(r.busy)
                    }
                }
                if r.d3dmetalOld {
                    Text("macOS 27부터는 4.0 베타(가장 새 베타)를 받아요. 이 런처는 D3DMetal 4를 기본으로 맞춰요. macOS가 그보다 낮으면 3.0을 받아요.")
                        .font(.caption).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("그래픽 엔진")
            } footer: {
                FoldNote(lines: [
                    isD3DMetal ? "D3DMetal은 DX11, DX12 둘 다 돼요." : "DXMT는 DX11만 돼요. DirectX를 DX11로 맞춰 주세요.",
                    "켜면 게임의 안티에일리어싱 목록에 DLSS가 생기고, DLSS가 Apple의 MetalFX 업스케일러로 돌아가요. ACE가 이를 어떻게 보는지는 아직 몰라요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요.",
                    "바꾸면 그 판을 받아서 바로 바꿔 끼워요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요. 4.0 베타에서 화면이 굳거나 게임이 안 켜지면 3.0으로 바꿔 보세요. 파란 줄이 깜빡이면 macOS부터 업데이트하고, 그래도 보이면 3.0으로 바꿔 보세요.",
                    "1. ‘Apple에서 받기’로 ‘Evaluation environment for Windows games’ 디스크 이미지를 받아요. 2. ‘가져오기…’를 누르고 받은 파일을 골라요 (디스크 이미지를 열어 두었으면 바로 가져와요)."])
            }
            Section {
                HStack(spacing: 8) {
                    presetButton("조용히", "quiet")
                    presetButton("균형", "balanced")
                    presetButton("성능", "performance")
                }
                Toggle("배터리일 때는 ‘조용히’로 켜기", isOn: r.toggle("power_preset"))
                Button("맥 사양 진단과 추천 설정…") { showMacCheck = true }
                    .sheet(isPresented: $showMacCheck) { MacCheckSheet(r: r) }
                HStack {
                    Text("게임 설정 백업")
                    Spacer()
                    Button("지금 백업") { r.backupConfig() }
                    Menu("되돌리기") {
                        ForEach(r.configBackups, id: \.self) { id in
                            Button(Runner.backupLabel(id)) { r.restoreConfig(id) }
                        }
                    }
                    .disabled(r.configBackups.isEmpty || r.gameRunning)
                    .fixedSize()
                }
                .disabled(r.busy || r.game.isEmpty)
            } header: {
                Text("게임 그래픽")
            } footer: {
                FoldNote(lines: ["조용히: 60 FPS, 낮은 품질 (팬 소리가 작아요) · 균형: 60 FPS, 중간 품질 · 성능: 120 FPS, 높은 품질",
                                 "게임 메뉴에서 바꾸는 것과 같은 설정 파일(GameUserSettings.ini)의 프레임 제한과 품질 단계만 바꾸고, 해상도·안티에일리어싱·프레임 생성은 그대로 둬요. 게임 프로그램 파일은 건드리지 않아요. 게임이 꺼져 있을 때만 바꾸고, 바꾸기 전 설정은 백업해 둬요. 배터리로 켰다가 전원을 연결하고 다시 켜면 원래 설정으로 돌아가요.",
                                 "배터리일 때 ‘조용히’를 켜 두면 전원 어댑터를 뽑는 순간 바로 바꾸고, 다시 꽂으면 되돌려요. 게임 중이면 게임 설정을 건드릴 수 없어서 다음 게임시작 때 바꿔요."])
            }
            Section {
                Toggle("Retina 해상도 (선명하지만 더 무거워요)", isOn: r.toggle("retina"))
                Toggle("Metal HUD (FPS와 GPU 시간 표시)", isOn: r.toggle("metal_hud"))
                Toggle("화면이 바뀌면 게임 해상도 맞추기", isOn: r.toggle("display_auto"))
                LabeledContent("게임이 안 보일 때 FPS") {
                    Picker("게임이 안 보일 때 FPS", selection: r.binding("bg_fps", quiet: true)) {
                        Text("끔").tag("0")
                        ForEach(["15", "20", "30", "45", "60"], id: \.self) { Text(verbatim: "\($0) FPS").tag($0) }
                        Text("Wine 기본값").tag("auto")
                    }.labelsHidden().fixedSize()
                }
                if (r.settings["engine"] ?? "d3dmetal") == "dxmt" || r.arm64Wine {   // arm64 Wine은 늘 DXMT예요
                    LabeledContent("DX11 프레임 제한") {
                        Picker("DX11 프레임 제한", selection: r.binding("dxmt_fps", quiet: true)) {
                            Text("끔").tag("off"); Text("화면에 맞춤").tag("auto")
                            ForEach(["30", "40", "60", "90", "120"], id: \.self) { Text(verbatim: "\($0) FPS").tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                    // 맥이 알려 주는 주사율이 틀려 FPS가 60 아래(144Hz에서 48 등)에 묶일 때 직접 고르는 주사율 (YAAGL과 같은 설정)
                    LabeledContent("모니터 주사율") {
                        Picker("모니터 주사율", selection: r.binding("refresh_hz", quiet: true)) {
                            Text("자동 (\(String(NSScreen.main?.maximumFramesPerSecond ?? 60))Hz)").tag("0")
                            ForEach(["60", "75", "90", "100", "120", "144", "165", "240"], id: \.self) { Text(verbatim: "\($0)Hz").tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                }
            } header: {
                Text("화면")
            } footer: {
                FoldNote(lines: ["macOS 화면 배율이 1배면(4K 모니터를 3840x2160으로 쓸 때 등) 게임이 8K로 커지지 않게 저절로 꺼져요.",
                                 "DX11 프레임 제한은 DXMT(DX11)로 켤 때만 쓰여요. 화면에 맞춤은 120Hz 화면이면 60, 144Hz면 72처럼 주사율을 고르게 나눠요. 게임 안 프레임 제한과 따로 걸려요. 다음 게임시작부터 적용돼요.",
                                 "FPS가 60 아래로 묶이면 (예: 144Hz 모니터에서 48 FPS) 모니터 주사율을 직접 골라 보세요. 고르면 그 주사율로 화면에 맞춤 제한을 걸어요.",
                                 "화면 맞추기: 외장 모니터를 꽂거나 빼서 메뉴 막대가 있는 화면이 바뀌면, 게임시작 때 게임 해상도를 그 화면에 꽉 차게 바꿔요. 화면마다 마지막에 쓴 해상도를 기억해서 다시 돌아오면 그 값을 써요. 프레임 제한이 전 화면의 Hz와 같았으면 새 화면의 Hz로 바꿔요.",
                                 "게임 창이 가려지거나 최소화되거나 다른 데스크톱에 있으면 이만큼만 그려서 맥이 덜 뜨거워요. 게임을 보고 있을 때는 그대로예요. 다음 게임시작부터 적용돼요."])
            }
            if ProcessInfo.processInfo.physicalMemory <= 16 << 30 {   // 16GB 이하 맥에서만 걸려요
                Section {
                    Toggle("16GB 맥 그래픽 메모리 줄이기", isOn: r.toggle("vram_cap")).disabled(!isD3DMetal)
                } header: {
                    Text("그래픽")
                } footer: {
                    FoldNote(lines: ["메모리가 16GB 이하인 맥에서만 걸려요. D3DMetal이 게임에 알려 주는 그래픽 메모리를 맥 메모리의 절반으로 줄여서 (16GB 맥은 8GB) macOS와 Wine이 쓸 메모리를 남겨요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요."])
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { r.loadBackups() }
        .disabled(r.busy)
    }

    // 게임
    var gameTab: some View {
        Form {
            Section("설치된 게임") {
                LabeledContent("게임") { pathText(r.game) }
                LabeledContent("공식 실행기") { pathText(r.launcher) }
                HStack {
                    Button("설치 파일로 설치…") { close(); r.install(nil) }
                    Button("게임 폴더 가져오기…") { r.linkGame() }
                }
                Button("받아 둔 게임 찾기…") { showFindGame = true }.sheet(isPresented: $showFindGame) { FindGameSheet(r: r) }
                Button("게임 폴더 열기") { r.run(["open-game"], quiet: true) }
                if !r.installer.isEmpty {
                    Text(verbatim: String(localized: "받아 둔 실버 팰리스 설치 파일(.exe)") + ": " + short(r.installer))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(r.busy || !r.wineReady)
            Section {
                Toggle("게임 안 글자 입력 보정 (한글·일본어·중국어)", isOn: r.toggle("game_hangul"))
                Toggle("왼쪽 Command 키를 Ctrl로 쓰기", isOn: r.toggle("left_cmd_ctrl"))
            } header: {
                Text("입력")
            } footer: {
                FoldNote(lines: ["게임에서 한글 같은 조합형 글자가 자모로 풀려 나오면 켜 두세요. 맥 입력기가 글자를 다 만든 뒤에 게임에 넘겨요."])
            }
            Section {
                LabeledContent("버튼 그림") {
                    Picker("버튼 그림", selection: r.binding("pad_icons", quiet: true)) {
                        Text("게임 기본").tag("game"); Text(verbatim: "PlayStation").tag("ps"); Text(verbatim: "Xbox").tag("xbox")
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                Toggle("컨트롤러 호환 (SDL로 읽기)", isOn: r.toggle("pad_sdl"))
            } header: {
                Text("컨트롤러")
            } footer: {
                FoldNote(lines: ["컨트롤러 호환은 패드를 SDL로만 읽어요. 패드가 안 잡히거나 버튼이 엉뚱하게 눌릴 때 켜 보세요. 다음 게임시작부터 적용돼요.",
                                 "게임은 듀얼센스도 Xbox 컨트롤러로 알아봐서 Y A X 버튼을 보여 줘요. PlayStation을 고르면 게임에 든 PS5 버튼 그림(✕ ○ □ △)을 쓰게 해요. 게임이 꺼져 있을 때 바뀌어요."])
            }
            RecordingSection(r: r)
            Section {
                LabeledContent("속도 제한") {
                    Picker("속도 제한", selection: r.binding("dl_limit", quiet: true)) {
                        Text("제한 없음").tag("0")
                        ForEach(["1", "2", "5", "10", "20", "50"], id: \.self) { v in Text(verbatim: "\(v) MB/s").tag(v) }
                    }.labelsHidden().fixedSize()
                }
                Toggle("정해진 시간에만 받기", isOn: Binding(get: { !(r.settings["dl_hours"] ?? "").isEmpty },
                                                    set: { r.binding("dl_hours", quiet: true).wrappedValue = $0 ? "1-7" : "" }))
                if !(r.settings["dl_hours"] ?? "").isEmpty {
                    LabeledContent("시간") {
                        HStack(spacing: 6) {
                            Picker("시작", selection: dlHour(0)) { ForEach(0..<24, id: \.self) { h in Text(verbatim: String(format: "%02d:00", h)).tag(h) } }
                                .labelsHidden().frame(width: 90)
                            Text(verbatim: "–")
                            Picker("끝", selection: dlHour(1)) { ForEach(0..<24, id: \.self) { h in Text(verbatim: String(format: "%02d:00", h)).tag(h) } }
                                .labelsHidden().frame(width: 90)
                        }
                    }
                }
            } header: {
                Text("게임 다운로드")
            } footer: {
                FoldNote(lines: ["게임 받기와 패치는 공식 실행기가 해요. 속도 제한은 받는 동안 실행기를 아주 짧게 쉬게 하는 방식이라 정확히 그 속도는 아니고 평균이 그 근처예요.",
                                 "정해진 시간에만 받기를 켜면 그 밖의 시간에 시작된 받기는 멈춰 두었다가 시간이 되면 이어서 받아요. 런처나 맥이 꺼져 있으면 이어 받지 못해요. 바로 받고 싶으면 메인 화면에서 ‘지금 받기’를 눌러요."])
            }
        }
        .formStyle(.grouped)
    }

    /// 받는 시간 고르기 (설정 dl_hours "시작-끝"): 0 시작, 1 끝. 같은 시각이 되면 끝을 한 시간 뒤로 밀어요
    func dlHour(_ i: Int) -> Binding<Int> {
        Binding(get: {
            let f = (r.settings["dl_hours"] ?? "1-7").split(separator: "-").compactMap { Int($0) }
            return f.count == 2 ? f[i] : (i == 0 ? 1 : 7)
        }, set: { h in
            var f = (r.settings["dl_hours"] ?? "1-7").split(separator: "-").compactMap { Int($0) }
            if f.count != 2 { f = [1, 7] }
            f[i] = h
            if f[0] == f[1] { f[1] = (f[0] + 1) % 24 }
            r.binding("dl_hours", quiet: true).wrappedValue = "\(f[0])-\(f[1])"
        })
    }

    /// 환경 변수 칸의 추천 값 (누르면 칸에 더해요, 같은 이름이 있으면 바꿔요)
    static let envSuggestions: [(title: LocalizedStringKey, value: String)] = [
        ("Metal 성능 표시 (HUD)", "MTL_HUD_ENABLED=1"),
        ("DX11(DXMT) 60fps 제한", "DXMT_CONFIG=d3d11.preferredMaxFrameRate=60"),
        ("DX11(DXMT) 30fps 제한", "DXMT_CONFIG=d3d11.preferredMaxFrameRate=30"),
    ]
    // 저장 공간: 데이터 폴더, 정리, 자동 삭제, 셰이더 캐시
    var storageTab: some View {
        Form {
            StorageSections(r: r, part: .storage)
            Section {
                LabeledContent("지금 캐시") {
                    Text(verbatim: r.shaderBytes > 0 ? Fmt.bytes(r.shaderBytes) : String(localized: "없음")).foregroundStyle(.secondary)
                }
                HStack {
                    Button("백업") { r.shaderCache(["backup"], done: String(localized: "셰이더 캐시를 백업했어요.")) }
                        .disabled(r.shaderBackupBytes == 0)
                    Button("백업으로 되돌리기") { r.shaderCache(["restore"], done: String(localized: "셰이더 캐시를 백업으로 되돌렸어요.")) }
                        .disabled(r.shaderBackup == nil)
                    Button("내보내기…") { r.exportShaders() }.disabled(r.shaderBackupBytes == 0)
                    Button("가져오기…") { r.importShaders() }
                    Button("지우기…") { askClearShaders = true }.disabled(r.shaderBytes == 0)
                        .confirmationDialog("셰이더 캐시를 지울까요?", isPresented: $askClearShaders) {
                            Button("지우기", role: .destructive) { r.shaderCache(["clear"], done: String(localized: "셰이더 캐시를 지웠어요.")) }
                            Button("취소", role: .cancel) {}
                        } message: {
                            Text("지금 캐시를 모두 지워요. 백업은 그대로 둬요. 다음 몇 판은 캐시를 다시 만드느라 끊길 수 있어요.")
                        }
                }
                .disabled(r.busy || r.gameRunning)
            } header: {
                Text("셰이더 캐시")
            } footer: {
                FoldNote(lines: ["그래픽 엔진이 게임 셰이더를 번역해 둔 캐시예요. 처음 몇 판의 끊김은 이 캐시를 만드는 중이라서 생겨요. 런처나 Wine을 다시 깔아도 지워지지 않지만, macOS나 D3DMetal이 바뀌면 엔진이 버리고 새로 만들 수 있어요.",
                                 "백업은 런처 안에 최근 2개까지 둬요. 다른 맥의 캐시는 GPU 세대나 D3DMetal 판이 다르면 쓰이지 않고 새로 만들어져요. 이 런처가 내보낸 파일만 가져올 수 있어요."])
            }
        }
        .formStyle(.grouped)
        .onAppear { r.loadStorage(); r.loadShaderInfo() }
    }

    // 문제 해결: 점검과 고치기, 안전 모드, 되돌리기, 게임 파일 검사
    var fixTab: some View {
        Form {
            DiagnosisSection(r: r)
            Section {
                Toggle("저사양 호환", isOn: Binding(get: { r.status["low_spec"] == "1" }, set: { r.setLowSpec($0) }))
                    .disabled(r.busy || r.gameRunning)
                Toggle("멈춘 게임 자동 종료", isOn: r.toggle("auto_quit"))
                Toggle("진단 기록 (게임이 느려져요)", isOn: r.toggle("wine_log"))
                HStack {
                    Button("안전 모드로 게임시작") { close(); r.playSafe() }.disabled(!r.canPlay)
                    Button("판별 비교…") { close(); r.showCompare = true }
                    Button("문제 보고…") { r.makeReport() }
                }
            } header: {
                Text("게임이 튕기거나 멈출 때")
            } footer: {
                FoldNote(lines: ["안전 모드는 게임이 계속 튕길 때 한 판만 켜 보는 방법이에요. 설정은 그대로 두고 그 판에서만 Metal 4, 레이 트레이싱, MetalFX, FSR 프레임 생성, 직접 넣은 환경 변수, Metal HUD를 빼요. 그 판은 FPS가 기록되지 않아요. 안전 모드에서 괜찮으면 끈 채로 계속 쓸지 물어봐요.",
                                 "저사양 호환은 컷신에서 멈추거나 그래픽이 깨질 때 먼저 해 볼 설정을 한 번에 켜요: Metal 4, MetalFX, 레이 트레이싱, FSR 프레임 생성 끄기, 그래픽 메모리 줄이기, 게임 그래픽 ‘조용히’, 준비돼 있으면 저사양 Wine. 끄면 켜기 전 설정으로 돌아가요.",
                                 "진단 기록을 켜면 다음 게임시작부터 Wine과 그래픽 엔진이 하는 일을 로그에 적어요. 게임이 켜지지 않을 때만 켜고, 문제 보고를 보낸 뒤에는 꺼 주세요.",
                                 "게임 창이 맨 앞에 있는데 30초 넘게 아무 반응이 없으면 멈춘 것으로 봐요. 자동 종료를 켜면 1분 더 기다린 뒤에 꺼요. 문제 보고는 개인 정보를 가린 영어 보고서로 GitHub 이슈를 열어요. 자동으로 고치기는 먼저 점검하고, 빠진 것은 설치하고, 꺼지지 않은 프로그램을 끄고, 설정과 그래픽 파일을 다시 맞춰요 (게임 파일은 건드리지 않아요)."])
            }
            SnapshotSection(r: r)
            if r.rollbackVersion != nil || r.runtimeRollbackName != nil || r.status["runtime_held"] == "1" {
                Section {
                    if let pv = r.rollbackVersion {
                        Button("v\(pv)로 되돌리기…") { askRollback = true }
                            .disabled(r.maintenanceBlocked)
                            .confirmationDialog("v\(pv)로 되돌릴까요?", isPresented: $askRollback) {
                                Button("되돌리기") { r.rollback() }
                                Button("취소", role: .cancel) {}
                            } message: {
                                Text("런처를 끄고 업데이트하기 전 버전으로 바꾼 뒤 다시 열어요. 새 버전은 나중에 다시 받을 수 있어요.")
                            }
                    }
                    if let n = r.runtimeRollbackName {
                        Button("Wine을 \(n)(으)로 되돌리기…") { askWineRollback = true }
                            .disabled(r.maintenanceBlocked)
                            .confirmationDialog("Wine을 \(n)(으)로 되돌릴까요?", isPresented: $askWineRollback) {
                                Button("되돌리기") { r.rollbackRuntime() }
                                Button("취소", role: .cancel) {}
                            } message: {
                                Text("게임과 공식 실행기를 끄고 바꾸기 전 Wine과 그 자리에서 맞바꿔요. 몇 초면 돼요. 한 번 더 누르면 새 판으로 돌아가요.")
                            }
                    }
                    if r.status["runtime_held"] == "1" {
                        Text("Wine을 되돌려 둔 상태예요. 이 런처 판의 새 Wine으로 알아서 바꾸지 않아요.").font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("이전 버전으로 되돌리기")
                } footer: {
                    FoldNote(lines: ["Wine도 바꾸기 전 판을 하나 남겨 둬서 업데이트 뒤에 문제가 생기면 되돌릴 수 있어요 (Wine 하나만큼 자리를 더 써요. 정리에서 지울 수 있어요)."])
                }
            }
            Section {
                HStack {
                    Button("게임 파일 검사") { r.gameCheck() }
                    Button("공식 실행기에서 복구") { r.openOfficialRepair() }
                }
                .disabled(r.busy || r.gameRunning || r.game.isEmpty || r.downloading)
            } header: {
                Text("게임 파일")
            } footer: {
                FoldNote(lines: ["검사는 읽기만 해요: 게임 실행 파일, 게임 데이터 폴더, 크기가 0인 파일, 받다 만 조각, 남은 자리를 봐요.",
                                 "복구는 공식 실행기가 해요: 실행기 창을 열면 메뉴의 ‘복구’로 파일을 모두 검사하고 깨진 파일만 다시 받아요. 런처는 게임 파일을 직접 지우거나 받지 않아요 (안티치트·약관 때문이에요)."])
            }
        }
        .formStyle(.grouped)
        .onAppear { r.checkRollback() }
    }

    // 고급: 평소에는 바꿀 일이 없는 것 (Wine, 게임 찾기, 공식 실행기, 환경 변수, 제거)
    var advancedTab: some View {
        Form {
            Section {
                Text("평소에는 바꿀 필요 없어요. 게임이 켜지지 않거나 문제가 있을 때만 쓰세요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("사용 중") {
                    Text(verbatim: r.runtimeOK ? (r.status["runtime"] ?? "") : String(localized: "없음"))
                        .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                }
                if r.runtimeUpdate {
                    HStack {
                        Text("새 실버 와인이 있어요: \(r.runtimeLatest)").foregroundStyle(Ink.waiting)
                            .lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("지금 바꾸기") { r.updateRuntime() }.disabled(r.maintenanceBlocked)
                    }
                } else if r.runtimeCustom {
                    Text("직접 깐 Wine이에요. 런처가 알아서 바꾸지 않아요.").font(.caption).foregroundStyle(.secondary)
                }
                LabeledContent("종류") {
                    if r.arm64Wine {
                        Text("arm64 시험판").foregroundStyle(.secondary)   // 실험에서 켜고 꺼요
                    } else {
                        Picker("종류", selection: Binding(get: { r.status["runtime_flavor"] ?? "standard" },
                                                         set: { r.setRuntimeFlavor($0) })) {
                            Text("기본").tag("standard")
                            Text("저사양").tag("lite")
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                        .disabled(r.maintenanceBlocked || r.status["runtime_lite"] != "1")
                    }
                }
                if r.status["runtime_lite"] != "1" {
                    Text("저사양 Wine은 아직 준비 중이에요.").font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    if r.runtimeOK && !r.runtimeUpdate {
                        Button("실버 와인 다시 깔기") { r.updateRuntime() }.disabled(r.maintenanceBlocked)
                    }
                    if !r.wineReady { Button("Wine 준비하기") { r.run(["setup"]) }.disabled(r.busy) }
                    Menu("도구") {
                        Button("모든 Wine 끄기") { r.stopWine() }
                        Button("로그 폴더") { r.run(["logs"], quiet: true) }
                    }
                    .fixedSize()
                }
            } header: {
                Text(verbatim: "Wine")
            } footer: {
                FoldNote(lines: ["Wine은 실버 팰리스용으로 빌드한 실버 와인 하나만 써요 (CrossOver 26.3 소스 + DXMT, ACE 패치 포함). 새 판이 나오면 게임과 공식 실행기가 꺼져 있을 때 런처가 그 자리에서 바꿔요.",
                                 "저사양은 게임에 덜 쓰는 부분을 덜어 낸 가벼운 판이라 사양이 낮은 맥에서 더 가볍게 돌아요. 바꾸면 게임과 공식 실행기를 끈 뒤에 Wine을 그 자리에서 바꿔 끼우고, 문제가 있으면 언제든 기본으로 돌아갈 수 있어요."])
            }
            Section {
                HStack {
                    Menu("실행 파일 직접 고르기") {
                        Button("게임 실행 파일…") { r.pickExe("game") }
                        Button("공식 실행기…") { r.pickExe("launcher") }
                    }.fixedSize()
                    Button("다시 찾기") { r.run(["find-exes"]) }
                }
                .disabled(r.busy || !r.wineReady)
            } header: {
                Text("게임 찾기")
            } footer: {
                FoldNote(lines: ["런처가 게임이나 공식 실행기를 못 찾을 때 직접 고르거나 다시 찾아요."])
            }
            Section {
                Toggle("런처를 열면 공식 실행기 미리 켜 두기", isOn: r.toggle("launcher_warm"))
                Toggle("게임 창이 뜨면 공식 실행기 끄기", isOn: r.toggle("launcher_close"))
                Toggle("게임 패치 자동 확인", isOn: $autoPatchCheck)
                Toggle("게임시작이 안 되면 다시 시도", isOn: $autoPlayRetry)
                    .onChange(of: autoPlayRetry) { _, on in if !on { r.cancelPlayRetry() } }
                if r.settings["game_mode_tool"] == "1" {   // Xcode의 gamepolicyctl이 있어야 해요
                    Toggle("게임하는 동안 macOS 게임 모드 켜기", isOn: r.toggle("game_mode_force"))
                }
            } header: {
                Text("게임시작과 공식 실행기")
            } footer: {
                FoldNote(lines: ["미리 켜 두면 게임시작이 빨라져요. 공식 실행기는 창 없이 켜져 업데이트를 확인한 뒤 멈춰 있어서 CPU를 쓰지 않고, 런처를 닫으면 같이 꺼져요.",
                                 "공식 실행기를 끄지 않으면 게임하는 동안 CPU 코어 하나를 계속 써요.",
                                 "패치 자동 확인: 런처 창을 닫고 메뉴 막대에만 있을 때 6시간마다, 전원이 연결되어 있으면 공식 실행기를 창 없이 잠깐 켜서 패치가 있으면 받아요.",
                                 "다시 시도: 공식 실행기나 게임이 뜨지 않으면 5초, 10초, 20초 뒤에 세 번까지 게임시작을 다시 눌러요. 서버 접속 대기는 게임 안에서 해요.",
                                 "게임 모드는 CPU와 GPU를 게임에 먼저 주고 컨트롤러와 에어팟의 지연을 줄여요. Wine 게임은 macOS가 알아보지 못할 때가 많아서 게임하는 동안만 강제로 켜고, 끝나면 원래대로 돌려놔요."])
            }
            Section {
                LabeledContent("업데이트 뒤 미리 데우기") {
                    Picker("업데이트 뒤 미리 데우기", selection: r.binding("shader_warm", quiet: true)) {
                        Text("물어보기").tag("ask"); Text("알아서").tag("auto"); Text("끄기").tag("off")
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                Button("지금 미리 데우기") { r.startShaderWarm() }.disabled(!r.canPlay || r.wineBusy)
            } header: {
                Text("셰이더 미리 데우기")
            } footer: {
                FoldNote(lines: ["게임 패치, Wine, D3DMetal, macOS가 바뀐 뒤 첫 판은 셰이더를 다시 만드느라 끊기거나 멈추기 쉬워요. 미리 데우기는 게임을 타이틀까지만 켰다가 2분쯤 뒤 스스로 닫아서 캐시를 채워 둬요. 로그인은 하지 않고, 플레이 시간에도 넣지 않아요.",
                                 "알아서는 런처 창이 열려 있고 전원이 꽂혀 있을 때만 해요. 그동안 게임 창이 잠깐 떠요."])
            }
            Section {
                TextField("환경 변수", text: $envVars, prompt: Text(verbatim: "D3DM_MTL4=1 MTL_HUD_ENABLED=1"))
                    .font(.system(size: 12, design: .monospaced))
                    .onSubmit { r.setEnvVars(envVars) { envVars = $0 } }
                Menu("추천 값 넣기") {
                    ForEach(Self.envSuggestions, id: \.value) { e in
                        Button(e.title) {
                            let name = e.value.split(separator: "=").first.map(String.init) ?? ""
                            var parts = envVars.split(separator: " ").map(String.init).filter { !$0.hasPrefix(name + "=") }
                            parts.append(e.value)
                            envVars = parts.joined(separator: " ")
                            r.setEnvVars(envVars) { envVars = $0 }
                        }
                    }
                }
                .fixedSize()
                TextField("프록시", text: $proxy, prompt: Text(verbatim: "127.0.0.1:7890"))
                    .font(.system(size: 12, design: .monospaced))
                    .onSubmit { r.setProxy(proxy) { proxy = $0 } }
            } header: {
                Text("환경 변수")
            } footer: {
                FoldNote(lines: ["이름=값을 띄어 써서 넣고 Return을 누르세요. Wine, 공식 실행기, 게임이 모두 받고, 런처가 넣는 값과 이름이 같으면 이 값을 써요. 다음 게임시작부터 적용돼요.",
                                 "DYLD_, WINEPREFIX처럼 Wine이 켜지는 데 필요한 이름은 넣을 수 없어요. 게임이 안 켜지면 칸을 비우세요.",
                                 "프록시는 주소:포트(socks5://도 돼요)를 넣고 Return을 누르세요. 공식 실행기, 게임, 로그인 페이지에 넘기지만 그중 실제로 어느 쪽이 쓰는지는 아직 확인 중이에요. 로그인이 안 되는 지역에서 써 보세요. 비우면 꺼져요."])
            }
            StorageSections(r: r, part: .uninstall)
        }
        .formStyle(.grouped)
    }

    // 실험: 계정 정지 위험이 있거나 아직 검증이 덜 된 것만 (다른 브랜치의 실험 스위치도 여기에 둬요)
    var experimentalTab: some View {
        Form {
            Section {
                Text("여기 있는 기능은 검증이 덜 됐거나 계정이 정지될 위험이 있어요. 무엇을 하는지 알 때만 켜 주세요.")
                    .font(.caption).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
            }
            Section {
                Toggle("tpshell 호환 처리 (실버 와인)", isOn: r.toggle("tpshell")).disabled(!r.aceBuiltin)
                Text("켜면 텐센트 보호 셸이 찾는 ntdll 함수 두 개 대신 쓸 함수를 넘겨줘요. ACE가 이를 변조로 보면 계정이 정지될 수 있어요.")
                    .font(.caption).foregroundStyle(Ink.waiting)
                    .fixedSize(horizontal: false, vertical: true)
                Text(r.aceBuiltin ? "이 Wine에는 ACE 패치가 처음부터 들어 있어서 따로 켜고 끄지 않아요." : "지금 Wine에는 ACE 패치가 없어요. 설정 > 고급에서 실버 와인을 다시 깔아 주세요.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: {
                Text("안티치트")
            }
            Section {
                if r.d3dmetalMajor >= 4 {   // D3DMetal 3에는 Metal 4 방식이 없어요
                    Toggle("Metal 4로 그리기", isOn: r.toggle("metal4")).disabled(!isD3DMetal)
                    Text("기본은 꺼져 있어요. 켜면 D3DMetal 4가 DX12를 Metal 4 방식으로 그리는데, 지금까지 확인된 GPU 멈춤은 모두 이때였어요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요.")
                        .font(.caption).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
                }
                Toggle("레이 트레이싱", isOn: Binding(get: { r.settings["raytracing"] == "1" },
                                                  set: { on in if on { askRaytracing = true } else { r.toggle("raytracing").wrappedValue = false } }))
                    .disabled((r.settings["engine"] ?? "d3dmetal") != "d3dmetal")
                    .alert("레이 트레이싱을 켤까요?", isPresented: $askRaytracing) {
                        Button("켜기") { r.toggle("raytracing").wrappedValue = true }
                        Button("취소", role: .cancel) {}
                    } message: {
                        Text("게임은 레이 트레이싱 항목을 높은 NVIDIA 카드에서만 보여 줘요. 켜면 D3DMetal이 레이 트레이싱을 켜고 게임에 이 맥을 NVIDIA RTX 5090으로 알려요. 게임 보호 프로그램(ACE)이 이를 어떻게 보는지 몰라서 계정 제재 위험이 있을 수 있어요. 많이 무거워질 수도 있어요.")
                    }
                Text("켜면 게임 그래픽 설정에 레이 트레이싱 항목이 생길 수 있어요. 이 맥을 NVIDIA RTX 5090으로 알리고, 제재 위험이 있을 수 있어요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요.")
                    .font(.caption).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
                if r.d3dmetalMajor >= 4 {   // MetalFX 프레임 생성은 D3DMetal 4부터
                    Toggle("FSR 프레임 생성을 MetalFX로 (실험)", isOn: r.toggle("fsr_metalfx"))
                        .disabled((r.settings["engine"] ?? "d3dmetal") != "d3dmetal" || r.settings["metalfx"] != "1")
                    Text("켜면 게임시작 때 게임의 FSR 프레임 생성을 켜고, 끼워 넣는 프레임을 Apple의 MetalFX가 만들어요. 끄면 원래대로 돌려요. MetalFX 업스케일러가 켜져 있어야 해요. 게임 파일은 그대로지만 게임 안에서 AMD의 서명된 파일 대신 런처의 파일이 쓰여서, 안티치트(ACE)가 이를 문제 삼으면 계정이 정지될 수 있어요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요.")
                        .font(.caption).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
                    LabeledContent("프레임 생성 프레임 제한") {
                        Picker("프레임 생성 프레임 제한", selection: r.binding("fsr_fps", quiet: true)) {
                            Text("끔").tag("off")
                            ForEach(["30", "40", "60", "90", "120"], id: \.self) { Text(verbatim: "\($0) FPS").tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                    .disabled(r.settings["fsr_metalfx"] != "1")
                    Text("프레임 생성을 켜면 게임 안 프레임 제한이 잠겨요. 위 스위치를 켰을 때 화면에 보이는 프레임을 여기서 묶을 수 있어요. 실제로 그리는 프레임은 그 절반이에요. 다음 게임시작부터 적용돼요.")
                        .font(.caption).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("그래픽")
            }
            Section {
                Toggle("arm64 Wine (로제타 없이)", isOn: Binding(get: { r.arm64Wine },
                                                             set: { r.setRuntimeFlavor($0 ? "arm64" : "standard") }))
                    .disabled(r.maintenanceBlocked || (!r.arm64Wine && r.status["runtime_arm64"] != "1"))
                Text("Wine과 그래픽을 로제타 없이 돌리는 시험판이에요. 게임 창이 뜨고 잠깐 도는 것까지만 확인했어요. D3DMetal 대신 다른 변환기로 그리고, 끄면 기본 Wine으로 돌아가요. MetalFX는 DirectX 11을 골랐을 때만 돼요. 안티치트가 어떻게 볼지 몰라서 계정이 정지될 수도 있어요. 처음 켜면 로그인을 다시 해야 할 수도 있어요.")
                    .font(.caption).foregroundStyle(Ink.waiting)
                    .fixedSize(horizontal: false, vertical: true)
                if let a = r.status["runtime_arm64"], a != "1" {
                    Text(a == "macos" ? "macOS 27 이상에서만 켤 수 있어요." : "arm64 Wine은 아직 준비 중이에요.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if r.arm64Wine {   // 기본 Wine은 로제타가 번역해서 고를 게 없어요
                    Toggle("Apple 번역기 쓰기 (실험)", isOn: Binding(get: { r.settings["arm64_apple"] == "1" },
                                                                 set: { on in if on && !r.hasAppleTranslator { showTranslatorLicense = true } else { r.toggle("arm64_apple").wrappedValue = on } }))
                        .disabled(r.busy)
                        .sheet(isPresented: $showTranslatorLicense) { D3DMetalLicenseSheet(r: r, ver: "4", translator: true) }
                    Text("게임을 번역하는 부분을 arm64 Wine에 든 FEX 대신 Apple이 만든 번역기로 바꿔요. 게임에서 더 빠른지는 아직 몰라요. 게임 없이 한 시험에서는 프로그램이 멈추거나 잘못 도는 문제가 남아 있었어요. 안티치트가 어떻게 볼지도 몰라서 계정이 정지될 수 있어요. 게임이 멈추면 꺼 주세요. 다음 게임시작부터 적용돼요.")
                        .font(.caption).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text(verbatim: "Wine")
            }
            Section {
                Toggle("계정 전환", isOn: Binding(get: { r.settings["accounts"] == "1" },
                                              set: { on in if on { askAccounts = true } else { r.toggle("accounts").wrappedValue = false } }))
                    .alert("계정 전환을 켤까요?", isPresented: $askAccounts) {
                        Button("켜기") { r.toggle("accounts").wrappedValue = true; r.loadAccounts() }
                        Button("취소", role: .cancel) {}
                    } message: {
                        Text("게임에 로그인된 상태(로그인 정보 파일과 레지스트리 값)를 이 맥에 떠 두고 바꿔 끼워요. 게임사가 여러 계정 사용이나 로그인 정보 복사를 문제 삼으면 계정이 정지될 수 있어요. 저장한 계정은 이 맥 밖으로 나가지 않아요.")
                    }
                if r.settings["accounts"] == "1" {
                    ForEach(r.accounts, id: \.id) { a in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: a.id == "previous" ? String(localized: "직전 상태") : a.name)
                                Text(verbatim: a.saved).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("이 계정으로") { r.useAccount(a.id) }
                            Button("삭제", role: .destructive) { r.deleteAccount(a.id) }
                        }
                    }
                    HStack {
                        TextField("계정 이름", text: $accountName, prompt: Text("예: 본계정"))
                        Button("지금 로그인된 계정 저장") { r.saveAccount(accountName); accountName = "" }
                            .disabled(accountName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            } header: {
                Text("계정")
            } footer: {
                FoldNote(lines: ["게임에서 로그인한 뒤 게임을 끄고 저장하세요. 바꿀 때는 게임과 공식 실행기를 끄고, 바꾸기 전 상태는 ‘직전 상태’로 남겨요. 같은 종류의 Wine에서 저장한 계정만 바꿀 수 있어요. 바꾼 뒤 게임이 로그인을 다시 하라고 하면 그 계정은 다시 로그인한 뒤 새로 저장해 주세요."])
                    .onAppear { r.loadAccounts() }
            }
            .disabled(r.busy || r.gameRunning)
        }
        .formStyle(.grouped)
    }
    func pathText(_ p: String) -> some View {
        Text(verbatim: p.isEmpty ? String(localized: "없음") : (p as NSString).lastPathComponent)
            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(p)
    }
}

/// 베타 앱만: 베타 서버(Cloudflare)에서 베타 런처와 베타 Wine을 받을 때 쓰는 개인 코드. 데이터 폴더의 .beta-code에 나만 읽게 저장하고
/// silverctl beta-code로 서버에 맞는지 물어봐요. 코드는 화면과 기록에 다시 보이지 않아요.
/// 베타 코드 저장과 확인 (설정 > 일반 칸과 처음 켤 때 뜨는 창이 같이 써요). 코드는 데이터 폴더의 .beta-code(600)에만 둬요.
@MainActor enum BetaCode {
    static var file: URL { AppChannel.home.appendingPathComponent(".beta-code") }
    static func save(_ code: String) {
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let fm = FileManager.default
        try? fm.createDirectory(at: AppChannel.home, withIntermediateDirectories: true)
        fm.createFile(atPath: file.path, contents: Data((c + "\n").utf8), attributes: [.posixPermissions: 0o600])
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    /// ok, missing, bad, offline, none(베타 앱 아님)
    static func check(_ r: Runner, then: @escaping (String) -> Void) {
        r.run(["beta-code"], quiet: true) { out, _ in
            let v = Runner.parse(out)["beta_code"] ?? ""
            DispatchQueue.main.async { then(v) }
        }
    }
    @ViewBuilder static func stateText(_ state: String) -> some View {
        switch state {
        case "ok": Text("맞는 코드예요").foregroundStyle(.green)
        case "bad": Text("서버가 이 코드를 받지 않아요").foregroundStyle(.red)
        case "missing": Text("코드를 넣어 주세요").foregroundStyle(.secondary)
        case "offline": Text("베타 서버에 닿지 않아요").foregroundStyle(.orange)
        default: EmptyView()
        }
    }
}

struct BetaCodeSection: View {
    @ObservedObject var r: Runner
    @State var code = ""
    @State var state = ""   // ok, missing, bad, offline

    var body: some View {
        Section {
            SecureField("베타 코드", text: $code)
            HStack {
                Button("저장하고 확인") { save() }.disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || r.busy)
                Button("확인만") { check() }.disabled(r.busy)
                Spacer()
                BetaCode.stateText(state)
            }
        } header: {
            Text("베타 코드")
        } footer: {
            FoldNote(lines: ["베타 앱은 베타 서버에서만 업데이트와 Wine을 받아요. 받은 코드는 이 맥에만 저장돼요."])
        }
        .onAppear { check() }
    }

    func save() { BetaCode.save(code); code = ""; check() }
    func check() { BetaCode.check(r) { state = $0 } }
}

/// 베타 앱을 켰는데 코드가 없거나 틀리면 창 가운데에 뜨는 입력 창 (오프라인이면 띄우지 않아요). ‘나중에’를 누르면 이번에는 닫혀요.
struct BetaCodeSheet: View {
    @ObservedObject var r: Runner
    @Binding var isPresented: Bool
    @State var code = ""
    @State var state: String
    @State var checking = false

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "key.fill").font(.system(size: 30)).foregroundStyle(.secondary)
            Text("베타 코드를 넣어 주세요").font(.title3.weight(.semibold))
            Text("디스코드에서 /betacode로 받은 코드예요. 코드가 있어야 베타 업데이트와 베타 Wine을 받아요.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            SecureField("베타 코드", text: $code).textFieldStyle(.roundedBorder).frame(width: 300).onSubmit { save() }
            HStack(spacing: 6) {
                if checking { ProgressView().controlSize(.small) }
                BetaCode.stateText(state == "missing" ? "" : state)
            }.frame(height: 18)
            if AppChannel.translocated {
                Text("이 앱이 응용 프로그램 폴더 밖에서 열려 있어요. 앱을 끄고 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요. 이대로면 런처 업데이트가 안 돼요.")
                    .font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("나중에") { isPresented = false }.keyboardShortcut(.cancelAction)
                Button("확인") { save() }.keyboardShortcut(.defaultAction)
                    .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || checking)
            }
        }
        .padding(28)
        .frame(width: 420)
    }

    func save() {
        guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !checking else { return }
        BetaCode.save(code); code = ""; checking = true
        BetaCode.check(r) { v in
            checking = false; state = v
            if v == "ok" { isPresented = false; r.checkUpdate(force: true) }
        }
    }
}

/// 정식 앱과 베타 앱(Beta Silver Palace Launcher, 번들 ID 끝이 .beta, build-app.sh CHANNEL=beta). 베타 앱은 데이터 폴더를 따로 써요
/// (silverctl.sh가 처음 켤 때 정식 앱 폴더를 복제해요). 이름은 모든 언어에서 영어예요 (사용자 결정).
enum AppChannel {
    static let stableID = "io.github.selcore.silverpalace-launcher"
    static let isBeta = Bundle.main.bundleIdentifier?.hasSuffix(".beta") ?? false
    static let name = isBeta ? "Beta Silver Palace Launcher" : "Silver Palace Launcher"
    /// 내려받은 앱을 응용 프로그램 폴더로 옮기지 않고 열면 macOS가 읽기 전용 임시 경로(AppTranslocation)에서 켜요. 그러면 런처 업데이트가 앱을 못 바꿔요.
    static let translocated = Bundle.main.bundlePath.contains("/AppTranslocation/")
    static var home: URL {
        ProcessInfo.processInfo.environment["SILVER_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/\(name)")
    }
    /// 베타 앱을 처음 켜면 정식 앱에서 고른 언어 등을 가져와요. 복제한 데이터 폴더가 이미 설정을 마쳤으니 처음 설정 화면을 다시 띄우지 않아요.
    static func adoptStableDefaults() {
        guard isBeta, UserDefaults.standard.string(forKey: AppLanguage.chosenKey) == nil,
              let stable = UserDefaults(suiteName: stableID) else { return }
        for key in [AppLanguage.chosenKey, "menuBarIcon"] {
            if let v = stable.object(forKey: key) { UserDefaults.standard.set(v, forKey: key) }
        }
    }
}

@main
struct SilverPalaceLauncherApp: App {
    /// Has to stay the first property: everything below it is code that could be what crashes.
    private let started: Void = { if StartGuard().begin() { exit(0) } }()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @ObservedObject var r = Runner.shared
    @AppStorage("menuBarIcon") var menuBarIcon = true

    init() { AppChannel.adoptStableDefaults() }

    var body: some Scene {
        Window(Text(verbatim: AppChannel.name), id: "main") {   // 앱 이름은 모든 언어에서 영어 (사용자 결정)
            ContentView(r: r).firstRunSetup(r)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        MenuBarExtra(isInserted: $menuBarIcon) {
            MenuBarContent(r: r)
        } label: {
            // 게임 중에는 아이콘 옆에 지금 FPS, 온도, 게임 메모리 (설정 > 일반에서 끌 수 있어요)
            if let t = r.liveShort {
                HStack(spacing: 4) {
                    Image(systemName: r.hung ? "exclamationmark.triangle.fill" : "gamecontroller.fill")
                    Text(verbatim: t).monospacedDigit()
                }
            } else {
                Image(systemName: r.hung ? "exclamationmark.triangle.fill" : (r.gameRunning ? "gamecontroller.fill" : "gamecontroller"))
            }
        }
    }
}
