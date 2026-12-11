// 실버 팰리스 런처 (맥용, 비공식): silverctl.sh를 감싸는 SwiftUI 창.
// 화면은 아주르 프로밀리아 런처와 같은 배치예요: 위는 공식 사이트 첫 화면 영상, 아래는 색 막대(상태 카드, 제목, 큰 단추, 설정).
import SwiftUI
import CryptoKit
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
    @Published var newVersion: String?     // GitHub 릴리스에 있는 새 런처 버전
    @Published var notice: String?         // 알림 창에 띄울 한 줄
    /// 공식 실행기가 뒤에서 받는 상태 (download-status)
    @Published var dl: [String: String] = [:]

    var appPath: String { Bundle.main.bundlePath }
    var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }

    /// 켤 때마다 GitHub 릴리스에 새 런처가 있는지 봐요 (설정에서 끌 수 있어요). force면 결과를 알려 줘요.
    func checkUpdate(force: Bool = false) {
        if !force && !(UserDefaults.standard.object(forKey: "autoUpdateCheck") as? Bool ?? true) { return }
        run(["check-update", "--app", appPath], quiet: true) { out, _ in
            let u = Runner.parse(out)["update"] ?? "unknown"
            self.newVersion = (u == "none" || u == "unknown") ? nil : u
            if force {
                if u == "none" { self.notice = "최신 버전이에요 (v\(self.appVersion))." }
                else if u == "unknown" { self.notice = "업데이트를 확인하지 못했어요. 잠시 뒤에 다시 해 보세요." }
            }
        }
    }
    /// 새 런처를 받아 검사하고, 이 런처가 꺼지면 바꿔서 다시 열어요.
    func startUpdate() {
        let pid = String(ProcessInfo.processInfo.processIdentifier)
        run(["self-update", "--app", appPath, "--wait-pid", pid]) { out, _ in
            if out.contains("update-ready=") { NSApp.terminate(nil) }
        }
    }
    /// 지난 업데이트 결과 (새 런처가 처음 켜질 때)
    func readUpdateResult() {
        run(["update-result"], quiet: true) { out, _ in
            guard let r = Runner.parse(out)["update_result"] else { return }
            if r.hasPrefix("ok ") { self.notice = "v\(r.dropFirst(3)) 으로 업데이트했어요." }
            else if r.hasPrefix("fail ") { self.notice = "업데이트하지 못했어요: \(r.dropFirst(5))" }
        }
    }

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
    var gameRunning: Bool { status["game_running"] == "1" }
    var launcherRunning: Bool { (dl["launcher"] ?? (status["launcher_running"] == "1" ? "running" : "off")) == "running" }
    var launcherShown: Bool { dl["window"] == "shown" }
    var dlState: String { dl["state"] ?? "" }
    var downloading: Bool { ["downloading", "installing", "stalled"].contains(dlState) }

    /// 3초마다: 받기 상태, 6초마다: 전체 상태. 받기가 끝나면 게임 실행 파일을 다시 찾아요.
    private var tick = 0
    func poll() {
        tick += 1
        let before = dlState
        run(["download-status"], quiet: true) { out, _ in
            self.dl = Runner.parse(out)
            if self.dlState == "done" && (before != "done" || self.game.isEmpty) && !before.isEmpty {
                self.run(["find-exes"], quiet: true) { _, _ in self.refresh() }
            }
        }
        if tick % 2 == 0 && !busy { run(["status"], quiet: true) { out, _ in self.status = Runner.parse(out) } }
    }
    /// 공식 실행기를 창 없이 띄워 게임을 받거나 패치해요
    func gameUpdate() { run(["game-update"]) { _, _ in self.poll() } }
    func launcherWindow(_ show: Bool) {
        run(["launcher-window", show ? "show" : "hide"], quiet: true) { _, _ in self.poll() }
    }
    func launcherQuit() { run(["launcher-quit"], quiet: true) { _, _ in self.poll(); self.refresh() } }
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

// MARK: - 공식 실행기 그림 (배경, 배너, 공지)

/// 공식 실행기(SilverPalaceLauncherGlobal)가 받아 두는 화면 묶음(template/manifest.json)을 읽어요. 평문 JSON이고,
/// 그림마다 CDN 주소, 실행기가 받아 둔 로컬 파일, md5가 적혀 있어요. 그림은 실행기가 받아 둔 것을 먼저 쓰고,
/// 없으면 CDN에서 받아 md5를 확인해요. 모두 ~/Library/Application Support/Silver Palace Launcher/cache/art/official에만 둬요
/// (저장소·릴리스에는 넣지 않아요). 아주르 런처가 넥슨 플러그 그림을 쓰던 방식과 같아요.
struct OfficialItem: Identifiable {
    let id = UUID()
    let title: String
    let link: URL?
    let kind: String          // 공지, 이벤트
}

@MainActor
final class OfficialArt: ObservableObject {
    @Published var background: NSImage?
    @Published var banners: [(image: NSImage, link: URL?)] = []
    @Published var notices: [OfficialItem] = []
    @Published var lang = "en_US"

    static let langs = ["zh_CN", "zh_TW", "en_US", "ja_JP", "ko_KR", "th_TH", "fr_FR", "de_DE", "es_LA", "ru_RU", "pt_BR", "id_ID"]

    var home: URL {
        ProcessInfo.processInfo.environment["SILVER_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Silver Palace Launcher")
    }
    var cache: URL { home.appendingPathComponent("cache/art/official") }

    /// 실버 팰리스가 지원하는 언어 가운데 이 맥의 언어 (런처에서 고른 언어가 있으면 그것). 없으면 영어.
    static func preferredLang() -> String {
        let picked = UserDefaults.standard.string(forKey: "appLanguage") ?? Locale.preferredLanguages.first ?? "en"
        let l = picked.replacingOccurrences(of: "-", with: "_")
        if l.hasPrefix("zh") { return (l.contains("Hant") || l.hasSuffix("TW") || l.hasSuffix("HK") || l.hasSuffix("MO")) ? "zh_TW" : "zh_CN" }
        let map = ["ko": "ko_KR", "ja": "ja_JP", "en": "en_US", "th": "th_TH", "fr": "fr_FR", "de": "de_DE",
                   "es": "es_LA", "ru": "ru_RU", "pt": "pt_BR", "id": "id_ID"]
        return map[String(l.prefix(2))] ?? "en_US"
    }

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
        var bs: [(NSImage, URL?)] = []
        for c in current("carousel") {
            guard let im = c["image"] as? [String: Any], let img = await image(im, tdir) else { continue }
            bs.append((img, (im["link"] as? String).flatMap(URL.init(string:))))
        }
        banners = bs
        let label: [String: String] = lang == "ko_KR" ? ["announcements": "공지", "active": "이벤트"]
            : lang == "ja_JP" ? ["announcements": "お知らせ", "active": "イベント"]
            : lang.hasPrefix("zh") ? ["announcements": "公告", "active": "活动"]
            : ["announcements": "News", "active": "Event"]
        notices = ["announcements", "active"].flatMap { k in
            current(k).compactMap { n -> OfficialItem? in
                guard let t = n["content"] as? String, !t.isEmpty else { return nil }
                return OfficialItem(title: t, link: (n["link"] as? String).flatMap(URL.init(string:)), kind: label[k] ?? k)
            }
        }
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
    @StateObject var r = Runner()
    @StateObject var art = SiteArt()
    @State var showSettings = false
    @State var showLog = false
    @State var askExe = false
    @StateObject var official = OfficialArt()
    @State var bannerIndex = 0
    /// 배경으로 공식 사이트 영상을 틀지 (기본은 공식 실행기 그림)
    @AppStorage("backgroundVideo") var motionBackground = false

    static let width: CGFloat = 960
    static let heroHeight: CGFloat = 412
    static let barHeight: CGFloat = 150

    enum Primary { case loading, busy, setup, install, download, downloading, play, running }
    var primary: Primary {
        if !r.loaded { return .loading }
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
        .frame(width: Self.width, height: Self.heroHeight + Self.barHeight)
        .background(alignment: .top) { heroArt.ignoresSafeArea() }
        .background(Color.black.ignoresSafeArea())
        .overlay { settingsOverlay }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .onAppear { r.refresh(); r.readUpdateResult(); r.checkUpdate(); r.poll() }
        .onReceive(Timer.publish(every: 3, on: .main, in: .common).autoconnect()) { _ in r.poll() }
        .task { await official.load() }
        .task(id: motionBackground) { if motionBackground { await art.load() } }
        .onReceive(Timer.publish(every: 6, on: .main, in: .common).autoconnect()) { _ in
            if !official.banners.isEmpty { withAnimation(.easeInOut(duration: 0.4)) { bannerIndex = (bannerIndex + 1) % official.banners.count } }
        }
        .alert("알림", isPresented: Binding(get: { r.notice != nil }, set: { if !$0 { r.notice = nil } })) {
            Button("확인") { r.notice = nil }
        } message: { Text(r.notice ?? "") }
        .sheet(isPresented: $showLog) { LogSheet(r: r) }
        .alert("설치된 실행 파일을 찾지 못했어요", isPresented: $askExe) {
            Button("게임 실행 파일 고르기…") { r.pickExe("game") }
            Button("나중에", role: .cancel) {}
        } message: {
            Text("받은 .exe가 설치 프로그램이 아니라 게임 자체라면 그 파일을, 설치가 끝났다면 C 드라이브 안의 게임 .exe를 골라 주세요.")
        }
    }

    // MARK: 위: 영상과 상태
    var heroArt: some View {
        let h = Self.heroHeight + 40
        return ZStack {
            if motionBackground, let v = art.video {
                LoopingVideo(url: v, playing: !r.gameRunning && !showSettings)
                    .id(art.generation)
                    .frame(width: Self.width, height: h)
                    .clipped()
            } else if let bg = official.background {
                // 공식 실행기 배경 (로고와 날짜가 왼쪽 위에 그려져 있어요). 창 버튼에 로고가 걸리지 않게 조금 내려요.
                Image(nsImage: bg).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: Self.width).offset(y: 24)
                    .frame(width: Self.width, height: h, alignment: .top)
                    .clipped()
            } else {
                Backdrop().frame(width: Self.width, height: h)
            }
            // 아래는 막대 색으로 이어지게, 위는 창 버튼과 글자가 잘 보이게
            LinearGradient(colors: [.clear, .clear, Color.key.opacity(0.95)], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.25))
        }
        .frame(width: Self.width, height: h)
    }

    var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                // 공식 그림에는 로고가 있어서 글자 제목은 영상·기본 바탕일 때만 써요
                if official.background == nil || motionBackground {
                    Text("SILVER PALACE LAUNCHER")
                        .font(.system(size: 12, weight: .heavy)).tracking(1.6)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                Text("비공식").font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.white.opacity(0.14), in: Capsule())
                HStack(spacing: 6) {
                    Circle().fill(r.gameRunning ? Color.green : (r.launcherRunning ? Color.blue : (r.running ? Color.green : Color.gray)))
                        .frame(width: 7, height: 7)
                    Text(r.gameRunning ? "게임 실행 중"
                         : r.launcherRunning ? (r.launcherShown ? "공식 실행기 열림" : "공식 실행기 (뒤에서)")
                         : r.running ? "Wine 실행 중" : (r.wineReady ? "대기 중" : "준비 전"))
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.black.opacity(0.45), in: Capsule())
                if r.running {
                    Button("강제 종료") { r.run(["stop"]) }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.red.opacity(0.85), in: Capsule())
                        .help("게임, 공식 실행기, Wine을 모두 꺼요. 저장하지 않은 진행은 사라져요.")
                }
            }
            .padding(.leading, 84).padding(.trailing, 16).padding(.top, 8)
            Spacer()
            if let v = r.newVersion {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle.fill")
                    Text("새 런처 v\(v)이 있어요 (지금 v\(r.appVersion))").font(.system(size: 12, weight: .medium))
                    Button("업데이트") { r.startUpdate() }.disabled(r.busy || r.running)
                        .help(r.running ? "게임과 공식 실행기를 끈 뒤에 업데이트할 수 있어요" : "받아서 바꾸고 런처를 다시 열어요")
                    Button("나중에") { r.newVersion = nil }.buttonStyle(.link).tint(.white.opacity(0.8))
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 16).padding(.bottom, 8)
            }
            if let e = r.lastError, !r.busy {
                Label(e, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12)).lineLimit(2)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, 16).padding(.bottom, 8)
            }
            if !official.banners.isEmpty || !official.notices.isEmpty { newsRow.padding(.horizontal, 16).padding(.bottom, 12) }
        }
        .frame(width: Self.width, height: Self.heroHeight)
    }

    /// 공식 실행기와 같은 배너(돌아가며)와 공지·이벤트 목록. 누르면 브라우저로 글을 열어요.
    var newsRow: some View {
        HStack(alignment: .bottom, spacing: 10) {
            if !official.banners.isEmpty {
                let b = official.banners[bannerIndex % official.banners.count]
                Button { if let u = b.link { NSWorkspace.shared.open(u) } } label: {
                    Image(nsImage: b.image).resizable().aspectRatio(2, contentMode: .fill)
                        .frame(width: 236, height: 118).clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(alignment: .bottom) {
                            if official.banners.count > 1 {
                                HStack(spacing: 4) {
                                    ForEach(0..<official.banners.count, id: \.self) { i in
                                        Circle().fill(.white.opacity(i == bannerIndex % official.banners.count ? 0.95 : 0.4)).frame(width: 5, height: 5)
                                    }
                                }.padding(.bottom, 6)
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.18)))
                        .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
                }
                .buttonStyle(.plain).focusable(false).help(b.link?.absoluteString ?? "")
                .id(bannerIndex).transition(.opacity)
            }
            if !official.notices.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(official.notices.prefix(4)) { n in
                        Button { if let u = n.link { NSWorkspace.shared.open(u) } } label: {
                            HStack(spacing: 6) {
                                Text(n.kind).font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 3))
                                Text(n.title).font(.system(size: 12)).lineLimit(1).truncationMode(.tail)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).focusable(false).help(n.link?.absoluteString ?? "")
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(width: 300, alignment: .leading)
                .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.1)))
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 아래 막대
    var bottomBar: some View {
        HStack(spacing: 20) {
            statusCard
            VStack(alignment: .leading, spacing: 7) {
                Text("실버 팰리스").font(.system(size: 24, weight: .bold))
                Text(subtitle)
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                    .lineLimit(2).truncationMode(.middle).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    if r.launcherRunning {
                        Button(r.launcherShown ? "실행기 숨기기" : "실행기 보기") { r.launcherWindow(!r.launcherShown) }
                            .help("로그인이나 확인이 필요할 때 공식 실행기 창을 잠깐 띄워요")
                        Button("실행기 끄기") { r.launcherQuit() }
                            .help(r.downloading ? "받는 중에 끄면 다음에 이어받아요" : "공식 실행기를 꺼요")
                    } else {
                        Button("게임 업데이트 확인") { r.gameUpdate() }
                            .disabled(r.busy || r.launcher.isEmpty || r.gameRunning)
                            .help("공식 실행기를 창 없이 띄워 패치가 있으면 받아요. 받을 게 없으면 5분 뒤에 저절로 꺼져요")
                    }
                    Button("종료") { r.run(["stop"]) }.disabled(r.busy || !r.running)
                    Button("게임 폴더") { r.run(["open-game"], quiet: true) }.disabled(!r.wineReady)
                    Button("기록") { showLog = true }
                }
                .buttonStyle(.link).font(.system(size: 12)).tint(.white.opacity(0.85))
                .lineLimit(1).fixedSize()   // 링크가 두 줄로 꺾이지 않게
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                BigButton(title: primaryTitle, enabled: primaryEnabled, action: primaryAction)
                Button { openSettings() } label: {
                    Text("설정").font(.system(size: 15, weight: .semibold))
                        .frame(width: 58, height: 58)
                        .background(.white.opacity(showSettings ? 0.24 : 0.12), in: RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain).focusable(false)
                .foregroundStyle(.white.opacity(0.85))
                .keyboardShortcut(",", modifiers: .command)
                .help("설정 (⌘,)")
            }
        }
        .padding(.horizontal, 22)
        .frame(width: Self.width, height: Self.barHeight)
        .background(LinearGradient(colors: [Color.key, Color.key.opacity(0.75)], startPoint: .top, endPoint: .bottom))
        .background(Color.black)
    }

    /// 왼쪽 카드: 평소에는 준비 상태 네 줄, 작업 중에는 단계와 진행 막대
    var statusCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !r.busy && r.downloading {
                Text(downloadTitle).font(.system(size: 13, weight: .bold)).lineLimit(1)
                ProgressView().progressViewStyle(.linear).tint(.white)
                Text(downloadDetail)
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                Spacer(minLength: 0)
            } else if r.busy {
                Text(r.stage.isEmpty ? "작업 중" : r.stage).font(.system(size: 13, weight: .bold)).lineLimit(1)
                Group {
                    if let p = r.progress { ProgressView(value: p) } else { ProgressView() }
                }
                .progressViewStyle(.linear).tint(.white)
                Text(r.stageDetail.isEmpty ? "자세한 진행은 ‘기록’에서 볼 수 있어요" : r.stageDetail)
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                Spacer(minLength: 0)
            } else {
                Text("준비 상태").font(.system(size: 13, weight: .bold)).padding(.bottom, 1)
                row(r.wineReady ? .ready : .next, "Wine", r.wineReady ? short(r.status["runtime"] ?? "") : "준비 전")
                row(r.gptkOK ? .ready : .warn, "D3DMetal", r.gptkOK ? "버전 \(r.status["d3dmetal"] ?? "")" : "없음 · DXMT(DX11)로 켜요")
                row(r.game.isEmpty ? (r.wineReady ? .next : .later) : .ready, "게임",
                    r.game.isEmpty ? (r.launcher.isEmpty ? "설치 전" : "아직 안 받았어요") : short(r.game))
                row(verdictLamp, "검사", verdictShort)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(width: 330, height: 116, alignment: .topLeading)
        .background(.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.1)))
    }
    var downloadTitle: String {
        switch r.dlState {
        case "installing": "게임 파일을 푸는 중"
        case "stalled": "받기가 멈췄어요"
        default: "게임 받는 중"
        }
    }
    var downloadDetail: String {
        let gb = r.dl["gb"] ?? "0", rate = r.dl["rate_mb"] ?? "0", parts = r.dl["parts"] ?? "0"
        switch r.dlState {
        case "stalled": return "\(gb)GB에서 2분 넘게 그대로예요. ‘실행기 보기’로 공식 실행기를 확인해 주세요."
        case "installing": return "받은 \(parts)개 조각을 게임 폴더로 옮기고 있어요 · 남은 조각 \(gb)GB"
        default: return "\(gb)GB 받음 · \(rate)MB/s · 조각 \(parts)개 · 공식 실행기가 뒤에서 받아요"
        }
    }
    func row(_ s: LampState, _ t: String, _ d: String) -> some View {
        HStack(spacing: 8) {
            Circle().fill(s.color.opacity(s == .later ? 0.4 : 1)).frame(width: 7, height: 7)
            Text(t).font(.system(size: 12, weight: .semibold)).frame(width: 62, alignment: .leading)
            Text(d).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.65)).lineLimit(1).truncationMode(.middle)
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
    var verdictShort: String {
        switch r.verdict {
        case "ok": "막는 요소 없음"
        case "ace": "ACE 있음 (설정 > 고급)"
        case "maybe": "EAC/BattlEye 있음"
        case "blocked": "커널 안티치트"
        default: "아직 안 했어요"
        }
    }

    var subtitle: String {
        switch primary {
        case .loading: return "확인하는 중…"
        case .busy: return r.stage.isEmpty ? "작업 중이에요" : r.stage
        case .setup: return "처음 실행이라 준비가 필요해요 (Wine 런타임 약 296MB, Windows 환경)"
        case .install: return r.installer.isEmpty
            ? "받아 둔 Windows 설치 파일(.exe)을 골라 주세요"
            : "다운로드 폴더의 설치 파일: \(short(r.installer))"
        case .download: return "공식 실행기가 창 없이 뒤에서 받아요 (약 42GB). 진행은 여기에 보여요."
        case .downloading: return downloadDetail
        case .play, .running:
            let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
            return r.game.isEmpty
                ? "공식 실행기에서 게임을 받아요 · 런처 v\(ver)"
                : "탐정 어드벤처 ARPG · 런처 v\(ver)"
        }
    }

    var primaryTitle: String {
        switch primary {
        case .loading: "확인 중…"
        case .busy: r.progress.map { "작업 중 \(Int($0 * 100))%" } ?? "작업 중…"
        case .setup: "준비 시작"
        case .install: r.installer.isEmpty ? "설치 파일 고르기" : "게임 설치"
        case .download: "게임 받기"
        case .downloading: r.dlState == "installing" ? "설치 중…" : (r.dlState == "stalled" ? "받기 멈춤" : "받는 중 \(r.dl["gb"] ?? "0")GB")
        case .play: "게임시작"
        case .running: "게임 실행 중"
        }
    }
    var primaryEnabled: Bool { [.setup, .install, .download, .play].contains(primary) }
    func primaryAction() {
        switch primary {
        case .setup: r.run(["setup"])
        case .install: r.install(r.installer.isEmpty ? nil : r.installer) { askExe = true }
        case .download: r.gameUpdate()
        case .play: r.run(["play", "--direct"])
        default: break
        }
    }

    // MARK: 설정 패널 (오른쪽에서 밀려 나와요)
    @ViewBuilder var settingsOverlay: some View {
        ZStack(alignment: .trailing) {
            if showSettings {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { closeSettings() }
                    .transition(.opacity)
                SettingsPanel(r: r, askExe: $askExe, motionBackground: $motionBackground, close: closeSettings)
                    .transition(.move(edge: .trailing))
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }
    func openSettings() { withAnimation(.easeOut(duration: 0.22)) { showSettings = true } }
    func closeSettings() { withAnimation(.easeIn(duration: 0.18)) { showSettings = false } }
}

/// 큰 시작 단추: 공식 사이트의 크림색 단추처럼 밝은 판에 짙은 글씨
struct BigButton: View {
    let title: String
    let enabled: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 19, weight: .bold))
                .frame(width: 222, height: 58)
                .foregroundStyle(enabled ? Color(red: 0.16, green: 0.13, blue: 0.2) : .white.opacity(0.7))
                .background(
                    LinearGradient(colors: enabled
                                   ? [Color(red: 0.98, green: 0.95, blue: hover ? 0.88 : 0.85), Color(red: 0.86, green: 0.79, blue: hover ? 0.66 : 0.62)]
                                   : [Color.white.opacity(0.22), Color.white.opacity(0.14)],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 5))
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
        .frame(width: 720, height: 460)
        .foregroundStyle(Ink.silver)
    }
}

// MARK: - 설정 패널 (게임 / Wine / 그래픽 / 고급)

struct SettingsPanel: View {
    @ObservedObject var r: Runner
    @Binding var askExe: Bool
    @Binding var motionBackground: Bool
    let close: () -> Void
    @State var tab = 0
    @State var extraArgs = ""
    static let width: CGFloat = 480

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("설정").font(.system(size: 18, weight: .bold))
                Spacer()
                if r.busy {
                    ProgressView().controlSize(.small)
                    Text(r.stage.isEmpty ? "작업 중" : r.stage).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Button { close() } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).frame(width: 26, height: 26) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction).help("닫기")
            }
            .padding(.horizontal, 20).padding(.top, 34).padding(.bottom, 10)
            Picker("", selection: $tab) {
                Text("게임").tag(0); Text("Wine").tag(1); Text("그래픽").tag(2); Text("고급").tag(3)
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 20).padding(.bottom, 4)
            Group {
                switch tab {
                case 0: gameTab
                case 1: wineTab
                case 2: graphicsTab
                default: advancedTab
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        // 첫 화면이 글자를 흰색으로 정해 두기 때문에, 패널에서는 시스템 글자색으로 되돌리고 어두운 모양으로 맞춰요.
        // (밝은 모양으로 두면 흰 글자가 밝은 바탕 위에 얹혀 안 보였어요.)
        .foregroundStyle(Color(nsColor: .labelColor))
        .environment(\.colorScheme, .dark)
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.11, green: 0.10, blue: 0.15).ignoresSafeArea())
        .overlay(alignment: .leading) { Rectangle().fill(.white.opacity(0.08)).frame(width: 1).ignoresSafeArea() }
        .shadow(color: .black.opacity(0.4), radius: 16, x: -4)
        .onAppear { extraArgs = r.settings["extra_args"] ?? "" }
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
                    Text("다운로드 폴더의 설치 파일: \(short(r.installer))").font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(r.busy || !r.wineReady)
            Section("게임 폴더 검사") {
                LabeledContent("결과") { Text(verdictLine).foregroundStyle(.secondary).multilineTextAlignment(.trailing) }
                Button(r.verdict == nil ? "검사하기" : "다시 검사") { r.probe() }.disabled(r.busy || !r.hasGame)
            }
            Section("실행") {
                LabeledContent("DirectX") {
                    Picker("DirectX", selection: r.binding("dx")) {
                        Text("자동").tag("auto"); Text("DX11").tag("11"); Text("DX12").tag("12")
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 180)
                }
                TextField("게임 인자", text: $extraArgs, prompt: Text("예: -windowed"))
                    .onSubmit { r.run(["set", "extra_args", extraArgs], quiet: true); r.settings["extra_args"] = extraArgs }
                Button("실행기 없이 게임 바로 켜기") { r.run(["play", "--direct"]) }.disabled(r.busy || r.game.isEmpty)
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
                if r.wines.isEmpty { Text("아직 깔린 Wine이 없어요.").foregroundStyle(.secondary) }
                ForEach(r.wines) { wine in
                    HStack(spacing: 10) {
                        Circle().fill(wine.state == "active" ? Ink.ready : (wine.state == "installed" ? Color.gray : Ink.waiting)).frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(wine.name).font(.system(size: 11.5, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                            if !wine.note.isEmpty { Text(wine.note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        Spacer()
                        switch wine.state {
                        case "active": Text("사용 중").font(.caption).foregroundStyle(.green)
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
                Text("기본 런타임은 CrossOver 26.3 소스 + DXMT예요. 직접 빌드한 Wine도 bin/wine이 든 폴더째 가져와 바꿔 쓸 수 있어요. ACE 모듈은 기본 런타임에서만 켜져요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .disabled(r.busy)
            Section("도구") {
                HStack {
                    Button("winecfg") { r.run(["winecfg"], quiet: true) }
                    Button("Wine 터미널") { r.run(["wine-terminal"], quiet: true) }
                    Button("C 드라이브") { r.run(["open-c"], quiet: true) }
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
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 180).disabled(r.busy || !r.wineReady)
                }
                Text((r.settings["engine"] ?? "d3dmetal") == "dxmt" ? "DXMT는 DX11만 돼요. 게임 탭에서 DirectX를 DX11로 맞춰요." : "D3DMetal은 DX11, DX12 둘 다 돼요.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("D3DMetal") {
                    HStack {
                        Text(r.gptkOK ? "버전 \(r.status["d3dmetal"] ?? "")" : "없음").foregroundStyle(.secondary)
                        Button(r.gptkOK ? "다시 가져오기…" : "가져오기…") { r.importGPTK() }.disabled(r.busy)
                    }
                }
                Text("developer.apple.com에서 ‘Evaluation environment for Windows games’ 디스크 이미지를 받아 가져와요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("화면") {
                Toggle("Retina 해상도 (선명하지만 더 무거워요)", isOn: r.toggle("retina"))
                Toggle("Metal HUD (FPS와 GPU 시간 표시)", isOn: r.toggle("metal_hud"))
            }
            Section {
                Toggle("배경을 공식 사이트 영상으로", isOn: $motionBackground)
            } header: {
                Text("런처")
            } footer: {
                Text("끄면 공식 실행기와 같은 배경 그림을 써요. 영상은 켤 때 공식 사이트에서 받아 이 맥에만 저장하고, 게임 중에는 멈춰요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .disabled(r.busy)
    }

    // 고급
    @AppStorage("autoUpdateCheck") var autoUpdateCheck = true
    var advancedTab: some View {
        Form {
            Section {
                LabeledContent("지금 버전") { Text("v\(r.appVersion)").foregroundStyle(.secondary) }
                Toggle("켤 때 새 버전 확인", isOn: $autoUpdateCheck)
                HStack {
                    Button("지금 확인") { r.checkUpdate(force: true) }.disabled(r.busy)
                    if let v = r.newVersion {
                        Button("v\(v) 으로 업데이트") { r.startUpdate() }.disabled(r.busy || r.running)
                    }
                }
            } header: {
                Text("런처 업데이트")
            } footer: {
                Text("GitHub 릴리스에서 새 런처를 받아 체크섬과 서명을 확인한 뒤 바꾸고 다시 열어요. 게임 업데이트는 공식 실행기가 해요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("입력") {
                Toggle("왼쪽 Command 키를 Ctrl로 쓰기", isOn: r.toggle("left_cmd_ctrl"))
            }
            Section {
                Toggle(isOn: Binding(get: { r.aceState.hasPrefix("켜짐") }, set: { v in r.run(["ace", v ? "on" : "off"]) })) {
                    HStack(spacing: 6) {
                        Text("ACE 호환 모듈")
                        Text("실험").font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.orange.opacity(0.5)))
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
        Text(p.isEmpty ? "없음" : (p as NSString).lastPathComponent).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(p)
    }
}

@main
struct SilverPalaceLauncherApp: App {
    var body: some Scene {
        WindowGroup("실버 팰리스 런처") { ContentView() }
            .windowResizability(.contentSize)
            .windowStyle(.hiddenTitleBar)
    }
}
