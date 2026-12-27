import SwiftUI

/// 처음 실행할 때 언어를 고른 다음 한 번 물어요: 추천 설정으로 바로 시작(빠른 설정)할지, 중요한 설정을 직접 고를지(커스텀 설정).
/// 커스텀 설정은 처음 고를 만한 것(그래픽, 게임할 때, 입력)만 펼쳐 두고, 나머지는 접힌 '고급' 칸에 둬요.
/// 계정 정지 위험이 있는 실험 기능(tpshell 등)은 여기에 넣지 않아요: 설정 > 실험에서만 켜요.
/// 언어를 처음 고를 때 needSetupMode를 켜 두고(FirstRunLanguage), 여기서 답하면 꺼요. 이미 쓰던 사람에게는 묻지 않아요.
struct SetupModePicker: View {
    @ObservedObject var r: Runner
    let done: () -> Void
    @State private var custom = false
    @State private var pickCustom = false
    @State private var showAdvanced = false   // 커스텀 설정의 고급 칸은 접힌 채로 시작해요
    @AppStorage("autoUpdateInstall") private var autoUpdateInstall = true   // Runner.autoInstallKey
    @AppStorage("menuBarIcon") private var menuBarIcon = true
    // 아래 값과 기본값은 설정 창(SettingsPanel)과 같아요
    @AppStorage("afterGame") private var afterGame = "restore"
    @AppStorage("autoPlay") private var autoPlay = false
    @AppStorage("hotkeys") private var hotkeys = true
    @AppStorage("autoUpdateCheck") private var autoUpdateCheck = true
    @AppStorage("autoPlayRetry") private var autoPlayRetry = true   // Runner.playRetryKey
    @AppStorage("autoPatchCheck") private var autoPatchCheck = true   // Runner.patchCheckKey

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                if custom { customPage } else { choicePage }
            }
            .frame(width: custom ? 540 : 420)
            .foregroundStyle(.white)
            // 비치지 않는 단색 판, 테두리 없음
            .background(Ink.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .environment(\.colorScheme, .dark)
        // 새로 설치하는 사람은 tpshell을 끈 채로 시작해요 (사용자 결정 2026-12-14: 꺼도 게임이 켜졌고, 켜면 계정 정지 위험 안내가 붙어요).
        // 이미 쓰던 사람의 값은 건드리지 않아요 (이 화면은 새로 설치할 때만 떠요). 커스텀 설정에서 다시 켤 수 있어요.
        .onAppear { if !UserDefaults.standard.bool(forKey: "setupTpshellOff") {
            UserDefaults.standard.set(true, forKey: "setupTpshellOff")
            r.toggle("tpshell").wrappedValue = false
        }
        // MetalFX도 새로 설치하는 사람은 끈 채로 시작해요 (사용자 결정 2026-12-15: 4K 아주 높음에서 MetalFX(DLSS)를 켠 채
        // 대화 장면에서 GPU 시간 초과로 꺼졌다는 보고). 이미 쓰던 사람의 값과 silverctl 기본값(1)은 그대로예요.
        if !UserDefaults.standard.bool(forKey: "setupMetalfxOff") {
            UserDefaults.standard.set(true, forKey: "setupMetalfxOff")
            r.toggle("metalfx").wrappedValue = false
        } }
    }

    var choicePage: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("시작하기").font(.system(size: 15, weight: .bold)).padding(.bottom, 8)
            // 이 맥의 사양과 빠른 설정이 넣을 추천값 (silverctl mac-check)
            MacCheckSummary(r: r)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .padding(.bottom, 8)
            choice("빠른 설정 (추천)", "권장값으로 바로 시작", on: !pickCustom) { pickCustom = false }
            choice("커스텀 설정", "그래픽·입력 직접 고르기", on: pickCustom) { pickCustom = true }
            Text("어떤 걸 골라도 나중에 설정에서 바꿀 수 있어요.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                .padding(.top, 8).padding(.horizontal, 10)
            HStack { Spacer(); flatButton("계속") {
                if pickCustom { custom = true } else {
                    // 빠른 설정: 이 맥에 맞춘 추천값을 한 번에 넣어요 (진단을 못 읽었으면 기본값 그대로)
                    if !r.macSpec.isEmpty { r.applyMacCheck(quietly: true) }
                    done()
                }
            } }
            .padding(.top, 14)
        }
        .padding(20)
    }

    /// 그림자나 그라데이션 없는 보라 단추 (게임시작 단추 색)
    func flatButton(_ t: LocalizedStringKey, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(t).font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                .frame(width: 180, height: 46)
                .background(Color(red: 0.51, green: 0.48, blue: 0.88), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain).focusable(false).keyboardShortcut(.defaultAction)
    }

    /// 메인 화면 준비 상태 줄처럼: 굵은 이름, 옅은 설명, 고른 줄은 옅은 판
    func choice(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, on: Bool, pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            HStack(spacing: 10) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(on ? 1 : 0.7))
                Spacer(minLength: 12)
                Text(detail).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.6))
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(.white.opacity(on ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
    }

    var customPage: some View {
        VStack(spacing: 0) {
            Text("커스텀 설정").font(.system(size: 15, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 16)
            Text("처음 하는 사람은 위쪽만 보면 돼요. 나머지는 문제가 있을 때만 바꿔요.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 4)
            Form {
                // 기본: 처음 고를 만한 것만
                Section("그래픽") {
                    // Wine이 아직 없으면 설정 값만 바꿔요 (`silverctl engine`은 Wine이 있어야 해요). 준비할 때 이 값을 써요.
                    // DXMT는 DX11만 돼요: DXMT를 고를 때 DX12였으면 DX11로 맞춰요
                    Picker("엔진", selection: Binding(get: { r.settings["engine"] ?? "d3dmetal" }, set: { v in
                        if r.wineReady { r.binding("engine", quiet: true).wrappedValue = v }
                        else { r.settings["engine"] = v; r.run(["set", "engine", v], quiet: true) }
                        if v == "dxmt" && r.settings["dx"] == "12" { r.binding("dx", quiet: true).wrappedValue = "11" }
                    })) {
                        Text(verbatim: "D3DMetal").tag("d3dmetal"); Text(verbatim: "DXMT").tag("dxmt")
                    }
                    Picker(selection: r.binding("dx", quiet: true)) {
                        Text("자동").tag("auto"); Text(verbatim: "DX11").tag("11")
                        if (r.settings["engine"] ?? "d3dmetal") != "dxmt" { Text(verbatim: "DX12").tag("12") }
                    } label: { Text(verbatim: "DirectX") }
                    if r.settings["dx"] == "11" && (r.settings["engine"] ?? "d3dmetal") != "dxmt" {
                        Text("DX11은 게임 안 로그인 창이 까맣게 나올 수 있어요.").font(.caption).foregroundStyle(Ink.waiting)
                    }
                    Toggle("MetalFX 업스케일러 (DLSS)", isOn: r.toggle("metalfx"))
                        .disabled((r.settings["engine"] ?? "d3dmetal") != "d3dmetal")
                    Text("D3DMetal은 설정 > 그래픽에서 Apple 파일을 가져와야 써요. 없으면 DXMT로 켜요.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Picker("게임 그래픽", selection: r.binding("start_preset", quiet: true)) {
                        Text("게임 기본").tag(""); Text("조용히").tag("quiet"); Text("균형").tag("balanced"); Text("성능").tag("performance")
                    }
                    Text("게임을 한 번 켠 뒤 그다음 게임시작부터 적용돼요.")
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle("Retina 해상도 (선명하지만 더 무거워요)", isOn: r.toggle("retina"))
                }
                Section("게임할 때") {
                    Picker("게임이 끝나면", selection: $afterGame) {
                        Text("런처 다시 띄우기").tag("restore"); Text("런처 끄기").tag("quit"); Text("그대로 두기").tag("none")
                    }
                    Toggle("런처를 열면 바로 게임시작", isOn: $autoPlay)
                }
                Section("입력") {
                    Toggle("게임 안 글자 입력 보정 (한글·일본어·중국어)", isOn: r.toggle("game_hangul"))
                    Toggle("왼쪽 Command 키를 Ctrl로 쓰기", isOn: r.toggle("left_cmd_ctrl"))
                    Picker("버튼 그림", selection: r.binding("pad_icons", quiet: true)) {
                        Text("게임 기본").tag("game"); Text(verbatim: "PlayStation").tag("ps"); Text(verbatim: "Xbox").tag("xbox")
                    }
                }
                // 고급: 접어 둬요. 권장값 그대로 두면 되는 것, 문제가 있을 때만 바꾸는 것
                Section(isExpanded: $showAdvanced) {
                    Picker("Wine 종류", selection: Binding(get: { r.status["runtime_flavor"] ?? r.settings["runtime_flavor"] ?? "standard" },
                                                      set: { v in
                        // Wine이 이미 깔려 있으면 그 자리에서 바꿔 끼우고, 아직이면 설정만 바꿔서 처음 준비할 때 그 판을 받아요
                        if r.wineReady { r.setRuntimeFlavor(v) } else { r.status["runtime_flavor"] = v; r.binding("runtime_flavor", quiet: true).wrappedValue = v }
                    })) {
                        Text("기본").tag("standard"); Text("저사양").tag("lite")
                    }
                    Toggle("Metal HUD (FPS와 GPU 시간 표시)", isOn: r.toggle("metal_hud"))
                    Toggle("배터리일 때는 ‘조용히’로 켜기", isOn: r.toggle("power_preset"))
                    Toggle("게임하는 동안 macOS 게임 모드 켜기", isOn: r.toggle("game_mode_force"))
                        .disabled(r.settings["game_mode_tool"] != "1")
                    Toggle("게임 창이 뜨면 공식 실행기 끄기", isOn: r.toggle("launcher_close"))
                    Toggle("런처를 열면 공식 실행기 미리 켜 두기", isOn: r.toggle("launcher_warm"))
                    Toggle("게임 패치 자동 확인", isOn: $autoPatchCheck)
                    Toggle("게임시작이 안 되면 다시 시도", isOn: $autoPlayRetry)
                        .onChange(of: autoPlayRetry) { _, on in if !on { r.cancelPlayRetry() } }
                    // 설정 > 일반과 같이 두 값을 스위치 하나로 (켜면 둘 다 켜고, 끄면 둘 다 꺼요)
                    Toggle("런처 자동 업데이트", isOn: Binding(get: { autoUpdateCheck }, set: { autoUpdateCheck = $0; autoUpdateInstall = $0 }))
                    Toggle("메뉴 막대에 아이콘 보이기", isOn: $menuBarIcon)
                    Toggle("단축키 쓰기", isOn: $hotkeys)
                        .onChange(of: hotkeys) { _, _ in HotKeys.shared.apply() }
                    Toggle("멈춘 게임 자동 종료", isOn: r.toggle("auto_quit"))
                } header: {
                    Text("고급 · 문제 해결용 (그대로 둬도 돼요)")
                }
            }
            .formStyle(.grouped).toggleStyle(.switch).controlSize(.small)
            .scrollContentBackground(.hidden)
            .foregroundStyle(Color(nsColor: .labelColor))
            .frame(height: 372)
            .padding(.bottom, 12)
            HStack {
                // 메인 화면의 설정 단추처럼 옅은 판
                Button { custom = false } label: {
                    Text("뒤로").font(.system(size: 15, weight: .bold)).frame(width: 80, height: 46)
                        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain).focusable(false).foregroundStyle(.white.opacity(0.85))
                Spacer()
                flatButton("완료") { done() }
            }
            .padding(.horizontal, 20).padding(.bottom, 16)
        }
    }
}

/// 언어를 고른 뒤(앱이 다시 켜졌어도) 빠른/커스텀 설정을 한 번 물어요
struct FirstRunSetup: ViewModifier {
    @ObservedObject var r: Runner
    @AppStorage("needSetupMode") private var need = false
    @AppStorage(AppLanguage.chosenKey) private var chosen: String?
    func body(content: Content) -> some View {
        content.overlay {
            if need && chosen != nil { SetupModePicker(r: r) { need = false } }
        }
    }
}

extension View {
    func firstRunSetup(_ r: Runner) -> some View { modifier(FirstRunSetup(r: r)) }
}

/// 맥 사양 진단 (silverctl mac-check): 칩, 메모리, GPU 코어와 그에 맞춘 추천 설정을 두 줄로 보여 줘요.
/// 처음 켜는 화면의 빠른 설정과 설정 > 그래픽의 진단 창이 같이 써요.
struct MacCheckSummary: View {
    @ObservedObject var r: Runner

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if r.macSpec.isEmpty {
                HStack(spacing: 6) { ProgressView().controlSize(.small); Text("이 맥을 살펴보는 중…").font(.system(size: 12)) }
            } else {
                Text(verbatim: Self.specLine(r.macSpec)).font(.system(size: 12.5, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: Self.recLine(r.macSpec)).font(.system(size: 12)).opacity(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                if let off = Self.offLine(r.macSpec) {
                    Text(verbatim: off).font(.system(size: 12)).foregroundStyle(Ink.waiting)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .task { if r.macSpec.isEmpty { r.macCheck() } }
    }

    static func specLine(_ m: [String: String]) -> String {
        let chip = (m["spec_chip"] ?? "?").replacingOccurrences(of: "Apple ", with: "")
        let mem = m["spec_mem_gb"] ?? "?", gpu = m["spec_gpu_cores"] ?? "?", os = m["spec_macos"] ?? "?"
        var line = String(localized: "\(chip) · 메모리 \(mem)GB · GPU 코어 \(gpu)개 · macOS \(os)")
        if m["spec_air"] == "1" { line += " · " + String(localized: "팬 없는 맥북 에어") }
        return line
    }
    /// 지금 켜져 있어서 추천 설정이 끌 것 (silverctl의 rec_off). 없으면 nil
    static func offLine(_ m: [String: String]) -> String? {
        let items = (m["rec_off"] ?? "").split(separator: " ").map { k -> String in
            switch k {
            case "raytracing": return String(localized: "레이 트레이싱")
            case "fsr_metalfx": return String(localized: "FSR 프레임 생성을 MetalFX로 (실험)")
            case "env_vars": return String(localized: "직접 넣은 환경 변수")
            case "low_spec": return String(localized: "저사양 호환")
            default: return String(k)
            }
        }
        return items.isEmpty ? nil : String(localized: "꺼지는 것: \(items.joined(separator: ", "))")
    }
    static func recLine(_ m: [String: String]) -> String {
        var items: [String] = []
        switch m["rec_preset"] {
        case "quiet": items.append(String(localized: "게임 그래픽 ‘조용히’"))
        case "balanced": items.append(String(localized: "게임 그래픽 ‘균형’"))
        case "performance": items.append(String(localized: "게임 그래픽 ‘성능’"))
        default: break
        }
        items.append(m["rec_retina"] == "1" ? String(localized: "Retina 켬") : String(localized: "Retina 끔"))
        if m["rec_vram_cap"] == "1" { items.append(String(localized: "그래픽 메모리 상한")) }
        if m["rec_runtime_flavor"] == "lite" { items.append(String(localized: "저사양 Wine")) }
        if m["rec_power_preset"] == "1" { items.append(String(localized: "배터리일 때 ‘조용히’")) }
        if let f = m["rec_bg_fps"] { items.append(String(localized: "안 보일 때 \(f) FPS")) }
        return String(localized: "추천: \(items.joined(separator: ", "))")
    }
}

/// 설정 > 그래픽의 ‘맥 사양 진단과 추천 설정…’
struct MacCheckSheet: View {
    @ObservedObject var r: Runner
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("맥 사양 진단").font(.system(size: 15, weight: .bold))
            MacCheckSummary(r: r)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text("칩, 메모리, GPU 코어 수와 팬이 있는지 보고 어울리는 값을 골라요. 넣으면 게임 그래픽 프리셋(게임이 꺼져 있을 때, 바꾸기 전 설정은 백업), Retina, 그래픽 메모리 상한, 배터리 설정, 안 보일 때 FPS가 바뀌어요. 레이 트레이싱, FSR 프레임 생성, 직접 넣은 환경 변수와 저사양 호환은 꺼요. 엔진, DirectX, MetalFX, 프록시와 tpshell은 그대로 둬요.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let env = r.settings["env_vars"], !env.isEmpty {   // 지우면 되돌릴 수 없어서 복사해 둘 수 있게 보여 줘요
                Text("지워질 환경 변수 (필요하면 복사해 두세요)").font(.system(size: 12)).foregroundStyle(Ink.waiting)
                Text(verbatim: env).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("닫기") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("추천 설정 넣기") { r.applyMacCheck(); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(r.macSpec.isEmpty || r.busy || r.gameRunning)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onAppear { r.macCheck() }
    }
}
