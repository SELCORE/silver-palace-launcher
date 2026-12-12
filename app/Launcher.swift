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

    @Published var log = ""
    @Published var busy = false
    @Published var stage = ""              // 마지막 '==> ' 줄
    @Published var stageDetail = ""        // progress 줄의 설명
    @Published var progress: Double?       // 0...1, 모르면 nil
    @Published var lastError: String?
    var lastErrorKey: String?              // 오류 문장의 틀(번역 전 한국어): 해결 단추를 고르는 데 써요
    private var lastRun: (args: [String], then: ((String, Bool) -> Void)?)?   // 마지막으로 보이게 돌린 명령과 그 뒤처리
    var lastCommand: String? { lastRun?.args.first }
    /// ‘다시 시도’: 마지막 명령을 그 뒤처리(업데이트 뒤 다시 열기, 공간 부족 알림 같은)까지 그대로 다시 해요
    func retryLast() { if let l = lastRun { run(l.args, then: l.then) } }
    @Published var settingsTabRequest: Int?   // 이 칸으로 설정 창을 열어 달라는 요청 (알림·오류 단추에서)
    @Published var status: [String: String] = [:]
    @Published var settings: [String: String] = [:]
    @Published var verdict: String?        // probe verdict=ok|ace|maybe|blocked
    @Published var newVersion: String?     // GitHub 릴리스에 있는 새 런처 버전
    @Published var notice: String?         // 알림 창에 띄울 한 줄
    @Published var noticeActions: [(title: String, run: () -> Void)] = []
    /// 공식 실행기가 뒤에서 받는 상태 (download-status)
    @Published var dl: [String: String] = [:]
    @Published var playtime: [String: String] = [:]
    @Published var homeInfo: [String: String] = [:]
    @Published var hdrOn = false   // 게임의 HDR 출력 (silverctl hdr). 상태 폴링에는 넣지 않고 설정 창에서만 읽어요
    @Published var configBackups: [String] = []   // 게임 설정 백업 id, 새것부터 ("20261212-095600-auto")
    @Published var cleanItems: [CleanItem] = []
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
    private var tick = 0
    private var statusLoaded = false
    private var autoPlayChecked = false
    private var runtimeUpdateTried = false

    /// 앱이 켜질 때 한 번: 상태를 읽고, 3초마다 받기 상태, 6초마다 전체 상태를 봐요 (창을 닫아도 메뉴 막대를 위해 계속).
    func start() {
        guard timer == nil else { return }
        refresh(); readUpdateResult(); checkUpdate(); poll()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            MainActor.assumeIsolated { Runner.shared.poll() }
        }
        HotKeys.shared.apply()
    }

    /// 켤 때마다 GitHub 릴리스에 새 런처가 있는지 봐요 (설정에서 끌 수 있어요). force면 결과를 알려 줘요.
    func checkUpdate(force: Bool = false) {
        if !force && !(UserDefaults.standard.object(forKey: "autoUpdateCheck") as? Bool ?? true) { return }
        run(["check-update", "--app", appPath], quiet: true) { out, _ in
            let u = Runner.parse(out)["update"] ?? "unknown"
            var v: String? = (u == "none" || u == "unknown") ? nil : u
            // 되돌린 버전은 저절로 다시 권하지 않아요 (설정에서 직접 확인하면 보여요)
            if !force, v != nil, v == UserDefaults.standard.string(forKey: "skippedUpdate") { v = nil }
            self.newVersion = v
            if force {
                if u == "none" { self.showNotice(String(localized: "최신 버전이에요 (v\(self.appVersion)).")) }
                else if u == "unknown" { self.showNotice(String(localized: "업데이트를 확인하지 못했어요. 잠시 뒤에 다시 해 보세요.")) }
            }
        }
    }
    /// 새 런처를 받아 검사하고, 이 런처가 꺼지면 바꿔서 다시 열어요.
    func startUpdate() {
        let pid = String(ProcessInfo.processInfo.processIdentifier)
        UserDefaults.standard.removeObject(forKey: "skippedUpdate")
        run(["self-update", "--app", appPath, "--wait-pid", pid]) { out, _ in
            if out.contains("update-ready=") { NSApp.terminate(nil) }
        }
    }
    /// 지난 업데이트나 되돌리기 결과 (새로 켜진 런처가 읽어요)
    func readUpdateResult() {
        run(["update-result"], quiet: true) { out, _ in
            guard let r = Runner.parse(out)["update_result"] else { return }
            let f = r.split(separator: " ", maxSplits: 2).map(String.init)
            switch f.first {
            case "ok": self.showNotice(String(localized: "v\(f.count > 1 ? f[1] : "?") 으로 업데이트했어요."))
            case "back":
                if f.count > 2 { UserDefaults.standard.set(f[2], forKey: "skippedUpdate") }
                self.showNotice(String(localized: "v\(f.count > 1 ? f[1] : "?")로 되돌렸어요. 새 버전은 설정 > 런처에서 다시 받을 수 있어요."))
            case "fail":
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
            if out.contains("update-ready=") { NSApp.terminate(nil) }
        }
    }
    /// GitHub 릴리스의 변경 사항 (업데이트 창)
    func loadReleaseNotes() async {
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

    let script: String = {
        if let p = Bundle.main.path(forResource: "silverctl", ofType: "sh") { return p }
        return FileManager.default.currentDirectoryPath + "/silverctl.sh"
    }()

    func run(_ args: [String], quiet: Bool = false, then: ((String, Bool) -> Void)? = nil) {
        if !quiet {
            busy = true; stage = ""; stageDetail = ""; progress = nil; lastError = nil; lastErrorKey = nil; lastRun = (args, then)
            log += "\n$ silverctl \(args.joined(separator: " "))\n"
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script] + args
        // 메시지를 틀과 인자로 따로 받아 이 앱의 언어로 바꿔 보여 줘요 (L10n.message)
        var env = ProcessInfo.processInfo.environment
        env["SILVER_UI"] = "1"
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
                        self.refresh()
                    }
                    then?(buf.text, code == 0)
                }
            }
        }
        do { try p.run() } catch {
            log += String(localized: "실행 실패: \(error.localizedDescription)") + "\n"
            if !quiet { busy = false }
        }
    }

    private func take(_ lines: [String], quiet: Bool, buf: LineBuf) {
        for l in lines {
            buf.text += l + "\n"
            if l.hasPrefix("progress=") {
                guard !quiet else { continue }
                let parts = l.dropFirst("progress=".count).split(separator: " ", maxSplits: 1)
                if let first = parts.first, let n = Double(first) { progress = min(max(n / 100, 0), 1) }
                if parts.count > 1 { stageDetail = L10n.message(String(parts[1])) }
                continue
            }
            guard !quiet else { continue }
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
    var gptkOK: Bool { let v = status["d3dmetal"] ?? "없음"; return !v.isEmpty && v != "없음" }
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
    var runtimeLatest: String { status["runtime_latest"] ?? "" }
    var gameRunning: Bool { status["game_running"] == "1" }
    var hung: Bool { gameRunning && status["game_hung"] == "1" }
    var homeMissing: Bool { status["home_missing"] == "1" }
    /// 빠진 디스크 이름 (없으면 데이터 폴더 경로)
    var homeDisk: String { status["home_disk"] ?? status["home_real"] ?? "" }
    var launcherRunning: Bool { (dl["launcher"] ?? (status["launcher_running"] == "1" ? "running" : "off")) == "running" }
    var launcherShown: Bool { dl["window"] == "shown" }
    /// The official launcher was pre-started for a quick Game Start (setting launcher_warm) and, once its update check
    /// was done, paused so it uses no CPU.
    var launcherPaused: Bool { launcherRunning && status["launcher_paused"] == "1" }
    /// Wine is in use for something that maintenance (Wine swap, cleanup, update, uninstall) must wait for. silverctl
    /// decides: a pre-started launcher that only waits for Game Start doesn't count, it quits that one first.
    var wineBusy: Bool { status["wine_busy"] == "1" }
    var maintenanceBlocked: Bool { busy || wineBusy }
    var dlState: String { dl["state"] ?? "" }
    var downloading: Bool { ["downloading", "installing", "stalled"].contains(dlState) }
    var canPlay: Bool { loaded && wineReady && !game.isEmpty && !gameRunning && !downloading && !busy }
    var playedToday: Int { Int(status["playtime_today"] ?? "") ?? 0 }
    var playedTotal: Int { Int(status["playtime_total"] ?? "") ?? 0 }

    /// 메뉴 막대 맨 위 한 줄
    var menuStatusLine: String {
        let state = gameRunning ? String(localized: "게임 실행 중")
            : launcherPaused ? String(localized: "게임시작 준비됨")
            : launcherRunning ? String(localized: "공식 실행기 (뒤에서)")
            : running ? String(localized: "Wine 실행 중") : String(localized: "대기 중")
        return String(localized: "\(state) · 오늘 \(Fmt.duration(playedToday)) 플레이")
    }

    /// 3초마다: 받기 상태, 6초마다: 전체 상태. 받기가 끝나면 게임 실행 파일을 다시 찾아요.
    func poll() {
        tick += 1
        let before = dlState
        run(["download-status"], quiet: true) { out, _ in
            self.dl = Runner.parse(out)
            if self.dlState == "done" && (before != "done" || self.game.isEmpty) && !before.isEmpty {
                self.run(["find-exes"], quiet: true) { _, _ in self.refresh() }
            }
            self.tryWarm()
            self.tryPatchCheck()
        }
        if tick % 2 == 0 && !busy { run(["status"], quiet: true) { out, _ in self.applyStatus(Runner.parse(out)) } }
    }

    /// 새 상태를 받을 때마다: 게임이 켜지고 꺼진 순간, 자동 종료 알림, 자동 게임시작
    private func applyStatus(_ s: [String: String]) {
        guard !s.isEmpty else { return }
        let was = gameRunning, first = !statusLoaded, wasMissing = homeMissing
        status = s
        // 데이터 폴더를 옮겨 둔 외장 디스크가 빠져 있으면 한 번 알려요 (다시 연결하면 상태 확인에서 저절로 이어져요)
        if homeMissing && !wasMissing {
            notice = String(localized: "‘\(homeDisk)’ 디스크가 연결되어 있지 않아요. 게임과 Wine이 이 디스크에 있어서, 연결하기 전에는 게임을 켜거나 받을 수 없어요. 디스크를 연결하면 런처가 저절로 알아채고 이어서 쓸 수 있어요.")
            noticeActions = []
        }
        statusLoaded = true
        DiscordPresence.shared.update(gameRunning: gameRunning)
        if !first {
            if !was && gameRunning { gameStarted() }
            if was && !gameRunning { gameEnded() }
        }
        if let t = Double(s["auto_quit_at"] ?? ""), t > UserDefaults.standard.double(forKey: "autoQuitSeen") {
            UserDefaults.standard.set(t, forKey: "autoQuitSeen")
            if !first {
                showNotice(String(localized: "게임이 멈춰서 자동으로 껐어요. 문제 보고를 보내 주면 원인을 찾는 데 도움이 돼요."),
                           action: String(localized: "문제 보고…")) { self.makeReport() }
            }
        }
        if !autoPlayChecked {
            autoPlayChecked = true
            if UserDefaults.standard.bool(forKey: "autoPlay") && canPlay { play() }
        }
        // A new Silver Wine replaces the old one in place, but only while nothing runs: no task, game, official
        // launcher or other Wine process. Tried once per app launch; Settings > Wine can retry.
        if runtimeUpdate && !runtimeUpdateTried && !busy && !wineBusy && !downloading {
            runtimeUpdateTried = true
            updateRuntime()
        }
        tryWarm()
    }

    // MARK: 공식 실행기 미리 켜 두기
    private var windowOpen = false
    /// The user is looking at the official launcher (they may close it with its own button), quit it, or stopped
    /// Wine: no pre-start, so it doesn't come back behind their back. Hiding it again, Game Start or reopening the
    /// window lifts this.
    private var warmBlocked = false
    private var warmTried = Date.distantPast
    /// While the window is open, keeps the hidden official launcher pre-started so Game Start only has to press its
    /// Start button (setting launcher_warm). Checked on every poll: it starts one when none runs and the game could
    /// start right now, at most once a minute. silverctl pauses it once its update check is done, and quits it when
    /// the window closes or this app quits (it watches the app's pid).
    private func tryWarm() {
        // Only with the game fully there ("done"): a half-finished download left behind would keep the launcher busy
        // and Game Start greyed out.
        guard windowOpen, !warmBlocked, canPlay, !launcherRunning, dlState == "done", settings["launcher_warm"] != "0",
              !(runtimeUpdate && !runtimeUpdateTried), warmTried.timeIntervalSinceNow < -60 else { return }
        warmTried = Date()
        run(["launcher-warm", String(ProcessInfo.processInfo.processIdentifier)], quiet: true) { _, _ in self.poll() }
    }
    func windowOpened() { windowOpen = true; warmBlocked = false; tryWarm() }
    private var windowClosedAt: Date?   // 창을 닫은 때 (메뉴 막대에만 있는 동안의 패치 확인에 써요)

    // MARK: 게임 패치 자동 확인
    static let patchCheckKey = "autoPatchCheck"
    static let patchCheckInterval: TimeInterval = 6 * 3600
    /// Window closed but the app still running (menu bar icon): every 6 hours, on AC power, opens the hidden official
    /// launcher once so it downloads a patch if there is one (it quits by itself after 5 minutes when there is
    /// nothing to get). With the window open the pre-started launcher already checks.
    private func tryPatchCheck() {
        let d = UserDefaults.standard
        guard !windowOpen, let closed = windowClosedAt, closed.timeIntervalSinceNow < -60,
              d.object(forKey: Self.patchCheckKey) as? Bool ?? true, canPlay, !launcherRunning,
              dlState == "done", !wineBusy, Power.onAC,
              Date().timeIntervalSince1970 - d.double(forKey: "lastPatchCheck") > Self.patchCheckInterval else { return }
        d.set(Date().timeIntervalSince1970, forKey: "lastPatchCheck")
        run(["game-update"], quiet: true) { _, _ in self.poll() }
    }
    /// Closing the launcher window without a game quits a pre-started official launcher too.
    func windowClosed() {
        windowOpen = false; windowClosedAt = Date()
        run(["launcher-quit", "--warm"], quiet: true) { _, _ in self.poll() }
    }
    /// Stops every Wine process, the game too. No pre-start until the window opens again.
    func stopWine() { warmBlocked = true; run(["stop"]) }
    /// 고치기: 남은 Wine 프로세스를 끄고 Wine, Windows 환경 설정, 그래픽 파일을 다시 맞춰요 (게임 파일은 그대로)
    func repair() {
        warmBlocked = true
        run(["repair"]) { _, ok in
            self.warmBlocked = false
            if ok { self.showNotice(String(localized: "다 고쳤어요. 하던 걸 다시 해 보세요. 그래도 안 되면 ‘문제 보고…’로 알려 주세요.")) }
        }
    }

    /// 기본/저사양 Wine을 고르면 설정을 바꾸고 그 Wine으로 그 자리에서 바꿔요 (받은 압축 파일이 있으면 그걸 써요)
    func setRuntimeFlavor(_ f: String) {
        guard f != (status["runtime_flavor"] ?? "standard") else { return }
        status["runtime_flavor"] = f
        run(["set", "runtime_flavor", f]) { _, ok in if ok { self.updateRuntime() } else { self.refresh() } }
    }
    /// Installs this version's Silver Wine in place of the current Wine (download, checksum, swap).
    func updateRuntime() {
        let latest = runtimeLatest
        run(["install-runtime"]) { _, ok in
            self.showNotice(ok ? String(localized: "Wine을 새 실버 와인으로 바꿨어요: \(latest)")
                               : String(localized: "새 Wine을 받지 못했어요. 설정 > Wine에서 다시 해 볼 수 있어요."))
        }
    }

    // MARK: 게임 전후
    /// 숨긴 공식 실행기가 게임을 켜요 (게임이 실행기의 일회용 실행 확인 값을 요구해서). silverctl이 게임 창이 뜰 때까지
    /// 단계를 보내서 카드에 진행이 보여요. 실행기가 게임 대신 업데이트를 받기 시작하면 알려요.
    func play() {
        warmBlocked = false
        run(["play"]) { out, _ in
            if Runner.parse(out)["play_result"] == "download" {
                self.showNotice(String(localized: "업데이트를 받는 중이에요. 다 받으면 게임시작을 다시 눌러 주세요."))
            }
        }
    }

    private func gameStarted() { bringGameForward(tries: 45) }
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
        switch UserDefaults.standard.string(forKey: "afterGame") ?? "restore" {
        case "quit": NSApp.terminate(nil)
        case "restore": showMainWindow()
        default: break
        }
    }
    func showMainWindow() {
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
    func showNotice(_ text: String, actions: [(title: String, run: () -> Void)]) {
        noticeActions = actions
        notice = text
    }

    // MARK: 문제 보고, 플레이 시간
    func makeReport() {
        run(["report", "--app", appPath], quiet: true) { out, _ in
            guard let path = Runner.parse(out)["report"],
                  let text = try? String(contentsOfFile: path, encoding: .utf8) else {
                self.showNotice(String(localized: "문제 보고서를 만들지 못했어요."))
                return
            }
            self.report = ReportDraft(title: "Problem report (v\(self.appVersion))", text: text, path: path)
        }
    }
    func loadPlaytime() {
        run(["playtime"], quiet: true) { out, _ in self.playtime = Runner.parse(out) }
    }

    // MARK: 저장 공간
    // MARK: 게임 그래픽 프리셋, 설정 백업
    func applyPreset(_ p: String) {
        run(["preset", p]) { _, ok in
            self.loadBackups()
            if ok { self.showNotice(String(localized: "그래픽 설정을 바꿨어요. 다음에 게임을 켜면 적용돼요. 이전 설정은 백업해 뒀어요.")) }
        }
    }
    /// 게임의 HDR 출력을 켜고 꺼요. HDR은 DXMT 엔진에서만 나가서, D3DMetal이면 DXMT로 바꿀지 물어요.
    func setHDR(_ on: Bool) {
        hdrOn = on
        run(["hdr", on ? "on" : "off"]) { _, ok in   // run이 끝나면 refresh는 알아서 해요
            self.loadBackups()
            // 지금 쓰는 엔진(status, D3DMetal이 없으면 DXMT)과 설정 둘 다 DXMT가 아닐 때만 물어요
            let usesDXMT = self.settings["engine"] == "dxmt" || (self.status["engine"] ?? "").hasPrefix("dxmt")
            guard ok, on, !usesDXMT else { return }
            self.showNotice(String(localized: "HDR은 DXMT 엔진에서만 나와요. 엔진을 DXMT(DX11)로 바꿀까요?"),
                            action: String(localized: "DXMT로 바꾸기")) {
                guard !self.busy, !self.gameRunning, self.wineReady else { return }   // 엔진 고르기와 같은 조건
                self.settings["engine"] = "dxmt"; self.settings["dx"] = "11"
                self.run(["engine", "dxmt"]) { _, ok in if ok { self.run(["set", "dx", "11"], quiet: true) } }
            }
        }
    }
    func loadBackups() {
        run(["hdr"], quiet: true) { out, _ in self.hdrOn = Runner.parse(out)["hdr"] == "1" }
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
        }
    }
    func moveHome(_ target: String) {
        run(["move-home", target]) { _, ok in
            if ok { self.showNotice(String(localized: "데이터 폴더를 옮겼어요.")) }
            self.loadStorage()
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
            self.showNotice(String(localized: "저장 공간이 모자라요. 남은 공간은 \(Fmt.bytes(n[0]))인데 게임을 받으려면 \(Fmt.bytes(n[1]))가 필요해요 (공식 PC 요구 사양 \(n[2])GiB). 공간을 비우거나 설정 > 고급 > 데이터 폴더에서 외장 디스크로 옮겨 주세요."),
                            actions: [(String(localized: "다른 디스크로 옮기기…"), { self.settingsTabRequest = 4 }),
                                      (String(localized: "그래도 받기"), { self.runDownload(args + ["--force"], then: then) })])
        }
    }
    /// 공식 실행기를 창 없이 띄워 게임을 받거나 패치해요
    func gameUpdate() { runDownload(["game-update"]) { _, _ in self.poll() } }
    /// 다운로드 단추: 공식 실행기가 없으면 설치 파일(다운로드 폴더에 없으면 공식 사이트에서 받아요)로 설치하고, 이어서
    /// 공식 실행기가 뒤에서 게임을 받아요. 설치는 끝났는데 실행 파일을 못 찾았으면 notFound를 불러요.
    func getGame(notFound: @escaping () -> Void) {
        runDownload(["get-game"]) { out, ok in
            self.refresh { if ok && out.contains("launcher_missing=1") && !self.hasGame { notFound() } }
            self.poll()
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

    /// 설치 파일을 돌리고, 끝나고도 실행 파일을 못 찾았으면 notFound를 불러요.
    func install(_ path: String?, notFound: @escaping () -> Void) {
        var exe = path
        if exe == nil || exe!.isEmpty {
            exe = pick(folder: false, types: [Runner.exeType], prompt: String(localized: "받아 둔 실버 팰리스 설치 파일(.exe)"),
                       start: NSHomeDirectory() + "/Downloads")
        }
        guard let exe else { return }
        run(["install", exe]) { _, _ in self.refresh { if !self.hasGame { notFound() } } }
    }
    func linkGame() {
        if let p = pick(folder: true, prompt: String(localized: "윈도우에서 받아 둔 실버 팰리스 폴더")) { run(["link-game", p]) }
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
    func probe() {
        run(["probe"]) { out, _ in
            if let line = out.split(separator: "\n").last(where: { $0.hasPrefix("probe verdict=") }),
               let v = line.split(separator: " ").first(where: { $0.hasPrefix("verdict=") }) {
                self.verdict = String(v.dropFirst("verdict=".count))
            }
        }
    }
    func binding(_ k: String) -> Binding<String> {
        Binding(get: { self.settings[k] ?? "" },
                set: { v in self.settings[k] = v; self.run(k == "engine" ? ["engine", v] : ["set", k, v]) })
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
    case stop, showLauncher, log, moveDisk, graphics, retry
    init?(key k: String) {
        if k.contains("끈 뒤에") { self = .stop }                                        // l10n: ignore
        else if k.contains("‘실행기 보기’") { self = .showLauncher }                      // l10n: ignore
        else if k.contains("‘기록’") { self = .log }                                     // l10n: ignore
        else if k.hasPrefix("공간이 모자라요") { self = .moveDisk }                        // l10n: ignore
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
        ProcessInfo.processInfo.environment["SILVER_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Silver Palace Launcher")
    }
    var cache: URL { home.appendingPathComponent("cache/art/official") }

    /// The official manifest's language key for the launcher's current language (see Language.swift).
    static func preferredLang() -> String { AppLanguage.current.officialCode }

    /// 공식 실행기의 template 폴더 (Wine 사용자 이름은 crossover 등으로 달라요)
    func templateDir() -> URL? {
        let users = home.appendingPathComponent("prefix/drive_c/users")
        let fm = FileManager.default
        for u in (try? fm.contentsOfDirectory(atPath: users.path)) ?? [] {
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
        let base = ProcessInfo.processInfo.environment["SILVER_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Silver Palace Launcher")
        return base.appendingPathComponent("cache/art/site")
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
    @State var askExe = false
    @StateObject var official = OfficialArt()
    /// 배경으로 공식 사이트 영상을 틀지 (기본은 공식 실행기 그림)
    @AppStorage("backgroundVideo") var motionBackground = false
    @Environment(\.openWindow) private var openWindow

    static let width: CGFloat = 960
    /// 창 전체(제목 막대 28pt + 내용)가 그림(960x540)보다 artTop만큼만 길게 맞춘 높이예요. 그림이 창 위아래 끝까지 닿아요.
    static let heroHeight: CGFloat = artTop + 540 - 28 - 150
    /// 그림을 창 맨 위에서 이만큼 내려 그려요: 그림 왼쪽 위의 로고가 창 버튼(빨강·노랑·초록) 아래로 비켜나요.
    /// 그 틈은 그림 윗부분을 거울처럼 비춰 채워서 띠가 보이지 않아요.
    static let artTop: CGFloat = 8
    static let barHeight: CGFloat = 124   // 아래 막대 (빈 줄 없이 낮게; 그만큼 그림 아래쪽 빈 부분이 잘려요)

    enum Primary { case loading, missing, busy, setup, install, download, downloading, play, running }
    var primary: Primary {
        if !r.loaded { return .loading }
        if r.homeMissing { return .missing }
        if r.busy { return .busy }
        if !r.wineReady { return .setup }
        if !r.hasGame { return .install }
        if r.gameRunning { return .running }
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
        .background(WindowAccessor { w in if let w { r.window = w } })
        .onAppear {
            r.openMainWindow = { openWindow(id: "main") }; r.start(); r.windowOpened()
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
        .sheet(isPresented: $showLog) { LogSheet(r: r) }
        .sheet(isPresented: $r.showUpdate) { UpdateSheet(r: r, art: official.background) }
        .sheet(item: $r.report) { d in ReportSheet(r: r, draft: d) }
        .alert("설치된 실행 파일을 찾지 못했어요", isPresented: $askExe) {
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
                Text("비공식").font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.white.opacity(0.14), in: Capsule())
                HStack(spacing: 6) {
                    Circle().fill(r.hung ? Ink.waiting : r.gameRunning ? Color.green : (r.launcherRunning ? Color.blue : (r.running ? Color.green : Color.gray)))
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
            Spacer()
            if r.hung {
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
            if !serverOpened {
                // 서버 오픈 카운트다운: 30초마다 다시 그려요
                TimelineView(.periodic(from: .now, by: 30)) { ctx in
                    if ctx.date < ServerOpen.date {
                        banner {
                            Image(systemName: "hourglass")
                            Text("서버 오픈까지 \(ServerOpen.left(from: ctx.date))").font(.system(size: 12, weight: .semibold))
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
            if let v = r.newVersion {
                banner {
                    Image(systemName: "arrow.down.circle.fill")
                    Text("새 런처 v\(v)이 있어요 (지금 v\(r.appVersion))").font(.system(size: 12, weight: .medium))
                    Button("변경 사항 보기") { r.showUpdate = true }
                    Button("나중에") { r.newVersion = nil }.buttonStyle(.link).tint(.white.opacity(0.8))
                }
            }
            if let e = r.lastError, !r.busy {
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
        .frame(width: Self.width, height: Self.heroHeight)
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
            if r.lastCommand != "play" { return nil }
            return ("고치기", { r.repair() })
        }
        switch fix {
        case .stop: return ("종료", { r.stopWine() })
        case .showLauncher: return ("실행기 보기", { r.launcherWindow(true) })
        case .log: return ("기록", { showLog = true })
        case .moveDisk: return ("다른 디스크로 옮기기…", { openSettings(tab: 4) })
        case .graphics: return ("그래픽 설정 열기", { openSettings(tab: 2) })
        case .retry:
            if r.lastCommand == nil { return nil }
            return ("다시 시도", { r.retryLast() })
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
            VStack(alignment: .leading, spacing: 5) {
                Text("실버 팰리스").font(.system(size: 28, weight: .bold)).silverTitle()
                Text(verbatim: subtitle)
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1).truncationMode(.middle)
                if !r.game.isEmpty {
                    Label { Text("오늘 \(Fmt.duration(r.playedToday)) · 모두 \(Fmt.duration(r.playedTotal))") } icon: { Image(systemName: "clock") }
                        .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.72))
                }
                // 영어·독일어처럼 글자가 길면 한 줄에 다 안 들어가요: 그때는 두 줄로 나눠서 막대가 창보다 넓어지지 않게 해요
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { launcherLinks; otherLinks }.fixedSize()
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 12) { launcherLinks }.fixedSize()
                        HStack(spacing: 12) { otherLinks }.fixedSize()
                    }
                }
                .buttonStyle(.link).font(.system(size: 12.5, weight: .medium)).tint(.white.opacity(0.92))
                .lineLimit(1)
            }
            .shadow(color: .black.opacity(0.5), radius: 3, y: 1)   // 아래 그러데이션이 옅어져서 글자에 그림자를 받쳐요
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                BigButton(title: primaryTitle, enabled: primaryEnabled, width: 208, fontSize: 21, action: primaryAction)
                Button { openSettings() } label: {
                    // 긴 말("Einstellungen" 등)은 한 줄 안에서 작아져요
                    Text("설정").font(.system(size: 16, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 6)
                        .frame(width: 72, height: 58)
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
        Button("게임 폴더") { r.run(["open-game"], quiet: true) }.disabled(!r.wineReady)
        Button("기록") { showLog = true }
    }

    /// 왼쪽 카드: 평소에는 준비 상태 네 줄, 작업 중에는 단계와 진행 막대
    var statusCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !r.busy && r.downloading {
                Text(verbatim: downloadTitle).font(.system(size: 13, weight: .bold)).lineLimit(1)
                ProgressView().progressViewStyle(.linear).tint(.white)
                Text(verbatim: downloadDetail)
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                Spacer(minLength: 0)
            } else if r.busy {
                Text(verbatim: r.stage.isEmpty ? String(localized: "작업 중") : r.stage).font(.system(size: 13, weight: .bold)).lineLimit(1)
                Group {
                    if let p = r.progress { ProgressView(value: p) } else { ProgressView() }
                }
                .progressViewStyle(.linear).tint(.white)
                Text(verbatim: r.stageDetail.isEmpty ? String(localized: "자세한 진행은 ‘기록’에서 볼 수 있어요") : r.stageDetail)
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                Spacer(minLength: 0)
            } else if r.game.isEmpty {
                firstRunSteps
            } else {
                // 메인 화면에는 쉬운 말만: 자세한 이름(Wine 판, D3DMetal 판, 게임 경로)은 마우스를 올리면 보여요
                Text("준비 상태").font(.system(size: 14, weight: .bold)).padding(.bottom, 1)
                row(r.wineReady ? .ready : .next, "실행 환경", r.wineReady ? String(localized: "준비됨") : String(localized: "준비 전"),
                    help: r.status["runtime"])
                row(r.gptkOK ? .ready : .warn, "그래픽", r.gptkOK ? String(localized: "준비됨") : String(localized: "기본 모드 · 설정 > 그래픽"),
                    help: r.gptkOK ? "D3DMetal \(r.status["d3dmetal"] ?? "")" : "DXMT (DX11)")
                row(.ready, "게임", String(localized: "설치됨"), help: r.game)
                row(r.gameRunning ? .ready : .later, "플레이",
                    String(localized: "오늘 \(Fmt.duration(r.playedToday)) · 모두 \(Fmt.duration(r.playedTotal))"))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .frame(width: 330, height: 106, alignment: .topLeading)
        .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.06)))
    }
    var downloadTitle: String {
        switch r.dlState {
        case "installing": String(localized: "게임 파일을 푸는 중")
        case "stalled": String(localized: "받기가 멈췄어요")
        default: String(localized: "게임 받는 중")
        }
    }
    var downloadDetail: String {
        let gb = r.dl["gb"] ?? "0", rate = r.dl["rate_mb"] ?? "0", parts = r.dl["parts"] ?? "0"
        switch r.dlState {
        case "stalled": return String(localized: "\(gb)GB에서 2분 넘게 그대로예요. ‘실행기 보기’로 공식 실행기를 확인해 주세요.")
        case "installing": return String(localized: "받은 \(parts)개 조각을 게임 폴더로 옮기고 있어요 · 남은 조각 \(gb)GB")
        default: return String(localized: "\(gb)GB 받음 · \(rate)MB/s · 조각 \(parts)개 · 공식 실행기가 뒤에서 받아요")
        }
    }
    func row(_ s: LampState, _ t: LocalizedStringKey, _ d: String, help: String? = nil) -> some View {
        HStack(spacing: 8) {
            Circle().fill(s.color.opacity(s == .later ? 0.4 : 1)).frame(width: 7, height: 7)
            Text(t).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                .frame(width: 70, alignment: .leading)
            Text(verbatim: d).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.65)).lineLimit(1).truncationMode(.middle)
        }
        .help(help ?? "")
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
            Text(verbatim: "\(current + 1)/3").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
        }
        .padding(.bottom, 1)
        step(lamp(0), "준비 시작", done[0] ? String(localized: "준비됨") : String(localized: "실행 환경 받기 · 약 295MB"))
        step(lamp(1), "공식 실행기", done[1] ? String(localized: "설치됨") : String(localized: "설치 창에서 약관에 동의해 주세요"))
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
            Text(verbatim: d).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).truncationMode(.tail)
        }
    }
    var subtitle: String {
        switch primary {
        case .loading: return String(localized: "확인하는 중…")
        case .missing: return String(localized: "데이터 폴더가 있는 디스크를 연결해 주세요: \(r.homeDisk)")
        case .busy: return r.stage.isEmpty ? String(localized: "작업 중이에요") : r.stage
        case .setup: return String(localized: "처음 한 번 실행 환경을 준비해요 (약 295MB)")
        case .install: return r.installer.isEmpty
            ? String(localized: "공식 사이트에서 설치 파일을 받아 공식 실행기를 설치하고, 이어서 게임(약 42GB)을 받아요")
            : String(localized: "받아 둔 실버 팰리스 설치 파일(.exe)") + ": " + short(r.installer)
        case .download: return String(localized: "공식 실행기가 창 없이 뒤에서 받아요 (약 42GB). 진행은 여기에 보여요.")
        case .downloading: return downloadDetail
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
        case .busy: r.progress.map { String(localized: "작업 중 \(Int($0 * 100))%") } ?? String(localized: "작업 중…")
        case .setup: String(localized: "준비 시작")
        case .install: r.installer.isEmpty ? String(localized: "다운로드") : String(localized: "게임 설치")
        case .download: String(localized: "게임 받기")
        case .downloading: r.dlState == "installing" ? String(localized: "설치 중…")
            : (r.dlState == "stalled" ? String(localized: "받기 멈춤") : String(localized: "받는 중 \(r.dl["gb"] ?? "0")GB"))
        case .play: String(localized: "게임시작")
        case .running: String(localized: "게임 실행 중")
        }
    }
    var primaryEnabled: Bool { [.setup, .install, .download, .play].contains(primary) }
    func primaryAction() {
        switch primary {
        case .setup: r.run(["setup"])
        case .install: r.getGame { askExe = true }
        case .download: r.gameUpdate()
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
                SettingsPanel(r: r, askExe: $askExe, motionBackground: $motionBackground, close: closeSettings, tab: $settingsTab)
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

struct LogSheet: View {
    @ObservedObject var r: Runner
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("기록").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("로그 폴더") { r.run(["logs"], quiet: true) }
                Button("지우기") { r.log = "" }.disabled(r.log.isEmpty)
                Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
            }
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
        }
        .padding(20)
        .frame(width: 720, height: 460)
        .foregroundStyle(Ink.silver)
        .background(Ink.ground)
    }
}

// MARK: - 설정 패널 (게임 / Wine / 그래픽 / 런처 / 고급)

struct SettingsPanel: View {
    @ObservedObject var r: Runner
    @Binding var askExe: Bool
    @Binding var motionBackground: Bool
    let close: () -> Void
    @Binding var tab: Int          // 메인 창이 열 칸을 정해요 (오류·알림의 해결 단추)
    @State var extraArgs = ""
    @State var askRollback = false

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
                VStack(spacing: 4) {
                    sideItem(0, "게임", "gamecontroller.fill")
                    sideItem(1, "Wine", "wineglass.fill")
                    sideItem(2, "그래픽", "sparkles")
                    sideItem(3, "런처", "macwindow")
                    sideItem(4, "고급", "slider.horizontal.3")
                    Spacer(minLength: 0)
                }
                .frame(width: 150)
                .padding(.leading, 12).padding(.bottom, 12)
                Group {
                    switch tab {
                    case 0: gameTab
                    case 1: wineTab
                    case 2: graphicsTab
                    case 3: launcherTab
                    default: advancedTab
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
        .onAppear { extraArgs = r.settings["extra_args"] ?? "" }
    }

    /// 왼쪽 항목: 고른 것은 밝은 회색 둥근 판
    func sideItem(_ id: Int, _ title: LocalizedStringKey, _ icon: String) -> some View {
        Button { tab = id } label: {
            HStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 12)).frame(width: 16)
                Text(title).font(.system(size: 13, weight: tab == id ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(tab == id ? Color.white : Color.white.opacity(0.55))
            .padding(.horizontal, 10).frame(height: 34)
            .background(tab == id ? Color.white.opacity(0.11) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
    }

    // 게임
    var gameTab: some View {
        Form {
            Section("설치된 게임") {
                LabeledContent("게임") { pathText(r.game) }
                LabeledContent("공식 실행기") { pathText(r.launcher) }
                HStack {
                    Button("설치 파일로 설치…") { close(); r.install(nil) { askExe = true } }
                    Button("게임 폴더 가져오기…") { r.linkGame() }
                }
                HStack {
                    Menu("실행 파일 직접 고르기") {
                        Button("게임 실행 파일…") { r.pickExe("game") }
                        Button("공식 실행기…") { r.pickExe("launcher") }
                    }.fixedSize()
                    Button("다시 찾기") { r.run(["find-exes"]) }
                    Button("Finder에서 보기") { r.run(["open-game"], quiet: true) }
                }
                if !r.installer.isEmpty {
                    Text(verbatim: String(localized: "받아 둔 실버 팰리스 설치 파일(.exe)") + ": " + short(r.installer))
                        .font(.caption).foregroundStyle(.secondary)
                }
                // 게임을 외장 SSD에 두려면 데이터 폴더째 옮겨요 (고급 > 데이터 폴더와 같은 기능)
                Button("다른 디스크로 옮기기…") { tab = 4 }
                    .help("데이터 폴더를 옮길 곳 (외장 SSD 등)")
            }
            .disabled(r.busy || !r.wineReady)
            Section("게임 폴더 검사") {
                LabeledContent("결과") { Text(verbatim: verdictLine).foregroundStyle(.secondary).multilineTextAlignment(.trailing) }
                Button(r.verdict == nil ? "검사하기" : "다시 검사") { r.probe() }.disabled(r.busy || !r.hasGame)
            }
            Section("실행") {
                LabeledContent("DirectX") {
                    Picker("DirectX", selection: r.binding("dx")) {
                        Text("자동").tag("auto"); Text(verbatim: "DX11").tag("11"); Text(verbatim: "DX12").tag("12")
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 180)
                }
                TextField("게임 인자", text: $extraArgs, prompt: Text("예: -windowed"))
                    .onSubmit { r.run(["set", "extra_args", extraArgs], quiet: true); r.settings["extra_args"] = extraArgs }
            }
        }
        .formStyle(.grouped)
    }
    var verdictLine: String {
        switch r.verdict {
        case "ok": String(localized: "막는 요소는 안 보여요")
        case "ace": String(localized: "텐센트 ACE가 있어요. ACE 패치가 든 실버 와인이 필요해요")
        case "maybe": String(localized: "EAC/BattlEye가 있어요. 켜 봐야 알 수 있어요")
        case "blocked": String(localized: "커널 안티치트가 있어서 Wine으로는 어려워요")
        default: String(localized: "엔진, DX11/DX12, 안티치트를 확인해요")
        }
    }

    // Wine
    var wineTab: some View {
        Form {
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
                if r.runtimeOK && !r.runtimeUpdate {
                    Button("실버 와인 다시 깔기") { r.updateRuntime() }.disabled(r.maintenanceBlocked)
                }
                LabeledContent("종류") {
                    Picker("종류", selection: Binding(get: { r.status["runtime_flavor"] ?? "standard" },
                                                     set: { r.setRuntimeFlavor($0) })) {
                        Text("기본").tag("standard")
                        Text("저사양").tag("lite")
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 180)
                    .disabled(r.maintenanceBlocked || r.status["runtime_lite"] != "1")
                }
                if r.status["runtime_lite"] != "1" {
                    Text("저사양 Wine은 아직 준비 중이에요.").font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text(verbatim: "Wine")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Wine은 실버 팰리스용으로 빌드한 실버 와인 하나만 써요 (CrossOver 26.3 소스 + DXMT, ACE 패치 포함). 새 판이 나오면 게임과 공식 실행기가 꺼져 있을 때 런처가 그 자리에서 바꿔요.")
                    Text("저사양은 게임에 덜 쓰는 부분을 덜어 낸 가벼운 판이라 사양이 낮은 맥에서 더 가볍게 돌아요. 바꾸면 게임과 공식 실행기를 끈 뒤에 Wine을 그 자리에서 바꿔 끼우고, 문제가 있으면 언제든 기본으로 돌아갈 수 있어요.")
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Section("도구") {
                HStack {
                    Button("winecfg") { r.run(["winecfg"], quiet: true) }
                    Button("Wine 터미널") { r.run(["wine-terminal"], quiet: true) }
                    Button("C 드라이브") { r.run(["open-c"], quiet: true) }
                }.disabled(!r.wineReady)
                HStack {
                    Button("모든 Wine 끄기") { r.stopWine() }
                    Button("로그 폴더") { r.run(["logs"], quiet: true) }
                    if !r.wineReady { Button("Wine 준비하기") { r.run(["setup"]) }.disabled(r.busy) }
                }
            }
        }
        .formStyle(.grouped)
    }

    // 그래픽
    func presetButton(_ title: LocalizedStringKey, _ p: String) -> some View {
        Button { r.applyPreset(p) } label: { Text(title).frame(maxWidth: .infinity) }
            .controlSize(.large)
            .disabled(r.busy || r.gameRunning || r.game.isEmpty)
            .help(r.gameRunning ? "게임을 끈 뒤에 바꿀 수 있어요" : "")
    }
    var graphicsTab: some View {
        Form {
            Section("그래픽 엔진") {
                LabeledContent("엔진") {
                    Picker("엔진", selection: r.binding("engine")) {
                        Text(verbatim: "D3DMetal").tag("d3dmetal"); Text(verbatim: "DXMT").tag("dxmt")
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 180).disabled(r.busy || !r.wineReady)
                }
                Text((r.settings["engine"] ?? "d3dmetal") == "dxmt" ? "DXMT는 DX11만 돼요. 게임 탭에서 DirectX를 DX11로 맞춰요." : "D3DMetal은 DX11, DX12 둘 다 돼요.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("MetalFX 업스케일러 (DLSS)", isOn: r.toggle("metalfx"))
                    .disabled((r.settings["engine"] ?? "d3dmetal") != "d3dmetal")
                Text("켜면 게임의 안티에일리어싱 목록에 DLSS가 생기고, DLSS가 Apple의 MetalFX 업스케일러로 돌아가요. ACE가 이를 어떻게 보는지는 아직 몰라요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                LabeledContent("D3DMetal") {
                    HStack {
                        Text(verbatim: r.gptkOK ? String(localized: "버전 \(r.status["d3dmetal"] ?? "")") : String(localized: "없음"))
                            .foregroundStyle(.secondary)
                        Button("Apple에서 받기") { NSWorkspace.shared.open(Runner.gptkPage) }
                            .help("Apple 개발자 사이트의 내려받기 목록을 열어요 (Apple 계정으로 로그인)")
                        Button(r.gptkOK ? "다시 가져오기…" : "가져오기…") { r.importGPTK() }.disabled(r.busy)
                    }
                }
                Text("1. ‘Apple에서 받기’로 ‘Evaluation environment for Windows games’ 디스크 이미지를 받아요. 2. ‘가져오기…’를 누르고 받은 파일을 골라요 (디스크 이미지를 열어 두었으면 바로 가져와요).")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Section {
                HStack(spacing: 8) {
                    presetButton("조용히", "quiet")
                    presetButton("균형", "balanced")
                    presetButton("성능", "performance")
                }
                Toggle("배터리일 때는 ‘조용히’로 켜기", isOn: r.toggle("power_preset"))
                HStack {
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
                VStack(alignment: .leading, spacing: 4) {
                    Text("조용히: 60 FPS, 낮은 품질 (팬 소리가 작아요) · 균형: 60 FPS, 중간 품질 · 성능: 120 FPS, 높은 품질")
                    Text("게임 메뉴에서 바꾸는 것과 같은 설정 파일(GameUserSettings.ini)의 프레임 제한과 품질 단계만 바꾸고, 해상도·안티에일리어싱·프레임 생성은 그대로 둬요. 게임 프로그램 파일은 건드리지 않아요. 게임이 꺼져 있을 때만 바꾸고, 바꾸기 전 설정은 백업해 둬요. 배터리로 켰다가 전원을 연결하고 다시 켜면 원래 설정으로 돌아가요.")
                }
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Section {
                Toggle("HDR 출력 (실험)", isOn: Binding(get: { r.hdrOn }, set: { r.setHDR($0) }))
                    .disabled(r.busy || r.gameRunning || r.game.isEmpty)
            } header: {
                Text(verbatim: "HDR")
            } footer: {
                Text("게임 메뉴의 HDR 출력과 같은 설정 파일(GameUserSettings.ini) 값 하나만 바꿔요. 아직 타이틀 화면에서는 달라지는 점이 없어요(게임이 HDR 화면을 만들지 않았어요). 서버가 열린 뒤 게임 안 그래픽 메뉴에서만 켜질 수도 있어요. HDR은 DXMT 엔진에서만 나오고, 게임이 꺼져 있을 때만 바꾸며, 바꾸기 전 설정은 백업해 둬요.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Section("화면") {
                Toggle("Retina 해상도 (선명하지만 더 무거워요)", isOn: r.toggle("retina"))
                Toggle("Metal HUD (FPS와 GPU 시간 표시)", isOn: r.toggle("metal_hud"))
            }
            Section {
                Toggle("게임하는 동안 macOS 게임 모드 켜기", isOn: r.toggle("game_mode_force"))
                    .disabled(r.settings["game_mode_tool"] != "1")
            } header: {
                Text("성능")
            } footer: {
                Text(r.settings["game_mode_tool"] == "1"
                     ? "게임 모드는 CPU와 GPU를 게임에 먼저 주고 컨트롤러와 에어팟의 지연을 줄여요. Wine 게임은 macOS가 알아보지 못할 때가 많아서 게임하는 동안만 강제로 켜고, 끝나면 원래대로 돌려놔요."
                     : "게임 모드를 강제로 켜려면 Xcode가 있어야 해요 (Xcode에 든 gamepolicyctl을 써요).")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .disabled(r.busy)
        .onAppear { r.loadBackups() }
    }

    // 런처
    @AppStorage("afterGame") var afterGame = "restore"
    @AppStorage("autoPlay") var autoPlay = false
    @AppStorage("menuBarIcon") var menuBarIcon = true
    @AppStorage("hotkeys") var hotkeys = true
    @AppStorage("autoUpdateCheck") var autoUpdateCheck = true
    @AppStorage("discordPresence") var discordPresence = true   // DiscordPresence.enabledKey
    @AppStorage("autoPatchCheck") var autoPatchCheck = true   // Runner.patchCheckKey
    @AppStorage("gameLanguageFollows") var gameLanguageFollows = true   // AppLanguage.followGameKey
    func seconds(_ k: String) -> Int { Int(r.playtime[k] ?? "") ?? 0 }

    var launcherTab: some View {
        Form {
            Section {
                LanguageSettingRow()
                Toggle("게임 언어도 같이 바꾸기", isOn: $gameLanguageFollows)
                    .onChange(of: gameLanguageFollows) { _, _ in r.syncGameLang() }
            } header: {
                Text("언어")
            } footer: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("바꾸면 런처를 다시 열어요.")
                    Text("게임 안 글자 언어를 런처 언어에 맞춰요. 게임이 꺼져 있을 때 바뀌고, 음성은 그대로예요.")
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Picker("게임이 끝나면", selection: $afterGame) {
                    Text("런처 다시 띄우기").tag("restore")
                    Text("런처 끄기").tag("quit")
                    Text("그대로 두기").tag("none")
                }
                Toggle("런처를 열면 바로 게임시작", isOn: $autoPlay)
                Toggle("런처를 열면 공식 실행기 미리 켜 두기", isOn: r.toggle("launcher_warm"))
                Toggle("게임 창이 뜨면 공식 실행기 끄기", isOn: r.toggle("launcher_close"))
                Toggle("게임 패치 자동 확인", isOn: $autoPatchCheck)
            } header: {
                Text("게임할 때")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("게임이 켜지면 런처 창은 Dock으로 내려가요 (‘그대로 두기’를 고르면 그대로 있어요).")
                    Text("미리 켜 두면 게임시작이 빨라져요. 공식 실행기는 창 없이 켜져 업데이트를 확인한 뒤 멈춰 있어서 CPU를 쓰지 않고, 런처를 닫으면 같이 꺼져요.")
                    Text("공식 실행기를 끄지 않으면 게임하는 동안 CPU 코어 하나를 계속 써요.")
                    Text("패치 자동 확인: 런처 창을 닫고 메뉴 막대에만 있을 때 6시간마다, 전원이 연결되어 있으면 공식 실행기를 창 없이 잠깐 켜서 패치가 있으면 받아요.")
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("메뉴 막대에 아이콘 보이기", isOn: $menuBarIcon)
                Toggle("단축키 쓰기", isOn: $hotkeys)
                    .onChange(of: hotkeys) { _, _ in HotKeys.shared.apply() }
                if DiscordPresence.available {
                    Toggle("디스코드에 ‘플레이 중’ 표시", isOn: $discordPresence)
                        .onChange(of: discordPresence) { _, _ in DiscordPresence.shared.update(gameRunning: r.gameRunning) }
                        .help("디스코드 앱이 켜져 있으면 게임하는 동안 프로필에 실버 팰리스를 하고 있다고 보여 줘요")
                }
                LabeledContent("게임 스크린샷") { Text(verbatim: "⌘⇧9").foregroundStyle(.secondary) }
                LabeledContent("게임 강제 종료") { Text(verbatim: "⌃⌥⌘G").foregroundStyle(.secondary) }
                Button("스크린샷 폴더 열기") { Screenshot.openFolder() }
            } header: {
                Text("메뉴 막대와 단축키")
            } footer: {
                Text("아이콘이 있으면 창을 닫아도 런처가 메뉴 막대에 남아요. 스크린샷은 게임 창만 찍어 사진 > Silver Palace 폴더에 저장해요. 처음 한 번 화면 녹화 권한을 물어봐요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("플레이 시간") {
                LabeledContent("오늘") { Text(verbatim: Fmt.duration(seconds("playtime_today"))).foregroundStyle(.secondary) }
                LabeledContent("최근 7일") { Text(verbatim: Fmt.duration(seconds("playtime_week"))).foregroundStyle(.secondary) }
                LabeledContent("모두") { Text(verbatim: Fmt.duration(seconds("playtime_total"))).foregroundStyle(.secondary) }
                LabeledContent("플레이 횟수") { Text(verbatim: String(seconds("playtime_sessions"))).foregroundStyle(.secondary) }
            }
            Section {
                Toggle("배경을 공식 사이트 영상으로", isOn: $motionBackground)
            } header: {
                Text("배경")
            } footer: {
                Text("끄면 공식 실행기와 같은 배경 그림을 써요. 영상은 켤 때 공식 사이트에서 받아 이 맥에만 저장하고, 게임 중에는 멈춰요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("지금 버전") { Text(verbatim: "v\(r.appVersion)").foregroundStyle(.secondary) }
                Toggle("켤 때 새 버전 확인", isOn: $autoUpdateCheck)
                HStack {
                    Button("지금 확인") { r.checkUpdate(force: true) }.disabled(r.busy)
                    if let v = r.newVersion {
                        Button("v\(v) 으로 업데이트") { r.showUpdate = true }.disabled(r.maintenanceBlocked)
                    }
                }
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
            } header: {
                Text("런처 업데이트")
            } footer: {
                Text("GitHub 릴리스에서 새 런처를 받아 체크섬과 서명을 확인한 뒤 바꾸고 다시 열어요. 바꾸기 전 버전은 하나 남겨 둬서 문제가 생기면 되돌릴 수 있어요. 게임 업데이트는 공식 실행기가 해요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { r.loadPlaytime(); r.checkRollback() }
    }

    // 고급
    var advancedTab: some View {
        Form {
            Section {
                Toggle("왼쪽 Command 키를 Ctrl로 쓰기", isOn: r.toggle("left_cmd_ctrl"))
                Toggle("게임 안 글자 입력 보정 (한글·일본어·중국어)", isOn: r.toggle("game_hangul"))
            } header: {
                Text("입력")
            } footer: {
                Text("게임에서 한글 같은 조합형 글자가 자모로 풀려 나오면 켜 두세요. 맥 입력기가 글자를 다 만든 뒤에 게임에 넘겨요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("멈춘 게임 자동 종료", isOn: r.toggle("auto_quit"))
                HStack {
                    Button("런처 고치기") { r.repair() }.disabled(r.busy || r.gameRunning)
                    Button("문제 보고…") { r.makeReport() }
                }
            } header: {
                Text("문제 해결")
            } footer: {
                Text("게임 창이 맨 앞에 있는데 30초 넘게 아무 반응이 없으면 멈춘 것으로 봐요. 자동 종료를 켜면 1분 더 기다린 뒤에 꺼요. 문제 보고는 개인 정보를 가린 영어 보고서로 GitHub 이슈를 열어요. 런처 고치기는 남은 Wine 프로세스를 끄고 Wine, Windows 환경 설정, 그래픽 파일을 다시 맞춰요 (게임 파일은 건드리지 않아요).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("tpshell 호환 처리 (실버 와인)", isOn: r.toggle("tpshell")).disabled(!r.aceBuiltin)
                Text("켜면 텐센트 보호 셸이 찾는 ntdll 함수 두 개 대신 쓸 함수를 넘겨줘요. ACE가 이를 변조로 보면 계정이 정지될 수 있어요.")
                    .font(.caption).foregroundStyle(Ink.waiting)
                    .fixedSize(horizontal: false, vertical: true)
                Text(r.aceBuiltin ? "이 Wine에는 ACE 패치가 처음부터 들어 있어서 따로 켜고 끄지 않아요." : "지금 Wine에는 ACE 패치가 없어요. 설정 > Wine에서 실버 와인으로 바꿔 주세요.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: {
                Text("안티치트")
            }
            StorageSections(r: r)
        }
        .formStyle(.grouped)
        .onAppear { r.loadStorage() }
    }
    func pathText(_ p: String) -> some View {
        Text(verbatim: p.isEmpty ? String(localized: "없음") : (p as NSString).lastPathComponent)
            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(p)
    }
}

@main
struct SilverPalaceLauncherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @ObservedObject var r = Runner.shared
    @AppStorage("menuBarIcon") var menuBarIcon = true

    var body: some Scene {
        Window(Text(verbatim: "Silver Palace Launcher"), id: "main") {   // 앱 이름은 모든 언어에서 영어 (사용자 결정)
            ContentView(r: r).firstRunLanguage()
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        MenuBarExtra(isInserted: $menuBarIcon) {
            MenuBarContent(r: r)
        } label: {
            Image(systemName: r.hung ? "exclamationmark.triangle.fill" : (r.gameRunning ? "gamecontroller.fill" : "gamecontroller"))
        }
    }
}
