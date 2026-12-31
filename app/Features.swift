// Launcher features ported from the Azur Promilia launcher: menu bar icon, global hotkeys (game screenshot,
// force quit), after-game behavior, problem reports, release notes and rollback, storage (move, clean, uninstall).
// Everything the user reads goes through Localizable.strings (keys are the Korean source strings).
import SwiftUI
import AppKit
import Carbon.HIToolbox
import UserNotifications

// MARK: - silverctl messages

/// silverctl prints its messages as "@template<US>arg<US>arg" when SILVER_UI=1 (see fmt() in silverctl.sh).
/// The template is the Korean source string, so it is also the Localizable.strings key; %s becomes %@.
/// Arguments that are keys themselves (for example "켜짐") are translated too.
enum L10n {
    static func message(_ s: String) -> String {
        guard s.hasPrefix("@") else { return s }
        var parts = s.dropFirst().components(separatedBy: "\u{1F}")
        let key = parts.removeFirst().replacingOccurrences(of: "%s", with: "%@")
        return format(lookup(key), parts.map(lookup))
    }
    static func lookup(_ k: String) -> String {
        k.isEmpty ? k : Bundle.main.localizedString(forKey: k, value: k, table: nil)
    }
    /// printf-style formatting that never crashes: %@ %s %d %ld %lld (also positional %1$@) take the next
    /// argument as text, %% is a percent sign, and a missing argument becomes empty.
    static func format(_ f: String, _ args: [String]) -> String {
        var out = "", next = 0
        let c = Array(f)
        var i = 0
        while i < c.count {
            guard c[i] == "%", i + 1 < c.count else { out.append(c[i]); i += 1; continue }
            if c[i + 1] == "%" { out.append("%"); i += 2; continue }
            var j = i + 1, digits = ""
            while j < c.count, c[j].isASCII, c[j].isNumber { digits.append(c[j]); j += 1 }
            var position: Int?
            if !digits.isEmpty, j < c.count, c[j] == "$" { position = Int(digits); j += 1 } else { j = i + 1 }
            while j < c.count, c[j] == "l" { j += 1 }
            guard j < c.count, "@sdi".contains(c[j]) else { out.append("%"); i += 1; continue }
            let index: Int
            if let p = position { index = p - 1 } else { index = next; next += 1 }
            if index >= 0 && index < args.count { out += args[index] }
            i = j + 1
        }
        return out
    }
}

/// Durations and sizes in the launcher's language.
enum Fmt {
    static func duration(_ seconds: Int) -> String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .abbreviated
        f.allowedUnits = seconds >= 3600 ? [.hour, .minute] : [.minute]
        f.zeroFormattingBehavior = seconds >= 3600 ? .dropAll : .default
        return f.string(from: TimeInterval(max(0, seconds) / 60 * 60)) ?? "0"
    }
    static func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
    static func bytes(_ s: String?) -> String { bytes(Int64(s ?? "") ?? 0) }
    /// Memory sizes count in 1024s, like Activity Monitor (file sizes above count in 1000s, like Finder).
    static func memory(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .memory) }
}

// MARK: - Server open countdown

/// The official servers open on 2026-12-14 at 12:00 KST (03:00 UTC). Until then the main window shows a countdown,
/// and the user can ask for a notification at that time. Permission is asked only when they press the button.
enum ServerOpen {
    static let date = Date(timeIntervalSince1970: 1_797_217_200)   // 2026-12-14 03:00:00 UTC
    static let alertKey = "serverOpenAlert"
    static let requestID = "server-open"

    /// Time left, like "1d 6h" / "1일 6시간", or with exact, "37h 5m 12s" / "37시간 5분 12초", in the app's language
    static func left(from now: Date, exact: Bool = false) -> String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .abbreviated
        if exact {
            f.allowedUnits = [.hour, .minute, .second]
            f.zeroFormattingBehavior = [.pad, .dropLeading]   // 0분도 보여서 글자 수가 흔들리지 않아요
        } else {
            f.allowedUnits = [.day, .hour, .minute]
            f.maximumUnitCount = 2
        }
        return f.string(from: max(exact ? 1 : 60, date.timeIntervalSince(now).rounded(.down))) ?? ""
    }
    /// The opening time in this Mac's time zone, like "Dec 14 (Sun) 12:00"
    static var localTime: String {
        date.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated).hour().minute())
    }

    /// Turns the notification on or off and returns whether it is on. Turning it on asks macOS for permission
    /// the first time.
    @MainActor static func setAlert(_ on: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        var granted = false
        if on {
            granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            if granted { await schedule() }
        } else {
            center.removePendingNotificationRequests(withIdentifiers: [requestID])
        }
        UserDefaults.standard.set(granted, forKey: alertKey)
        return granted
    }
    /// Adds the notification again (same id, so never twice) when the user had turned it on
    static func reschedule() async {
        guard UserDefaults.standard.bool(forKey: alertKey), Date() < date else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus == .authorized else { return }
        await schedule()
    }
    private static func schedule() async {
        guard Date() < date else { return }
        let c = UNMutableNotificationContent()
        c.title = String(localized: "실버 팰리스 서버가 열렸어요")
        c.body = String(localized: "런처에서 게임시작을 눌러 접속해 보세요.")
        c.sound = .default
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let req = UNNotificationRequest(identifier: requestID, content: c,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
        try? await UNUserNotificationCenter.current().add(req)
    }
}

// MARK: - macOS notifications

/// Banners for things that happen while the launcher sits in the background: a game update finished, a new
/// maintenance or update notice, the power source changed the graphics preset, a screenshot was saved. macOS asks
/// for permission the first time one is sent. A click on a screenshot banner shows the file in Finder; the others open
/// the launcher window (AppDelegate).
@MainActor
enum GameAlerts {
    static let enabledKey = "gameAlerts"
    static let screenshotKey = "screenshotAlerts"
    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
    static var screenshots: Bool { UserDefaults.standard.object(forKey: screenshotKey) as? Bool ?? true }

    /// id: same id replaces the earlier banner. reveal: a file to show in Finder when the banner is clicked.
    static func post(_ id: String, title: String, body: String, reveal: String? = nil) {
        if RecordingMode.quietNow { return }   // 녹화 모드: 영상에 런처 알림이 찍히지 않게 해요
        Task {
            let center = UNUserNotificationCenter.current()
            var st = await center.notificationSettings()
            if st.authorizationStatus == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
                st = await center.notificationSettings()
            }
            guard st.authorizationStatus == .authorized || st.authorizationStatus == .provisional else { return }
            let c = UNMutableNotificationContent()
            c.title = title; c.body = body; c.sound = .default
            if let reveal { c.userInfo = ["reveal": reveal] }
            try? await center.add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
        }
    }
    /// Asks for permission right away (when the user turns the switch on), so the first real banner isn't lost.
    static func askPermission() {
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }
}

// MARK: - Global hotkeys

/// System-wide shortcuts through the Carbon hot key API: they work while the game is in front and need no
/// Accessibility permission. ⌘⇧9 takes a screenshot of the game window, ⌘⇧0 opens the screenshot folder,
/// ⌃⌥⌘G force-quits the game.
@MainActor
final class HotKeys {
    static let shared = HotKeys()
    static let enabledKey = "hotkeys"
    private var refs: [EventHotKeyRef] = []
    private var actions: [UInt32: () -> Void] = [:]
    private var handlerInstalled = false

    var enabled: Bool { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }

    func apply() {
        for r in refs { UnregisterEventHotKey(r) }
        refs = []; actions = [:]
        guard enabled else { return }
        installHandler()
        register(1, UInt32(kVK_ANSI_9), UInt32(cmdKey | shiftKey)) { Screenshot.take() }
        register(3, UInt32(kVK_ANSI_0), UInt32(cmdKey | shiftKey)) { Screenshot.openFolder() }
        if RecordingMode.active && RecordingMode.hideCursor {   // 평소에는 이 키를 다른 앱에서 뺏지 않아요
            register(4, UInt32(kVK_ANSI_H), UInt32(cmdKey | optionKey | controlKey)) { RecordingMode.toggleCursor() }
        }
        register(2, UInt32(kVK_ANSI_G), UInt32(cmdKey | optionKey | controlKey)) {
            let r = Runner.shared
            if r.running { r.stopWine() } else { NSSound.beep() }
        }
    }

    private func register(_ id: UInt32, _ key: UInt32, _ mods: UInt32, _ action: @escaping () -> Void) {
        var ref: EventHotKeyRef?
        let hid = EventHotKeyID(signature: OSType(0x5350_4C48), id: id)   // 'SPLH'
        if RegisterEventHotKey(key, mods, hid, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
            refs.append(ref); actions[id] = action
        }
    }

    fileprivate func fire(_ id: UInt32) { actions[id]?() }

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hid = EventHotKeyID()
            let err = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &hid)
            if err == noErr {
                let id = hid.id
                DispatchQueue.main.async { MainActor.assumeIsolated { HotKeys.shared.fire(id) } }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }
}

// MARK: - Game screenshot

/// Saves the game window (not the whole screen) to ~/Pictures/Silver Palace (or the folder picked in Settings) with
/// screencapture. macOS asks once for Screen Recording permission for the launcher.
@MainActor
enum Screenshot {
    static let folderKey = "screenshotFolder"
    static var defaultFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/Silver Palace")
    }
    static var folder: URL {
        if let p = UserDefaults.standard.string(forKey: folderKey), !p.isEmpty { return URL(fileURLWithPath: p, isDirectory: true) }
        return defaultFolder
    }
    /// Settings > General: pick another folder (nil = back to the default)
    static func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = folder
        panel.prompt = String(localized: "이 폴더에 저장")
        guard panel.runModal() == .OK, let u = panel.url else { return }
        UserDefaults.standard.set(u.path, forKey: folderKey)
    }
    static func resetFolder() { UserDefaults.standard.removeObject(forKey: folderKey) }

    static func openFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    /// Process ids of the game (the Shipping exe owns the window; the bootstrap exe only when it is alone).
    nonisolated static func gamePIDs() -> [pid_t] {
        for pattern in ["SilverPalaceClient-Win64-Shipping\\.exe", "SilverPalaceClient\\.exe"] {
            let p = Process(), pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
            p.arguments = ["-f", pattern]
            p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { continue }
            p.waitUntilExit()
            let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let pids = out.split(separator: "\n").compactMap { pid_t($0.trimmingCharacters(in: .whitespaces)) }
            if !pids.isEmpty { return pids }
        }
        return []
    }

    /// The biggest normal-layer window the game owns on screen, and the process that owns it. With anySpace, a game
    /// window of at least 640x360 on another Space (a full-screen game has its own) also counts when none is on screen.
    /// Window owners and bounds need no Screen Recording permission (only window titles do).
    static func gameWindowAndOwner(anySpace: Bool = false) -> (window: CGWindowID, pid: pid_t)? {
        var onScreen: (CGWindowID, pid_t, CGFloat)?, elsewhere: (CGWindowID, pid_t, CGFloat)?
        for w in gameWindows(gamePIDs()) {
            let area = w.rect.width * w.rect.height
            if w.onScreen {
                if area > (onScreen?.2 ?? 0) { onScreen = (w.id, w.pid, area) }
            } else if anySpace, w.rect.width >= 640, w.rect.height >= 360, area > (elsewhere?.2 ?? 0) {
                elsewhere = (w.id, w.pid, area)
            }
        }
        return (onScreen ?? elsewhere).map { ($0.0, $0.1) }
    }
    /// Normal-layer windows these processes own, on this Space or not (also runs off the main thread).
    nonisolated static func gameWindows(_ pids: [pid_t]) -> [(id: CGWindowID, pid: pid_t, rect: CGRect, onScreen: Bool)] {
        let ids = Set(pids)
        guard !ids.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return list.compactMap { w in
            guard let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, ids.contains(pid),
                  ((w[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0) == 0,
                  let num = (w[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bd as CFDictionary) else { return nil }
            return (num, pid, rect, (w[kCGWindowIsOnscreen as String] as? Bool) == true)
        }
    }
    static func gameWindow() -> CGWindowID? { gameWindowAndOwner()?.window }
    /// For the game watch: does one of these processes have a game-sized (640x360 or more) window on screen, or only
    /// elsewhere (another Space, full screen, minimized, hidden)?
    nonisolated static func gameWindowPlace(_ pids: [pid_t]) -> (onScreen: Bool, elsewhere: Bool) {
        let big = gameWindows(pids).filter { $0.rect.width >= 640 && $0.rect.height >= 360 }
        return (big.contains { $0.onScreen }, big.contains { !$0.onScreen })
    }

    static func take() {
        let r = Runner.shared
        guard r.gameRunning || !gamePIDs().isEmpty else { NSSound.beep(); return }
        guard CGPreflightScreenCaptureAccess() else {
            _ = CGRequestScreenCaptureAccess()
            r.showNotice(String(localized: "스크린샷을 찍으려면 시스템 설정 > 개인정보 보호 및 보안 > 화면 및 시스템 오디오 녹음에서 Silver Palace Launcher를 켜 주세요. 켠 뒤에는 런처를 다시 열어야 해요."),
                         action: String(localized: "시스템 설정 열기")) {
                if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(u)
                }
            }
            return
        }
        guard let win = gameWindow() else { NSSound.beep(); return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let file = folder.appendingPathComponent("Silver Palace \(df.string(from: Date())).png")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-o", "-l\(win)", file.path]
        p.terminationHandler = { proc in
            let ok = proc.terminationStatus == 0
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if ok && FileManager.default.fileExists(atPath: file.path) {
                        NSSound(named: NSSound.Name("Tink"))?.play()
                        r.log += String(localized: "스크린샷을 저장했어요: \(file.path)") + "\n"
                        if GameAlerts.screenshots {
                            GameAlerts.post("screenshot", title: String(localized: "스크린샷을 저장했어요"),
                                            body: String(localized: "누르면 Finder에서 보여 줘요. ⌘⇧0으로 폴더를 열 수 있어요."), reveal: file.path)
                        }
                    } else {
                        NSSound.beep()
                    }
                }
            }
        }
        if !Missed.log("take a screenshot", p.run) { NSSound.beep() }
    }
}

// MARK: - Window plumbing

/// Hands the hosting NSWindow to the Runner, so it can hide and bring back the launcher around a game session.
struct WindowAccessor: NSViewRepresentable {
    let found: (NSWindow?) -> Void
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async { found(v.window) }
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {
        DispatchQueue.main.async { found(v.window) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        MainActor.assumeIsolated { Runner.shared.start() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Runner.shared.noteWillPowerOff() }
        }
    }
    /// A launcher update downloaded in the background is swapped in after the app is gone (not at logout/shutdown).
    func applicationWillTerminate(_ notification: Notification) {
        StartGuard().ready()
        MainActor.assumeIsolated { Runner.shared.installOnQuit() }
    }
    /// A click on a banner: a screenshot shows its file in Finder, everything else opens the launcher window
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let reveal = response.notification.request.content.userInfo["reveal"] as? String
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if let reveal, FileManager.default.fileExists(atPath: reveal) {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: reveal)])
                } else {
                    Runner.shared.showMainWindow()
                }
            }
        }
        completionHandler()
    }
    /// Shows our notification (server open) even while the launcher is the app in front
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
    /// 데이터 폴더를 옮기거나 스냅샷으로 되돌리는 중이면 한 번 더 물어요 (그래도 끄면 다음에 켤 때 silverctl이 정리해요)
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let why = MainActor.assumeIsolated({ Runner.shared.quitWarning }) else { return .terminateNow }
        let a = NSAlert()
        a.messageText = String(localized: "아직 하는 일이 있어요")
        a.informativeText = why
        a.addButton(withTitle: String(localized: "계속하기"))
        a.addButton(withTitle: String(localized: "그래도 끄기"))
        return a.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
    /// With the menu bar icon on, closing the window keeps the launcher running there.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !(UserDefaults.standard.object(forKey: "menuBarIcon") as? Bool ?? true)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MainActor.assumeIsolated { Runner.shared.showMainWindow() } }
        return true
    }
}

// MARK: - Menu bar

struct MenuBarContent: View {
    @ObservedObject var r: Runner
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(verbatim: r.menuStatusLine)
        if let l = r.liveLine { Text(verbatim: l) }
        if r.safeRunning { Text("안전 모드") }
        if let l = r.shaderPrepLine { Text(verbatim: l) }
        if r.hung { Text("게임이 멈춘 것 같아요") }
        Divider()
        Button("런처 열기") { open() }
        Button("게임시작") { r.play() }.disabled(!r.canPlay)
        Button("게임 스크린샷") { Screenshot.take() }
            .keyboardShortcut("9", modifiers: [.command, .shift])
            .disabled(!r.gameRunning)
        Button("스크린샷 폴더 열기") { Screenshot.openFolder() }
            .keyboardShortcut("0", modifiers: [.command, .shift])
        Divider()
        Button("게임 강제 종료") { r.stopWine() }
            .keyboardShortcut("g", modifiers: [.command, .option, .control])
            .disabled(!r.running)
        Button("문제 보고…") { open(); r.makeReport() }
        if Community.discordURL != nil { Button("디스코드 열기") { Community.openDiscord() } }
        Divider()
        Button("런처 끝내기") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    func open() {
        r.openMainWindow = { openWindow(id: "main") }
        r.showMainWindow()
    }
}

// MARK: - Problem report

struct ReportDraft: Identifiable {
    let id = UUID()
    var title: String
    var text: String
    let path: String
    /// 보고서 전체와 로그를 가려서 담은 zip (silverctl report_zip). 이슈 페이지에 끌어다 놓는 파일이에요
    var zip: String? = nil
    /// 멈추거나 튕긴 순간 런처가 떠 둔 보고서면 그 때 (logs/incidents)
    var incidentAt: Date? = nil
    /// 이슈 페이지에 끌어다 놓을 파일: zip이 있으면 zip, 없으면 보고서 글 파일
    var attachment: String { zip ?? path }
}

/// 커뮤니티 디스코드 서버 (실버 팰리스 맥 런처 이야기와 문제 해결). 초대 링크가 비어 있으면 단추를 모두 숨겨요.
enum Community {
    static let discordInvite = "https://discord.gg/y9mxJv2ctT"   // 만료 없는 초대 링크 (비우면 단추를 숨겨요)
    static var discordURL: URL? { discordInvite.isEmpty ? nil : URL(string: discordInvite) }
    @MainActor static func openDiscord() { if let u = discordURL { NSWorkspace.shared.open(u) } }
}

/// 문제 보고 창 맨 위의 자주 묻는 문제. 보고하기 전에 이미 아는 해결법부터 하나씩 보게 해요 (이슈 #5~#9에서 나온 것들).
struct FAQItem {
    let q: LocalizedStringKey
    let a: LocalizedStringKey
    var action: (title: LocalizedStringKey, run: @MainActor () -> Void)? = nil
}

struct ReportSheet: View {
    @ObservedObject var r: Runner
    @State var draft: ReportDraft
    @Environment(\.dismiss) private var dismiss
    @State private var truncated = false
    @State private var opened = false
    @State private var sending = false
    @State private var sentID: String?
    @State private var sendError: String?
    @State private var area = 0
    @State private var what = ""
    @State private var steps = ""
    @State private var when = ReportSheet.now()
    @State private var showDiag = false
    /// 화면이 낮은 맥(1280x800 같은)에서는 접어 두고 열어요: 펼친 창이 화면보다 높으면 아래 단추가 가려져요
    @State private var showFAQ = (NSScreen.main?.visibleFrame.height ?? 900) >= 860

    static var faq: [FAQItem] {
        [FAQItem(q: "게임 창이 안 뜨고 메모리만 계속 늘어나요",
                 a: "macOS 26.2 이하(15도 마찬가지)에서 생겨요. macOS를 27로 업데이트하면 켜졌어요.",
                 action: ("소프트웨어 업데이트 열기", { MacNotice.openSoftwareUpdate() })),
         FAQItem(q: "로그인하면 ‘인증 실패’가 떠요",
                 a: "게임 로그인은 기본 브라우저에서 열려요. 기본 브라우저가 사파리면 실패해서, 크롬 같은 다른 브라우저를 기본으로 바꾸니 됐어요.",
                 action: ("기본 브라우저 설정 열기", { BrowserNotice.openSettings() })),
         FAQItem(q: "게임 안 로그인 창이 까맣게 나와요",
                 a: "DX11에서 생겨요. 설정 > 그래픽 > DirectX를 자동이나 DX12로 바꿔 주세요."),
         FAQItem(q: "게임 화면이 하얗게 뜬 것처럼 뿌옇게 보여요",
                 a: "게임의 HDR 출력이 켜져 있으면 생길 수 있어요. 0.3.31부터는 게임시작 때 런처가 HDR을 저절로 꺼요. 게임을 껐다가 런처에서 다시 켜 주세요. 그래도 뿌옇다면 설정 > 그래픽에서 엔진을 D3DMetal로 바꿔 보세요."),
         FAQItem(q: "4K 모니터에서 게임이 8K로 그려져요",
                 a: "설정 > 그래픽에서 ‘Retina 해상도’를 꺼 주세요. 0.3.21부터는 macOS 화면 배율이 1배면 저절로 꺼져요."),
         FAQItem(q: "컨트롤러를 못 알아보거나 버튼 안내가 패드와 키보드로 계속 바뀌어요",
                 a: "설정 > 게임 > 컨트롤러 > 컨트롤러 확인에서 맥이 컨트롤러를 알아보는지 먼저 봐 주세요. 설정 > 고급 > Wine에서 런타임이 sp11 이상인지 확인하고 컨트롤러를 다시 연결해 주세요. 그래도 그러면 문제 보고를 보내 주세요."),
         FAQItem(q: "듀얼센스인데 Xbox 버튼(Y A X)이 보여요",
                 a: "설정 > 게임 > 컨트롤러 > 버튼 그림에서 PlayStation을 골라 주세요. 게임이 꺼져 있을 때 바뀌어요."),
         FAQItem(q: "채팅에서 한글이 스페이스를 눌러야 보여요",
                 a: "아직 고치는 중이에요. 엔터를 누르기 전에 스페이스를 한 번 누르면 마지막 글자까지 들어가요."),
         FAQItem(q: "MetalFX(DLSS)를 켜고 하다가 대화 장면에서 게임이 멈추고 꺼져요",
                 a: "4K 아주 높음 같은 무거운 설정에서 GPU 시간 초과로 보고됐어요. 설정 > 그래픽에서 MetalFX를 끄고, 게임 안 안티에일리어싱을 TSR이나 FSR로 바꾸고, 볼류메트릭 안개와 조명 품질을 중간으로 낮춰 주세요."),
         FAQItem(q: "메모리가 16GB보다 적은데 끊기거나 꺼져요",
                 a: "게임은 16GB 이상을 권장해요. 게임할 때는 다른 앱을 닫고, 설정 > 고급 > Wine에서 저사양을 골라 보세요.")]
    }

    static let issueBase = "https://github.com/SELCORE/silver-palace-launcher/issues/new"
    /// 항목 이름(이 앱의 언어)과 GitHub 양식의 값. .github/ISSUE_TEMPLATE/bug_report.yml의 area 선택지와 같아야 해요.
    static var areas: [(LocalizedStringKey, String)] {
        [("게임이 안 켜져요", "The game won't start"), ("게임이 멈추거나 꺼져요", "The game freezes or quits"),
         ("다운로드·설치", "Download or install"), ("그래픽·성능", "Graphics or performance"),
         ("런처 화면", "Launcher window"), ("기타", "Other"),
         ("잘 돼요: 내 맥 결과 공유", compatValue)]
    }
    /// 마지막 항목은 문제가 아니라 '이 맥에서 이렇게 돌아가요' 공유예요. 다른 양식(compatibility.yml)으로 열려서,
    /// 쌓이면 README의 맥 호환성 표를 채워요. 보고서에는 판마다 FPS와 메모리 기록이 들어가요.
    static let compatValue = "It works"
    var isCompat: Bool { areaValue == Self.compatValue }
    static func now() -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm zzz"
        return f.string(from: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("문제 보고").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("이메일, 사용자 이름, 홈 폴더 경로, 실행 토큰은 가렸어요. 칸을 채우고 ‘GitHub에 이슈 열기’를 누르면 같은 양식으로 채운 이슈 페이지가 열려요. 이슈는 GitHub에 공개돼요.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            DisclosureGroup("보고하기 전에: 자주 묻는 문제", isExpanded: $showFAQ) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Self.faq.indices, id: \.self) { i in
                            let f = Self.faq[i]
                            DisclosureGroup(f.q) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(f.a).font(.system(size: 12)).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let a = f.action { Button(a.title) { a.run() }.controlSize(.small) }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 2)
                            }
                            .font(.system(size: 12))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 170)
                if Community.discordURL != nil {
                    HStack {
                        Text("여기 없는 문제는 디스코드에서도 물어볼 수 있어요.").font(.system(size: 12)).foregroundStyle(.secondary)
                        Button("디스코드 열기") { Community.openDiscord() }.controlSize(.small)
                    }
                }
            }
            .font(.system(size: 12, weight: .medium))
            Text("편한 언어로 써도 돼요.").font(.system(size: 12, weight: .medium))
            Picker("어떤 문제인가요?", selection: $area) {
                ForEach(Self.areas.indices, id: \.self) { i in Text(Self.areas[i].0).tag(i) }
            }
            .fixedSize()
            if isCompat {
                field("어디까지 얼마나 해 봤고, 어땠나요? (예: 필드 30분, 전투 중 끊김 없음)", text: $what, height: 84)
            } else {
                field("무슨 일이 있었나요?", text: $what, height: 84)
            }
            if isCompat {
                field("안 되거나 이상한 건 있었나요? (없으면 비워 두세요)", text: $steps, height: 56)
            } else {
                field("어떻게 하면 다시 생기나요? (모르면 비워 두세요)", text: $steps, height: 56)
            }
            HStack {
                Text("언제 생겼나요?").font(.system(size: 12, weight: .medium))
                TextField("", text: $when).textFieldStyle(.roundedBorder).frame(width: 220)
                Spacer()
                TextField("제목", text: $draft.title).textFieldStyle(.roundedBorder).frame(width: 260)
            }
            DisclosureGroup("자동으로 넣는 진단 정보", isExpanded: $showDiag) {
                editor($draft.text).frame(height: 150)
            }
            .font(.system(size: 12, weight: .medium))
            if let at = draft.incidentAt {
                HStack(spacing: 8) {
                    Text("게임이 멈추거나 꺼진 순간(\(at.formatted(date: .omitted, time: .shortened)))에 런처가 떠 둔 보고서와 로그예요.")
                        .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button("지금 상태로 새로 만들기") { dismiss(); DispatchQueue.main.async { r.makeReport(fresh: true) } }
                        .buttonStyle(.link).font(.system(size: 11))
                }
            }
            if let id = sentID {
                Text("디스코드 보고 채널에 올렸어요 (번호 \(id)). 개발자가 확인해요.")
                    .font(.system(size: 11)).foregroundStyle(Color.green)
            } else if let e = sendError {
                Text(verbatim: e).font(.system(size: 11)).foregroundStyle(Ink.waiting)
            }
            if opened && draft.zip != nil {
                Text("보고서 전체와 로그를 zip 파일 하나로 묶어 Finder에 띄웠어요. 이슈 페이지 맨 아래 ‘런처 보고서’ 칸에 끌어다 놓아 주세요. 그래야 잘린 부분과 로그까지 보여요.")
                    .font(.system(size: 11)).foregroundStyle(Ink.waiting)
                    .fixedSize(horizontal: false, vertical: true)
            } else if truncated {
                Text("보고서가 길어서 GitHub 주소에는 앞부분만 넣었어요. Finder에 띄운 보고서 파일을 이슈 페이지 맨 아래 ‘런처 보고서’ 칸에 끌어다 놓아 주세요.")
                    .font(.system(size: 11)).foregroundStyle(Ink.waiting)
            }
            Spacer(minLength: 0)
            HStack {
                Button("파일 보기") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: draft.attachment)]) }
                Button("복사") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(markdown, forType: .string)
                }
                Spacer()
                // 베타 앱: 보고서 zip을 베타 서버를 거쳐 디스코드 보고 채널에 바로 올려요 (누를 때만, 적은 설명도 같이)
                if AppChannel.isBeta, let z = draft.zip {
                    Button(sending ? LocalizedStringKey("보내는 중…") : LocalizedStringKey("디스코드에 올리기")) {
                        sending = true; sendError = nil
                        let note = [what, steps].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "\n")
                        r.uploadReport(z, note: note) { id, err in sending = false; sentID = id; sendError = err }
                    }
                    .disabled(sending || sentID != nil)
                }
                Button("GitHub에 이슈 열기") {
                    let (url, cut) = Self.issueURL(title: title, fields: fields, report: draft.text,
                                                   template: isCompat ? "compatibility.yml" : "bug_report.yml",
                                                   zipName: draft.zip.map { ($0 as NSString).lastPathComponent })
                    truncated = cut; opened = true
                    NSWorkspace.shared.open(url)
                    // 보고서 zip(전체 보고서와 로그)은 늘, zip이 없으면 잘렸을 때 보고서 파일을 Finder에 바로 띄워서
                    // 이슈 페이지 맨 아래 칸에 끌어다 놓기만 하면 되게 해요 (이슈 #16: 앞부분만 붙고 로그가 빠졌어요)
                    if cut || draft.zip != nil { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: draft.attachment)]) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(what.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 720, height: min(showFAQ ? 790 : 620, max(560, (NSScreen.main?.visibleFrame.height ?? 900) - 40)))
        .background(Ink.ground)
    }

    func field(_ label: LocalizedStringKey, text: Binding<String>, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 12, weight: .medium))
            editor(text).frame(height: height)
        }
    }
    func editor(_ text: Binding<String>) -> some View {
        TextEditor(text: text)
            .font(.system(size: 11.5, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Ink.well))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.rule))
    }

    var areaValue: String { Self.areas[min(max(area, 0), Self.areas.count - 1)].1 }
    var title: String {
        isCompat ? "[It works] " + draft.title.replacingOccurrences(of: "Problem report", with: "Mac compatibility report")   // l10n: ignore (GitHub 이슈 제목)
                 : "[\(areaValue)] " + draft.title
    }
    /// GitHub 양식의 칸 id와 값 (bug_report.yml, 공유는 compatibility.yml)
    var fields: [(String, String)] {
        isCompat ? [("what-happened", what), ("steps", steps), ("when", when)]
                 : [("area", areaValue), ("what-happened", what), ("steps", steps), ("when", when)]
    }
    /// 양식으로 낸 이슈와 같은 모양의 글 (복사용). 제목은 bug_report.yml의 label과 같아요
    var markdown: String {
        func v(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "_No response_" : s }
        if isCompat {
            return "### How far did you play, and how did it run? / 어디까지 얼마나 해 봤고, 어땠나요?\n\n\(v(what))"   // l10n: ignore (GitHub 양식 제목)
                + "\n\n### Anything that did not work? / 안 되는 건 있었나요?\n\n\(v(steps))\n\n### When did you play? / 언제 해 봤나요?\n\n\(v(when))"   // l10n: ignore (GitHub 양식 제목)
                + "\n\n### Launcher report / 런처 보고서\n\n\(draft.text)"   // l10n: ignore (GitHub 양식 제목)
        }
        return "### What kind of problem is it? / 어떤 문제인가요?\n\n\(areaValue)\n\n### What happened? / 무슨 일이 있었나요?\n\n\(v(what))"   // l10n: ignore (GitHub 양식 제목)
            + "\n\n### Steps to reproduce / 다시 생기게 하는 법\n\n\(v(steps))\n\n### When did it happen? / 언제 생겼나요?\n\n\(v(when))"   // l10n: ignore (GitHub 양식 제목)
            + "\n\n### Launcher report / 런처 보고서\n\n\(draft.text)"   // l10n: ignore (GitHub 양식 제목)
    }

    /// A "new issue" link that opens the bug_report form with its fields filled in. GitHub refuses very long addresses,
    /// so each typed field is capped and the launcher report is cut to fit what is left.
    static func issueURL(title: String, fields: [(String, String)], report: String, template: String = "bug_report.yml", zipName: String? = nil) -> (URL, Bool) {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        var cut = false
        /// Encoded text of at most `cap` characters (Korean takes 9 per letter), shortened with "…" when needed
        func capped(_ s: String, _ cap: Int) -> String {
            var e = enc(s)
            guard e.count > cap else { return e }
            cut = true
            var t = Substring(s)
            while !t.isEmpty && e.count > cap { t = t.dropLast(Swift.max(1, t.count / 10)); e = enc(String(t) + " …") }
            return e
        }
        var base = issueBase + "?template=" + template + "&title=" + capped(title, 600)
        for (k, v) in fields where !v.isEmpty { base += "&" + k + "=" + capped(v, 1500) }
        base += "&report="
        let limit = 7800 - base.count   // GitHub answers 414 a little above 8,000 characters
        let tail = zipName.map { "\n\n_(Full report and logs: \($0), attached below.)_" } ?? ""
        var b = enc(report + tail)
        if b.count > limit {
            cut = true
            var lines = report.components(separatedBy: "\n")
            func assemble() -> String {
                var s = lines.joined(separator: "\n")
                if lines.filter({ $0.hasPrefix("```") }).count % 2 == 1 { s += "\n```" }
                return s + (zipName.map { "\n\n_(Report shortened to fit the link; the full report and logs are in \($0), attached below.)_" }
                            ?? "\n\n_(Report shortened to fit the link; the full report file is attached below.)_")
            }
            while lines.count > 1 && enc(assemble()).count > limit { lines.removeLast() }
            b = enc(assemble())
        }
        return (URL(string: base + b) ?? URL(string: issueBase)!, cut)
    }
}

// MARK: - Update notes

struct UpdateSheet: View {
    @ObservedObject var r: Runner
    /// 메인 화면과 같은 공식 실행기 그림 (없으면 기본 바탕)
    var art: NSImage? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var notesHeight: CGFloat = 80
    static let width: CGFloat = 600
    /// 새 버전: 업데이트 확인이 찾은 것, 없으면 변경 사항을 불러온 릴리스의 것
    var version: String? { r.newVersion ?? r.releaseVersion }

    var body: some View {
        VStack(spacing: 0) {
            header
            notes
            footer
        }
        .frame(width: Self.width)   // 높이는 내용에 맞춰요 (변경 사항이 짧으면 창도 낮아져요)
        .background(Ink.ground)
        .foregroundStyle(Ink.silver)
        .environment(\.colorScheme, .dark)
        .task { await r.loadReleaseNotes() }
    }

    /// 위: 그림 위에 새 버전 이름과 지금 버전 → 새 버전
    var header: some View {
        ZStack(alignment: .bottomLeading) {
            // 공식 그림은 왼쪽에 로고와 날짜가 있어서, 크게 키워 오른쪽(인물들)만 보여요
            Group {
                if let art {
                    Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: Self.width * 1.7, height: Self.width * 1.7 * 9 / 16)
                        .offset(y: -40)
                } else { Backdrop() }
            }
            .frame(width: Self.width, height: 200, alignment: .topTrailing)
            .clipped()
            LinearGradient(stops: [.init(color: Ink.ground.opacity(0.85), location: 0),
                                   .init(color: Ink.ground.opacity(0.35), location: 0.55),
                                   .init(color: .clear, location: 0.8)],
                           startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [.init(color: .clear, location: 0.35),
                                   .init(color: Ink.ground.opacity(0.75), location: 0.75),
                                   .init(color: Ink.ground, location: 1)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 8) {
                if let v = version {
                    Text("새 런처 v\(v)").font(.system(size: 26, weight: .bold)).silverTitle()
                    Text(verbatim: "v\(r.appVersion)  →  v\(v)")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palace.gold)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Ink.well.opacity(0.7), in: Capsule())
                        .overlay(Capsule().strokeBorder(Palace.gold.opacity(0.4)))
                        .help(Text("지금 쓰는 버전: v\(r.appVersion)"))
                }
            }
            .padding(.horizontal, 28).padding(.bottom, 12)
        }
        .frame(width: Self.width, height: 200)
    }

    /// 가운데: 변경 사항 (항목마다 금빛 마름모)
    var notes: some View {
        VStack(spacing: 8) {
            Ornament().padding(.horizontal, 28)
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    if let n = r.releaseNotes {
                        ForEach(Array(Self.blocks(n).enumerated()), id: \.offset) { _, b in block(b) }
                    } else {
                        Text("변경 사항을 불러오는 중…").foregroundStyle(Ink.dim)
                    }
                }
                .font(.system(size: 12.5))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28).padding(.vertical, 6)
                .background(GeometryReader { g in Color.clear.preference(key: NotesHeight.self, value: g.size.height) })
            }
            .frame(height: min(max(notesHeight, 40), 300))   // 길면 300pt에서 스크롤
            .onPreferenceChange(NotesHeight.self) { notesHeight = $0 }
        }
        .padding(.bottom, 12)
    }

    struct NotesHeight: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }

    /// 아래: GitHub 링크, 나중에, 업데이트
    var footer: some View {
        HStack(spacing: 12) {
            if let u = r.releaseURL, let url = URL(string: u) {
                Button("GitHub에서 보기") { NSWorkspace.shared.open(url) }
                    .buttonStyle(.link).tint(Ink.dim).font(.system(size: 12))
            }
            Spacer()
            Button("나중에") { dismiss() }
                .buttonStyle(Hairline()).keyboardShortcut(.cancelAction)
            BigButton(title: String(localized: "업데이트"), enabled: !r.updateBlocked, width: 168, height: 42, fontSize: 16) {
                dismiss(); r.updateNow()
            }
            .help(r.downloading ? "공식 실행기가 받는 중이에요. 다 받은 뒤에 해 주세요." : "받아서 바꾸고 런처를 다시 열어요")
        }
        .padding(.horizontal, 28).padding(.vertical, 14)
        .background(Ink.panel)
        .overlay(alignment: .top) { Rectangle().fill(Palace.gold.opacity(0.22)).frame(height: 1) }
    }

    enum Block { case heading(String), bullet(AttributedString), text(AttributedString) }

    @ViewBuilder func block(_ b: Block) -> some View {
        switch b {
        case .heading(let t):
            Text(verbatim: t).font(.system(size: 15, weight: .bold)).foregroundStyle(.white).padding(.top, 2)
        case .bullet(let t):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "diamond.fill").font(.system(size: 7)).foregroundStyle(Palace.gold.opacity(0.85))
                Text(t).foregroundStyle(Ink.silver.opacity(0.82)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
        case .text(let t):
            Text(t).foregroundStyle(Ink.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// GitHub release notes are Markdown: headings, bullets and paragraphs become blocks; links and emphasis stay,
    /// and bold lead-ins ("**Feature:**") are drawn in white.
    static func blocks(_ md: String) -> [Block] {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        func inline(_ s: String) -> AttributedString {
            var a = (try? AttributedString(markdown: s, options: options)) ?? AttributedString(s)
            let strong = a.runs.filter { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }.map(\.range)
            for range in strong { a[range].swiftUI.foregroundColor = .white }
            return a
        }
        // 릴리스 본문은 "새 소식 --- 설치 안내" 순서라 첫 가로줄 앞(새 소식)만 보여요
        let lines = md.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n")
        let news = lines.prefix { !["---", "***", "___"].contains($0.trimmingCharacters(in: .whitespaces)) }
        return news.compactMap { raw -> Block? in
            let l = raw.trimmingCharacters(in: .whitespaces)
            if l.isEmpty { return nil }
            if l.hasPrefix("#") { return .heading(String(l.drop(while: { $0 == "#" })).trimmingCharacters(in: .whitespaces)) }
            if l.hasPrefix("- ") || l.hasPrefix("* ") { return .bullet(inline(String(l.dropFirst(2)))) }
            return .text(inline(l))
        }
    }
}

// MARK: - Storage: data folder, cleanup, uninstall

struct CleanItem: Identifiable, Equatable {
    let name: String
    let bytes: Int64
    var id: String { name }
    var label: String {
        switch name {
        case "logs": String(localized: "로그와 문제 보고서")
        case "runtime": String(localized: "예전 Wine과 받아 둔 Wine 압축 파일")
        case "temp": String(localized: "Windows 임시 파일")
        case "crashes": String(localized: "게임 크래시 기록")
        case "update": String(localized: "런처 업데이트 임시 파일")
        default: name
        }
    }
}

struct StorageSections: View {
    @ObservedObject var r: Runner
    /// storage: 데이터 폴더 (저장 공간 칸), uninstall: 런처 제거 (고급 칸)
    enum Part { case storage, uninstall }
    var part: Part
    @State private var askUninstall = false

    var moved: Bool { r.homeInfo["home_moved"] == "1" }

    var body: some View {
        if part == .storage { storage } else { uninstall }
    }

    @ViewBuilder var storage: some View {
        Section {
            LabeledContent("위치") {
                Text(verbatim: r.homeInfo["home_real"] ?? r.status["home"] ?? "")
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    .help(r.homeInfo["home_real"] ?? "")
            }
            LabeledContent("크기") {
                if let b = r.homeInfo["home_bytes"] {
                    Text("\(Fmt.bytes(b)) · 디스크에 \(Fmt.bytes(r.homeInfo["home_free"])) 남음").foregroundStyle(.secondary)
                } else {
                    Text("계산하는 중…").foregroundStyle(.secondary)
                }
            }
            HStack {
                Button("외장 SSD로 옮기기…") { pickTarget() }
                if moved { Button("이 Mac으로 되돌리기") { r.moveHome("--internal") } }
                Button("Finder에서 보기") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: r.homeInfo["home_real"] ?? r.status["home"] ?? "")])
                }
            }
            .disabled(r.maintenanceBlocked)
        } header: {
            Text("데이터 폴더")
        } footer: {
            Text("Wine, Windows 환경, 게임(약 42GB)이 모두 이 폴더에 있어요. 외장 SSD로 옮기면 원래 자리에는 링크만 남아요. APFS로 포맷한 디스크만 쓸 수 있고, 게임할 때는 그 디스크를 연결해 둬야 해요.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .sheet(item: $r.moveCheck) { c in MoveSheet(r: r, check: c) }
    }

    var uninstall: some View {
        Section {
            Button("런처 제거…", role: .destructive) { askUninstall = true }
                .disabled(r.maintenanceBlocked)
                .confirmationDialog("런처를 제거할까요?", isPresented: $askUninstall) {
                    Button("게임은 남기고 제거") { r.uninstall(keepGame: true) }
                    Button("게임까지 모두 제거", role: .destructive) { r.uninstall(keepGame: false) }
                    Button("취소", role: .cancel) {}
                } message: {
                    Text("런처 앱은 휴지통으로 옮겨요. 게임을 남기면 다시 설치했을 때 그대로 이어서 쓸 수 있어요. 스크린샷은 사진 폴더에 그대로 있어요.")
                }
        } header: {
            Text("제거")
        }
    }

    func pickTarget() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = String(localized: "데이터 폴더를 옮길 곳 (외장 SSD 등)")
        panel.directoryURL = URL(fileURLWithPath: "/Volumes")
        if panel.runModal() == .OK, let p = panel.url?.path { r.checkMove(p) }
    }
}

/// 저장 공간 칸의 접힌 줄: 정리와 로그 자동 삭제
struct CleanupRows: View {
    @ObservedObject var r: Runner
    @State private var selected: Set<String> = []
    var limited: Bool { ["log_keep_days", "log_max_gb"].contains { (r.settings[$0] ?? "0") != "0" } }

    var body: some View {
        FoldRows("정리", summary: r.cleanItems.isEmpty ? "" : Fmt.bytes(r.cleanItems.reduce(0) { $0 + $1.bytes }), notes: ["게임과 설정은 지우지 않아요. 게임과 공식 실행기가 꺼져 있을 때만 지울 수 있어요."]) {
            if r.cleanItems.isEmpty { Text("확인하는 중…").foregroundStyle(.secondary) }
            ForEach(r.cleanItems) { item in
                Toggle(isOn: Binding(get: { selected.contains(item.name) },
                                     set: { if $0 { selected.insert(item.name) } else { selected.remove(item.name) } })) {
                    HStack {
                        Text(verbatim: item.label)
                        Spacer()
                        Text(verbatim: Fmt.bytes(item.bytes)).foregroundStyle(.secondary)
                    }
                }
                .disabled(item.bytes == 0)
            }
            Button("고른 항목 지우기") {
                r.cleanup(Array(selected)); selected = []
            }
            .disabled(selected.isEmpty || r.maintenanceBlocked)
        }
        FoldRows("로그와 문제 보고서 자동 삭제", summary: onOff(limited), notes: ["런처를 켤 때와 게임을 시작할 때 확인해요. 크기를 넘으면 오래된 파일부터 지워요. 게임 시작 시간 기록과 지금 알리고 있는 멈춤 보고서는 남겨요."]) {
            Picker("보관 기간", selection: r.binding("log_keep_days", quiet: true) { r.loadCleanItems() }) {
                Text("끄기").tag("0"); Text("1일").tag("1"); Text("3일").tag("3"); Text("5일").tag("5"); Text("2주").tag("14")
            }
            Picker("최대 크기", selection: r.binding("log_max_gb", quiet: true) { r.loadCleanItems() }) {
                Text("끄기").tag("0"); Text(verbatim: "1GB").tag("1"); Text(verbatim: "2GB").tag("2")
                Text(verbatim: "5GB").tag("5"); Text(verbatim: "10GB").tag("10")
            }
        }
    }
}

// MARK: - 한 번에 점검

/// macOS 버전 안내. 이슈 #6: 같은 맥(기본형 M5, 16GB)이 macOS 26.2에서는 게임 창 없이 메모리만 늘었고, macOS 27로 올린 뒤에는
/// 켜졌어요. 이슈 #7의 맥(26.6.2)도 게임 창까지는 떴어요. 26.3보다 낮으면 그 보고를 알리고, 27보다 낮으면 27로 올리기를
/// 권해요(사용자 요청 12/13). 막지는 않아요. silverctl.sh의 MACOS_GAME_MIN, MACOS_RECOMMENDED와 같은 값이에요.
enum MacNotice {
    static let needed = (major: 26, minor: 3)
    static let recommended = 27
    static var versionText: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return v.patchVersion > 0 ? "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)" : "\(v.majorVersion).\(v.minorVersion)"
    }
    static var tooOld: Bool {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return v.majorVersion < needed.major || (v.majorVersion == needed.major && v.minorVersion < needed.minor)
    }
    /// 27보다 낮으면 참 (tooOld도 포함)
    static var belowRecommended: Bool { ProcessInfo.processInfo.operatingSystemVersion.majorVersion < recommended }
    static var text: String {
        String(localized: "이 맥은 지금 macOS \(versionText) 버전이에요.") + " "
            + (tooOld ? String(localized: "macOS 26.2에서는 게임 창이 뜨지 않고 메모리만 늘어난다는 보고가 있어요. 26.6과 27에서는 게임이 켜졌어요. 게임이 안 켜지면 macOS를 업데이트해 주세요.")
                : String(localized: "macOS 27로 업데이트하는 걸 권장해요. 게임은 macOS 27에서 가장 많이 확인됐어요."))
    }
    /// 메모리가 16GB보다 적은 맥 (게임 권장 16GB). 막지는 않고 한 번 알려요 (사용자 요청 12/13)
    static let ramRecommendedGB: UInt64 = 16
    static var lowRAM: Bool { ProcessInfo.processInfo.physicalMemory < ramRecommendedGB << 30 }
    static var ramText: String {
        String(localized: "이 맥은 메모리가 \(Fmt.memory(Int64(ProcessInfo.processInfo.physicalMemory)))예요. 게임은 16GB 이상을 권장해서 빠듯할 수 있어요. 게임할 때는 다른 앱을 닫아 주세요.")
    }
    /// 아직 알려 주지 않은 것. 27 권장과 메모리는 한 번만, 게임이 안 켜질 수 있는 macOS(26.2 이하)는 버전마다 알려요
    static var osUnseen: Bool {
        guard belowRecommended else { return false }
        let seen = UserDefaults.standard.string(forKey: "oldMacAck")
        return tooOld ? seen != versionText : seen == nil
    }
    static var unseen: [String] {
        (osUnseen ? [text] : []) + (lowRAM && !UserDefaults.standard.bool(forKey: "lowRamAck") ? [ramText] : [])
    }
    static func markSeen() {
        if belowRecommended { UserDefaults.standard.set(versionText, forKey: "oldMacAck") }
        if lowRAM { UserDefaults.standard.set(true, forKey: "lowRamAck") }
    }
    @MainActor static func openSoftwareUpdate() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension") { NSWorkspace.shared.open(u) }
    }
}

/// 게임 로그인은 기본 브라우저에 뜨는 웹사이트에서 하고, 그 결과를 게임으로 돌려줘요. 기본 브라우저가 사파리면 로그인 뒤
/// "인증 실패"가 떴고 크롬으로 바꾸니 됐어요 (이슈 #7, 2026-12-13). 사파리에서 왜 막히는지는 아직 몰라요.
enum BrowserNotice {
    static var defaultBrowserID: String? {
        guard let u = URL(string: "https://example.com"),
              let app = NSWorkspace.shared.urlForApplication(toOpen: u) else { return nil }
        return Bundle(url: app)?.bundleIdentifier
    }
    static var isSafari: Bool { defaultBrowserID?.hasPrefix("com.apple.Safari") ?? false }
    static var text: String { String(localized: "게임 로그인은 기본 브라우저에서 열려요. 기본 브라우저가 사파리면 로그인한 뒤 ‘인증 실패’가 뜬다는 보고가 있어요. 크롬 같은 다른 브라우저를 기본으로 바꾸면 돼요.") }
    @MainActor static func openSettings() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") { NSWorkspace.shared.open(u) }
    }
}

/// One line of `silverctl diagnose`: "check=<id>|<ok|warn|fail>|<value>"
struct DiagItem: Identifiable {
    let id: String
    let state: String
    let value: String
    init?(line: String) {
        guard line.hasPrefix("check=") else { return nil }
        let f = line.dropFirst(6).split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        guard f.count == 3 else { return nil }
        id = f[0]; state = f[1]; value = f[2]
    }
    var icon: String {
        switch state { case "ok": "checkmark.circle.fill"; case "warn": "exclamationmark.triangle.fill"; default: "xmark.octagon.fill" }
    }
    var color: Color {
        switch state { case "ok": Ink.ready; case "warn": Ink.waiting; default: Ink.danger }
    }
    /// 쉬운 이름. 기술 이름(Wine, D3DMetal 같은)은 마우스를 올리면 보여요 (techName)
    var title: String {
        switch id {
        case "disk": String(localized: "데이터 폴더 디스크")
        case "runtime": String(localized: "게임 실행 도구")
        case "prefix": String(localized: "게임용 Windows 폴더")
        case "rosetta": String(localized: "인텔 앱 지원 (Rosetta)")
        case "macos": "macOS"
        case "memory": String(localized: "메모리")
        case "graphics": String(localized: "그래픽 변환")
        case "game": String(localized: "게임 파일")
        case "launcher": String(localized: "공식 실행기")
        case "download": String(localized: "게임 받기")
        case "space": String(localized: "남은 공간")
        case "leftovers": String(localized: "꺼지지 않은 프로그램")
        case "network": String(localized: "인터넷 연결")
        default: id
        }
    }
    var techName: String {
        switch id {
        case "runtime": "Wine"
        case "prefix": "Wine prefix (C:)"
        case "rosetta": "Rosetta 2"
        case "graphics": "D3DMetal / DXMT"
        case "leftovers": "wineserver"
        default: ""
        }
    }
    var detail: String {
        let ok = state == "ok"
        switch id {
        case "disk": return ok ? String(localized: "연결되어 있어요") : String(localized: "데이터 폴더가 있는 디스크가 연결되어 있지 않아요. 디스크를 연결해 주세요.")
        case "runtime":
            if ok { return value.isEmpty ? String(localized: "설치되어 있어요") : value }
            return state == "warn" ? String(localized: "새 판이 있어요. 바꾸기를 누르면 받아서 바꿔요.")
                                   : String(localized: "아직 없어요. 준비하기를 누르면 받아요 (약 295MB).")
        case "prefix": return ok ? String(localized: "준비되어 있어요") : String(localized: "아직 없거나 덜 만들어졌어요. 준비하기를 누르면 다시 만들어요.")
        case "rosetta": return ok ? String(localized: "설치되어 있어요") : String(localized: "없어요. 설치하기를 누르면 macOS가 맥 암호를 한 번 물어요.")
        case "macos": return ok ? value : MacNotice.text
        case "memory": return ok ? Fmt.memory((Int64(value) ?? 0) * 1_048_576) : MacNotice.ramText
        case "graphics": return ok ? value : String(localized: "기본 모드(DX11)로 켜요. 설정 > 그래픽에서 Apple 그래픽 파일을 가져오면 더 잘 돌아요.")
        case "game":
            if !ok { return String(localized: "아직 설치되어 있지 않아요. 첫 화면의 큰 단추로 설치해요.") }
            return value.isEmpty ? String(localized: "있어요") : String(localized: "버전 \(value)")
        case "launcher":
            if state == "fail" { return String(localized: "아직 설치되어 있지 않아요. 게임을 설치할 때 같이 깔려요.") }
            switch value {
            case "game": return String(localized: "게임을 켜 둔 상태예요")
            case "shown": return String(localized: "창이 열려 있어요")
            case "paused": return String(localized: "미리 켜 두고 쉬는 중이에요")
            case "running": return String(localized: "숨어서 켜져 있어요")
            default: return String(localized: "꺼져 있어요")
            }
        case "download":
            switch value {
            case "stalled", "paused": return String(localized: "받다 멈춘 업데이트가 있어요. 이어 받기를 누르면 공식 실행기에서 계속 받아요.")
            case "downloading": return String(localized: "받는 중이에요")
            case "installing": return String(localized: "설치하는 중이에요")
            default: return String(localized: "받을 게 없어요")
            }
        case "space":
            let f = value.split(separator: "|").map(String.init)
            let free = Fmt.bytes(f.first), need = Fmt.bytes(f.count > 1 ? f[1] : nil)
            switch state {
            case "fail": return String(localized: "\(free) 남았어요. 게임을 받으려면 \(need) 더 필요해요.")
            case "warn": return String(localized: "\(free) 남았어요. 패치를 받기에 빠듯할 수 있어요.")
            default: return String(localized: "\(free) 남았어요")
            }
        case "leftovers": return ok ? String(localized: "없어요") : String(localized: "게임을 껐는데 뒤에서 아직 돌고 있어요. 정리하기를 누르면 끝내요.")
        case "network": return ok ? String(localized: "연결되어 있어요") : String(localized: "인터넷에 닿지 않아요. Wi-Fi나 인터넷 연결을 확인해 주세요.")
        default: return value
        }
    }
}

/// Settings > Advanced: ‘자동으로 고치기’ (check, fix everything fixable in order, check again) on top, then each
/// result line with its own fix button for people who want to fix one thing.
struct DiagnosisSection: View {
    @ObservedObject var r: Runner
    @State private var recheck = false   // 고치기 단추를 눌렀으면 그 일이 끝난 뒤 다시 점검해요

    var body: some View {
        Section {
            HStack {
                Button(r.fixing ? LocalizedStringKey("고치는 중…") : LocalizedStringKey("자동으로 고치기")) { r.autoFix() }
                    .buttonStyle(.borderedProminent)
                    .disabled(r.busy || r.fixing || r.gameRunning)
                Button(r.diagnosing ? LocalizedStringKey("점검하는 중…") : LocalizedStringKey("점검만 하기")) { r.diagnose() }
                    .disabled(r.diagnosing || r.fixing)
            }
            ForEach(r.diagnosis) { d in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: d.icon).foregroundStyle(d.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: d.title).font(.system(size: 12, weight: .semibold))
                        Text(verbatim: d.detail).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .help(d.techName)
                    Spacer()
                    fix(d)
                }
            }
        } header: {
            Text("점검과 고치기")
        } footer: {
            Text("뭐가 문제인지 몰라도 ‘자동으로 고치기’만 누르면 돼요. 점검한 뒤 빠진 것을 설치하고, 꺼지지 않은 프로그램을 끄고, 설정을 다시 맞춰요. 게임 파일과 게임 설정은 건드리지 않아요.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: r.busy) { _, busy in
            if !busy && recheck { recheck = false; r.diagnose() }
        }
    }

    @ViewBuilder func fix(_ d: DiagItem) -> some View {
        switch (d.id, d.state) {
        case ("runtime", "warn"): Button("바꾸기") { recheck = true; r.updateRuntimeNow() }.disabled(r.updateBlocked || r.fixing)
        case ("runtime", "fail"), ("prefix", "fail"): Button("준비하기") { recheck = true; r.run(["setup"]) }.disabled(r.busy || r.fixing)
        case ("rosetta", "fail"): Button("설치하기") { recheck = true; r.installRosetta() }.disabled(r.busy || r.fixing)
        case ("leftovers", "warn"): Button("정리하기") { recheck = true; r.repair() }.disabled(r.busy || r.fixing || r.gameRunning)
        case ("download", "warn"): Button("이어 받기") { recheck = true; r.resumeDownload() }.disabled(r.busy || r.fixing || r.gameRunning)
        case ("macos", "warn"): Button("소프트웨어 업데이트 열기") { MacNotice.openSoftwareUpdate() }
        default: EmptyView()
        }
    }
}


// MARK: - Game memory and CPU (live log)

/// Memory and CPU of the game's processes, for the live log after Game Start. Reads them with proc_pidinfo, which
/// needs no permission for the user's own processes. CPU is the share since the last sample (100 = one core), counted
/// per process so a process that starts or ends between samples doesn't skew it. One instance per watch, used only on
/// the watch's own queue.
final class GameUsage: @unchecked Sendable {
    private var prev: [pid_t: UInt64] = [:], prevAt: UInt64 = 0
    func sample(_ pids: [pid_t]) -> (memory: Int64, cpu: Int) {
        var mem: UInt64 = 0, delta: UInt64 = 0, now: [pid_t: UInt64] = [:]
        var tb = mach_timebase_info_data_t(); mach_timebase_info(&tb)
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        for pid in pids {
            var info = proc_taskinfo()
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { continue }
            mem += GameUsage.footprint(pid) ?? info.pti_resident_size
            // Mach time units on Apple silicon -> ns
            let ns = (info.pti_total_user + info.pti_total_system) * UInt64(tb.numer) / UInt64(max(tb.denom, 1))
            now[pid] = ns
            if let p = prev[pid], ns >= p { delta += ns - p }
        }
        let at = DispatchTime.now().uptimeNanoseconds
        let pct = prevAt > 0 && at > prevAt ? Int(delta * 100 / (at - prevAt)) : 0
        prev = now; prevAt = at
        return (Int64(mem), pct)
    }
    /// The memory Activity Monitor shows (phys_footprint: compressed and swapped-out pages count too, unlike RSS, which
    /// shrinks exactly when memory runs short).
    static func footprint(_ pid: pid_t) -> UInt64? {
        var info = rusage_info_v2()
        let rc = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
        }
        return rc == 0 ? info.ri_phys_footprint : nil
    }
}

// MARK: - Official launcher disk reads (verify progress)

/// How many bytes the official launcher processes have read from disk in their lifetime (proc_pid_rusage, same user,
/// no permission needed). While Game Start waits, a fast climb with no game yet means the official launcher is
/// verifying the game files; the share of the game folder read so far gives a rough percentage.
enum LauncherIO {
    nonisolated static func bytesRead() -> UInt64 {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        p.arguments = ["-f", "SilverPalaceLauncherGlobal\\.exe"]
        p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return 0 }
        p.waitUntilExit()
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        var total: UInt64 = 0
        for pid in out.split(separator: "\n").compactMap({ pid_t($0.trimmingCharacters(in: .whitespaces)) }) {
            var info = rusage_info_v2()
            let rc = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
            }
            if rc == 0 { total += info.ri_diskio_bytesread }
        }
        return total
    }
}

/// 설정 코드 불러오기 (설정 > 일반 > 설정 공유): 붙여 넣으면 무엇이 바뀌는지 먼저 보여 주고, 누르면 불러와요
struct ProfileSheet: View {
    @ObservedObject var r: Runner
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var items: [(String, String)] = []
    @State private var error: String?
    @State private var working = false

    /// 코드 안 키의 이름 (게임 그래픽 칸은 게임 설정 파일의 이름 그대로 보여요)
    static func label(_ k: String) -> String {
        switch k {
        case "engine": return String(localized: "그래픽 엔진")
        case "dx": return "DirectX"
        case "metalfx": return "MetalFX"
        case "metal4": return "Metal 4"
        case "vram_cap": return String(localized: "그래픽 메모리 줄이기")
        case "retina": return String(localized: "Retina 해상도")
        case "dxmt_fps": return String(localized: "DX11 프레임 제한")
        case "refresh_hz": return String(localized: "화면 주사율")
        case "g.FrameRateLimit": return String(localized: "게임 프레임 제한")
        case "g.bUseVSync": return String(localized: "수직 동기")
        default: return k.hasPrefix("g.sg.") ? String(localized: "게임 그래픽") + " · " + String(k.dropFirst(5)) : k
        }
    }
    var info: [String: String] { Dictionary(items.filter { ["chip", "mem", "macos"].contains($0.0) }, uniquingKeysWith: { a, _ in a }) }
    var changes: [(String, String)] { items.filter { !["chip", "mem", "macos", "v"].contains($0.0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("설정 코드 불러오기").font(.system(size: 15, weight: .bold))
            TextEditor(text: $code)
                .font(.system(size: 11, design: .monospaced))
                .scrollContentBackground(.hidden).padding(6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Ink.well))
                .frame(height: 70)
                .onChange(of: code) { _, v in
                    items = []; error = nil
                    let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard t.hasPrefix("SPP1-") else { if !t.isEmpty { error = String(localized: "설정 코드가 아니에요. SPP1-로 시작하는 코드를 통째로 붙여 넣어 주세요.") }; return }
                    r.previewProfile(t) { list, err in if code.trimmingCharacters(in: .whitespacesAndNewlines) == t { items = list ?? []; error = err } }
                }
            if let e = error {
                Text(verbatim: e).font(.system(size: 11)).foregroundStyle(Ink.waiting)
            }
            if !changes.isEmpty {
                Text(verbatim: String(localized: "만든 맥") + ": " + [info["chip"], info["mem"].map { "\($0) GB" }, info["macos"].map { "macOS \($0)" }]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 12, weight: .medium))
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(changes.enumerated()), id: \.offset) { _, kv in
                            HStack {
                                Text(verbatim: Self.label(kv.0)).font(.system(size: 11.5))
                                Spacer()
                                Text(verbatim: kv.1).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(maxHeight: 200)
                Text("칩이나 메모리가 다른 맥의 설정이면 더 무겁거나 가벼울 수 있어요. 불러오기 전 게임 그래픽 설정은 백업해 둬요.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("취소") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(working ? LocalizedStringKey("불러오는 중…") : LocalizedStringKey("불러오기")) {
                    working = true
                    r.importProfile(code.trimmingCharacters(in: .whitespacesAndNewlines)) { ok in working = false; if ok { dismiss() } }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(changes.isEmpty || working || r.gameRunning)
            }
        }
        .padding(20)
        .frame(width: 480, height: 460)
        .background(Ink.ground)
    }
}
