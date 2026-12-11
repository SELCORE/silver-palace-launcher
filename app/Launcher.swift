// 실버 팰리스 런처 (맥용, 비공식): silverctl.sh를 감싸는 SwiftUI 창.
// 화면은 아주르 프로밀리아 런처처럼 한 장짜리예요: 위는 공식 사이트 첫 화면 영상, 아래 막대에 준비 상태 + 큰 시작 단추 하나, 나머지는 설정 창.
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import AVFoundation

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

struct WineEntry: Identifiable, Equatable {
    let name: String, state: String, note: String
    var id: String { name }
}

@MainActor
final class Runner: ObservableObject {
    @Published var log = ""
    @Published var busy = false
    @Published var stage = ""              // 마지막 '==> ' 줄
    @Published var stageDetail = ""        // progress 줄의 설명
    @Published var progress: Double?       // 0...1, 모르면 nil
    @Published var lastError: String?
    @Published var status: [String: String] = [:]
    @Published var settings: [String: String] = [:]
    @Published var wines: [WineEntry] = []
    @Published var verdict: String?        // probe verdict=ok|ace|maybe|blocked

    let script: String = {
        if let p = Bundle.main.path(forResource: "silverctl", ofType: "sh") { return p }
        return FileManager.default.currentDirectoryPath + "/silverctl.sh"
    }()

    func run(_ args: [String], quiet: Bool = false, then: ((String, Bool) -> Void)? = nil) {
        if !quiet {
            busy = true; stage = ""; stageDetail = ""; progress = nil; lastError = nil
            log += "\n$ silverctl \(args.joined(separator: " "))\n"
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script] + args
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
                        if code != 0 { self.log += "(끝: 오류 \(code))\n" }
                        self.refresh()
                    }
                    then?(buf.text, code == 0)
                }
            }
        }
        do { try p.run() } catch { log += "실행 실패: \(error)\n"; busy = false }
    }

    private func take(_ lines: [String], quiet: Bool, buf: LineBuf) {
        for l in lines {
            buf.text += l + "\n"
            if l.hasPrefix("progress=") {
                guard !quiet else { continue }
                let parts = l.dropFirst("progress=".count).split(separator: " ", maxSplits: 1)
                if let first = parts.first, let n = Double(first) { progress = min(max(n / 100, 0), 1) }
                if parts.count > 1 { stageDetail = String(parts[1]) }
                continue
            }
            guard !quiet else { continue }
            if l.hasPrefix("==> ") { stage = String(l.dropFirst(4)); stageDetail = ""; progress = nil }
            if l.hasPrefix("오류: ") { lastError = String(l.dropFirst(4)) }
            log += l + "\n"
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
        run(["status"], quiet: true) { out, _ in self.status = Runner.parse(out); done?() }
        run(["settings"], quiet: true) { out, _ in self.settings = Runner.parse(out) }
        run(["wine-list"], quiet: true) { out, _ in
            self.wines = out.split(separator: "\n").compactMap { line in
                guard line.hasPrefix("wine=") else { return nil }
                let f = line.dropFirst(5).split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
                guard f.count >= 2 else { return nil }
                return WineEntry(name: f[0], state: f[1], note: f.count > 2 ? f[2] : "")
            }
        }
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
    var aceState: String { status["ace"] ?? "없음" }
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
            exe = pick(folder: false, types: [Runner.exeType], prompt: "받아 둔 실버 팰리스 설치 파일(.exe)",
                       start: NSHomeDirectory() + "/Downloads")
        }
        guard let exe else { return }
        run(["install", exe]) { _, _ in self.refresh { if !self.hasGame { notFound() } } }
    }
    func linkGame() {
        if let p = pick(folder: true, prompt: "윈도우에서 받아 둔 실버 팰리스 폴더") { run(["link-game", p]) }
    }
    func pickExe(_ kind: String) {
        let prompt = kind == "game" ? "게임 실행 파일(.exe)" : "공식 실행기(.exe)"
        if let p = pick(folder: false, types: [Runner.exeType], prompt: prompt, start: driveC) { run(["set-exe", kind, p]) }
    }
    func importGPTK() {
        if let p = pick(folder: false, types: [UTType(filenameExtension: "dmg") ?? .diskImage],
                        prompt: "Evaluation environment for Windows games 디스크 이미지", start: NSHomeDirectory() + "/Downloads") {
            run(["gptk-import", p])
        }
    }
    func importWine() {
        if let p = pick(folder: true, prompt: "bin/wine이 들어 있는 Wine 폴더") { run(["wine-import", p]) }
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

func short(_ p: String) -> String { p.isEmpty ? "없음" : (p as NSString).lastPathComponent }

// MARK: - 밤의 계기판: 흑연 바탕, 은색 선, 불 켜진 키 하나.
enum Ink {
    static let ground   = Color(red: 0.067, green: 0.071, blue: 0.082)
    static let panel    = Color(red: 0.098, green: 0.104, blue: 0.118)
    static let well     = Color(red: 0.052, green: 0.055, blue: 0.064)
    static let rule     = Color.white.opacity(0.075)
    static let silver   = Color(red: 0.86, green: 0.875, blue: 0.9)
    static let dim      = Color(red: 0.58, green: 0.61, blue: 0.67)
    static let faint    = Color(red: 0.42, green: 0.45, blue: 0.5)
    static let ready    = Color(red: 0.47, green: 0.84, blue: 0.62)
    static let waiting  = Color(red: 0.96, green: 0.73, blue: 0.38)
    static let danger   = Color(red: 0.95, green: 0.45, blue: 0.42)
    static let off      = Color(red: 0.27, green: 0.29, blue: 0.33)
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

/// 불 켜진 키: 은색 판에 짙은 글씨. 화면에 하나만 써요.
struct LitKey: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(enabled ? Ink.ground : Ink.dim)
            .padding(.vertical, 15).frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(enabled
                          ? AnyShapeStyle(LinearGradient(colors: [Color(white: 0.96), Color(red: 0.76, green: 0.78, blue: 0.82)], startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(Ink.panel))
            )
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(enabled ? Color.white.opacity(0.6) : Ink.rule, lineWidth: 1))
            .shadow(color: .black.opacity(enabled ? 0.5 : 0), radius: configuration.isPressed ? 2 : 10, y: configuration.isPressed ? 1 : 5)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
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
                     with: .linearGradient(Gradient(colors: [Color(red: 0.09, green: 0.10, blue: 0.12), Ink.ground, Color(red: 0.04, green: 0.045, blue: 0.055)]),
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

// MARK: - 움직이는 배경 (공식 사이트 첫 화면 영상)

/// 공식 사이트(silverpalace.elementagames.com) 첫 화면 영상을 배경으로 써요.
/// 처음 한 번 사이트에서 받아 이 맥의 cache/art/site에만 둬요 (저장소·릴리스에는 넣지 않아요).
@MainActor
final class SiteArt: ObservableObject {
    static let videoURL = URL(string: "https://silverpalace.elementagames.com/media/home_kv.mp4")!
    @Published var video: URL?
    /// 영상의 첫 장면 (영상을 끄거나 게임 중일 때)
    @Published var still: NSImage?

    var dir: URL {
        let home = ProcessInfo.processInfo.environment["SILVER_HOME"]
            ?? (NSHomeDirectory() + "/Library/Application Support/Silver Palace Launcher")
        return URL(fileURLWithPath: home).appendingPathComponent("cache/art/site")
    }

    func load() async {
        let fm = FileManager.default, d = dir
        let video = d.appendingPathComponent("hero.mp4"), stillFile = d.appendingPathComponent("hero.jpg")
        let tagFile = d.appendingPathComponent("hero.tag")
        let had = fm.fileExists(atPath: video.path)
        if had { await show(video, stillFile) }
        // 일주일에 한 번, 사이트 영상이 바뀌었는지(ETag, Last-Modified) 봐요. 못 보면 받아 둔 영상을 그대로 써요.
        let ud = UserDefaults.standard
        if had && Date().timeIntervalSince1970 - ud.double(forKey: "siteVideoChecked") < 7 * 86400 { return }
        var head = URLRequest(url: Self.videoURL, timeoutInterval: 15)
        head.httpMethod = "HEAD"
        head.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        guard let (_, r) = try? await URLSession.shared.data(for: head),
              let http = r as? HTTPURLResponse, http.statusCode == 200 else { return }
        ud.set(Date().timeIntervalSince1970, forKey: "siteVideoChecked")
        let stamp = (http.value(forHTTPHeaderField: "ETag") ?? "") + "|" + (http.value(forHTTPHeaderField: "Last-Modified") ?? "")
        if had && (try? String(contentsOf: tagFile, encoding: .utf8)) == stamp { return }
        var get = URLRequest(url: Self.videoURL, timeoutInterval: 120)
        get.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        guard let (tmp, resp) = try? await URLSession.shared.download(for: get),
              let h = resp as? HTTPURLResponse, h.statusCode == 200,
              (h.mimeType ?? "").hasPrefix("video/") else { return }
        try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        self.video = nil   // 재생 중인 파일을 바꾸기 전에 내려요
        try? fm.removeItem(at: video)
        try? fm.removeItem(at: stillFile)
        guard (try? fm.moveItem(at: tmp, to: video)) != nil else { return }
        try? stamp.write(to: tagFile, atomically: true, encoding: .utf8)
        await show(video, stillFile)
    }

    private func show(_ video: URL, _ stillFile: URL) async {
        if !FileManager.default.fileExists(atPath: stillFile.path) {
            let g = AVAssetImageGenerator(asset: AVURLAsset(url: video))
            g.maximumSize = CGSize(width: 1920, height: 1080)
            if let (cg, _) = try? await g.image(at: CMTime(seconds: 1, preferredTimescale: 600)) {
                let rep = NSBitmapImageRep(cgImage: cg)
                try? rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9])?.write(to: stillFile)
            }
        }
        still = NSImage(contentsOf: stillFile)
        self.video = video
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
        /// 창이 화면에 보이고 재생해야 할 때만 틀어요.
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

/// 큰 시작 단추: 공식 사이트의 ‘지금 다운로드’처럼 크림빛 금색 판에 짙은 글씨.
struct GoldButton: View {
    let title: String
    let icon: String?
    let busy: Bool
    let enabled: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if busy { ProgressView().controlSize(.small).tint(Gold.ink) }
                else if let icon { Image(systemName: icon).font(.system(size: 15, weight: .bold)) }
                Text(title).font(.system(size: 19, weight: .bold))
            }
            .frame(width: 222, height: 58)
            .foregroundStyle(enabled ? Gold.ink : .white.opacity(0.7))
            .background(
                LinearGradient(colors: enabled
                               ? [hover ? Color(red: 1, green: 0.97, blue: 0.88) : Gold.light, hover ? Color(red: 0.88, green: 0.76, blue: 0.52) : Gold.deep]
                               : [Color.white.opacity(0.22), Color.white.opacity(0.14)],
                               startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(enabled ? 0.55 : 0.1), lineWidth: 1))
            .overlay(alignment: .leading) { diamond.padding(.leading, 8) }
            .overlay(alignment: .trailing) { diamond.padding(.trailing, 8) }
            .shadow(color: .black.opacity(enabled ? 0.35 : 0), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!enabled)
        .onHover { hover = $0 }
    }
    var diamond: some View {
        Rectangle().fill(enabled ? Gold.ink.opacity(0.55) : .white.opacity(0.25))
            .frame(width: 5, height: 5).rotationEffect(.degrees(45))
    }
}

enum Gold {
    static let light = Color(red: 0.97, green: 0.93, blue: 0.82)
    static let deep  = Color(red: 0.84, green: 0.72, blue: 0.48)
    static let ink   = Color(red: 0.11, green: 0.09, blue: 0.06)
    static let line  = Color(red: 0.84, green: 0.72, blue: 0.48).opacity(0.35)
}

// MARK: - 첫 화면 (아주르 런처처럼: 위는 영상, 아래는 상태와 큰 단추)

struct ContentView: View {
    @StateObject var r = Runner()
    @StateObject var art = SiteArt()
    @AppStorage("motionBackground") var motionBackground = true
    @State var showSettings = false
    @State var showLog = false
    @State var askExe = false

    static let width: CGFloat = 960
    static let heroHeight: CGFloat = 412   // 제목 줄 아래부터. 영상은 제목 줄 뒤까지 이어져요.
    static let barHeight: CGFloat = 150

    enum Primary { case loading, busy, setup, install, play, running }
    var primary: Primary {
        if !r.loaded { return .loading }
        if r.busy { return .busy }
        if !r.wineReady { return .setup }
        if !r.hasGame { return .install }
        return r.running ? .running : .play
    }

    var body: some View {
        VStack(spacing: 0) {
            hero
            bottomBar
        }
        .frame(width: Self.width, height: Self.heroHeight + Self.barHeight)
        // 배경 영상만 창 제목 줄 뒤까지 그려요 (창 버튼이 영상 위에 떠요).
        .background(alignment: .top) { heroArt.ignoresSafeArea() }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .tint(Ink.silver)
        .preferredColorScheme(.dark)
        .onAppear { r.refresh() }
        .task { await art.load() }
        .sheet(isPresented: $showSettings) { SettingsSheet(r: r, askExe: $askExe) }
        .sheet(isPresented: $showLog) { LogSheet(r: r) }
        .alert("설치된 실행 파일을 찾지 못했어요", isPresented: $askExe) {
            Button("게임 실행 파일 고르기…") { r.pickExe("game") }
            Button("나중에", role: .cancel) {}
        } message: {
            Text("받은 .exe가 설치 프로그램이 아니라 게임 자체라면 그 파일을, 설치가 끝났다면 C 드라이브 안의 게임 .exe를 골라 주세요.")
        }
    }

    // MARK: 위: 배경 영상, 이름, 상태

    var heroArt: some View {
        let h = Self.heroHeight + 40
        return ZStack {
            if motionBackground, let v = art.video {
                // Wine이 켜져 있거나 다른 창이 덮고 있으면 멈춰요.
                LoopingVideo(url: v, playing: !r.running && !showSettings && !showLog)
                    .frame(width: Self.width, height: h)
                    .clipped()
            } else if let s = art.still {
                Image(nsImage: s).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: Self.width, height: h).clipped()
            } else {
                Backdrop()
            }
            // 아래는 막대 색으로 이어지게, 위는 창 버튼과 글자가 잘 보이게
            LinearGradient(colors: [.clear, .clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.25))
        }
        .frame(width: Self.width, height: h)
    }

    var hero: some View {
        ZStack(alignment: .top) {
            topBar
            VStack(alignment: .leading, spacing: 6) {
                Spacer()
                notices
            }
            .frame(width: Self.width - 36, alignment: .leading)
            .padding(.bottom, 14)
        }
        .frame(width: Self.width, height: Self.heroHeight)
    }

    var topBar: some View {
        HStack(spacing: 10) {
            Text("SILVER PALACE LAUNCHER")
                .font(.system(size: 12, weight: .heavy)).tracking(1.6)
                .foregroundStyle(.white.opacity(0.85))
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(r.running ? Ink.ready : Color.gray).frame(width: 7, height: 7)
                Text(r.running ? "Wine 실행 중" : "꺼져 있음").font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(.black.opacity(0.45), in: Capsule())
            iconButton("text.alignleft", "기록") { showLog = true }
            iconButton("gearshape.fill", "설정 (⌘,)") { showSettings = true }
                .keyboardShortcut(",", modifiers: .command)
        }
        .padding(.horizontal, 18).padding(.top, 4)
        .frame(width: Self.width, alignment: .top)
    }
    func iconButton(_ name: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 26)
                .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain).help(help)
    }

    /// 영상 왼쪽 아래에 쌓이는 알림
    @ViewBuilder var notices: some View {
        if primary == .busy {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(r.stage.isEmpty ? "작업 중이에요" : r.stage).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    if let p = r.progress { Text("\(Int(p * 100))%").font(.system(size: 12).monospacedDigit()).foregroundStyle(.white.opacity(0.7)) }
                }
                if !r.stageDetail.isEmpty {
                    Text(r.stageDetail).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
                if let p = r.progress { ProgressView(value: p).progressViewStyle(.linear).tint(Gold.deep) }
            }
            .frame(width: 420, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
        }
        if let e = r.lastError, primary != .busy {
            pill(text: e, button: "닫기") { r.lastError = nil }
        }
        if primary == .install && !r.installer.isEmpty {
            pill(text: "다운로드 폴더에서 \(short(r.installer))을(를) 찾았어요. 설치 창이 뜨면 안내대로 진행하고, 위치는 C:\\Games\\SilverPalace를 권해요.")
        }
        if primary == .play && !r.gptkOK {
            pill(text: "D3DMetal이 없어서 DXMT(DX11)로 켜요. 설정 → 그래픽에서 GPTK를 가져올 수 있어요.")
        }
    }
    func pill(text: String, button: String? = nil, action: (() -> Void)? = nil) -> some View {
        HStack(spacing: 10) {
            Text(text).font(.system(size: 12.5)).lineLimit(2).textSelection(.enabled)
            if let button, let action {
                Button(button, action: action).buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Gold.light)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
        .frame(maxWidth: 620, alignment: .leading)
    }

    // MARK: 아래 막대: 준비 상태 + 큰 단추

    var headline: String {
        switch primary {
        case .loading: "상태를 읽고 있어요"
        case .busy: r.stage.isEmpty ? "작업 중이에요" : r.stage
        case .setup: r.runtimeOK ? "Windows 환경을 만들어야 해요" : "먼저 Wine을 준비해요"
        case .install: r.installer.isEmpty ? "게임을 설치해요" : "설치 파일을 찾았어요"
        case .play: "준비됐어요"
        case .running: "실버 팰리스가 켜져 있어요"
        }
    }
    var detail: String {
        switch primary {
        case .loading: return ""
        case .busy: return r.stageDetail.isEmpty ? "자세한 진행은 ‘기록’에서 볼 수 있어요" : r.stageDetail
        case .setup: return "Wine 런타임(약 296MB)을 받고 Windows 환경을 만들어요. 처음 한 번만 해요."
        case .install: return r.installer.isEmpty ? "받아 둔 Windows 설치 파일(.exe)을 골라 주세요." : short(r.installer)
        case .play: return r.game.isEmpty ? "공식 실행기 · \(short(r.launcher))" : short(r.game)
        case .running: return "끄려면 오른쪽 ⋯ 메뉴에서 ‘모든 Wine 끄기’"
        }
    }

    var bottomBar: some View {
        HStack(alignment: .center, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 16) {
                    lamp("Wine", r.wineReady ? .ready : .next)
                    lamp("D3DMetal", r.gptkOK ? .ready : .warn)
                    lamp("게임", r.hasGame ? .ready : (r.wineReady ? .next : .later))
                    lamp("검사", verdictLamp)
                }
                Text(headline).font(.system(size: 17, weight: .bold)).lineLimit(1)
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                GoldButton(title: primaryTitle, icon: primaryIcon,
                           busy: primary == .busy || primary == .loading,
                           enabled: !(primary == .busy || primary == .loading || primary == .running),
                           action: primaryAction)
                    .keyboardShortcut(.defaultAction)
                moreMenu
            }
        }
        .padding(.horizontal, 28).padding(.bottom, 12)
        .frame(width: Self.width, height: Self.barHeight)
        .background(LinearGradient(colors: [.black.opacity(0.85), .black.opacity(0.95)], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Gold.line).frame(height: 1) }
        .overlay(alignment: .bottom) {
            Text("Elementa Games, Apple, CodeWeavers와 관련 없는 비공식 도구예요. 배경 영상은 공식 사이트에서 받아 이 맥에만 저장해요.")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.35)).padding(.bottom, 6)
        }
    }

    var moreMenu: some View {
        Menu {
            Button("실행기 없이 게임 바로 켜기") { r.run(["play", "--direct"]) }.disabled(r.busy || r.game.isEmpty)
            Button("ACE 빼고 이번만 켜기") { r.run(["play", "--safe"]) }.disabled(r.busy || !r.hasGame)
            Divider()
            Button("다른 설치 파일로 설치…") { r.install(nil) { askExe = true } }.disabled(r.busy || !r.wineReady)
            Button("게임 폴더 열기") { r.run(["open-game"], quiet: true) }.disabled(!r.wineReady)
            Divider()
            Button("모든 Wine 끄기") { r.run(["stop"]) }
            Button("설정…") { showSettings = true }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).frame(width: 46, height: 58)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.18)))
        .help("다른 동작")
    }

    func lamp(_ t: String, _ s: LampState) -> some View {
        HStack(spacing: 6) {
            Lamp(state: s)
            Text(t).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(s == .later ? 0.4 : 0.7))
        }
    }
    var verdictLamp: LampState {
        switch r.verdict {
        case "ok": .ready
        case "ace", "maybe": .warn
        case "blocked": .bad
        default: .later
        }
    }

    var primaryTitle: String {
        switch primary {
        case .loading: "불러오는 중"
        case .busy: r.progress.map { "\(Int($0 * 100))%" } ?? "작업 중"
        case .setup: "Wine 준비"
        case .install: r.installer.isEmpty ? "설치 파일 고르기" : "게임 설치"
        case .play: "게임 시작"
        case .running: "실행 중"
        }
    }
    var primaryIcon: String? {
        switch primary {
        case .setup: "arrow.down.circle.fill"
        case .install: "square.and.arrow.down.fill"
        case .running: "gamecontroller.fill"
        case .play: "play.fill"
        default: nil
        }
    }
    func primaryAction() {
        switch primary {
        case .setup: r.run(["setup"])
        case .install: r.install(r.installer.isEmpty ? nil : r.installer) { askExe = true }
        case .play: r.run(["play"])
        default: break
        }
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
                    Text(r.log.isEmpty ? "아직 한 일이 없어요." : r.log.trimmingCharacters(in: .newlines))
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
        .frame(width: 720, height: 480)
        .preferredColorScheme(.dark)
    }
}

// MARK: - 설정 창 (게임 / Wine / 그래픽 / 고급)

struct SettingsSheet: View {
    @ObservedObject var r: Runner
    @Binding var askExe: Bool
    @Environment(\.dismiss) var dismiss
    @State var extraArgs = ""
    @AppStorage("motionBackground") var motionBackground = true

    var body: some View {
        VStack(spacing: 0) {
            TabView {
                gameTab.tabItem { Text("게임") }
                wineTab.tabItem { Text("Wine") }
                graphicsTab.tabItem { Text("그래픽") }
                advancedTab.tabItem { Text("고급") }
            }
            .padding([.horizontal, .top], 16)
            HStack {
                if r.busy {
                    ProgressView().controlSize(.small)
                    Text(r.stage.isEmpty ? "작업 중" : r.stage).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button("완료") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(16)
        }
        .frame(width: 660, height: 560)
        .preferredColorScheme(.dark)
        .onAppear { extraArgs = r.settings["extra_args"] ?? "" }
    }

    // 게임
    var gameTab: some View {
        Form {
            Section("설치된 게임") {
                LabeledContent("게임 실행 파일") { pathText(r.game) }
                LabeledContent("공식 실행기") { pathText(r.launcher) }
                HStack {
                    Button("설치 파일로 설치…") { dismiss(); r.install(nil) { askExe = true } }
                    Button("게임 폴더 가져오기…") { r.linkGame() }
                    Menu("직접 고르기") {
                        Button("게임 실행 파일…") { r.pickExe("game") }
                        Button("공식 실행기…") { r.pickExe("launcher") }
                    }.fixedSize()
                    Spacer()
                    Button("Finder에서 보기") { r.run(["open-game"], quiet: true) }
                }
                .disabled(r.busy || !r.wineReady)
                if !r.installer.isEmpty {
                    Text("다운로드 폴더의 설치 파일: \(short(r.installer))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("게임 폴더 검사") {
                LabeledContent("결과") { Text(verdictLine).foregroundStyle(.secondary) }
                Button(r.verdict == nil ? "검사하기" : "다시 검사") { r.probe() }.disabled(r.busy || !r.hasGame)
            }
            Section("실행") {
                LabeledContent("DirectX") {
                    Picker("DirectX", selection: r.binding("dx")) {
                        Text("자동").tag("auto"); Text("DX11").tag("11"); Text("DX12").tag("12")
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 200)
                }
                TextField("게임에 넘길 인자", text: $extraArgs, prompt: Text("예: -windowed"))
                    .onSubmit { r.run(["set", "extra_args", extraArgs], quiet: true); r.settings["extra_args"] = extraArgs }
            }
        }
        .formStyle(.grouped)
    }
    var verdictLine: String {
        switch r.verdict {
        case "ok": "막는 요소는 안 보여요"
        case "ace": "텐센트 ACE가 있어요. 고급에서 ACE 모듈을 켜 봐요"
        case "maybe": "EAC/BattlEye가 있어요. 켜 봐야 알 수 있어요"
        case "blocked": "커널 안티치트가 있어서 Wine으로는 어려워요"
        default: "엔진, DX11/DX12, 안티치트를 확인해요"
        }
    }

    // Wine
    var wineTab: some View {
        Form {
            Section {
                if r.wines.isEmpty {
                    Text("아직 깔린 Wine이 없어요.").foregroundStyle(.secondary)
                }
                ForEach(r.wines) { wine in
                    HStack(spacing: 10) {
                        Lamp(state: wine.state == "active" ? .ready : (wine.state == "installed" ? .later : .next))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(wine.name).font(.system(size: 12, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                            if !wine.note.isEmpty { Text(wine.note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        Spacer()
                        switch wine.state {
                        case "active": Text("사용 중").font(.caption).foregroundStyle(Ink.ready)
                        case "installed":
                            Button("삭제") { r.run(["wine-remove", wine.name]) }
                            Button("사용") { r.run(["wine-use", wine.name]) }
                        default:
                            Button("받기") { r.run(["wine-use", wine.name]) }
                        }
                    }
                }
                Button("다른 Wine 가져오기…") { r.importWine() }
            } header: {
                Text("Wine 버전")
            } footer: {
                Text("기본 런타임은 CrossOver 26.3 소스 + DXMT예요. 직접 빌드한 Wine도 bin/wine이 든 폴더째 가져와서 바꿔 쓸 수 있어요. ACE 모듈은 기본 런타임에서만 켜져요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .disabled(r.busy)
            Section("도구") {
                HStack {
                    Button("Wine 설정 (winecfg)") { r.run(["winecfg"], quiet: true) }
                    Button("Wine 터미널") { r.run(["wine-terminal"], quiet: true) }
                    Button("C 드라이브 열기") { r.run(["open-c"], quiet: true) }
                }.disabled(!r.wineReady)
                HStack {
                    Button("모든 Wine 끄기") { r.run(["stop"]) }
                    Button("로그 폴더") { r.run(["logs"], quiet: true) }
                    if !r.wineReady { Button("Wine 준비하기") { r.run(["setup"]) }.disabled(r.busy) }
                }
            }
        }
        .formStyle(.grouped)
    }

    // 그래픽
    var graphicsTab: some View {
        Form {
            Section("그래픽 엔진") {
                LabeledContent("엔진") {
                    Picker("엔진", selection: r.binding("engine")) {
                        Text("D3DMetal").tag("d3dmetal"); Text("DXMT").tag("dxmt")
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 200).disabled(r.busy || !r.wineReady)
                }
                Text((r.settings["engine"] ?? "d3dmetal") == "dxmt" ? "DXMT는 DX11만 돼요. 게임 탭에서 DirectX를 DX11로 맞춰요." : "D3DMetal은 DX11, DX12 둘 다 돼요.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("D3DMetal (Apple GPTK)") {
                    HStack {
                        Text(r.gptkOK ? "버전 \(r.status["d3dmetal"] ?? "")" : "없음").foregroundStyle(.secondary)
                        Button(r.gptkOK ? "다시 가져오기…" : "가져오기…") { r.importGPTK() }.disabled(r.busy)
                    }
                }
                Text("developer.apple.com에서 ‘Evaluation environment for Windows games’ 디스크 이미지를 받아 가져와요 (재배포가 안 돼서 직접 받아야 해요).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("움직이는 배경 (공식 사이트 첫 화면 영상)", isOn: $motionBackground)
            } header: {
                Text("런처 배경")
            } footer: {
                Text("공식 사이트 첫 화면 영상을 처음 한 번 받아 이 맥에만 저장하고, 소리 없이 반복해서 틀어요. Wine이 켜져 있으면 멈춰요. 끄면 첫 장면만 보여줘요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("화면") {
                Toggle("Retina 해상도 (선명하지만 더 무거워요)", isOn: r.toggle("retina"))
                Toggle("Metal HUD (FPS와 GPU 시간 표시)", isOn: r.toggle("metal_hud"))
            }
        }
        .formStyle(.grouped)
        .disabled(r.busy)
    }

    // 고급
    var advancedTab: some View {
        Form {
            Section("입력") {
                Toggle("왼쪽 Command 키를 Ctrl로 쓰기", isOn: r.toggle("left_cmd_ctrl"))
            }
            Section {
                Toggle(isOn: Binding(get: { r.aceState.hasPrefix("켜짐") }, set: { v in r.run(["ace", v ? "on" : "off"]) })) {
                    HStack(spacing: 6) {
                        Text("ACE 호환 모듈")
                        Text("실험").font(.system(size: 10, weight: .semibold)).foregroundStyle(Ink.waiting)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Ink.waiting.opacity(0.5)))
                    }
                }
                .disabled(r.busy || r.aceState.hasPrefix("없음"))
                Text(aceNote).font(.caption).foregroundStyle(.secondary)
                Button("ACE 빼고 이번만 켜기") { r.run(["play", "--safe"]) }.disabled(r.busy || !r.hasGame)
            } header: {
                Text("안티치트")
            }
        }
        .formStyle(.grouped)
    }
    var aceNote: String {
        if r.aceState.hasPrefix("켜짐") { return "켜져 있어요. 문제가 생기면 끄거나 ‘ACE 빼고 이번만 켜기’를 써요." }
        if r.aceState.hasPrefix("꺼짐") { return "꾸러미는 있어요. 게임 폴더 검사에서 ACE가 나올 때만 켜요." }
        return "꾸러미가 없어요. runtime/build-ace.sh로 만든 뒤 silverctl.sh ace-import로 가져와요."
    }

    func pathText(_ p: String) -> some View {
        Text(p.isEmpty ? "없음" : p).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.head).textSelection(.enabled).help(p)
    }
}

@main
struct SilverPalaceLauncherApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
            .windowResizability(.contentSize)
            .windowStyle(.hiddenTitleBar)
    }
}
