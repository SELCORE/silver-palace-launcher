// 실버 팰리스 런처 (맥용, 비공식): silverctl.sh를 감싸는 SwiftUI 창.
import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
final class Runner: ObservableObject {
    @Published var log = ""
    @Published var busy = false
    @Published var status: [String: String] = [:]
    @Published var settings: [String: String] = [:]

    let script: String = {
        if let p = Bundle.main.path(forResource: "silverctl", ofType: "sh") { return p }
        return FileManager.default.currentDirectoryPath + "/silverctl.sh"
    }()

    func run(_ args: [String], quiet: Bool = false, then: ((String) -> Void)? = nil) {
        if !quiet { busy = true; log += "\n$ silverctl \(args.joined(separator: " "))\n" }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script] + args
        let pipe = Pipe()
        p.standardOutput = pipe; p.standardError = pipe
        var all = ""
        pipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            guard !d.isEmpty, let s = String(data: d, encoding: .utf8) else { return }
            Task { @MainActor in
                all += s
                if !quiet { self.log += s }
            }
        }
        p.terminationHandler = { proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            let rest = pipe.fileHandleForReading.readDataToEndOfFile()
            Task { @MainActor in
                if let s = String(data: rest, encoding: .utf8), !s.isEmpty { all += s; if !quiet { self.log += s } }
                if !quiet {
                    self.busy = false
                    if proc.terminationStatus != 0 { self.log += "(끝: 오류 \(proc.terminationStatus))\n" }
                    self.refresh()
                }
                then?(all)
            }
        }
        do { try p.run() } catch { log += "실행 실패: \(error)\n"; busy = false }
    }

    static func parse(_ s: String) -> [String: String] {
        var m: [String: String] = [:]
        for line in s.split(separator: "\n") {
            guard let i = line.firstIndex(of: "=") else { continue }
            m[String(line[..<i])] = String(line[line.index(after: i)...])
        }
        return m
    }

    func refresh() {
        run(["status"], quiet: true) { self.status = Runner.parse($0) }
        run(["settings"], quiet: true) { self.settings = Runner.parse($0) }
    }

    func pick(folder: Bool, types: [UTType] = [], prompt: String) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = folder
        panel.canChooseFiles = !folder
        if !types.isEmpty { panel.allowedContentTypes = types }
        panel.message = prompt
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}

// MARK: - 밤의 계기판: 흑연 바탕, 은색 선, 단계마다 표시등 하나, 불 켜진 키 하나.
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
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(enabled ? Ink.ground : Ink.faint)
            .padding(.vertical, 12).frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(enabled
                          ? AnyShapeStyle(LinearGradient(colors: [Color(white: 0.95), Color(red: 0.76, green: 0.78, blue: 0.82)], startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(Ink.panel))
            )
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(enabled ? Color.white.opacity(0.6) : Ink.rule, lineWidth: 1))
            .shadow(color: .black.opacity(enabled ? 0.45 : 0), radius: configuration.isPressed ? 2 : 8, y: configuration.isPressed ? 1 : 4)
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
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(configuration.isPressed ? Color.white.opacity(0.1) : Color.white.opacity(enabled ? 0.04 : 0)))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(enabled ? 0.16 : 0.06), lineWidth: 1))
            .contentShape(Rectangle())
    }
}

struct ContentView: View {
    @StateObject var r = Runner()
    @State var verdict: String?          // probe verdict=ok|ace|maybe|blocked (이번 실행에서)
    @State var showLog = true

    // 상태
    var runtimeOK: Bool { let v = r.status["runtime"] ?? "없음"; return !v.isEmpty && v != "없음" }
    var ready: Bool { (r.status["prefix"] ?? "") == "있음" }
    var gptkOK: Bool { let v = r.status["d3dmetal"] ?? "없음"; return !v.isEmpty && v != "없음" }
    var hasGame: Bool { !(r.status["game"] ?? "").isEmpty || !(r.status["launcher"] ?? "").isEmpty }
    var running: Bool { r.status["running"] == "1" }
    var aceState: String { r.status["ace"] ?? "없음" }
    var loaded: Bool { !r.status.isEmpty }

    var nextHint: String {
        if !loaded { return "상태를 읽고 있어요" }
        if !(runtimeOK && ready) { return "먼저 Wine 환경을 준비해요" }
        if !gptkOK { return "DX12 게임이라 D3DMetal(GPTK)이 필요해요" }
        if !hasGame { return "사전 다운로드가 열리면 게임을 가져와요" }
        if verdict == nil { return "켜기 전에 게임 폴더를 검사해 봐요" }
        return running ? "게임이 켜져 있어요" : "준비됐어요"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Ink.rule).frame(height: 1)
            HStack(alignment: .top, spacing: 0) {
                route.frame(width: 400)
                Rectangle().fill(Ink.rule).frame(width: 1)
                VStack(spacing: 0) {
                    settingsPanel
                    Rectangle().fill(Ink.rule).frame(height: 1)
                    console
                }
            }
            Rectangle().fill(Ink.rule).frame(height: 1)
            footer
        }
        .background(Ink.ground)
        .foregroundStyle(Ink.silver)
        .tint(Ink.silver)
        .preferredColorScheme(.dark)
        .frame(minWidth: 860, minHeight: 620)
        .onAppear { r.refresh() }
    }

    // MARK: 머리
    var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("실버 팰리스 런처")
                    .font(.system(size: 22, weight: .semibold, design: .serif))
                    .tracking(-0.2)
                Text("맥용 비공식 런처 · 실험 단계")
                    .font(.system(size: 12)).foregroundStyle(Ink.dim)
            }
            Spacer()
            if r.busy {
                HStack(spacing: 7) { ProgressView().controlSize(.small); Text("작업 중").font(.system(size: 12)).foregroundStyle(Ink.dim) }
            }
            HStack(spacing: 7) {
                Lamp(state: running ? .ready : .later)
                Text(running ? "Wine 실행 중" : "꺼져 있음").font(.system(size: 12, weight: .medium))
                    .foregroundStyle(running ? Ink.silver : Ink.dim)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(Ink.well))
            .overlay(Capsule().strokeBorder(Ink.rule))
        }
        .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 16)
    }

    // MARK: 왼쪽: 순서대로 밟는 길
    var route: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("시작까지").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.dim)
                .padding(.bottom, 12)

            step(1, "Wine 환경",
                 lamp: runtimeOK && ready ? .ready : .next,
                 detail: runtimeOK && ready ? (r.status["runtime"] ?? "") : (runtimeOK ? "런타임은 있어요. Windows 환경을 만들어요" : "런타임을 받고 Windows 환경을 만들어요"),
                 mono: runtimeOK && ready) {
                if !(runtimeOK && ready) {
                    Button("준비 시작") { r.run(["setup"]) }.buttonStyle(Hairline()).disabled(r.busy)
                }
            }
            step(2, "D3DMetal (Apple GPTK)",
                 lamp: gptkOK ? .ready : (ready ? .next : .later),
                 detail: gptkOK ? "버전 \(r.status["d3dmetal"] ?? "")" : "developer.apple.com에서 받은 디스크 이미지를 가져와요",
                 mono: gptkOK) {
                Button(gptkOK ? "다시 가져오기…" : "GPTK 가져오기…") { importGPTK() }.buttonStyle(Hairline()).disabled(r.busy)
            }
            step(3, "게임",
                 lamp: hasGame ? .ready : (ready ? .next : .later),
                 detail: hasGame ? gameLine : "공식 실행기를 설치하거나, 윈도우에서 받은 폴더를 가져와요",
                 mono: hasGame) {
                HStack(spacing: 6) {
                    Button("실행기 설치…") { installLauncher() }.buttonStyle(Hairline())
                    Button("폴더 가져오기…") { linkGame() }.buttonStyle(Hairline())
                }.disabled(r.busy || !ready)
            }
            step(4, "게임 폴더 검사",
                 lamp: verdictLamp,
                 detail: verdictLine,
                 mono: false, last: true) {
                Button(verdict == nil ? "검사하기" : "다시 검사") { probe() }.buttonStyle(Hairline()).disabled(r.busy || !hasGame)
            }

            Spacer(minLength: 18)

            Text(nextHint).font(.system(size: 12)).foregroundStyle(Ink.dim)
                .frame(maxWidth: .infinity, alignment: .center).padding(.bottom, 10)
            Button { r.run(["play"]) } label: {
                Label(running ? "게임 한 번 더 켜기" : "게임 시작", systemImage: "play.fill")
            }
            .buttonStyle(LitKey())
            .keyboardShortcut(.defaultAction)
            .disabled(r.busy || !hasGame)

            HStack(spacing: 6) {
                Button("모두 끄기") { r.run(["stop"]) }.buttonStyle(Hairline()).disabled(!running && !r.busy)
                Spacer()
                Menu {
                    Button("실행기 없이 게임 바로 켜기") { r.run(["play", "--direct"]) }
                        .disabled(r.busy || (r.status["game"] ?? "").isEmpty)
                    Button("ACE 빼고 이번만 켜기") { r.run(["play", "--safe"]) }
                        .disabled(r.busy || !hasGame)
                    Divider()
                    Button("Wine 터미널 열기") { r.run(["wine-terminal"], quiet: true) }.disabled(!ready)
                    Button("Wine 설정 (winecfg)") { r.run(["winecfg"], quiet: true) }.disabled(!ready)
                    Button("로그 폴더 열기") { r.run(["logs"], quiet: true) }
                } label: {
                    Label("더 보기", systemImage: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton).fixedSize()
                .foregroundStyle(Ink.silver)
            }.padding(.top, 10)
        }
        .padding(24)
    }

    var gameLine: String {
        let g = short(r.status["game"]), l = short(r.status["launcher"])
        return [g == "없음" ? nil : g, l == "없음" ? nil : "실행기 \(l)"].compactMap { $0 }.joined(separator: " · ")
    }
    var verdictLamp: LampState {
        switch verdict {
        case "ok": .ready
        case "ace", "maybe": .warn
        case "blocked": .bad
        default: hasGame ? .next : .later
        }
    }
    var verdictLine: String {
        switch verdict {
        case "ok": "막는 요소는 안 보여요"
        case "ace": "텐센트 ACE가 있어요. 오른쪽에서 ACE 모듈을 켜 봐요"
        case "maybe": "EAC/BattlEye가 있어요. 켜 봐야 알 수 있어요"
        case "blocked": "커널 안티치트가 있어서 Wine으로는 어려워요"
        default: "엔진, DX11/DX12, 안티치트를 확인해요"
        }
    }

    @ViewBuilder
    func step<A: View>(_ n: Int, _ title: String, lamp: LampState, detail: String, mono: Bool, last: Bool = false,
                       @ViewBuilder action: () -> A) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Lamp(state: lamp).padding(.top, 2)
                if !last { Rectangle().fill(Ink.rule).frame(width: 1).frame(maxHeight: .infinity).padding(.top, 4) }
            }.frame(width: 14)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text("\(n)").font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(Ink.faint)
                    Text(title).font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(lamp == .later ? Ink.dim : Ink.silver)
                }
                Text(detail)
                    .font(mono ? .system(size: 11.5, design: .monospaced) : .system(size: 12))
                    .foregroundStyle(Ink.dim)
                    .lineLimit(2).truncationMode(.middle)
                    .textSelection(.enabled)
                action().padding(.top, 3)
            }
            .padding(.bottom, last ? 0 : 18)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 오른쪽 위: 설정
    var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("그래픽").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.dim)
            settingRow("엔진", note: engineNote) {
                Picker("엔진", selection: binding("engine")) {
                    Text("D3DMetal").tag("d3dmetal"); Text("DXMT").tag("dxmt")
                }.pickerStyle(.segmented).labelsHidden().frame(width: 180).focusable(false)
            }
            settingRow("DirectX", note: "자동이면 게임이 고르게 둬요") {
                Picker("DirectX", selection: binding("dx")) {
                    Text("자동").tag("auto"); Text("DX11").tag("11"); Text("DX12").tag("12")
                }.pickerStyle(.segmented).labelsHidden().frame(width: 180).focusable(false)
            }
            settingRow("Retina 해상도", note: "선명하지만 더 무거워요") {
                Toggle("Retina", isOn: toggle("retina")).labelsHidden().toggleStyle(.switch).controlSize(.small).focusable(false)
            }
            settingRow("Metal HUD", note: "FPS와 GPU 시간을 화면에 띄워요") {
                Toggle("Metal HUD", isOn: toggle("metal_hud")).labelsHidden().toggleStyle(.switch).controlSize(.small).focusable(false)
            }
            Rectangle().fill(Ink.rule).frame(height: 1)
            settingRow("ACE 모듈", badge: "실험", note: aceNote) {
                Toggle("ACE 모듈", isOn: Binding(
                    get: { aceState.hasPrefix("켜짐") },
                    set: { v in r.run(["ace", v ? "on" : "off"]) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small).focusable(false)
                    .disabled(aceState.hasPrefix("없음"))
            }
            .help("Endfield_FineWine의 ACE 패치를 넣은 Wine 모듈이에요. 먼저 silverctl.sh ace-import로 꾸러미를 가져와야 해요.")
        }
        .disabled(r.busy)
        .padding(.horizontal, 24).padding(.vertical, 20)
    }
    var engineNote: String { (r.settings["engine"] ?? "d3dmetal") == "dxmt" ? "DX11만 돼요. DX을 11로 맞춰요" : "DX11, DX12 둘 다 돼요" }
    var aceNote: String {
        if aceState.hasPrefix("켜짐") { return "켜져 있어요. 문제가 생기면 끄거나 ‘ACE 빼고 이번만 켜기’" }
        if aceState.hasPrefix("꺼짐") { return "꾸러미는 있어요. 게임에 ACE가 있을 때만 켜요" }
        return "꾸러미가 없어요 (silverctl.sh ace-import)"
    }

    @ViewBuilder
    func settingRow<C: View>(_ title: String, badge: String? = nil, note: String, @ViewBuilder control: () -> C) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.system(size: 13, weight: .medium))
                    if let badge {
                        Text(badge).font(.system(size: 10, weight: .semibold)).foregroundStyle(Ink.waiting)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Ink.waiting.opacity(0.5)))
                    }
                }
                Text(note).font(.system(size: 11.5)).foregroundStyle(Ink.dim).lineLimit(1)
            }
            Spacer(minLength: 8)
            control()
        }
    }

    // MARK: 오른쪽 아래: 기록
    var console: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("기록").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.dim)
                Spacer()
                if !r.log.isEmpty {
                    Button("지우기") { r.log = "" }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Ink.dim)
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    Text(r.log.isEmpty ? "아직 한 일이 없어요.\n작업을 하면 silverctl 출력이 여기에 쌓여요." : r.log.trimmingCharacters(in: .newlines))
                        .font(r.log.isEmpty ? .system(size: 12) : .system(size: 11, design: .monospaced))
                        .foregroundStyle(r.log.isEmpty ? Ink.faint : Ink.silver.opacity(0.88))
                        .lineSpacing(2)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                    Color.clear.frame(height: 1).id("end")
                }
                .scrollIndicators(.automatic)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Ink.well))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Ink.rule))
                .onChange(of: r.log) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }
        }
        .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 20)
    }

    // MARK: 바닥
    var footer: some View {
        HStack {
            Text("Elementa Games, Apple, CodeWeavers와 관련 없는 비공식 도구예요. 계정 제재 위험은 본인 책임이에요.")
            Spacer()
            Text("아주르 프로밀리아 런처와 같은 런타임")
        }
        .font(.system(size: 11)).foregroundStyle(Ink.faint)
        .padding(.horizontal, 24).padding(.vertical, 10)
        .background(Ink.well)
    }

    // MARK: 동작
    func importGPTK() {
        if let p = r.pick(folder: false, types: [UTType(filenameExtension: "dmg")!], prompt: "Evaluation environment for Windows games 디스크 이미지") { r.run(["gptk-import", p]) }
    }
    func installLauncher() {
        if let p = r.pick(folder: false, types: [UTType(filenameExtension: "exe")!], prompt: "공식 실행기 설치 프로그램(.exe)") { r.run(["install-launcher", p]) }
    }
    func linkGame() {
        if let p = r.pick(folder: true, prompt: "윈도우에서 받아 둔 실버 팰리스 폴더") { r.run(["link-game", p]) }
    }
    func probe() {
        r.run(["probe"]) { out in
            if let line = out.split(separator: "\n").last(where: { $0.hasPrefix("probe verdict=") }),
               let v = line.split(separator: " ").first(where: { $0.hasPrefix("verdict=") }) {
                verdict = String(v.dropFirst("verdict=".count))
            }
        }
    }

    func short(_ p: String?) -> String {
        guard let p, !p.isEmpty else { return "없음" }
        return (p as NSString).lastPathComponent
    }
    func binding(_ k: String) -> Binding<String> {
        Binding(get: { r.settings[k] ?? "" }, set: { v in r.settings[k] = v; r.run(k == "engine" ? ["engine", v] : ["set", k, v]) })
    }
    func toggle(_ k: String) -> Binding<Bool> {
        Binding(get: { r.settings[k] == "1" }, set: { v in r.settings[k] = v ? "1" : "0"; r.run(["set", k, v ? "1" : "0"], quiet: true) })
    }
}

@main
struct SilverPalaceLauncherApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
            .windowResizability(.contentMinSize)
            .windowStyle(.hiddenTitleBar)
            .defaultSize(width: 900, height: 660)
    }
}
