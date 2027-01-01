// The main window: the layout of the azur launcher, art on top and a bar below. The upper part is in MainHero.swift, the bar in MainBar.swift.
import SwiftUI

struct ContentView: View {
    @ObservedObject var r: Runner
    @StateObject var art = SiteArt()
    @State var showSettings = false
    @State var showLog = false
    @State var settingsTab = SettingsTab.general      // 설정 창을 열 때 처음 보여 줄 칸
    @State var serverOpened = Date() >= ServerOpen.date
    @AppStorage(ServerOpen.alertKey) var serverAlert = false
    @AppStorage("liveLog") var liveLog = true   // 받기·게임시작·준비 중에 메인 화면에 실시간 로그
    @AppStorage("countdownExact") var countdownExact = false   // 남은 시간을 시·분·초로 (글자를 눌러 바꿔요)
    @StateObject var official = OfficialArt()
    @StateObject var news = OfficialNews()
    @AppStorage("newsHidden") var newsHidden = false   // 오른쪽 공지 판을 닫아 뒀는지
    /// 배경으로 공식 사이트 영상을 틀지 (기본은 공식 실행기 그림)
    @AppStorage("backgroundVideo") var motionBackground = false
    @Environment(\.openWindow) private var openWindow
    @State var askBetaCode = false
    @State var betaCodeState = ""
    @State var showFindGame = false
    @State var startChecked = false   // 켤 때 한 번: 베타 코드, 앱 위치

    static let width: CGFloat = 960
    /// 창 전체(제목 막대 28pt + 내용)가 그림(960x540)보다 artTop만큼만 길게 맞춘 높이예요. 그림이 창 위아래 끝까지 닿아요.
    static let heroHeight: CGFloat = artTop + 540 - 28 - 150
    /// 그림을 창 맨 위에서 이만큼 내려 그려요: 그림 왼쪽 위의 로고가 창 버튼(빨강·노랑·초록) 아래로 비켜나요.
    /// 그 틈은 그림 윗부분을 거울처럼 비춰 채워서 띠가 보이지 않아요.
    static let artTop: CGFloat = 8
    static let barHeight: CGFloat = 124   // 아래 막대 (빈 줄 없이 낮게; 그만큼 그림 아래쪽 빈 부분이 잘려요)

    enum Primary { case loading, missing, busy, setup, install, download, downloading, resume, play, running }
    var primary: Primary {
        if !r.loaded { return .loading }
        if r.homeMissing { return .missing }
        if r.busy || r.fixing || r.updateHolds { return .busy }
        if !r.wineReady { return .setup }
        if !r.hasGame { return .install }
        if r.gameRunning { return .running }
        if r.dlResumable || r.dlScheduled { return .resume }
        if r.downloading { return .downloading }
        if r.game.isEmpty { return .download }
        return .play
    }

    var body: some View {
        VStack(spacing: 0) {
            hero
            bottomBar
        }
        // 첫 화면 단추의 파란 초점 테두리는 AppKit이 맨 위에 그려서 설정 창 위로 비쳐요. 첫 화면에서는 그리지 않고,
        // 설정 창이 떠 있는 동안에는 뒤 단추가 초점이나 클릭을 받지 않게 해요.
        .focusEffectDisabled()
        .disabled(showSettings)
        .frame(width: Self.width, height: Self.heroHeight + Self.barHeight)
        .background { heroArt.ignoresSafeArea() }   // 그림은 제목 막대 자리까지 창 전체에 깔고 아래 막대는 그 위에 얹어요
        .background(Color.black.ignoresSafeArea())
        .overlay { settingsOverlay }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .background(WindowAccessor { w in
            guard let w else { return }
            r.window = w
            if r.keepWindowClosed { r.keepWindowClosed = false; w.close() }
        })
        .onAppear {
            r.openMainWindow = { openWindow(id: "main") }; r.start()
            if !r.startHidden || r.userOpenedWindow { r.windowOpened() }   // 업데이트 뒤 창 없이 다시 열렸으면 창은 WindowAccessor가 닫아요
            // 화면 확인용 (SILVER_PREVIEW=update|settings): 업데이트 창이나 설정 패널을 바로 띄워요
            switch ProcessInfo.processInfo.environment["SILVER_PREVIEW"] {
            case "update": r.newVersion = r.newVersion ?? "9.9.9"; r.showUpdate = true
            case "settings": showSettings = true
            case "error":   // 오류 띠와 해결 단추 확인용
                r.lastErrorKey = "게임과 공식 실행기를 끈 뒤에 Wine을 바꿔 주세요."
                r.lastError = L10n.lookup(r.lastErrorKey!)
            default: break
            }
        }
        .onDisappear { r.windowClosed() }
        .task { await official.load() }
        .task {   // 공식 소식: 창을 여는 동안 30분마다 새로
            while !Task.isCancelled {
                await news.load()
                r.noteNews(news.items)   // 새 점검·업데이트 공지면 맥 알림
                try? await Task.sleep(for: .seconds(1800))
            }
        }
        .task { await ServerOpen.reschedule() }
        .task(id: motionBackground) { if motionBackground { await art.load() } }
        .alert("알림", isPresented: Binding(get: { r.notice != nil }, set: { if !$0 { r.notice = nil; r.noticeActions = [] } })) {
            if r.noticeActions.isEmpty {
                Button("확인") { r.notice = nil }
            } else {
                ForEach(r.noticeActions.indices, id: \.self) { i in
                    let a = r.noticeActions[i]
                    Button(a.title) { r.notice = nil; r.noticeActions = []; a.run() }
                }
                Button("닫기", role: .cancel) { r.notice = nil; r.noticeActions = [] }
            }
        } message: { Text(r.notice ?? "") }
        .onChange(of: r.settingsTabRequest) { _, t in
            guard let t else { return }
            r.settingsTabRequest = nil
            openSettings(tab: t)
        }
        .sheet(isPresented: $askBetaCode) { BetaCodeSheet(r: r, isPresented: $askBetaCode, state: betaCodeState) }
        // 데이터 폴더가 준비된 뒤(첫 상태 읽기가 끝난 뒤)에만 물어봐요: 베타 앱은 그때 정식 앱 폴더 복제를 마쳐요
        .onChange(of: r.loaded) { _, loaded in
            guard loaded, !startChecked else { return }
            startChecked = true
            r.offerFoundGame()
            if AppChannel.isBeta {
                BetaCode.check(r) { v in
                    if v == "missing" || v == "bad" { betaCodeState = v; askBetaCode = true }
                    else if AppChannel.translocated { r.showNotice(String(localized: "이 앱이 응용 프로그램 폴더 밖에서 열려 있어요. 앱을 끄고 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요. 이대로면 런처 업데이트가 안 돼요.")) }
                }
            } else if AppChannel.translocated {
                r.showNotice(String(localized: "이 앱이 응용 프로그램 폴더 밖에서 열려 있어요. 앱을 끄고 응용 프로그램 폴더로 옮긴 뒤 다시 열어 주세요. 이대로면 런처 업데이트가 안 돼요."))
            }
        }
        .sheet(isPresented: $showLog) { LogSheet(r: r) }
        .sheet(isPresented: $showFindGame) { FindGameSheet(r: r) }
        .sheet(isPresented: $r.showCompare) { CompareSheet(r: r) }
        .sheet(isPresented: $r.showUpdate) { UpdateSheet(r: r, art: official.background) }
        .sheet(item: $r.report) { d in ReportSheet(r: r, draft: d) }
        .alert("설치된 실행 파일을 찾지 못했어요", isPresented: $r.askExe) {
            Button("게임 실행 파일 고르기…") { r.pickExe("game") }
            Button("나중에", role: .cancel) {}
        } message: {
            Text("받은 .exe가 설치 프로그램이 아니라 게임 자체라면 그 파일을, 설치가 끝났다면 C 드라이브 안의 게임 .exe를 골라 주세요.")
        }
    }

    // MARK: 설정 패널 (오른쪽에서 밀려 나와요)
    @ViewBuilder var settingsOverlay: some View {
        // 공식 실행기의 게임 설정 창처럼 그림 위 가운데에 뜨는 창
        ZStack {
            if showSettings {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { closeSettings() }
                    .transition(.opacity)
                SettingsPanel(r: r, motionBackground: $motionBackground, close: closeSettings, tab: $settingsTab)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    func openSettings(tab: SettingsTab = .general) { settingsTab = tab; withAnimation(.easeOut(duration: 0.22)) { showSettings = true } }
    func closeSettings() { withAnimation(.easeIn(duration: 0.18)) { showSettings = false } }
}
