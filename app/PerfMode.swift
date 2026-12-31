import SwiftUI

/// The one performance setting. What it is right now comes from `silverctl perf-mode`, which reads it from the real values.
enum PerfMode: String, CaseIterable {
    case quiet, balanced, performance, low
    var name: String {
        switch self {
        case .quiet: return String(localized: "조용히")
        case .balanced: return String(localized: "균형")
        case .performance: return String(localized: "성능")
        case .low: return String(localized: "저사양")
        }
    }
    var note: LocalizedStringKey {
        switch self {
        case .quiet: return "60 FPS, 낮은 품질. 팬 소리가 작아요."
        case .balanced: return "60 FPS, 중간 품질. 배터리로 켜면 ‘조용히’로 바꿔요."
        case .performance: return "120 FPS, 높은 품질. 배터리로 켜면 ‘조용히’로 바꿔요."
        case .low: return "60 FPS, 낮은 품질. 무거운 기능을 끄고 저사양 Wine을 써요."
        }
    }
}

/// The answer of `silverctl perf-mode`.
struct PerfState {
    let mode: PerfMode?         // nil: a mix of its own, or nothing picked yet
    let near: PerfMode?         // the one a mix of its own is closest to
    let differs: [String]
    let nothingPicked: Bool     // the game never ran and nobody picked: it draws the way the game wants
    let canGoBack: Bool         // to what was set before low-spec
    let isPending: Bool, isQuietOnBattery: Bool
    init?(_ m: [String: String]) {
        guard let said = m["perf_mode"] else { return nil }
        mode = PerfMode(rawValue: said); near = PerfMode(rawValue: m["perf_near"] ?? "")
        differs = (m["perf_diff"] ?? "").split(separator: " ").map { Self.name(of: String($0)) }
        nothingPicked = said == "none"
        canGoBack = m["perf_back"] == "1"; isPending = m["perf_pending"] == "1"; isQuietOnBattery = m["perf_on_battery"] == "1"
    }
    static func name(of key: String) -> String {
        switch key {
        case "graphics": return String(localized: "게임 안 그래픽")
        case "battery": return String(localized: "배터리 설정")
        case "wine": return String(localized: "Wine 종류")
        case "metal4": return "Metal 4"
        case "metalfx": return "MetalFX"
        case "raytracing": return String(localized: "레이 트레이싱")
        case "fsr_metalfx": return String(localized: "FSR 프레임 생성")
        case "vram_cap": return String(localized: "그래픽 메모리 줄이기")
        default: return key
        }
    }
    /// One line for a mix that is none of the four
    var ownMix: String? {
        guard mode == nil, !nothingPicked else { return nil }
        let own = String(localized: "직접 맞춘 설정이에요.") + " "
        guard let near else { return own + String(localized: "하나를 고르면 그 설정으로 바꾸고, 지금 게임 그래픽은 백업해 둬요.") }
        return own + String(localized: "‘\(near.name)’에서 바뀐 것: \(differs.joined(separator: ", "))")
    }
}

extension Runner {
    /// Commands after which the performance setting can be another one (Runner.run asks again after them)
    static let changesPerf: Set<String> = ["set", "engine", "preset", "low-spec", "config-restore", "profile", "power-switch", "mac-check", "crash-fix", "safe-keep", "snapshot"]

    func loadPerf() {
        run(["perf-mode"], quiet: true) { out, _ in self.perf = PerfState(Runner.parse(out)) ?? self.perf }
    }
    /// Not while something else is being changed. Another kind of Wine can't go in while the game downloads either.
    func perfBlocked(_ m: PerfMode? = nil) -> Bool {
        if busy || gameRunning || updatingAll || updateHolds || movingElsewhere { return true }
        guard downloading, wineReady, status["runtime_lite"] == "1", !arm64Wine, let m else { return false }
        return (m == .low) != (status["runtime_flavor"] == "lite")
    }
    /// Wine is swapped here when silverctl asks for the other kind, because it has to be downloaded.
    func setPerf(_ m: PerfMode?, quiet: Bool = false) {
        guard !perfBlocked(m) else { return }
        run(["perf-mode", m?.rawValue ?? "none"], quiet: quiet) { out, ok in
            let said = Runner.parse(out)
            guard ok, let now = PerfState(said) else { self.refresh(); self.loadPerf(); return }
            self.perf = now; self.loadBackups()
            if !quiet, let m { self.showNotice(String(localized: "성능 설정을 ‘\(m.name)’로 바꿨어요. 다음 게임시작부터 적용돼요.")) }
            self.swapWine(said)
        }
    }
    /// Back to exactly what was set before low-spec, the game's own settings files included.
    func leaveLowSpec() {
        guard !perfBlocked(.balanced) else { return }
        run(["low-spec", "off"]) { out, ok in
            if ok { self.showNotice(String(localized: "저사양을 고르기 전 설정으로 돌렸어요.")); self.swapWine(Runner.parse(out)) }
        }
    }
    private func swapWine(_ said: [String: String]) {
        if let kind = said["runtime_suggest"], kind != (status["runtime_flavor"] ?? "standard") {
            setRuntimeFlavor(kind) { self.loadPerf() }   // the download can fail, then the old Wine and its name stay
        } else { refresh() }
    }
}

/// Settings > Graphics, first card
struct PerfRows: View {
    @ObservedObject var r: Runner
    @State private var showMacCheck = false

    var body: some View {
        HStack(spacing: 8) { ForEach(PerfMode.allCases, id: \.self) { button($0) } }
            .disabled(r.perfBlocked() || r.perf == nil)
            .help(r.gameRunning ? "게임을 끈 뒤에 바꿀 수 있어요" : "")
        if let p = r.perf { said(p) }
        FoldRows("따로 고르기", summary: summary, notes: [
                "저사양 Wine은 게임에 덜 쓰는 부분을 덜어 낸 가벼운 판이에요. 바꾸면 게임과 공식 실행기를 끈 뒤에 Wine을 그 자리에서 바꿔 끼우고, 언제든 기본으로 돌아갈 수 있어요.",
                "배터리일 때 ‘조용히’를 켜 두면 전원 어댑터를 뽑는 순간 바로 바꾸고, 다시 꽂으면 되돌려요. 게임 중이면 게임 설정을 건드릴 수 없어서 다음 게임시작 때 바꿔요."]) {
            Toggle("배터리일 때는 ‘조용히’로 켜기", isOn: r.toggle("power_preset"))
            LabeledContent("Wine 종류") {
                if r.arm64Wine {
                    Text("arm64 시험판").foregroundStyle(.secondary)   // 실험에서 켜고 꺼요
                } else {
                    Picker("Wine 종류", selection: Binding(get: { r.status["runtime_flavor"] ?? "standard" },
                                                         set: { r.setRuntimeFlavor($0) { r.loadPerf() } })) {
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
        }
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
    }
    @ViewBuilder private func button(_ m: PerfMode) -> some View {
        let picked = r.perf?.mode == m
        let b = Button { r.setPerf(m) } label: {
            Text(verbatim: m.name).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
        }.controlSize(.large).disabled(r.perfBlocked(m)).accessibilityAddTraits(picked ? .isSelected : [])
        // the system draws a prominent button gray while another window is in front, so the picked one gets an edge of its own
        if picked { b.buttonStyle(.borderedProminent).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.accentColor, lineWidth: 2)) } else { b.buttonStyle(.bordered) }
    }
    @ViewBuilder private func said(_ p: PerfState) -> some View {
        Group {
            if let own = p.ownMix { Text(verbatim: own) } else if let m = p.mode { Text(m.note) } else { Text("아직 고르지 않았어요. 게임이 정한 그래픽으로 켜져요.") }
            if p.isPending { Text("게임을 한 번 켠 뒤 그다음 게임시작부터 적용돼요.") }
            if p.isQuietOnBattery { Text("지금은 배터리라서 ‘조용히’로 켜져요.") }
        }
        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if p.canGoBack {
            Button("저사양을 고르기 전 설정으로 돌아가기") { r.leaveLowSpec() }.disabled(r.perfBlocked(.balanced))
        }
    }
    private var summary: String {
        let lite = r.status["runtime_flavor"] == "lite"
        return (r.arm64Wine ? "arm64" : lite ? String(localized: "저사양") : String(localized: "기본")) + " Wine · "
            + String(localized: "배터리일 때 ‘조용히’") + " " + onOff(r.settings["power_preset"] == "1")
    }
}
