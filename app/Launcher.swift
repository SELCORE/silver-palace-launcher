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

struct ContentView: View {
    @StateObject var r = Runner()

    var ready: Bool { (r.status["prefix"] ?? "") == "있음" }
    var hasGame: Bool { !(r.status["game"] ?? "").isEmpty || !(r.status["launcher"] ?? "").isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("실버 팰리스 런처").font(.title.bold())
                Text("비공식 · 실험").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if r.busy { ProgressView().controlSize(.small) }
            }

            GroupBox {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    row("Wine 런타임", r.status["runtime"] ?? "…")
                    row("Windows 환경", r.status["prefix"] ?? "…")
                    row("그래픽 엔진", r.status["engine"] ?? "…")
                    row("D3DMetal (GPTK)", r.status["d3dmetal"] ?? "…")
                    row("실행기", short(r.status["launcher"]))
                    row("게임", short(r.status["game"]))
                }.frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Button("준비 시작") { r.run(["setup"]) }.disabled(r.busy)
                Button("GPTK 가져오기…") {
                    if let p = r.pick(folder: false, types: [UTType(filenameExtension: "dmg")!], prompt: "Evaluation environment for Windows games 디스크 이미지") {
                        r.run(["gptk-import", p])
                    }
                }.disabled(r.busy)
                Spacer()
            }
            HStack {
                Button("실행기 설치…") {
                    if let p = r.pick(folder: false, types: [UTType(filenameExtension: "exe")!], prompt: "공식 실행기 설치 프로그램(.exe)") {
                        r.run(["install-launcher", p])
                    }
                }.disabled(r.busy || !ready)
                Button("게임 폴더 가져오기…") {
                    if let p = r.pick(folder: true, prompt: "윈도우에서 받아 둔 실버 팰리스 폴더") { r.run(["link-game", p]) }
                }.disabled(r.busy || !ready)
                Button("게임 폴더 검사") { r.run(["probe"]) }.disabled(r.busy || !hasGame)
                Spacer()
            }

            HStack(spacing: 16) {
                Picker("엔진", selection: binding("engine")) {
                    Text("D3DMetal (DX12)").tag("d3dmetal"); Text("DXMT (DX11)").tag("dxmt")
                }.frame(width: 220)
                Picker("DirectX", selection: binding("dx")) {
                    Text("자동").tag("auto"); Text("-dx11").tag("11"); Text("-dx12").tag("12")
                }.frame(width: 160)
                Toggle("Metal HUD", isOn: toggle("metal_hud"))
                Toggle("Retina", isOn: toggle("retina"))
                Toggle("ACE 모듈 (실험)", isOn: Binding(
                    get: { (r.status["ace"] ?? "").hasPrefix("켜짐") },
                    set: { v in r.run(["ace", v ? "on" : "off"]) }))
                    .disabled((r.status["ace"] ?? "없음").hasPrefix("없음"))
                    .help("Endfield_FineWine의 ACE 패치를 넣은 Wine 모듈. 먼저 silverctl.sh ace-import로 꾸러미를 가져와야 해요.")
            }.disabled(r.busy)

            HStack {
                Button { r.run(["play"]) } label: { Text("게임 시작").frame(minWidth: 120) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(r.busy || !hasGame)
                Button("게임 바로 켜기") { r.run(["play", "--direct"]) }.disabled(r.busy || (r.status["game"] ?? "").isEmpty)
                Button("모두 끄기") { r.run(["stop"]) }
                Spacer()
                Button("로그 폴더") { r.run(["logs"], quiet: true) }
                Button("Wine 터미널") { r.run(["wine-terminal"], quiet: true) }.disabled(!ready)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    Text(r.log.isEmpty ? "사전 다운로드 전이에요. ‘준비 시작’으로 Wine 환경부터 만들어 둘 수 있어요." : r.log)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                    Color.clear.frame(height: 1).id("end")
                }
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onChange(of: r.log) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }
        }
        .padding(20)
        .frame(minWidth: 720, minHeight: 600)
        .onAppear { r.refresh() }
    }

    func row(_ k: String, _ v: String) -> some View {
        GridRow { Text(k).foregroundStyle(.secondary); Text(v).textSelection(.enabled).lineLimit(1).truncationMode(.middle) }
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
        WindowGroup { ContentView() }.windowResizability(.contentMinSize)
    }
}
