import SwiftUI

/// 처음 실행할 때 뜨는 화면 하나: 설치 시작을 누르면 이 맥에 맞춘 추천 설정을 넣고 게임 받기까지 이어서 해요.
/// 언어는 맥 언어를 따르고 여기서 바꿀 수 있어요. 설정을 직접 고르고 싶은 사람만 ‘커스텀 설정’을 눌러요.
/// 커스텀 설정은 처음 고를 만한 것(그래픽, 게임할 때, 입력)만 펼쳐 두고, 나머지는 접힌 '고급' 칸에 둬요.
/// 계정 정지 위험이 있는 실험 기능(tpshell 등)은 여기에 넣지 않아요: 설정 > 실험에서만 켜요.
/// 언어를 바꾸면 앱이 다시 켜지니 needSetupMode를 켜 두고, 여기서 답하면 꺼요. 이미 쓰던 사람에게는 묻지 않아요.
struct SetupModePicker: View {
    @ObservedObject var r: Runner
    let done: () -> Void
    static let cardWidth: CGFloat = 540
    @State var custom = false
    @State private var starting = false   // 두 번 눌러도 한 번만
    @State private var showLicense = false
    @State private var showFindGame = false
    /// 이미 쓰던 사람이 D3DMetal 사용권 때문에 다시 본 화면이에요: 쓰던 설정은 바꾸지 않아요
    @AppStorage(FirstRunSetup.keepKey) private var keepSettings = false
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
            .frame(width: Self.cardWidth)
            .foregroundStyle(.white)
            // 비치지 않는 단색 판, 테두리 없음
            .background(Ink.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showLicense) { D3DMetalLicenseSheet(r: r, ver: r.d3dmetalDLVersions.first ?? "4", readOnly: true) }
        .sheet(isPresented: $showFindGame) { FindGameSheet(r: r) }
        // 새로 설치하는 사람은 tpshell을 끈 채로 시작해요 (사용자 결정 2026-12-14: 꺼도 게임이 켜졌고, 켜면 계정 정지 위험 안내가 붙어요).
        // 이미 쓰던 사람의 값은 건드리지 않아요 (이 화면은 새로 설치할 때만 떠요). 커스텀 설정에서 다시 켤 수 있어요.
        .onAppear {
        if keepSettings { return }
        if !UserDefaults.standard.bool(forKey: "setupTpshellOff") {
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
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("시작하기").font(.system(size: 17, weight: .bold))
                Spacer()
                languageMenu
            }
            // 이 맥의 사양과 설치 시작이 넣을 추천값 (silverctl mac-check)
            MacCheckSummary(r: r)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            // 큰 게임을 받기 전에 알려요. 여기서 보여 준 것은 게임시작 때 다시 묻지 않아요
            ForEach(MacNotice.unseen, id: \.self) { t in
                Text(verbatim: t).font(.system(size: 12)).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
            }
            if MacNotice.osUnseen {
                Button("소프트웨어 업데이트 열기") { MacNotice.openSoftwareUpdate() }
                    .buttonStyle(.plain).underline().focusable(false)
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
            }
            if r.needsInstall {
                Text("한 번 누르면 게임 받기까지 이어서 해요. 게임사 약관 동의와 로그인만 직접 해 주세요.")
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            }
            startButton { start(recommended: !keepSettings) }
            licenseLine
            HStack(spacing: 16) {
                Button("커스텀 설정") { custom = true }
                // 다른 앱이나 외장 디스크에 받아 둔 사람이 42GB를 다시 받지 않게
                if r.game.isEmpty { Button("이미 받았어요…") { showFindGame = true } }
            }
            .buttonStyle(.plain).underline().focusable(false).disabled(starting)
            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
        }
        .padding(20)
    }
    /// 맥 언어로 이미 떠 있어요. 다른 언어를 고르면 앱이 그 언어로 다시 켜지고 이 화면으로 돌아와요
    var languageMenu: some View {
        Menu {
            ForEach(AppLanguage.allCases) { l in Button { switchLanguage(l) } label: { Text(verbatim: l.nativeName) } }
        } label: {
            Label { Text(verbatim: AppLanguage.current.nativeName) } icon: { Image(systemName: "globe") }.font(.system(size: 12))
        }
        .menuStyle(.borderlessButton).fixedSize().disabled(starting)
        .accessibilityLabel(Text("런처 언어"))
    }
    func switchLanguage(_ l: AppLanguage) {
        guard l != .current else { return }
        UserDefaults.standard.set(true, forKey: FirstRunSetup.needKey)
        AppLanguage.choose(l)
        AppLanguage.relaunch()
    }
    /// D3DMetal은 Apple 사용권에 동의해야 받을 수 있어요: 단추를 누르는 게 동의라는 것과 사용권을 단추 바로 아래에 보여 줘요
    @ViewBuilder var licenseLine: some View {
        if r.wantsLicense {
            VStack(alignment: .leading, spacing: 2) {
                Text("누르면 D3DMetal의 Apple 사용권에 동의하는 거예요.").fixedSize(horizontal: false, vertical: true)
                Button("사용권 보기") { showLicense = true }.buttonStyle(.plain).underline().focusable(false)
            }
            .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6))
        }
    }
    func start(recommended: Bool) {
        guard !starting else { return }
        starting = true
        r.finishFirstSetup(recommended: recommended, done: done)
    }

    /// 그림자나 그라데이션 없는 보라 단추 (게임시작 단추 색)
    func startButton(run: @escaping () -> Void) -> some View {
        let on = r.loaded && !starting
        return Button(action: run) {
            Text(r.needsInstall ? "설치 시작" : "계속").font(.system(size: 18, weight: .bold)).foregroundStyle(.white.opacity(on ? 1 : 0.6))
                .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 10)
                .frame(maxWidth: custom ? 220 : .infinity).frame(height: 46)
                .background(Color(red: 0.51, green: 0.48, blue: 0.88).opacity(on ? 1 : 0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain).focusable(false).keyboardShortcut(.defaultAction).disabled(!on)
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
            .frame(height: 280)   // 창 안에 들어가게: 아래에 단추와 사용권 줄이 있어요 (test/first-setup.sh가 재요)
            .padding(.bottom, 12)
            HStack {
                // 메인 화면의 설정 단추처럼 옅은 판
                Button { custom = false } label: {
                    Text("뒤로").font(.system(size: 15, weight: .bold)).frame(width: 80, height: 46)
                        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain).focusable(false).foregroundStyle(.white.opacity(0.85))
                Spacer()
                startButton { start(recommended: false) }
            }
            .padding(.horizontal, 20).padding(.bottom, 10)
            licenseLine.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.bottom, 16)
        }
    }
}

/// 처음이거나 언어를 바꿔 다시 켜졌으면 처음 설정 화면을 띄워요. 게임을 가져오는 것처럼 다른 일을 하는 동안에는 비켜 있어요
struct FirstRunSetup: ViewModifier {
    static let needKey = "needSetupMode", keepKey = "setupKeepSettings"
    @ObservedObject var r: Runner
    @AppStorage(needKey) private var need = false
    @AppStorage(AppLanguage.chosenKey) private var chosen: String?
    func body(content: Content) -> some View {
        let open = need || chosen == nil, show = open && !r.busy
        content.disabled(show).overlay {   // 뒤의 큰 단추도 Return을 받아요: 이 화면이 떠 있는 동안에는 막아요
            // 일하는 동안에는 없애지 않고 숨겨요: 커스텀 설정에서 고르던 자리가 그대로 남게 (Wine 종류를 바꾸면 바로 받아요)
            if open {
                SetupModePicker(r: r) { AppLanguage.choose(.current); need = false; UserDefaults.standard.removeObject(forKey: Self.keepKey) }
                    .opacity(show ? 1 : 0).allowsHitTesting(show).disabled(!show)
            }
        }
    }
}

extension Runner {
    /// 설치 시작을 누른 것이 Apple 사용권 동의였어요 (licenseLine을 보여 준 화면에서만 적어요)
    static let licenseKey = "d3dmetalAccepted"
    var licenseArgs: [String] { UserDefaults.standard.bool(forKey: Self.licenseKey) ? ["--accept-d3dmetal"] : [] }
    /// D3DMetal을 받을 수 있는데 아직 없어요 (DXMT를 직접 골랐으면 필요 없어요)
    var wantsLicense: Bool { d3dmetalDL && !gptkOK && ((settings["engine"] ?? "d3dmetal") != "dxmt" || status["dxmt_why"] == "auto") }
    var needsInstall: Bool { !wineReady || game.isEmpty || wantsLicense }

    /// 설치 단추: 아직 사용권에 동의한 적이 없으면 처음 설정 화면을 다시 띄워 거기서 시작하게 해요
    func startInstall() {
        guard wantsLicense && licenseArgs.isEmpty else { installAll(); return }
        if AppLanguage.chosen != nil { UserDefaults.standard.set(true, forKey: FirstRunSetup.keepKey) }
        UserDefaults.standard.set(true, forKey: FirstRunSetup.needKey)
    }
    /// 처음 설정 화면의 단추. 추천 설정을 다 넣은 다음에 설치를 시작해요: Wine 종류(메모리 8GB면 저사양)를 설치가 읽어요.
    /// 추천 설정을 못 넣어도 설치는 해요 (기본값 그대로). done은 화면을 닫아요.
    func finishFirstSetup(recommended: Bool, done: @escaping () -> Void) {
        if wantsLicense { UserDefaults.standard.set(true, forKey: Self.licenseKey) }
        MacNotice.markSeen()
        let install = needsInstall
        let go = { done(); if install { self.installAll() } }
        // 게임을 해 본 사람(다시 설치)의 설정은 바꾸지 않아요
        if recommended && playedGames == 0 { applyMacCheck(quietly: true, then: go) } else { go() }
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
            case "arm64_apple": return String(localized: "Apple 번역기")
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
