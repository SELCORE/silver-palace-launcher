// Launcher features ported from the Azur Promilia launcher: menu bar icon, global hotkeys (game screenshot,
// force quit), after-game behavior, problem reports, release notes and rollback, storage (move, clean, uninstall).
// Everything the user reads goes through Localizable.strings (keys are the Korean source strings).
import SwiftUI
import AppKit
import Carbon.HIToolbox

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

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { Runner.shared.start() }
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

    static let issueBase = "https://github.com/SELCORE/silver-palace-launcher/issues/new"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("문제 보고").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("이메일, 사용자 이름, 홈 폴더 경로, 실행 토큰은 가렸어요. 올리기 전에 내용을 한 번 읽어 보고, 맨 위 ‘What happened’ 아래에 무슨 일이 있었는지 적어 주세요. 이슈는 GitHub에 공개돼요.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("제목", text: $draft.title)
            TextEditor(text: $draft.text)
                .font(.system(size: 11, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Ink.well))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.rule))
            if truncated {
                Text("보고서가 길어서 GitHub 주소에는 앞부분만 넣었어요. ‘파일 보기’로 연 파일을 이슈에 끌어다 붙여 주세요.")
                    .font(.system(size: 11)).foregroundStyle(Ink.waiting)
            }
            HStack {
                Button("파일 보기") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: draft.path)]) }
                Button("복사") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(draft.text, forType: .string)
                }
                Spacer()
                Button("GitHub에 이슈 열기") {
                    let (url, cut) = Self.issueURL(title: draft.title, body: draft.text)
                    truncated = cut
                    NSWorkspace.shared.open(url)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 720, height: 540)
    }

    /// A prefilled "new issue" link. GitHub refuses very long addresses, so the body is cut to fit.
    static func issueURL(title: String, body: String) -> (URL, Bool) {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        let base = issueBase + "?title=" + enc(title) + "&body="
        let limit = 7000 - base.count
        var b = enc(body), cut = false
        if b.count > limit {
            cut = true
            var lines = body.components(separatedBy: "\n")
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
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("새 런처 v\(r.newVersion ?? "")").font(.system(size: 17, weight: .bold))
            Text("지금 쓰는 버전: v\(r.appVersion)").font(.system(size: 12)).foregroundStyle(.secondary)
            ScrollView {
                Group {
                    if let notes = r.releaseNotes {
                        Text(Self.render(notes)).textSelection(.enabled)
                    } else {
                        Text("변경 사항을 불러오는 중…").foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 8).fill(Ink.well))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.rule))
            HStack {
                if let u = r.releaseURL, let url = URL(string: u) {
                    Button("GitHub에서 보기") { NSWorkspace.shared.open(url) }
                }
                Spacer()
                Button("나중에") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("업데이트") { dismiss(); r.startUpdate() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(r.maintenanceBlocked)
                    .help(r.wineBusy ? "게임과 공식 실행기를 끈 뒤에 업데이트할 수 있어요" : "받아서 바꾸고 런처를 다시 열어요")
            }
        }
        .padding(20)
        .frame(width: 560, height: 460)
        .task { await r.loadReleaseNotes() }
    }

    /// GitHub release notes are Markdown: keep links and emphasis, turn headings and bullets into plain lines.
    static func render(_ md: String) -> AttributedString {
        let lines = md.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n").map { line -> String in
            var l = line
            while l.hasPrefix("#") { l.removeFirst() }
            if l.hasPrefix("* ") || l.hasPrefix("- ") { l = "• " + l.dropFirst(2) }
            return l.trimmingCharacters(in: .whitespaces).isEmpty ? "" : l
        }
        let text = lines.joined(separator: "\n")
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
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
