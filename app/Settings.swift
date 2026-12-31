import SwiftUI
import AppKit

// MARK: - 설정 패널 (일반 / 그래픽 / 게임 / 저장 공간, 문제가 있을 때: 문제 해결 / 고급 / 실험)

/// 섹션 아래 긴 설명: 평소에는 '자세히'만 보이고, 누르면 펼쳐져요
struct FoldNote: View {
    let lines: [LocalizedStringKey]
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } } label: {
                HStack(spacing: 3) {
                    Text(open ? "설명 접기" : "자세히")
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .semibold))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).focusable(false)
            if open {
                ForEach(lines.indices, id: \.self) { i in Text(lines[i]) }
            }
        }
        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// 설정 창의 칸 (오류·알림의 해결 단추가 이 이름으로 열어요)
enum SettingsTab: CaseIterable { case general, graphics, game, storage, fix, advanced, experimental }

/// 접힌 줄에 보이는 켬·끔
func onOff(_ on: Bool) -> String { on ? String(localized: "켬") : String(localized: "끔") }

/// 가끔 쓰는 설정 묶음: 이름과 지금 값만 한 줄로 보이고, 누르면 그 자리에서 펼쳐져요. Section 안에 여러 개를 나란히 둬요.
/// startOpen은 칸을 열 때 한 번만 봐요: 펼친 채로 값을 바꿔도 손 밑에서 접히지 않아요.
struct FoldRows<Content: View>: View {
    let title: Text, summary: String, notes: [LocalizedStringKey]
    let content: Content
    @State private var open: Bool

    init(_ title: LocalizedStringKey, summary: String = "", startOpen: Bool = false, notes: [LocalizedStringKey] = [], @ViewBuilder content: () -> Content) {
        self.init(Text(title), summary, startOpen, notes, content())
    }
    init(verbatim title: String, summary: String = "", startOpen: Bool = false, notes: [LocalizedStringKey] = [], @ViewBuilder content: () -> Content) {
        self.init(Text(verbatim: title), summary, startOpen, notes, content())
    }
    private init(_ title: Text, _ summary: String, _ startOpen: Bool, _ notes: [LocalizedStringKey], _ content: Content) {
        self.title = title; self.summary = summary; self.notes = notes; self.content = content
        _open = State(initialValue: startOpen || Self.showAll)
    }

    var body: some View {
        Button { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } } label: {
            HStack(spacing: 8) {
                title.fontWeight(open ? .semibold : .regular)
                Spacer(minLength: 12)
                Text(verbatim: summary).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
        .accessibilityValue(open ? Text("펼쳐짐") : Text("접힘"))
        if open {
            Group { content }.padding(.leading, 14)   // 어디까지가 이 묶음인지 보이게
            if notes.count == 1 {   // 한 줄짜리 설명은 한 번 더 접지 않아요
                Text(notes[0]).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.leading, 14)
            } else if !notes.isEmpty { FoldNote(lines: notes).padding(.leading, 14) }
        }
    }
    /// 테스트가 접힌 것까지 다 펼쳐서 그릴 때만 (test/first-setup.sh)
    private static var showAll: Bool { ProcessInfo.processInfo.environment["SILVER_TEST_UNFOLD"] == "1" }
}

struct SettingsPanel: View {
    @ObservedObject var r: Runner
    @State var showFindGame = false
    @Binding var motionBackground: Bool
    let close: () -> Void
    var height: CGFloat = 440      // 테스트가 칸 전체를 한 장에 그릴 때만 늘려요
    @Binding var tab: SettingsTab          // 메인 창이 열 칸을 정해요 (오류·알림의 해결 단추)
    @State var envVars = ""
    @State var proxy = ""
    @State var askRollback = false
    @State var askWineRollback = false
    @State var showProfile = false
    @State var showLicenses = false
    @State var askClearShaders = false
    @State var showD3DMetalLicense = false
    @State var askRaytracing = false
    @State var showTranslatorLicense = false
    @State var accountName = ""
    @State var askAccounts = false
    @State var d3dVer = "4"

    /// 공식 실행기의 게임 설정 창 모양: 위에 톱니와 제목, 왼쪽에 항목 목록, 오른쪽에 둥근 카드들(그룹 폼)
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "gearshape.fill").font(.system(size: 14))
                Text("설정").font(.system(size: 15, weight: .bold))
                Spacer()
                if r.busy {
                    ProgressView().controlSize(.small)
                    Text(verbatim: r.stage.isEmpty ? String(localized: "작업 중") : r.stage)
                        .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Button { close() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .light)).frame(width: 26, height: 26) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction).help("닫기")
            }
            .padding(.leading, 18).padding(.trailing, 12).frame(height: 46)
            HStack(alignment: .top, spacing: 0) {
                // 위는 평소에 쓰는 칸, 아래는 문제가 있을 때만 여는 칸
                VStack(spacing: 4) {
                    sideItem(.general, "일반", "gearshape")
                    sideItem(.graphics, "그래픽", "sparkles")
                    sideItem(.game, "게임", "gamecontroller.fill")
                    sideItem(.storage, "저장 공간", "externaldrive")
                    Spacer(minLength: 0)
                    sideHeader("문제가 있을 때")
                    sideItem(.fix, "문제 해결", "wrench.and.screwdriver")
                    sideItem(.advanced, "고급", "slider.horizontal.3")
                    sideItem(.experimental, "실험", "testtube.2")
                }
                .frame(width: 164)
                .padding(.leading, 12).padding(.bottom, 12)
                Group {
                    switch tab {
                    case .graphics: graphicsTab.sheet(isPresented: $showD3DMetalLicense) { D3DMetalLicenseSheet(r: r, ver: d3dVer) }
                    case .game: gameTab
                    case .storage: storageTab
                    case .fix: fixTab
                    case .advanced: advancedTab
                    case .experimental: experimentalTab
                    case .general: generalTab
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 780, height: height)
        // 첫 화면이 글자를 흰색으로 정해 두기 때문에, 설정 창에서는 시스템 글자색으로 되돌리고 어두운 모양으로 맞춰요.
        .foregroundStyle(Color(nsColor: .labelColor))
        .environment(\.colorScheme, .dark)
        .scrollContentBackground(.hidden)
        .background(Color(white: 0.115), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.08)))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.5), radius: 24, y: 8)
        .onAppear { envVars = r.settings["env_vars"] ?? ""; proxy = r.settings["proxy"] ?? "" }
        .onChange(of: r.settings["env_vars"]) { _, v in envVars = v ?? "" }   // 추천 설정이 지웠는데 칸에 남은 글을 다시 넣지 않게
    }

    /// 왼쪽 목록의 작은 묶음 이름
    func sideHeader(_ t: LocalizedStringKey) -> some View {
        Text(t).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.4))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 2)
    }

    /// 왼쪽 항목: 고른 것은 밝은 회색 둥근 판
    func sideItem(_ id: SettingsTab, _ title: LocalizedStringKey, _ icon: String) -> some View {
        Button { tab = id } label: {
            HStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 12)).frame(width: 16)
                Text(title).font(.system(size: 13, weight: tab == id ? .medium : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(tab == id ? Color.white : Color.white.opacity(0.55))
            .padding(.horizontal, 10).frame(height: 34)
            .background(tab == id ? Color.white.opacity(0.11) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
    }

    // 일반
    @AppStorage(DiscordPresence.enabledKey) var discordPresence = true
    @AppStorage("afterGame") var afterGame = "restore"
    @AppStorage("autoPlay") var autoPlay = false
    @AppStorage("menuBarIcon") var menuBarIcon = true
    @AppStorage("hotkeys") var hotkeys = true
    @AppStorage("autoUpdateCheck") var autoUpdateCheck = true
    @AppStorage("autoUpdateInstall") var autoUpdateInstall = true   // Runner.autoInstallKey
    @AppStorage("autoPlayRetry") var autoPlayRetry = true   // Runner.playRetryKey
    @AppStorage("autoPatchCheck") var autoPatchCheck = true   // Runner.patchCheckKey
    @AppStorage("gameLanguageFollows") var gameLanguageFollows = true   // AppLanguage.followGameKey
    @AppStorage("gameAlerts") var gameAlerts = true   // GameAlerts.enabledKey
    @AppStorage("screenshotAlerts") var screenshotAlerts = true   // GameAlerts.screenshotKey
    @AppStorage("menuBarStats") var menuBarStats = true   // Runner.menuBarStatsKey
    @AppStorage("screenshotFolder") var screenshotFolder = ""   // Screenshot.folderKey
    @State var showMacCheck = false
    /// '새 버전 자동 확인'과 '알아서 설치'를 스위치 하나로: 켜면 둘 다 켜고, 끄면 둘 다 꺼요 (확인만 켠 예전 값은 켜진 것으로 보여요)
    var autoUpdate: Binding<Bool> {
        Binding(get: { autoUpdateCheck }, set: { autoUpdateCheck = $0; autoUpdateInstall = $0 })
    }

    var generalTab: some View {
        Form {
            if AppChannel.isBeta { BetaCodeSection(r: r) }
            Section {
                LanguageSettingRow()
                Toggle("게임 언어도 같이 바꾸기", isOn: $gameLanguageFollows)
                    .onChange(of: gameLanguageFollows) { _, _ in r.syncGameLang() }
            } header: {
                Text("언어")
            } footer: {
                FoldNote(lines: ["바꾸면 런처를 다시 열어요.", "게임 안 글자 언어를 런처 언어에 맞춰요. 게임이 꺼져 있을 때 바뀌고, 음성은 그대로예요."])
            }
            Section {
                Picker("게임이 끝나면", selection: $afterGame) {
                    Text("런처 다시 띄우기").tag("restore")
                    Text("런처 끄기").tag("quit")
                    Text("그대로 두기").tag("none")
                }
                Toggle("런처를 열면 바로 게임시작", isOn: $autoPlay)
                Toggle("디스코드에 ‘플레이 중’ 표시", isOn: $discordPresence)
                    .onChange(of: discordPresence) { _, _ in r.syncDiscord() }
                    .help("디스코드 앱이 켜져 있으면 게임하는 동안 프로필에 실버 팰리스를 하고 있다고 보여 줘요")
            } header: {
                Text("게임할 때")
            } footer: {
                FoldNote(lines: ["게임이 켜지면 런처 창은 Dock으로 내려가요 (‘그대로 두기’를 고르면 그대로 있어요)."])
            }
            Section {
                LabeledContent("지금 버전") {
                    HStack {
                        Text(verbatim: "v\(r.appVersion)").foregroundStyle(.secondary)
                        if let v = r.newVersion {
                            Button("v\(v) 으로 업데이트") { r.showUpdate = true }.disabled(r.updateBlocked)
                        } else {
                            Button("지금 확인") { r.checkUpdate(force: true) }.disabled(r.busy)
                        }
                    }
                }
                Toggle("런처 자동 업데이트", isOn: autoUpdate)
            } header: {
                Text("런처 업데이트")
            } footer: {
                FoldNote(lines: ["GitHub 릴리스에서 새 런처를 받아 체크섬과 서명을 확인한 뒤 바꾸고 다시 열어요. 바꾸기 전 버전은 하나 남겨 둬서 문제가 생기면 되돌릴 수 있어요. 게임 업데이트는 공식 실행기가 해요.",
                                 "30분마다 확인해서 미리 받아 두고, 창을 닫아 두거나 런처를 끄면 저절로 바꿔요. 작은 업데이트는 알리지 않아요. 바뀐 점은 GitHub 릴리스 페이지에 있어요."])
            }
            Section {
                FoldRows("런처 창", notes: ["아이콘이 있으면 창을 닫아도 런처가 메뉴 막대에 남아요.",
                                     "게임 중에는 아이콘 옆에 지금 FPS, 가장 뜨거운 CPU·GPU 온도, 게임이 쓰는 메모리를 10초마다 보여 줘요. FPS는 게임이 맨 앞에 있을 때 재요.",
                                     "끄면 공식 실행기와 같은 배경 그림을 써요. 영상은 켤 때 공식 사이트에서 받아 이 맥에만 저장하고, 게임 중에는 멈춰요."]) {
                    Toggle("메뉴 막대에 아이콘 보이기", isOn: $menuBarIcon)
                    Toggle("게임 중 메뉴 막대에 FPS·온도·메모리 보이기", isOn: $menuBarStats)
                        .disabled(!menuBarIcon)
                    Toggle("배경을 공식 사이트 영상으로", isOn: $motionBackground)
                }
                FoldRows("맥 알림", summary: onOff(gameAlerts || screenshotAlerts), notes: ["공식 실행기가 게임 업데이트를 다 받으면 알려요. 공식 사이트에 새 점검·업데이트 공지가 올라오면 한 번 알리고, 12시간 동안 15분마다 패치를 확인해서 점검이 끝나고 업데이트까지 받으면 다시 알려요.",
                                     "배터리로 바뀌어 게임 그래픽을 바꿨을 때도 알려요. 처음 한 번 macOS가 알림 권한을 물어봐요."]) {
                    Toggle("게임 업데이트·점검이 끝나면 알림", isOn: $gameAlerts)
                        .onChange(of: gameAlerts) { _, on in if on { GameAlerts.askPermission() } }
                    Toggle("스크린샷을 찍으면 알림", isOn: $screenshotAlerts)
                        .onChange(of: screenshotAlerts) { _, on in if on { GameAlerts.askPermission() } }
                }
                FoldRows("단축키", summary: onOff(hotkeys), notes: ["스크린샷은 게임 창만 찍어 사진 > Silver Palace 폴더에 저장해요. 처음 한 번 화면 녹화 권한을 물어봐요.",
                                     "저장 폴더를 바꾸면 다음 스크린샷부터 그 폴더에 저장해요. 찍으면 알림이 뜨고, 누르면 Finder에서 그 파일을 보여 줘요."]) {
                    Toggle("단축키 쓰기", isOn: $hotkeys)
                        .onChange(of: hotkeys) { _, _ in HotKeys.shared.apply() }
                    LabeledContent("게임 스크린샷") { Text(verbatim: "⌘⇧9").foregroundStyle(.secondary) }
                    LabeledContent("스크린샷 폴더 열기") { Text(verbatim: "⌘⇧0").foregroundStyle(.secondary) }
                    LabeledContent("게임 강제 종료") { Text(verbatim: "⌃⌥⌘G").foregroundStyle(.secondary) }
                    LabeledContent("녹화 모드에서 커서 보이기·숨기기") { Text(verbatim: "⌃⌥⌘H").foregroundStyle(.secondary) }
                    LabeledContent("저장 폴더") {
                        HStack {
                            Text(verbatim: (Screenshot.folder.path as NSString).abbreviatingWithTildeInPath)
                                .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                .id(screenshotFolder)   // 폴더를 바꾸면 다시 그려요
                            Button("바꾸기…") { Screenshot.chooseFolder(); screenshotFolder = UserDefaults.standard.string(forKey: Screenshot.folderKey) ?? "" }
                            if !screenshotFolder.isEmpty { Button("기본으로") { Screenshot.resetFolder(); screenshotFolder = "" } }
                        }
                    }
                    Button("스크린샷 폴더 열기") { Screenshot.openFolder() }
                }
                FoldRows("설정 공유", notes: ["맥에서 잘 되는 그래픽 설정(엔진, DirectX, MetalFX, Metal 4, 게임 그래픽 품질과 프레임 제한)을 코드 한 줄로 나눠요. 칩, 메모리, macOS 버전이 함께 들어가고 계정, 경로, 환경 변수는 들어가지 않아요.",
                                     "불러오기 전에 무엇이 바뀌는지 보여 줘요. 계정 정지 위험이 있는 실험 설정과 Wine 종류는 코드로 바뀌지 않아요."]) {
                    HStack {
                        Button("내 설정 코드 복사") { r.exportProfile() }.disabled(r.busy)
                        Button("코드 불러오기…") { showProfile = true }.disabled(r.busy || r.gameRunning)
                            .sheet(isPresented: $showProfile) { ProfileSheet(r: r) }
                    }
                }
                Button("오픈 소스 라이선스…") { showLicenses = true }
                    .sheet(isPresented: $showLicenses) { LicensesSheet(wine: (r.status["home"] ?? "") + "/wine/share/licenses") }
            }
        }
        .formStyle(.grouped)
        .onAppear { r.checkRollback() }
    }

    // 그래픽
    func presetButton(_ title: LocalizedStringKey, _ p: String) -> some View {
        Button { r.applyPreset(p) } label: { Text(title).frame(maxWidth: .infinity) }
            .controlSize(.large)
            .disabled(r.busy || r.gameRunning || r.game.isEmpty)
            .help(r.gameRunning ? "게임을 끈 뒤에 바꿀 수 있어요" : "")
    }
    var isD3DMetal: Bool { (r.settings["engine"] ?? "d3dmetal") == "d3dmetal" }
    /// D3DMetal 판 고르기: 다른 판을 고르면 사용권을 보여 준 뒤 받아서 바꿔 끼워요
    var d3dmetalVersion: Binding<String> {
        Binding(get: { String(r.d3dmetalMajor) },
                set: { v in if v != String(r.d3dmetalMajor) { d3dVer = v; showD3DMetalLicense = true } })
    }
    var smallMemory: Bool { ProcessInfo.processInfo.physicalMemory <= 16 << 30 }
    /// 접힌 줄에 보이는 지금 엔진: "D3DMetal 4.0 · 자동"
    var engineSummary: String {
        let dx = r.settings["dx"] ?? "auto"
        return (isD3DMetal ? "D3DMetal" + (r.gptkOK ? " " + (r.status["d3dmetal"] ?? "") : "") : "DXMT")
            + " · " + (dx == "auto" ? String(localized: "자동") : "DX" + dx)
    }
    /// 받거나 바꿔야 할 것이 있으면 펼친 채로 시작해요 (첫 화면의 ‘그래픽 설정 열기’도 이 때문에 와요)
    var engineNeedsLook: Bool { !r.gptkOK || r.d3dmetalOld || !isD3DMetal || r.settings["dx"] == "11" }
    /// Macs without a notch don't see the switch, unless it is on: then it can be turned off.
    var showsNotch: Bool { r.settings["notch_fit"] == "1" || NSScreen.screens.contains { $0.safeAreaInsets.top > 0 } }
    var graphicsTab: some View {
        Form {
            Section {
                HStack(spacing: 8) {
                    presetButton("조용히", "quiet")
                    presetButton("균형", "balanced")
                    presetButton("성능", "performance")
                }
                Toggle("배터리일 때는 ‘조용히’로 켜기", isOn: r.toggle("power_preset"))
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
            } header: {
                Text("게임 그래픽")
            } footer: {
                FoldNote(lines: ["조용히: 60 FPS, 낮은 품질 (팬 소리가 작아요) · 균형: 60 FPS, 중간 품질 · 성능: 120 FPS, 높은 품질",
                                 "게임 메뉴에서 바꾸는 것과 같은 설정 파일(GameUserSettings.ini)의 프레임 제한과 품질 단계만 바꾸고, 해상도·안티에일리어싱·프레임 생성은 그대로 둬요. 게임 프로그램 파일은 건드리지 않아요. 게임이 꺼져 있을 때만 바꾸고, 바꾸기 전 설정은 백업해 둬요. 배터리로 켰다가 전원을 연결하고 다시 켜면 원래 설정으로 돌아가요.",
                                 "배터리일 때 ‘조용히’를 켜 두면 전원 어댑터를 뽑는 순간 바로 바꾸고, 다시 꽂으면 되돌려요. 게임 중이면 게임 설정을 건드릴 수 없어서 다음 게임시작 때 바꿔요."])
            }
            Section {
                Toggle("Retina 해상도 (선명하지만 더 무거워요)", isOn: r.toggle("retina"))
                Toggle("Metal HUD (FPS와 GPU 시간 표시)", isOn: r.toggle("metal_hud"))
                if showsNotch { Toggle("노치 아래에 게임 표시", isOn: r.toggle("notch_fit")) }
                if (r.settings["engine"] ?? "d3dmetal") == "dxmt" || r.arm64Wine {   // arm64 Wine은 늘 DXMT예요
                    LabeledContent("DX11 프레임 제한") {
                        Picker("DX11 프레임 제한", selection: r.binding("dxmt_fps", quiet: true)) {
                            Text("끔").tag("off"); Text("화면에 맞춤").tag("auto")
                            ForEach(["30", "40", "60", "90", "120"], id: \.self) { Text(verbatim: "\($0) FPS").tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                    // 맥이 알려 주는 주사율이 틀려 FPS가 60 아래(144Hz에서 48 등)에 묶일 때 직접 고르는 주사율 (YAAGL과 같은 설정)
                    LabeledContent("모니터 주사율") {
                        Picker("모니터 주사율", selection: r.binding("refresh_hz", quiet: true)) {
                            Text("자동 (\(String(NSScreen.main?.maximumFramesPerSecond ?? 60))Hz)").tag("0")
                            ForEach(["60", "75", "90", "100", "120", "144", "165", "240"], id: \.self) { Text(verbatim: "\($0)Hz").tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                }
            } header: {
                Text("화면")
            } footer: {
                FoldNote(lines: ["macOS 화면 배율이 1배면(4K 모니터를 3840x2160으로 쓸 때 등) 게임이 8K로 커지지 않게 저절로 꺼져요.",
                                 "DX11 프레임 제한은 DXMT(DX11)로 켤 때만 쓰여요. 화면에 맞춤은 120Hz 화면이면 60, 144Hz면 72처럼 주사율을 고르게 나눠요. 게임 안 프레임 제한과 따로 걸려요. 다음 게임시작부터 적용돼요.",
                                 "FPS가 60 아래로 묶이면 (예: 144Hz 모니터에서 48 FPS) 모니터 주사율을 직접 골라 보세요. 고르면 그 주사율로 화면에 맞춤 제한을 걸어요.",
                                 "노치 아래에 게임 표시: 게임하는 동안만 화면을 노치 아래 높이로 바꿔서 노치가 게임을 가리지 않아요. 노치 양옆은 검게 비고 게임 화면 높이가 조금 줄어요. 게임이 끝나면 원래대로 돌아와요. 공식 실행기를 새로 켜야 해서 게임시작이 조금 더 걸려요. 다음 게임시작부터 적용돼요."])
            }
            Section {
                FoldRows("그래픽 엔진", summary: engineSummary, startOpen: engineNeedsLook, notes: [
                        isD3DMetal ? "D3DMetal은 DX11, DX12 둘 다 돼요." : "DXMT는 DX11만 돼요. DirectX를 DX11로 맞춰 주세요.",
                        "켜면 게임의 안티에일리어싱 목록에 DLSS가 생기고, DLSS가 Apple의 MetalFX 업스케일러로 돌아가요. ACE가 이를 어떻게 보는지는 아직 몰라요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요.",
                        "바꾸면 그 판을 받아서 바로 바꿔 끼워요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요. 4.0 베타에서 화면이 굳거나 게임이 안 켜지면 3.0으로 바꿔 보세요. 파란 줄이 깜빡이면 macOS부터 업데이트하고, 그래도 보이면 3.0으로 바꿔 보세요.",
                        "1. ‘Apple에서 받기’로 ‘Evaluation environment for Windows games’ 디스크 이미지를 받아요. 2. ‘가져오기…’를 누르고 받은 파일을 골라요 (디스크 이미지를 열어 두었으면 바로 가져와요)."]) {
                    LabeledContent("엔진") {
                        Picker("엔진", selection: r.binding("engine")) {
                            Text(verbatim: "D3DMetal").tag("d3dmetal"); Text(verbatim: "DXMT").tag("dxmt")
                        }.pickerStyle(.segmented).labelsHidden().fixedSize().disabled(r.busy || !r.wineReady)
                    }
                    LabeledContent("DirectX") {
                        Picker("DirectX", selection: r.binding("dx")) {
                            Text("자동").tag("auto"); Text(verbatim: "DX11").tag("11"); Text(verbatim: "DX12").tag("12")
                        }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                    if !isD3DMetal {
                        Text("DXMT는 DX11만 돼요. DirectX를 DX11로 맞춰 주세요.").font(.caption).foregroundStyle(.secondary)
                    } else if r.settings["dx"] == "11" {
                        Text("DX11은 게임 안 로그인 창이 까맣게 나올 수 있어요.").font(.caption).foregroundStyle(Ink.waiting)
                    }
                    if isD3DMetal || r.arm64Wine { Toggle("MetalFX 업스케일러 (DLSS)", isOn: r.toggle("metalfx")) }   // arm64 Wine은 DXMT로 MetalFX를 써요
                    // D3DMetal: 판과 바꾸기 메뉴 한 줄. 아직 없으면 받기 단추를 바로 보여요
                    LabeledContent("D3DMetal") {
                        HStack {
                            Text(verbatim: r.gptkOK ? String(localized: "버전 \(r.status["d3dmetal"] ?? "")") : String(localized: "없음"))
                                .foregroundStyle(.secondary)
                            if r.d3dmetalDL && (!r.gptkOK || r.d3dmetalOld) {
                                Button("D3DMetal 받기…") { guard let v = r.d3dmetalDLVersions.first else { return }; d3dVer = v; showD3DMetalLicense = true }.disabled(r.busy)
                            }
                            Menu("바꾸기…") {
                                if r.d3dmetalDLVersions.count > 1 && r.gptkOK {
                                    Picker("D3DMetal 판", selection: d3dmetalVersion) {
                                        ForEach(r.d3dmetalDLVersions, id: \.self) { v in
                                            Text(v == "4" ? String(localized: "4.0 베타 (기본)") : String(localized: "3.0")).tag(v)
                                        }
                                        if !r.d3dmetalDLVersions.contains(String(r.d3dmetalMajor)) {
                                            Text(verbatim: r.status["d3dmetal"] ?? "").tag(String(r.d3dmetalMajor))
                                        }
                                    }
                                    .pickerStyle(.inline)
                                    Divider()
                                }
                                Button("Apple에서 받기") { NSWorkspace.shared.open(Runner.gptkPage) }
                                Button(r.gptkOK ? "다시 가져오기…" : "가져오기…") { r.importGPTK() }
                            }
                            .fixedSize().disabled(r.busy)
                        }
                    }
                    if r.d3dmetalOld {
                        Text("macOS 27부터는 4.0 베타(가장 새 베타)를 받아요. 이 런처는 D3DMetal 4를 기본으로 맞춰요. macOS가 그보다 낮으면 3.0을 받아요.")
                            .font(.caption).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
                    }
                }
                FoldRows("세부 설정", notes: detailNotes) {
                    Toggle("화면이 바뀌면 게임 해상도 맞추기", isOn: r.toggle("display_auto"))
                    LabeledContent("게임이 안 보일 때 FPS") {
                        Picker("게임이 안 보일 때 FPS", selection: r.binding("bg_fps", quiet: true)) {
                            Text("끔").tag("0")
                            ForEach(["15", "20", "30", "45", "60"], id: \.self) { Text(verbatim: "\($0) FPS").tag($0) }
                            Text("Wine 기본값").tag("auto")
                        }.labelsHidden().fixedSize()
                    }
                    if smallMemory {   // 16GB 이하 맥에서만 걸려요
                        Toggle("16GB 맥 그래픽 메모리 줄이기", isOn: r.toggle("vram_cap")).disabled(!isD3DMetal)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { r.loadBackups() }
        .disabled(r.busy)
    }

    // 게임
    var gameTab: some View {
        Form {
            Section("설치된 게임") {
                LabeledContent("게임") { pathText(r.game) }
                LabeledContent("공식 실행기") { pathText(r.launcher) }
                Button("게임 폴더 열기") { r.run(["open-game"], quiet: true) }
                FoldRows("게임 찾기", startOpen: r.game.isEmpty || r.launcher.isEmpty, notes: ["런처가 게임이나 공식 실행기를 못 찾을 때 직접 고르거나 다시 찾아요."]) {
                    HStack {
                        Button("다시 찾기") { r.run(["find-exes"]) }
                        Menu("실행 파일 직접 고르기") {
                            Button("게임 실행 파일…") { r.pickExe("game") }
                            Button("공식 실행기…") { r.pickExe("launcher") }
                        }.fixedSize()
                    }
                    HStack {
                        Button("게임 폴더 가져오기…") { r.linkGame() }
                        Button("받아 둔 게임 찾기…") { showFindGame = true }.sheet(isPresented: $showFindGame) { FindGameSheet(r: r) }
                    }
                    Button("설치 파일로 설치…") { close(); r.install(nil) }
                }
                if !r.installer.isEmpty {
                    Text(verbatim: String(localized: "받아 둔 실버 팰리스 설치 파일(.exe)") + ": " + short(r.installer))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(r.busy || !r.wineReady)
            Section {
                Toggle("게임 안 글자 입력 보정 (한글·일본어·중국어)", isOn: r.toggle("game_hangul"))
                Toggle("왼쪽 Command 키를 Ctrl로 쓰기", isOn: r.toggle("left_cmd_ctrl"))
            } header: {
                Text("입력")
            } footer: {
                FoldNote(lines: ["게임에서 한글 같은 조합형 글자가 자모로 풀려 나오면 켜 두세요. 맥 입력기가 글자를 다 만든 뒤에 게임에 넘겨요."])
            }
            Section {
                LabeledContent("버튼 그림") {
                    Picker("버튼 그림", selection: r.binding("pad_icons", quiet: true)) {
                        Text("게임 기본").tag("game"); Text(verbatim: "PlayStation").tag("ps"); Text(verbatim: "Xbox").tag("xbox")
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                Toggle("컨트롤러 호환 (SDL로 읽기)", isOn: r.toggle("pad_sdl"))
            } header: {
                Text("컨트롤러")
            } footer: {
                FoldNote(lines: ["컨트롤러 호환은 패드를 SDL로만 읽어요. 패드가 안 잡히거나 버튼이 엉뚱하게 눌릴 때 켜 보세요. 다음 게임시작부터 적용돼요.",
                                 "게임은 듀얼센스도 Xbox 컨트롤러로 알아봐서 Y A X 버튼을 보여 줘요. PlayStation을 고르면 게임에 든 PS5 버튼 그림(✕ ○ □ △)을 쓰게 해요. 게임이 꺼져 있을 때 바뀌어요."])
            }
            Section {
                RecordingRows(r: r)
                FoldRows("게임 다운로드", summary: downloadSummary, notes: ["게임 받기와 패치는 공식 실행기가 해요. 속도 제한은 받는 동안 실행기를 아주 짧게 쉬게 하는 방식이라 정확히 그 속도는 아니고 평균이 그 근처예요.",
                                     "정해진 시간에만 받기를 켜면 그 밖의 시간에 시작된 받기는 멈춰 두었다가 시간이 되면 이어서 받아요. 런처나 맥이 꺼져 있으면 이어 받지 못해요. 바로 받고 싶으면 메인 화면에서 ‘지금 받기’를 눌러요."]) {
                    LabeledContent("속도 제한") {
                        Picker("속도 제한", selection: r.binding("dl_limit", quiet: true)) {
                            Text("제한 없음").tag("0")
                            ForEach(["1", "2", "5", "10", "20", "50"], id: \.self) { v in Text(verbatim: "\(v) MB/s").tag(v) }
                        }.labelsHidden().fixedSize()
                    }
                    Toggle("정해진 시간에만 받기", isOn: Binding(get: { !(r.settings["dl_hours"] ?? "").isEmpty },
                                                        set: { r.binding("dl_hours", quiet: true).wrappedValue = $0 ? "1-7" : "" }))
                    if !(r.settings["dl_hours"] ?? "").isEmpty {
                        LabeledContent("시간") {
                            HStack(spacing: 6) {
                                Picker("시작", selection: dlHour(0)) { ForEach(0..<24, id: \.self) { h in Text(verbatim: String(format: "%02d:00", h)).tag(h) } }
                                    .labelsHidden().frame(width: 90)
                                Text(verbatim: "–")
                                Picker("끝", selection: dlHour(1)) { ForEach(0..<24, id: \.self) { h in Text(verbatim: String(format: "%02d:00", h)).tag(h) } }
                                    .labelsHidden().frame(width: 90)
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    var downloadSummary: String {
        let v = r.settings["dl_limit"] ?? "0", h = r.settings["dl_hours"] ?? ""
        return (v == "0" || v.isEmpty ? String(localized: "제한 없음") : v + " MB/s") + (h.isEmpty ? "" : String(format: " · %02d:00–%02d:00", dlHour(0).wrappedValue, dlHour(1).wrappedValue))
    }
    /// 받는 시간 고르기 (설정 dl_hours "시작-끝"): 0 시작, 1 끝. 같은 시각이 되면 끝을 한 시간 뒤로 밀어요
    func dlHour(_ i: Int) -> Binding<Int> {
        Binding(get: {
            let f = (r.settings["dl_hours"] ?? "1-7").split(separator: "-").compactMap { Int($0) }
            return f.count == 2 ? f[i] : (i == 0 ? 1 : 7)
        }, set: { h in
            var f = (r.settings["dl_hours"] ?? "1-7").split(separator: "-").compactMap { Int($0) }
            if f.count != 2 { f = [1, 7] }
            f[i] = h
            if f[0] == f[1] { f[1] = (f[0] + 1) % 24 }
            r.binding("dl_hours", quiet: true).wrappedValue = "\(f[0])-\(f[1])"
        })
    }

    /// 환경 변수 칸의 추천 값 (누르면 칸에 더해요, 같은 이름이 있으면 바꿔요)
    static let envSuggestions: [(title: LocalizedStringKey, value: String)] = [
        ("Metal 성능 표시 (HUD)", "MTL_HUD_ENABLED=1"),
        ("DX11(DXMT) 60fps 제한", "DXMT_CONFIG=d3d11.preferredMaxFrameRate=60"),
        ("DX11(DXMT) 30fps 제한", "DXMT_CONFIG=d3d11.preferredMaxFrameRate=30"),
    ]
    // 저장 공간: 데이터 폴더, 정리, 자동 삭제, 셰이더 캐시
    var storageTab: some View {
        Form {
            StorageSections(r: r, part: .storage)
            Section {
                CleanupRows(r: r)
                FoldRows("셰이더 캐시", summary: r.shaderBytes > 0 ? Fmt.bytes(r.shaderBytes) : "", notes: ["그래픽 엔진이 게임 셰이더를 번역해 둔 캐시예요. 처음 몇 판의 끊김은 이 캐시를 만드는 중이라서 생겨요. 런처나 Wine을 다시 깔아도 지워지지 않지만, macOS나 D3DMetal이 바뀌면 엔진이 버리고 새로 만들 수 있어요.",
                                     "백업은 런처 안에 최근 2개까지 둬요. 다른 맥의 캐시는 GPU 세대나 D3DMetal 판이 다르면 쓰이지 않고 새로 만들어져요. 이 런처가 내보낸 파일만 가져올 수 있어요.",
                                     "게임 패치, Wine, D3DMetal, macOS가 바뀐 뒤 첫 판은 셰이더를 다시 만드느라 끊기거나 멈추기 쉬워요. 미리 데우기는 게임을 타이틀까지만 켰다가 2분쯤 뒤 스스로 닫아서 캐시를 채워 둬요. 로그인은 하지 않고, 플레이 시간에도 넣지 않아요.",
                                     "알아서는 런처 창이 열려 있고 전원이 꽂혀 있을 때만 해요. 그동안 게임 창이 잠깐 떠요."]) {
                    LabeledContent("지금 캐시") {
                        Text(verbatim: r.shaderBytes > 0 ? Fmt.bytes(r.shaderBytes) : String(localized: "없음")).foregroundStyle(.secondary)
                    }
                    HStack {
                        Menu("백업과 옮기기") {
                            Button("백업") { r.shaderCache(["backup"], done: String(localized: "셰이더 캐시를 백업했어요.")) }
                                .disabled(r.shaderBackupBytes == 0)
                            Button("백업으로 되돌리기") { r.shaderCache(["restore"], done: String(localized: "셰이더 캐시를 백업으로 되돌렸어요.")) }
                                .disabled(r.shaderBackup == nil)
                            Divider()
                            Button("내보내기…") { r.exportShaders() }.disabled(r.shaderBackupBytes == 0)
                            Button("가져오기…") { r.importShaders() }
                        }.fixedSize()
                        Button("지우기…") { askClearShaders = true }.disabled(r.shaderBytes == 0)
                            .confirmationDialog("셰이더 캐시를 지울까요?", isPresented: $askClearShaders) {
                                Button("지우기", role: .destructive) { r.shaderCache(["clear"], done: String(localized: "셰이더 캐시를 지웠어요.")) }
                                Button("취소", role: .cancel) {}
                            } message: {
                                Text("지금 캐시를 모두 지워요. 백업은 그대로 둬요. 다음 몇 판은 캐시를 다시 만드느라 끊길 수 있어요.")
                            }
                    }
                    .disabled(r.busy || r.gameRunning)
                    LabeledContent("업데이트 뒤 미리 데우기") {
                        Picker("업데이트 뒤 미리 데우기", selection: r.binding("shader_warm", quiet: true)) {
                            Text("물어보기").tag("ask"); Text("알아서").tag("auto"); Text("끄기").tag("off")
                        }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                    Button("지금 미리 데우기") { r.startShaderWarm() }.disabled(!r.canPlay || r.wineBusy)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { r.loadStorage(); r.loadShaderInfo() }
    }

    // 문제 해결: 점검과 고치기, 안전 모드, 되돌리기, 게임 파일 검사
    var fixTab: some View {
        Form {
            DiagnosisSection(r: r)
            Section {
                Toggle("저사양 호환", isOn: Binding(get: { r.status["low_spec"] == "1" }, set: { r.setLowSpec($0) }))
                    .disabled(r.busy || r.gameRunning)
                Toggle("멈춘 게임 자동 종료", isOn: r.toggle("auto_quit"))
                Toggle("진단 기록 (게임이 느려져요)", isOn: r.toggle("wine_log"))
                HStack {
                    Button("안전 모드로 게임시작") { close(); r.playSafe() }.disabled(!r.canPlay)
                    Button("판별 비교…") { close(); r.showCompare = true }
                    Button("문제 보고…") { r.makeReport() }
                }
            } header: {
                Text("게임이 튕기거나 멈출 때")
            } footer: {
                FoldNote(lines: ["안전 모드는 게임이 계속 튕길 때 한 판만 켜 보는 방법이에요. 설정은 그대로 두고 그 판에서만 Metal 4, 레이 트레이싱, MetalFX, FSR 프레임 생성, 직접 넣은 환경 변수, Metal HUD를 빼요. 그 판은 FPS가 기록되지 않아요. 안전 모드에서 괜찮으면 끈 채로 계속 쓸지 물어봐요.",
                                 "저사양 호환은 컷신에서 멈추거나 그래픽이 깨질 때 먼저 해 볼 설정을 한 번에 켜요: Metal 4, MetalFX, 레이 트레이싱, FSR 프레임 생성 끄기, 그래픽 메모리 줄이기, 게임 그래픽 ‘조용히’, 준비돼 있으면 저사양 Wine. 끄면 켜기 전 설정으로 돌아가요.",
                                 "진단 기록을 켜면 다음 게임시작부터 Wine과 그래픽 엔진이 하는 일을 로그에 적어요. 게임이 켜지지 않을 때만 켜고, 문제 보고를 보낸 뒤에는 꺼 주세요.",
                                 "게임 창이 맨 앞에 있는데 30초 넘게 아무 반응이 없으면 멈춘 것으로 봐요. 자동 종료를 켜면 1분 더 기다린 뒤에 꺼요. 문제 보고는 개인 정보를 가린 영어 보고서로 GitHub 이슈를 열어요. 자동으로 고치기는 먼저 점검하고, 빠진 것은 설치하고, 꺼지지 않은 프로그램을 끄고, 설정과 그래픽 파일을 다시 맞춰요 (게임 파일은 건드리지 않아요)."])
            }
            Section {
                SnapshotRows(r: r)
                if r.rollbackVersion != nil || r.runtimeRollbackName != nil || r.status["runtime_held"] == "1" {
                    FoldRows("이전 버전으로 되돌리기", startOpen: r.status["runtime_held"] == "1", notes: ["Wine도 바꾸기 전 판을 하나 남겨 둬서 업데이트 뒤에 문제가 생기면 되돌릴 수 있어요 (Wine 하나만큼 자리를 더 써요. 정리에서 지울 수 있어요)."]) {
                        if let pv = r.rollbackVersion {
                            Button("v\(pv)로 되돌리기…") { askRollback = true }
                                .disabled(r.updateBlocked)
                                .confirmationDialog("v\(pv)로 되돌릴까요?", isPresented: $askRollback) {
                                    Button("되돌리기") { r.rollback() }
                                    Button("취소", role: .cancel) {}
                                } message: {
                                    Text("런처를 끄고 업데이트하기 전 버전으로 바꾼 뒤 다시 열어요. 새 버전은 나중에 다시 받을 수 있어요.")
                                }
                        }
                        if let n = r.runtimeRollbackName {
                            Button("Wine을 \(n)(으)로 되돌리기…") { askWineRollback = true }
                                .disabled(r.updateBlocked)
                                .confirmationDialog("Wine을 \(n)(으)로 되돌릴까요?", isPresented: $askWineRollback) {
                                    Button("되돌리기") { r.rollbackRuntime() }
                                    Button("취소", role: .cancel) {}
                                } message: {
                                    Text("게임과 공식 실행기를 끄고 바꾸기 전 Wine과 그 자리에서 맞바꿔요. 몇 초면 돼요. 한 번 더 누르면 새 판으로 돌아가요.")
                                }
                        }
                        if r.status["runtime_held"] == "1" {
                            Text("Wine을 되돌려 둔 상태예요. 이 런처 판의 새 Wine으로 알아서 바꾸지 않아요.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                FoldRows("게임 파일", notes: ["검사는 읽기만 해요: 게임 실행 파일, 게임 데이터 폴더, 크기가 0인 파일, 받다 만 조각, 남은 자리를 봐요.",
                                     "복구는 공식 실행기가 해요: 실행기 창을 열면 메뉴의 ‘복구’로 파일을 모두 검사하고 깨진 파일만 다시 받아요. 런처는 게임 파일을 직접 지우거나 받지 않아요 (안티치트·약관 때문이에요)."]) {
                    HStack {
                        Button("게임 파일 검사") { r.gameCheck() }
                        Button("공식 실행기에서 복구") { r.openOfficialRepair() }
                    }
                    .disabled(r.busy || r.gameRunning || r.game.isEmpty || r.downloading)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { r.checkRollback(); r.loadSnapshots() }
    }

    // 고급: 평소에는 바꿀 일이 없는 것 (Wine, 공식 실행기, 환경 변수, 제거)
    var advancedTab: some View {
        Form {
            Section {
                Text("평소에는 바꿀 필요 없어요. 게임이 켜지지 않거나 문제가 있을 때만 쓰세요.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                FoldRows(verbatim: "Wine", summary: r.runtimeOK ? CompareRow.build(of: r.status["runtime"] ?? "") : String(localized: "없음"), startOpen: r.runtimeUpdate || !r.wineReady, notes: ["Wine은 실버 팰리스용으로 빌드한 실버 와인 하나만 써요 (CrossOver 26.3 소스 + DXMT, ACE 패치 포함). 새 판이 나오면 게임과 공식 실행기가 꺼져 있을 때 런처가 그 자리에서 바꿔요.",
                                     "저사양은 게임에 덜 쓰는 부분을 덜어 낸 가벼운 판이라 사양이 낮은 맥에서 더 가볍게 돌아요. 바꾸면 게임과 공식 실행기를 끈 뒤에 Wine을 그 자리에서 바꿔 끼우고, 문제가 있으면 언제든 기본으로 돌아갈 수 있어요."]) {
                    LabeledContent("사용 중") {
                        Text(verbatim: r.runtimeOK ? (r.status["runtime"] ?? "") : String(localized: "없음"))
                            .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                    if r.runtimeUpdate {
                        HStack {
                            Text("새 실버 와인이 있어요: \(r.runtimeLatest)").foregroundStyle(Ink.waiting)
                                .lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button("지금 바꾸기") { r.updateRuntimeNow() }.disabled(r.updateBlocked)
                        }
                    } else if r.runtimeCustom {
                        Text("직접 깐 Wine이에요. 런처가 알아서 바꾸지 않아요.").font(.caption).foregroundStyle(.secondary)
                    }
                    LabeledContent("종류") {
                        if r.arm64Wine {
                            Text("arm64 시험판").foregroundStyle(.secondary)   // 실험에서 켜고 꺼요
                        } else {
                            Picker("종류", selection: Binding(get: { r.status["runtime_flavor"] ?? "standard" },
                                                             set: { r.setRuntimeFlavor($0) })) {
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
                    HStack {
                        if r.runtimeOK && !r.runtimeUpdate {
                            Button("실버 와인 다시 깔기") { r.updateRuntimeNow() }.disabled(r.updateBlocked)
                        }
                        if !r.wineReady { Button("Wine 준비하기") { r.run(["setup"]) }.disabled(r.busy) }
                        Menu("도구") {
                            Button("모든 Wine 끄기") { r.stopWine() }
                            Button("로그 폴더") { r.run(["logs"], quiet: true) }
                        }
                        .fixedSize()
                    }
                }
                FoldRows("게임시작과 공식 실행기", notes: ["미리 켜 두면 게임시작이 빨라져요. 공식 실행기는 창 없이 켜져 업데이트를 확인한 뒤 멈춰 있어서 CPU를 쓰지 않고, 런처를 닫으면 같이 꺼져요.",
                                     "공식 실행기를 끄지 않으면 게임하는 동안 CPU 코어 하나를 계속 써요.",
                                     "패치 자동 확인: 런처 창을 닫고 메뉴 막대에만 있을 때 6시간마다, 전원이 연결되어 있으면 공식 실행기를 창 없이 잠깐 켜서 패치가 있으면 받아요.",
                                     "다시 시도: 공식 실행기나 게임이 뜨지 않으면 5초, 10초, 20초 뒤에 세 번까지 게임시작을 다시 눌러요. 서버 접속 대기는 게임 안에서 해요.",
                                     "게임 모드는 CPU와 GPU를 게임에 먼저 주고 컨트롤러와 에어팟의 지연을 줄여요. Wine 게임은 macOS가 알아보지 못할 때가 많아서 게임하는 동안만 강제로 켜고, 끝나면 원래대로 돌려놔요."]) {
                    Toggle("런처를 열면 공식 실행기 미리 켜 두기", isOn: r.toggle("launcher_warm"))
                    Toggle("게임 창이 뜨면 공식 실행기 끄기", isOn: r.toggle("launcher_close"))
                    Toggle("게임 패치 자동 확인", isOn: $autoPatchCheck)
                    Toggle("게임시작이 안 되면 다시 시도", isOn: $autoPlayRetry)
                        .onChange(of: autoPlayRetry) { _, on in if !on { r.cancelPlayRetry() } }
                    if r.settings["game_mode_tool"] == "1" {   // Xcode의 gamepolicyctl이 있어야 해요
                        Toggle("게임하는 동안 macOS 게임 모드 켜기", isOn: r.toggle("game_mode_force"))
                    }
                }
                FoldRows("환경 변수", summary: (r.settings["env_vars"] ?? "").isEmpty && (r.settings["proxy"] ?? "").isEmpty ? "" : onOff(true), notes: ["이름=값을 띄어 써서 넣고 Return을 누르세요. Wine, 공식 실행기, 게임이 모두 받고, 런처가 넣는 값과 이름이 같으면 이 값을 써요. 다음 게임시작부터 적용돼요.",
                                     "DYLD_, WINEPREFIX처럼 Wine이 켜지는 데 필요한 이름은 넣을 수 없어요. 게임이 안 켜지면 칸을 비우세요.",
                                     "프록시는 주소:포트(socks5://도 돼요)를 넣고 Return을 누르세요. 공식 실행기, 게임, 로그인 페이지에 넘기지만 그중 실제로 어느 쪽이 쓰는지는 아직 확인 중이에요. 로그인이 안 되는 지역에서 써 보세요. 비우면 꺼져요."]) {
                    TextField("환경 변수", text: $envVars, prompt: Text(verbatim: "D3DM_MTL4=1 MTL_HUD_ENABLED=1"))
                        .font(.system(size: 12, design: .monospaced))
                        .onSubmit { r.setEnvVars(envVars) { envVars = $0 } }
                    Menu("추천 값 넣기") {
                        ForEach(Self.envSuggestions, id: \.value) { e in
                            Button(e.title) {
                                let name = e.value.split(separator: "=").first.map(String.init) ?? ""
                                var parts = envVars.split(separator: " ").map(String.init).filter { !$0.hasPrefix(name + "=") }
                                parts.append(e.value)
                                envVars = parts.joined(separator: " ")
                                r.setEnvVars(envVars) { envVars = $0 }
                            }
                        }
                    }
                    .fixedSize()
                    TextField("프록시", text: $proxy, prompt: Text(verbatim: "127.0.0.1:7890"))
                        .font(.system(size: 12, design: .monospaced))
                        .onSubmit { r.setProxy(proxy) { proxy = $0 } }
                }
            }
            StorageSections(r: r, part: .uninstall)
        }
        .formStyle(.grouped)
    }

    // 실험: 계정 정지 위험이 있거나 아직 검증이 덜 된 것만 (다른 브랜치의 실험 스위치도 여기에 둬요)
    var experimentalTab: some View {
        Form {
            Section {
                Text("여기 있는 기능은 검증이 덜 됐거나 계정이 정지될 위험이 있어요. 무엇을 하는지 알 때만 켜 주세요.")
                    .font(.caption).foregroundStyle(Ink.waiting).fixedSize(horizontal: false, vertical: true)
            }
            Section {
                riskToggle("tpshell 호환 처리 (실버 와인)", "계정이 정지될 수 있어요.", isOn: r.toggle("tpshell")).disabled(!r.aceBuiltin)
                Text(r.aceBuiltin ? "이 Wine에는 ACE 패치가 처음부터 들어 있어서 따로 켜고 끄지 않아요." : "지금 Wine에는 ACE 패치가 없어요. 설정 > 고급에서 실버 와인을 다시 깔아 주세요.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: {
                Text("안티치트")
            } footer: {
                FoldNote(lines: ["켜면 텐센트 보호 셸이 찾는 ntdll 함수 두 개 대신 쓸 함수를 넘겨줘요. ACE가 이를 변조로 보면 계정이 정지될 수 있어요."])
            }
            Section {
                if r.d3dmetalMajor >= 4 {   // D3DMetal 3에는 Metal 4 방식이 없어요
                    riskToggle("Metal 4로 그리기", "게임이 멈출 수 있어요.", isOn: r.toggle("metal4")).disabled(!isD3DMetal)
                }
                riskToggle("레이 트레이싱", "계정이 정지될 수 있어요.", isOn: Binding(get: { r.settings["raytracing"] == "1" },
                                                  set: { on in if on { askRaytracing = true } else { r.toggle("raytracing").wrappedValue = false } }))
                    .disabled((r.settings["engine"] ?? "d3dmetal") != "d3dmetal")
                    .alert("레이 트레이싱을 켤까요?", isPresented: $askRaytracing) {
                        Button("켜기") { r.toggle("raytracing").wrappedValue = true }
                        Button("취소", role: .cancel) {}
                    } message: {
                        Text("게임은 레이 트레이싱 항목을 높은 NVIDIA 카드에서만 보여 줘요. 켜면 D3DMetal이 레이 트레이싱을 켜고 게임에 이 맥을 NVIDIA RTX 5090으로 알려요. 게임 보호 프로그램(ACE)이 이를 어떻게 보는지 몰라서 계정 제재 위험이 있을 수 있어요. 많이 무거워질 수도 있어요.")
                    }
                if r.d3dmetalMajor >= 4 {   // MetalFX 프레임 생성은 D3DMetal 4부터
                    riskToggle("FSR 프레임 생성을 MetalFX로 (실험)", "계정이 정지될 수 있어요.", isOn: r.toggle("fsr_metalfx"))
                        .disabled((r.settings["engine"] ?? "d3dmetal") != "d3dmetal" || r.settings["metalfx"] != "1")
                    if isD3DMetal && r.settings["metalfx"] != "1" {   // 스위치가 흐린 까닭
                        Text("MetalFX 업스케일러를 먼저 켜 주세요.").font(.caption).foregroundStyle(.secondary)
                    }
                    LabeledContent("프레임 생성 프레임 제한") {
                        Picker("프레임 생성 프레임 제한", selection: r.binding("fsr_fps", quiet: true)) {
                            Text("끔").tag("off")
                            ForEach(["30", "40", "60", "90", "120"], id: \.self) { Text(verbatim: "\($0) FPS").tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                    .disabled(r.settings["fsr_metalfx"] != "1")
                }
            } header: {
                Text("그래픽")
            } footer: {
                FoldNote(lines: experimentNotes)
            }
            Section {
                riskToggle("arm64 Wine (로제타 없이)", "계정이 정지될 수 있어요.", isOn: Binding(get: { r.arm64Wine },
                                                             set: { r.setRuntimeFlavor($0 ? "arm64" : "standard") }))
                    .disabled(r.maintenanceBlocked || (!r.arm64Wine && r.status["runtime_arm64"] != "1"))
                if let a = r.status["runtime_arm64"], a != "1" {
                    Text(a == "macos" ? "macOS 27 이상에서만 켤 수 있어요." : "arm64 Wine은 아직 준비 중이에요.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if r.arm64Wine {   // 기본 Wine은 로제타가 번역해서 고를 게 없어요
                    riskToggle("Apple 번역기 쓰기 (실험)", "계정이 정지될 수 있어요.", isOn: Binding(get: { r.settings["arm64_apple"] == "1" },
                                                                 set: { on in if on && !r.hasAppleTranslator { showTranslatorLicense = true } else { r.toggle("arm64_apple").wrappedValue = on } }))
                        .disabled(r.busy)
                        .sheet(isPresented: $showTranslatorLicense) { D3DMetalLicenseSheet(r: r, ver: "4", translator: true) }
                }
            } header: {
                Text(verbatim: "Wine")
            } footer: {
                FoldNote(lines: ["Wine과 그래픽을 로제타 없이 돌리는 시험판이에요. 게임 창이 뜨고 잠깐 도는 것까지만 확인했어요. D3DMetal 대신 다른 변환기로 그리고, 끄면 기본 Wine으로 돌아가요. MetalFX는 DirectX 11을 골랐을 때만 돼요. 안티치트가 어떻게 볼지 몰라서 계정이 정지될 수도 있어요. 처음 켜면 로그인을 다시 해야 할 수도 있어요."] + (r.arm64Wine ? ["게임을 번역하는 부분을 arm64 Wine에 든 FEX 대신 Apple이 만든 번역기로 바꿔요. 게임에서 더 빠른지는 아직 몰라요. 게임 없이 한 시험에서는 프로그램이 멈추거나 잘못 도는 문제가 남아 있었어요. 안티치트가 어떻게 볼지도 몰라서 계정이 정지될 수 있어요. 게임이 멈추면 꺼 주세요. 다음 게임시작부터 적용돼요."] : []))
            }
            Section {
                Toggle("계정 전환", isOn: Binding(get: { r.settings["accounts"] == "1" },
                                              set: { on in if on { askAccounts = true } else { r.toggle("accounts").wrappedValue = false } }))
                    .alert("계정 전환을 켤까요?", isPresented: $askAccounts) {
                        Button("켜기") { r.toggle("accounts").wrappedValue = true; r.loadAccounts() }
                        Button("취소", role: .cancel) {}
                    } message: {
                        Text("게임에 로그인된 상태(로그인 정보 파일과 레지스트리 값)를 이 맥에 떠 두고 바꿔 끼워요. 게임사가 여러 계정 사용이나 로그인 정보 복사를 문제 삼으면 계정이 정지될 수 있어요. 저장한 계정은 이 맥 밖으로 나가지 않아요.")
                    }
                if r.settings["accounts"] == "1" {
                    ForEach(r.accounts, id: \.id) { a in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: a.id == "previous" ? String(localized: "직전 상태") : a.name)
                                Text(verbatim: a.saved).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("이 계정으로") { r.useAccount(a.id) }
                            Button("삭제", role: .destructive) { r.deleteAccount(a.id) }
                        }
                    }
                    HStack {
                        TextField("계정 이름", text: $accountName, prompt: Text("예: 본계정"))
                        Button("지금 로그인된 계정 저장") { r.saveAccount(accountName); accountName = "" }
                            .disabled(accountName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            } header: {
                Text("계정")
            } footer: {
                FoldNote(lines: ["게임에서 로그인한 뒤 게임을 끄고 저장하세요. 바꿀 때는 게임과 공식 실행기를 끄고, 바꾸기 전 상태는 ‘직전 상태’로 남겨요. 같은 종류의 Wine에서 저장한 계정만 바꿀 수 있어요. 바꾼 뒤 게임이 로그인을 다시 하라고 하면 그 계정은 다시 로그인한 뒤 새로 저장해 주세요."])
                    .onAppear { r.loadAccounts() }
            }
            .disabled(r.busy || r.gameRunning)
        }
        .formStyle(.grouped)
    }
    var detailNotes: [LocalizedStringKey] {
        var a: [LocalizedStringKey] = ["화면 맞추기: 외장 모니터를 꽂거나 빼서 메뉴 막대가 있는 화면이 바뀌면, 게임시작 때 게임 해상도를 그 화면에 꽉 차게 바꿔요. 화면마다 마지막에 쓴 해상도를 기억해서 다시 돌아오면 그 값을 써요. 프레임 제한이 전 화면의 Hz와 같았으면 새 화면의 Hz로 바꿔요.", "게임 창이 가려지거나 최소화되거나 다른 데스크톱에 있으면 이만큼만 그려서 맥이 덜 뜨거워요. 게임을 보고 있을 때는 그대로예요. 다음 게임시작부터 적용돼요."]
        if smallMemory { a.append("메모리가 16GB 이하인 맥에서만 걸려요. D3DMetal이 게임에 알려 주는 그래픽 메모리를 맥 메모리의 절반으로 줄여서 (16GB 맥은 8GB) macOS와 Wine이 쓸 메모리를 남겨요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요.") }
        return a
    }
    var experimentNotes: [LocalizedStringKey] {
        var a: [LocalizedStringKey] = ["켜면 게임 그래픽 설정에 레이 트레이싱 항목이 생길 수 있어요. 이 맥을 NVIDIA RTX 5090으로 알리고, 제재 위험이 있을 수 있어요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요."]
        if r.d3dmetalMajor >= 4 { a = ["기본은 꺼져 있어요. 켜면 D3DMetal 4가 DX12를 Metal 4 방식으로 그리는데, 지금까지 확인된 GPU 멈춤은 모두 이때였어요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요."] + a + ["켜면 게임시작 때 게임의 FSR 프레임 생성을 켜고, 끼워 넣는 프레임을 Apple의 MetalFX가 만들어요. 끄면 원래대로 돌려요. MetalFX 업스케일러가 켜져 있어야 해요. 게임 파일은 그대로지만 게임 안에서 AMD의 서명된 파일 대신 런처의 파일이 쓰여서, 안티치트(ACE)가 이를 문제 삼으면 계정이 정지될 수 있어요. 게임 중에 바꾸면 다음 게임시작부터 적용돼요.", "프레임 생성을 켜면 게임 안 프레임 제한이 잠겨요. 위 스위치를 켰을 때 화면에 보이는 프레임을 여기서 묶을 수 있어요. 실제로 그리는 프레임은 그 절반이에요. 다음 게임시작부터 적용돼요."] }   // Metal 4와 MetalFX 프레임 생성은 D3DMetal 4부터
        return a
    }
    /// 실험 스위치: 위험은 이름 아래에 늘 보이고, 긴 설명은 ‘자세히’에 있어요
    func riskToggle(_ title: LocalizedStringKey, _ risk: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(risk).font(.caption).foregroundStyle(Ink.waiting)
            }
        }
    }
    func pathText(_ p: String) -> some View {
        Text(verbatim: p.isEmpty ? String(localized: "없음") : (p as NSString).lastPathComponent)
            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(p)
    }
}
