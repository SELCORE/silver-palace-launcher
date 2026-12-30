// Recording mode (cursor, notifications), the Wine build comparison sheet and their settings rows.
// The game start side (HUD, fixed frame rate, safe mode, crash cause) lives in silverctl.sh; Runner in RunnerCrash.swift and RunnerPlay.swift
// reads its status lines.

import AppKit
import SwiftUI

// MARK: - Recording mode

/// While a game started with recording mode runs: hides the Mac cursor whenever the game is the front app, and keeps
/// the launcher's own banners quiet. macOS has no API for an app to switch on Do Not Disturb, so for the system's
/// notifications it runs two Shortcuts the user can make once ("Silver Palace Recording On" / "... Off", each with a
/// Set Focus action); without them it does nothing there and Settings says so.
@MainActor
enum RecordingMode {
    static let cursorKey = "recCursor", quietKey = "recQuiet"
    nonisolated static let shortcutOn = "Silver Palace Recording On"
    nonisolated static let shortcutOff = "Silver Palace Recording Off"
    static var hideCursor: Bool { UserDefaults.standard.object(forKey: cursorKey) as? Bool ?? true }
    static var quiet: Bool { UserDefaults.standard.object(forKey: quietKey) as? Bool ?? true }

    private(set) static var active = false
    /// The launcher's own banners stay silent
    static var quietNow: Bool { active && quiet }
    private static var timer: Timer?
    private static var hidden = false
    private static var shownByKey = false     // ⌃⌥⌘H brought the cursor back for now
    private static var ranShortcut = false
    private static var gamePid: pid_t = 0
    private static var pidAt = Date.distantPast

    static func sync(on: Bool) { if on { begin() } else { end() } }

    static func begin() {
        guard !active else { return }
        active = true; shownByKey = false; gamePid = 0; pidAt = .distantPast
        ranShortcut = quiet
        if quiet { runShortcut(shortcutOn) }
        HotKeys.shared.apply()   // ⌃⌥⌘H는 녹화 모드로 켠 게임이 도는 동안에만 잡아요
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in MainActor.assumeIsolated { tick() } }
    }

    static func end() {
        guard active else { return }
        active = false
        timer?.invalidate(); timer = nil
        showCursor()
        if ranShortcut { runShortcut(shortcutOff) }   // only undo what this game start switched on
        ranShortcut = false
        HotKeys.shared.apply()
    }

    /// ⌃⌥⌘H: show the cursor again (menus, inventory) or hide it again
    static func toggleCursor() {
        guard active, hideCursor else { NSSound.beep(); return }
        shownByKey.toggle()
        tick()
    }

    private static func tick() {
        guard active, hideCursor, !shownByKey else { showCursor(); return }
        if Date().timeIntervalSince(pidAt) > 3 {
            pidAt = Date()
            gamePid = Screenshot.gameWindowAndOwner(anySpace: true)?.pid ?? 0
        }
        if gamePid != 0, NSWorkspace.shared.frontmostApplication?.processIdentifier == gamePid {
            if !hidden, backgroundCursor { hidden = CGDisplayHideCursor(CGMainDisplayID()) == .success }
        } else {
            showCursor()
        }
    }

    private static func showCursor() {
        guard hidden else { return }
        hidden = false
        CGDisplayShowCursor(CGMainDisplayID())
    }

    /// An app that isn't in front can't hide the cursor unless its window server connection says it sets the cursor in
    /// the background. That switch has no public API; the two functions are looked up at run time, so a macOS without
    /// them only means the cursor stays visible.
    static let backgroundCursor: Bool = {
        typealias Conn = @convention(c) () -> Int32
        typealias SetProp = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        guard let h = dlopen(nil, RTLD_NOW), let c = dlsym(h, "_CGSDefaultConnection"),
              let p = dlsym(h, "CGSSetConnectionProperty") else { return false }
        let cid = unsafeBitCast(c, to: Conn.self)()
        return unsafeBitCast(p, to: SetProp.self)(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
    }()

    // MARK: Shortcuts (Focus)
    nonisolated private static func shortcuts(_ args: [String]) -> String? {
        let tool = "/usr/bin/shortcuts"
        guard FileManager.default.isExecutableFile(atPath: tool) else { return nil }
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: tool); p.arguments = args
        p.standardOutput = out; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
    nonisolated private static func has(_ name: String) -> Bool {
        (shortcuts(["list"]) ?? "").split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces) == name }
    }
    nonisolated private static func runShortcut(_ name: String) {
        DispatchQueue.global(qos: .utility).async {
            if has(name) { _ = shortcuts(["run", name]) }
        }
    }
    /// For Settings: are both shortcuts there?
    static func checkShortcuts(_ done: @escaping @MainActor (Bool) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let ok = has(shortcutOn) && has(shortcutOff)
            DispatchQueue.main.async { MainActor.assumeIsolated { done(ok) } }
        }
    }
    static func openFocusSettings() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension") { NSWorkspace.shared.open(u) }
    }
}

/// Settings > Game: the recording mode rows
struct RecordingRows: View {
    @ObservedObject var r: Runner
    @AppStorage(RecordingMode.cursorKey) var cursor = true
    @AppStorage(RecordingMode.quietKey) var quiet = true
    @State var shortcutsOK: Bool?

    var body: some View {
        FoldRows("녹화", summary: onOff(r.recMode), notes: ["영상을 찍을 때 쓰는 값을 한 번에 켜요. 켜 둔 동안 게임을 켜면 프레임 제한을 고른 값으로 바꾸고 FPS가 보이게 Metal HUD를 띄워요. 끄면 프레임 제한은 다음 게임시작 때 원래 값으로 돌아가요.",
                             "커서는 게임 창이 맨 앞일 때만 숨겨요. 메뉴에서 커서가 필요하면 ⌃⌥⌘H로 다시 보이게 했다가 한 번 더 눌러 숨길 수 있어요.",
                             "macOS는 앱이 방해 금지를 켜지 못하게 해서, 런처는 자기 알림만 꺼요. 단축어 앱에 ‘Silver Palace Recording On’과 ‘Silver Palace Recording Off’라는 단축어(집중 모드 설정 동작)를 만들어 두면 게임을 켤 때와 끌 때 런처가 돌려요.",
                             "안전 모드로 켠 판에서는 녹화 모드가 쉬어요."]) {
            Toggle("녹화 모드", isOn: r.toggle("rec_mode"))
                .onAppear { RecordingMode.checkShortcuts { shortcutsOK = $0 } }
            if r.recMode {
                LabeledContent("프레임 고정") {
                    Picker("프레임 고정", selection: r.binding("rec_fps", quiet: true)) {
                        Text("안 함").tag("off")
                        ForEach(["30", "60", "120"], id: \.self) { Text(verbatim: "\($0) FPS").tag($0) }
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                Toggle("Metal HUD 보이기 (FPS 표시)", isOn: r.toggle("rec_hud"))
                Toggle("게임이 앞에 있을 때 맥 커서 숨기기", isOn: $cursor)
                Toggle("런처 알림 끄기", isOn: $quiet)
                if quiet {
                    HStack(spacing: 8) {
                        Text(shortcutsOK == true ? "집중 모드 단축어를 찾았어요. 게임을 켤 때와 끌 때 돌려요."
                             : "macOS 알림까지 끄려면 집중 모드를 직접 켜 주세요.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("집중 모드 설정 열기") { RecordingMode.openFocusSettings() }.controlSize(.small)
                    }
                }
                if r.gameRunning {
                    Text("게임 중에 바꾼 프레임 고정과 HUD는 다음 게임시작부터 적용돼요.")
                        .font(.caption).foregroundStyle(Ink.waiting)
                }
            }
        }
    }
}

// MARK: - Wine build comparison

/// One line of `silverctl compare`: a group of games on the same Wine, engine, DirectX and resolution (cmp=), or one game (game=)
struct CompareRow: Identifiable {
    let id = UUID()
    let runtime, engine, dx, d3dmetal, res: String
    let games, minutes, fps, low, memAvgMB, memPeakMB, cpu: Int
    let at: Date
    let safe: Bool

    init?(group line: String) {
        let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count == 13, let g = Int(f[5]), let m = Int(f[6]), let fps = Int(f[7]), let low = Int(f[8]),
              let ma = Int(f[9]), let mp = Int(f[10]), let c = Int(f[11]), let t = Double(f[12]) else { return nil }
        runtime = f[0]; engine = f[1]; dx = f[2]; d3dmetal = f[3]; res = f[4]
        games = g; minutes = m; self.fps = fps; self.low = low; memAvgMB = ma; memPeakMB = mp; cpu = c
        at = Date(timeIntervalSince1970: t); safe = false
    }
    init?(game line: String) {
        let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count == 13, let t = Double(f[0]), let m = Int(f[6]), let fps = Int(f[7]), let low = Int(f[8]),
              let ma = Int(f[9]), let mp = Int(f[10]), let c = Int(f[11]) else { return nil }
        runtime = f[1]; engine = f[2]; dx = f[3]; d3dmetal = f[4]; res = f[5]
        games = 1; minutes = m; self.fps = fps; self.low = low; memAvgMB = ma; memPeakMB = mp; cpu = c
        at = Date(timeIntervalSince1970: t); safe = f[12] == "1"
    }

    /// "silver-wine-cx26.3.0-dxmt0.81-sp16-beta3" → "sp16-beta3", "silver-wine-arm64-mach9-0.8.0-a6-beta3" → "arm64 a6-beta3"
    var build: String { Self.build(of: runtime) }
    static func build(of runtime: String) -> String {
        if runtime.contains("arm64"), let r = runtime.range(of: #"a[0-9]+[^/]*$"#, options: .regularExpression) { return "arm64 " + runtime[r] }
        if let r = runtime.range(of: #"sp[0-9]+[^/]*$"#, options: .regularExpression) { return String(runtime[r]) }
        return runtime.replacingOccurrences(of: "silver-wine-", with: "")
    }
    /// "D3DMetal 4.0b4 · DX12 · 3600x2338"
    var setup: String {
        var a = [engine == "d3dmetal" ? "D3DMetal" + (d3dmetal == "-" ? "" : " " + d3dmetal) : engine == "dxmt" ? "DXMT" : engine]
        if dx != "auto" && dx != "-" { a.append("DX" + dx) }
        if res != "-" { a.append(res) }
        return a.joined(separator: " · ")
    }
    /// Same engine, DirectX and resolution: only then is a difference between two Wine builds worth showing
    func comparable(to o: CompareRow) -> Bool { engine == o.engine && dx == o.dx && res == o.res && d3dmetal == o.d3dmetal }
    static func gb(_ mb: Int) -> String { String(format: "%.1f GB", Double(mb) / 1024) }
}

struct CompareSheet: View {
    @ObservedObject var r: Runner
    @Environment(\.dismiss) private var dismiss
    static let fewMinutes = 10   // fewer measured minutes than this: say the record is thin

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("판별 비교").font(.title3.bold())
                Spacer()
                Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("Wine 판을 바꾼 뒤 좋아졌는지 보는 곳이에요. 게임 창이 뜨고 5분 뒤부터, 게임이 맨 앞에 있던 분만 세요. 장면에 따라 값이 달라서 몇 FPS 차이는 뜻이 없을 수 있어요.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if r.compareGroups.isEmpty {
                Text("아직 기록이 없어요. 게임을 5분 넘게 한 판 하면 여기에 보여요.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(r.compareGroups.enumerated()), id: \.element.id) { i, g in
                            groupCard(g, older: i + 1 < r.compareGroups.count ? r.compareGroups[i + 1] : nil, newest: i == 0)
                        }
                        Text("최근 판").font(.headline).padding(.top, 6)
                        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 3) {
                            ForEach(r.compareGames) { g in
                                GridRow {
                                    Text(g.at, format: .dateTime.month().day().hour().minute()).foregroundStyle(.secondary)
                                    Text(verbatim: g.build + (g.safe ? " · " + String(localized: "안전 모드") : ""))
                                    Text(verbatim: "\(g.fps) FPS").monospacedDigit()
                                    Text("가장 낮을 때 \(String(g.low))").foregroundStyle(.secondary)
                                    Text(verbatim: CompareRow.gb(g.memAvgMB)).monospacedDigit()
                                    Text("\(String(g.minutes))분").foregroundStyle(.secondary)
                                }
                            }
                        }
                        .font(.system(size: 11.5))
                    }
                }
            }
        }
        .padding(18)
        .frame(width: 620, height: 460)
        .onAppear { r.loadCompare() }
    }

    func groupCard(_ g: CompareRow, older: CompareRow?, newest: Bool) -> some View {
        let top = max(r.compareGroups.map(\.fps).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: g.build).font(.system(size: 14, weight: .semibold))
                if newest { Text("가장 최근").font(.caption2).padding(.horizontal, 5).padding(.vertical, 1).background(.white.opacity(0.12), in: Capsule()) }
                Text(verbatim: g.setup).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
                Text("\(String(g.games))판 · \(String(g.minutes))분").font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.10))
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3).fill(Ink.silver.opacity(0.85))
                                .frame(width: geo.size.width * CGFloat(g.fps) / CGFloat(top))
                        }
                }
                .frame(height: 8)
                Text(verbatim: "\(g.fps) FPS").font(.system(size: 13, weight: .semibold)).monospacedDigit().frame(width: 64, alignment: .trailing)
            }
            HStack(spacing: 14) {
                Text("가장 낮을 때 \(String(g.low))")
                Text("메모리 평균 \(CompareRow.gb(g.memAvgMB)) · 최고 \(CompareRow.gb(g.memPeakMB))")
                Text(verbatim: "CPU \(g.cpu)%")
            }
            .font(.caption).foregroundStyle(.secondary)
            if let o = older {
                if g.comparable(to: o) {
                    let df = g.fps - o.fps
                    let fpsDiff = String(format: "%+d", df), memDiff = String(format: "%+.1f", Double(g.memAvgMB - o.memAvgMB) / 1024)
                    Text("\(o.build)보다 FPS \(fpsDiff), 메모리 \(memDiff) GB")
                        .font(.caption).foregroundStyle(df > 0 ? Ink.ready : df < 0 ? Ink.waiting : Color.secondary)
                } else {
                    Text("\(o.build)와는 엔진, DirectX나 해상도가 달라서 견주지 않아요.").font(.caption).foregroundStyle(.secondary)
                }
            }
            if g.minutes < Self.fewMinutes {
                Text("기록이 \(String(g.minutes))분뿐이라 아직 믿기 어려워요.").font(.caption).foregroundStyle(Ink.waiting)
            }
        }
        .padding(10)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }
}
