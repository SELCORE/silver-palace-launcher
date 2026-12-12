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

// MARK: - Global hotkeys

/// System-wide shortcuts through the Carbon hot key API: they work while the game is in front and need no
/// Accessibility permission. ⌘⇧9 takes a screenshot of the game window, ⌃⌥⌘G force-quits the game.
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

/// Saves the game window (not the whole screen) to ~/Pictures/Silver Palace with screencapture.
/// macOS asks once for Screen Recording permission for the launcher.
@MainActor
enum Screenshot {
    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/Silver Palace")
    }

    static func openFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    /// Process ids of the game (the Shipping exe owns the window; the bootstrap exe only when it is alone).
    static func gamePIDs() -> [pid_t] {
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
        let pids = Set(gamePIDs())
        guard !pids.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        var onScreen: (CGWindowID, pid_t, CGFloat)?, elsewhere: (CGWindowID, pid_t, CGFloat)?
        for w in list {
            guard let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pids.contains(pid),
                  ((w[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0) == 0,
                  let num = (w[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bd as CFDictionary) else { continue }
            let area = rect.width * rect.height
            if (w[kCGWindowIsOnscreen as String] as? Bool) == true {
                if area > (onScreen?.2 ?? 0) { onScreen = (num, pid, area) }
            } else if anySpace, rect.width >= 640, rect.height >= 360, area > (elsewhere?.2 ?? 0) {
                elsewhere = (num, pid, area)
            }
        }
        return (onScreen ?? elsewhere).map { ($0.0, $0.1) }
    }
    static func gameWindow() -> CGWindowID? { gameWindowAndOwner()?.window }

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
                    } else {
                        NSSound.beep()
                    }
                }
            }
        }
        try? p.run()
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
    }
    /// Shows our notification (server open) even while the launcher is the app in front
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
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
        if r.hung { Text("게임이 멈춘 것 같아요") }
        Divider()
        Button("런처 열기") { open() }
        Button("게임시작") { r.play() }.disabled(!r.canPlay)
        Button("게임 스크린샷") { Screenshot.take() }
            .keyboardShortcut("9", modifiers: [.command, .shift])
            .disabled(!r.gameRunning)
        Button("스크린샷 폴더 열기") { Screenshot.openFolder() }
        Divider()
        Button("게임 강제 종료") { r.stopWine() }
            .keyboardShortcut("g", modifiers: [.command, .option, .control])
            .disabled(!r.running)
        Button("문제 보고…") { open(); r.makeReport() }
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
}

struct ReportSheet: View {
    @ObservedObject var r: Runner
    @State var draft: ReportDraft
    @Environment(\.dismiss) private var dismiss
    @State private var truncated = false
    @State private var area = 0
    @State private var what = ""
    @State private var steps = ""
    @State private var when = ReportSheet.now()
    @State private var showDiag = false

    static let issueBase = "https://github.com/SELCORE/silver-palace-launcher/issues/new"
    /// 항목 이름(이 앱의 언어)과 GitHub 양식의 값. .github/ISSUE_TEMPLATE/bug_report.yml의 area 선택지와 같아야 해요.
    static var areas: [(LocalizedStringKey, String)] {
        [("게임이 안 켜져요", "The game won't start"), ("게임이 멈추거나 꺼져요", "The game freezes or quits"),
         ("다운로드·설치", "Download or install"), ("그래픽·성능", "Graphics or performance"),
         ("런처 화면", "Launcher window"), ("기타", "Other")]
    }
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
            Picker("어떤 문제인가요?", selection: $area) {
                ForEach(Self.areas.indices, id: \.self) { i in Text(Self.areas[i].0).tag(i) }
            }
            .fixedSize()
            field("무슨 일이 있었나요?", text: $what, height: 84)
            field("어떻게 하면 다시 생기나요? (모르면 비워 두세요)", text: $steps, height: 56)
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
            if truncated {
                Text("보고서가 길어서 GitHub 주소에는 앞부분만 넣었어요. ‘파일 보기’로 연 파일을 이슈에 끌어다 붙여 주세요.")
                    .font(.system(size: 11)).foregroundStyle(Ink.waiting)
            }
            Spacer(minLength: 0)
            HStack {
                Button("파일 보기") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: draft.path)]) }
                Button("복사") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(markdown, forType: .string)
                }
                Spacer()
                Button("GitHub에 이슈 열기") {
                    let (url, cut) = Self.issueURL(title: title, fields: fields, report: draft.text)
                    truncated = cut
                    NSWorkspace.shared.open(url)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(what.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 720, height: 600)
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
    var title: String { "[\(areaValue)] " + draft.title }
    /// GitHub 양식의 칸 id와 값 (bug_report.yml)
    var fields: [(String, String)] {
        [("area", areaValue), ("what-happened", what), ("steps", steps), ("when", when)]
    }
    /// 양식으로 낸 이슈와 같은 모양의 글 (복사용)
    var markdown: String {
        func v(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "_No response_" : s }
        return "### What kind of problem is it?\n\n\(areaValue)\n\n### What happened?\n\n\(v(what))\n\n### Steps to reproduce\n\n\(v(steps))"
            + "\n\n### When did it happen?\n\n\(v(when))\n\n### Launcher report\n\n\(draft.text)"
    }

    /// A "new issue" link that opens the bug_report form with its fields filled in. GitHub refuses very long addresses,
    /// so each typed field is capped and the launcher report is cut to fit what is left.
    static func issueURL(title: String, fields: [(String, String)], report: String) -> (URL, Bool) {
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
        var base = issueBase + "?template=bug_report.yml&title=" + capped(title, 600)
        for (k, v) in fields where !v.isEmpty { base += "&" + k + "=" + capped(v, 1500) }
        base += "&report="
        let limit = 7000 - base.count
        var b = enc(report)
        if b.count > limit {
            cut = true
            var lines = report.components(separatedBy: "\n")
            func assemble() -> String {
                var s = lines.joined(separator: "\n")
                if lines.filter({ $0.hasPrefix("```") }).count % 2 == 1 { s += "\n```" }
                return s + "\n\n_(Report shortened to fit the link; the full report file is attached below.)_"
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
            BigButton(title: String(localized: "업데이트"), enabled: !r.maintenanceBlocked, width: 168, height: 42, fontSize: 16) {
                dismiss(); r.startUpdate()
            }
            .help(r.wineBusy ? "게임과 공식 실행기를 끈 뒤에 업데이트할 수 있어요" : "받아서 바꾸고 런처를 다시 열어요")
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
    @State private var selected: Set<String> = []
    @State private var askUninstall = false
    @State private var moveTarget: String?

    var moved: Bool { r.homeInfo["home_moved"] == "1" }

    var body: some View {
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
                Button("다른 디스크로 옮기기…") { pickTarget() }
                if moved { Button("이 Mac으로 되돌리기") { r.moveHome("--internal") } }
                Button("Finder에서 보기") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: r.homeInfo["home_real"] ?? r.status["home"] ?? "")])
                }
            }
            .disabled(r.maintenanceBlocked)
        } header: {
            Text("데이터 폴더")
        } footer: {
            Text("Wine, Windows 환경, 게임(약 42GB)이 모두 이 폴더에 있어요. 외장 SSD로 옮기면 원래 자리에는 링크만 남아요. APFS나 Mac OS 확장으로 포맷한 디스크만 쓸 수 있고, 게임할 때는 그 디스크를 연결해 둬야 해요.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .alert("데이터 폴더를 옮길까요?", isPresented: Binding(get: { moveTarget != nil }, set: { if !$0 { moveTarget = nil } })) {
            Button("옮기기") { if let t = moveTarget { r.moveHome(t) }; moveTarget = nil }
            Button("취소", role: .cancel) { moveTarget = nil }
        } message: {
            Text("\(moveTarget ?? "") 안에 ‘Silver Palace Launcher’ 폴더를 만들어 옮겨요. 게임이 들어 있어서 몇 분 걸릴 수 있어요. 끝날 때까지 런처를 끄지 마세요.")
        }

        Section {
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
        } header: {
            Text("정리")
        } footer: {
            Text("게임과 설정은 지우지 않아요. 게임과 공식 실행기가 꺼져 있을 때만 지울 수 있어요.")
                .font(.caption).foregroundStyle(.secondary)
        }

        Section {
            Picker("보관 기간", selection: r.binding("log_keep_days", quiet: true) { r.loadCleanItems() }) {
                Text("끄기").tag("0"); Text("1일").tag("1"); Text("3일").tag("3"); Text("5일").tag("5"); Text("2주").tag("14")
            }
            Picker("최대 크기", selection: r.binding("log_max_gb", quiet: true) { r.loadCleanItems() }) {
                Text("끄기").tag("0"); Text(verbatim: "1GB").tag("1"); Text(verbatim: "2GB").tag("2")
                Text(verbatim: "5GB").tag("5"); Text(verbatim: "10GB").tag("10")
            }
        } header: {
            Text("로그와 문제 보고서 자동 삭제")
        } footer: {
            Text("런처를 켤 때와 게임을 시작할 때 확인해요. 크기를 넘으면 오래된 파일부터 지워요. 게임 시작 시간 기록과 지금 알리고 있는 멈춤 보고서는 남겨요.")
                .font(.caption).foregroundStyle(.secondary)
        }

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
        if panel.runModal() == .OK, let p = panel.url?.path { moveTarget = p }
    }
}

// MARK: - Discord "Playing" status

/// Shows "Playing Silver Palace" on the user's Discord profile while the game runs, through the Discord desktop app's
/// local IPC socket ($TMPDIR/discord-ipc-N, frames of little-endian op + length + JSON). Nothing is sent anywhere
/// else, and nothing happens when Discord isn't running. Closing the socket clears the status.
/// All socket state lives on `queue`, so the class is safe to share.
final class DiscordPresence: @unchecked Sendable {
    static let shared = DiscordPresence()
    /// Application ID of the "Silver Palace" app on the Discord developer portal (its name is what friends see)
    static let appID = ""
    static let enabledKey = "discordPresence"
    static var available: Bool { !appID.isEmpty }

    private let queue = DispatchQueue(label: "discord-presence")
    private var fd: Int32 = -1
    private var since: Date?
    private var lastTry = Date.distantPast

    /// Called on every status update: connects and sets the status while the game runs (retrying at most once a
    /// minute, so Discord can be started later), and clears it when the game ends or the switch is off.
    func update(gameRunning: Bool) {
        let on = Self.available && (UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true)
        let details = String(localized: "Mac에서 플레이 중")
        queue.async {
            guard on && gameRunning else { self.since = nil; self.lastTry = .distantPast; self.disconnect(); return }
            if self.since == nil { self.since = Date() }
            if self.fd >= 0 && !self.alive() { self.disconnect() }   // Discord를 껐다 켰으면 다시 붙어요
            guard self.fd < 0, self.lastTry.timeIntervalSinceNow < -60 else { return }
            self.lastTry = Date()
            guard self.connect() else { return }
            let activity: [String: Any] = ["details": details,
                                           "timestamps": ["start": Int(self.since!.timeIntervalSince1970)]]
            let ok = self.send(op: 1, ["cmd": "SET_ACTIVITY", "nonce": UUID().uuidString,
                                       "args": ["pid": Int(getpid()), "activity": activity]])
            if ok { _ = self.readFrame() } else { self.disconnect() }
        }
    }

    private func connect() -> Bool {
        var dirs = [NSTemporaryDirectory()]
        if let t = ProcessInfo.processInfo.environment["TMPDIR"] { dirs.append(t) }
        dirs.append("/tmp/")
        for d in dirs {
            for i in 0..<10 {
                let path = (d as NSString).appendingPathComponent("discord-ipc-\(i)")
                guard FileManager.default.fileExists(atPath: path), path.utf8.count < 104 else { continue }
                let s = socket(AF_UNIX, SOCK_STREAM, 0)
                guard s >= 0 else { continue }
                var one: Int32 = 1
                setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
                var wait = timeval(tv_sec: 2, tv_usec: 0)
                setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
                var addr = sockaddr_un()
                addr.sun_family = sa_family_t(AF_UNIX)
                withUnsafeMutableBytes(of: &addr.sun_path) { raw in
                    let bytes = Array(path.utf8)
                    raw.copyBytes(from: bytes)
                    raw[bytes.count] = 0
                }
                let r = withUnsafePointer(to: &addr) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        Darwin.connect(s, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                    }
                }
                guard r == 0 else { Darwin.close(s); continue }
                fd = s
                if send(op: 0, ["v": 1, "client_id": Self.appID]), readFrame() { return true }
                disconnect()
            }
        }
        return false
    }
    /// The socket is still open on Discord's side (a peek that returns 0 bytes means Discord closed it)
    private func alive() -> Bool {
        var b: UInt8 = 0
        let n = recv(fd, &b, 1, MSG_PEEK | MSG_DONTWAIT)
        return n > 0 || (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
    }
    private func disconnect() {
        if fd >= 0 { Darwin.close(fd) }
        fd = -1
    }
    private func send(op: UInt32, _ body: [String: Any]) -> Bool {
        guard fd >= 0, let json = try? JSONSerialization.data(withJSONObject: body) else { return false }
        var frame = Data()
        withUnsafeBytes(of: op.littleEndian) { frame.append(contentsOf: $0) }
        withUnsafeBytes(of: UInt32(json.count).littleEndian) { frame.append(contentsOf: $0) }
        frame.append(json)
        return frame.withUnsafeBytes { buf -> Bool in
            var off = 0
            while off < buf.count {
                let n = Darwin.write(fd, buf.baseAddress! + off, buf.count - off)
                if n <= 0 { return false }
                off += n
            }
            return true
        }
    }
    /// Reads one reply frame (Discord answers the handshake with READY and each command with its result)
    private func readFrame() -> Bool {
        var header = [UInt8](repeating: 0, count: 8)
        guard Darwin.read(fd, &header, 8) == 8 else { return false }
        let len = Int(UInt32(header[4]) | UInt32(header[5]) << 8 | UInt32(header[6]) << 16 | UInt32(header[7]) << 24)
        let total = min(len, 65536)
        var body = [UInt8](repeating: 0, count: total)
        var got = 0
        while got < total {
            let n = body.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress! + got, total - got) }
            if n <= 0 { return false }
            got += n
        }
        // op 2 = CLOSE (bad app ID and the like); an "ERROR" event means the command was refused
        if header[0] == 2 { return false }
        let reply = (try? JSONSerialization.jsonObject(with: Data(body))) as? [String: Any]
        return reply?["evt"] as? String != "ERROR"
    }
}
