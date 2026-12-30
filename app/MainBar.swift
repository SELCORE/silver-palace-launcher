// The bar at the bottom of the main window: status card, title and links, the big button.
import SwiftUI

extension ContentView {
    // MARK: 아래 막대
    var bottomBar: some View {
        HStack(spacing: 20) {
            statusCard
            VStack(alignment: .leading, spacing: 3) {
                Text("실버 팰리스").font(.system(size: 28, weight: .bold)).silverTitle()
                Text(verbatim: subtitle)
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2).truncationMode(.middle).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                // 독일어·러시아어처럼 글자가 길면 한 줄에 다 안 들어가요: 남는 자리에서 줄을 바꿔서 막대가 창보다 넓어지지 않게 해요
                WrapRow(spacing: 12, lineSpacing: 2) { launcherLinks; otherLinks }
                    .buttonStyle(.link).font(.system(size: 12.5, weight: .medium)).tint(.white.opacity(0.92))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .shadow(color: .black.opacity(0.5), radius: 3, y: 1)   // 아래 그러데이션이 옅어져서 글자에 그림자를 받쳐요
            HStack(spacing: 8) {
                BigButton(title: primaryTitle, enabled: primaryEnabled, width: 208, fontSize: 21, action: primaryAction)
                Button { openSettings() } label: {
                    // 긴 말("Einstellungen" 등)은 한 줄 안에서 작아져요
                    Text("설정").font(.system(size: 16, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                        .frame(width: 84, height: 58)
                        .background(.white.opacity(showSettings ? 0.26 : 0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain).focusable(false)
                .foregroundStyle(.white.opacity(0.85))
                .keyboardShortcut(",", modifiers: .command)
                .help("설정 (⌘,)")
            }
        }
        .padding(.horizontal, 22)
        .frame(width: Self.width, height: Self.barHeight)
        // 막대에는 따로 바탕을 깔지 않아요: 배경 그림이 창 아래 끝까지 이어지고, heroArt의 어두운 그러데이션이 글자를 받쳐요
    }

    @ViewBuilder var launcherLinks: some View {
        if r.launcherRunning {
            Button(r.launcherShown ? "실행기 숨기기" : "실행기 보기") { r.launcherWindow(!r.launcherShown) }
                .help("확인이 필요할 때 공식 실행기 창을 잠깐 띄워요")
            Button("실행기 끄기") { r.launcherQuit() }
                .help(r.downloading ? "받는 중에 끄면 다음에 이어받아요" : "공식 실행기를 꺼요")
        } else {
            Button("게임 업데이트 확인") { r.gameUpdate() }
                .disabled(r.busy || r.launcher.isEmpty || r.gameRunning)
                .help("공식 실행기를 창 없이 띄워 패치가 있으면 받아요. 받을 게 없으면 5분 뒤에 저절로 꺼져요")
        }
    }
    @ViewBuilder var otherLinks: some View {
        Button("종료") { r.stopWine() }.disabled(r.busy || !r.running)
        // 무엇이 문제인지 몰라도 누르면 돼요: 점검하고 고칠 수 있는 걸 차례로 고친 뒤 결과를 알려요
        Button("문제 해결") { r.autoFix() }.disabled(r.busy || r.fixing || r.gameRunning)
            .help("점검하고, 고칠 수 있는 건 알아서 고쳐요. 게임 파일은 건드리지 않아요.")
        // 게임 폴더는 설정 > 게임으로 옮기고, 커뮤니티(디스코드)를 이 자리에 꺼내 놓아요
        if Community.discordURL != nil {
            Button("커뮤니티") { Community.openDiscord() }
                .help("런처와 게임 이야기, 문제 해결을 디스코드에서 같이 해요.")
        }
        Button("기록") { showLog = true }
    }

    /// 왼쪽 카드가 받기 진행을 보여 주나요
    var showsDownload: Bool { !r.busy && (r.downloading || r.dlResumable) && r.status["shader_warm_running"] != "1" }
    /// 왼쪽 카드: 평소에는 준비 상태 네 줄, 작업 중에는 단계와 진행 막대
    var statusCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showsDownload {
                HStack { Text(verbatim: r.downloadTitle).font(.system(size: 13, weight: .bold)).lineLimit(1); Spacer(); showLogLink }
                Group {
                    if let p = r.dlFraction { ProgressView(value: p) } else { ProgressView() }
                }
                .progressViewStyle(.linear).tint(.white)
                Text(verbatim: r.downloadDetail)
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                Spacer(minLength: 0)
            } else if r.busy || r.fixing {
                HStack {
                    // 단추 한 번 설치는 몇 번째 단계인지, 자동으로 고치기는 점검 중인지 앞에 붙여요
                    if let st = r.installStep {
                        Text(verbatim: String(localized: "설치 \(st)")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).fixedSize()
                    }
                    Text(verbatim: !r.busy ? String(localized: "점검하는 중…") : r.stage.isEmpty ? String(localized: "작업 중") : r.stage).font(.system(size: 13, weight: .bold)).lineLimit(1)
                    Spacer(); showLogLink
                }
                Group {
                    if let p = r.progress { ProgressView(value: p) } else { ProgressView() }
                }
                .progressViewStyle(.linear).tint(.white)
                Text(verbatim: r.verifyPercent.map { String(localized: "공식 실행기가 게임 파일을 검증하는 중 · 약 \(String($0))%") }
                     ?? (r.stageDetail.isEmpty ? String(localized: "자세한 진행은 ‘기록’에서 볼 수 있어요") : r.stageDetail))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                Spacer(minLength: 0)
            } else if r.game.isEmpty {
                firstRunSteps
            } else {
                playCard
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .frame(width: 330, height: 106, alignment: .topLeading)
        .background(Ink.panel.opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))   // 그림이 비쳐 보이게
    }

    /// 왼쪽 카드의 평소 모습 ‘내 플레이’: 오늘, 모두(판 수), 이번 주, 평균 FPS(최근 5판). 준비 상태는 오른쪽 위 한 줄로만:
    /// 모두 되면 ‘모두 준비됨’, 아니면 안 된 것 하나. 자세한 이름(Wine 판, D3DMetal 판, 게임 경로)은 마우스를 올리면 보여요.
    @ViewBuilder var playCard: some View {
        HStack {
            Text("내 플레이").font(.system(size: 14, weight: .bold))
            Spacer()
            showLogLink   // 게임을 켠 뒤 창을 지켜보는 동안에도 숨긴 로그를 다시 열 수 있게
            readiness
        }
        .padding(.bottom, 2)
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
            GridRow {
                stat("오늘", Fmt.duration(r.playedToday))
                stat("모두", Fmt.duration(r.playedTotal),
                     note: r.playedGames > 0 ? String(localized: "\(String(r.playedGames))판") : nil)
            }
            GridRow {
                stat("이번 주", Fmt.duration(r.playedWeek))
                fpsStat
            }
            // 전력과 온도: 평균 FPS와 같은 분(게임이 맨 앞, 타이틀 뒤)에 잰 값. 기록이 생긴 뒤에만 보여요
            if r.sensorGames > 0 {
                GridRow {
                    if let c = r.powerCPU, let g = r.powerGPU {
                        stat("평균 전력", String(format: "%.0f W", c + g), note: String(format: "CPU %.0f · GPU %.0f", c, g))
                            .help("최근 5판에서 게임이 맨 앞에 있던 때의 칩 전력 평균이에요 (CPU + GPU).")
                    } else if let g = r.powerGPU {   // CPU 전력을 못 읽는 맥 (M5 Pro는 CPU 값이 늘 0으로 와요)
                        stat("평균 전력", String(format: "%.0f W", g), note: "GPU")
                            .help("이 맥은 CPU 전력을 읽을 수 없어서 GPU 전력만 보여요.")
                    } else { stat("평균 전력", "—") }
                    if r.tempCPU != nil || r.tempGPU != nil {
                        stat("최고 온도", (r.tempCPU ?? r.tempGPU).map { "\($0)°C" } ?? "—",
                             note: r.tempCPU != nil ? r.tempGPU.map { "GPU \($0)°C" } : nil)
                            .help("최근 5판에서 판마다 가장 뜨거웠던 CPU 온도의 평균이에요. 옆은 GPU예요. 너무 뜨거우면 맥이 스스로 속도를 낮춰요.")
                    } else { stat("최고 온도", "—") }
                }
            }
        }
    }
    var readinessState: (lamp: LampState, text: String, help: String) {
            !r.wineReady ? (.next, String(localized: "실행 환경 준비 전"), r.status["runtime"] ?? "")
            : !r.gptkOK ? (.warn, String(localized: "그래픽: 기본 모드"), "DXMT (DX11)")
            : (.ready, String(localized: "모두 준비됨"), "Wine \(r.status["runtime"] ?? "") · D3DMetal \(r.status["d3dmetal"] ?? "")\n\(r.game)")
    }
    var readiness: some View {
        let st = readinessState
        return HStack(spacing: 5) {
            Circle().fill(st.lamp.color).frame(width: 7, height: 7)
            Text(verbatim: st.text).font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.dim).lineLimit(1)
        }
        .help(st.help)
    }
    func stat(_ label: LocalizedStringKey, _ value: String, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                Text(label)
                if let note { Text(verbatim: "· " + note).foregroundStyle(Ink.faint) }
            }
            .font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1)
            Text(verbatim: value).font(.system(size: 16, weight: .semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(width: 147, alignment: .leading)
    }
    /// 평균 FPS: 게임이 맨 앞이던 분만, 창이 뜨고 몇 분 지난 뒤부터 잰 값 (silverctl fps_history_add)
    var fpsStat: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 3) {
                Text("평균 FPS")
                if r.fpsGames > 0 { Text(verbatim: "· " + String(localized: "최근 \(String(r.fpsGames))판")).foregroundStyle(Ink.faint) }
            }
            .font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1)
            if let avg = r.fpsAvg {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: String(avg)).font(.system(size: 16, weight: .semibold)).monospacedDigit()
                    if let low = r.fpsLow {
                        Text("가장 낮을 때 \(String(low))").font(.system(size: 11)).foregroundStyle(Ink.dim)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: "—").font(.system(size: 16, weight: .semibold))
                    Text("한 판 하면 보여요")
                        .font(.system(size: 11)).foregroundStyle(Ink.faint)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .frame(width: 147, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { r.showCompare = true }
        .help("누르면 Wine 판마다 FPS와 메모리를 견줘 볼 수 있어요.")
        .help("게임 창이 맨 앞에 있던 때만 재요. 타이틀과 로그인 화면(창이 뜨고 처음 몇 분)은 빼요.")
    }
    /// 실시간 로그를 숨겨 두었으면 다시 켜는 작은 단추
    /// 받기, 준비, 게임시작, 게임 창 지켜보기 가운데 하나가 돌고 있어요 (실시간 로그를 보여 줄 때)
    var liveLogActive: Bool { r.busy || r.downloading || r.gameWatch }
    @ViewBuilder var showLogLink: some View {
        if !liveLog && liveLogActive {
            Button("로그 보기") { liveLog = true }.buttonStyle(.link).tint(.white.opacity(0.8)).font(.system(size: 11))
        }
    }
    /// 게임이 아직 없을 때: 준비 → 공식 실행기 설치 → 게임 받기 세 단계와 지금 할 차례
    @ViewBuilder var firstRunSteps: some View {
        let done = [r.wineReady, !r.launcher.isEmpty, false]
        let current = done.firstIndex(of: false) ?? 2
        let lowSpace = r.diskNeed > 0 && (r.diskFree.map { $0 < r.diskNeed } ?? false)
        let lamp = { (i: Int) -> LampState in done[i] ? .ready : (i == current ? (i == 2 && lowSpace ? .warn : .next) : .later) }
        HStack {
            Text("시작하기").font(.system(size: 14, weight: .bold))
            Spacer()
            if !r.downloading {
                Button("이미 받았어요…") { showFindGame = true }.buttonStyle(.plain).underline()
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).help("다른 앱이나 외장 디스크에 받아 둔 게임을 찾아 가져와요")
            }
            Text(verbatim: "\(current + 1)/3").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
        }
        .padding(.bottom, 1)
        step(lamp(0), "실행 도구", done[0] ? String(localized: "준비됨") : String(localized: "Windows 게임을 맥에서 켜는 도구 · 약 295MB"))
        step(lamp(1), "공식 실행기", done[1] ? String(localized: "설치됨") : String(localized: "설치 창이 뜨면 ‘설치’만 눌러 주세요"))
        if r.diskNeed > 0, let free = r.diskFree {
            step(lamp(2), "게임 받기", String(localized: "남은 \(Fmt.bytes(free)) · 필요 \(Fmt.bytes(r.diskNeed))"))
        } else {
            step(lamp(2), "게임 받기", String(localized: "공식 실행기가 뒤에서 받아요"))
        }
    }
    /// 단계 한 줄: 이름이 긴 언어도 이름은 다 보이고, 설명이 남은 자리에서 잘려요
    func step(_ s: LampState, _ t: LocalizedStringKey, _ d: String) -> some View {
        HStack(spacing: 8) {
            Circle().fill(s.color.opacity(s == .later ? 0.4 : 1)).frame(width: 7, height: 7)
            Text(t).font(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize()
                .foregroundStyle(Color.white.opacity(s == .later ? 0.55 : 1))
            Text(verbatim: d).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).truncationMode(.tail).help(Text(verbatim: d))
        }
    }
    var subtitle: String {
        switch primary {
        case .loading: return String(localized: "확인하는 중…")
        case .missing: return String(localized: "데이터 폴더가 있는 디스크를 연결해 주세요: \(r.homeDisk)")
        case .busy: return r.stage.isEmpty ? String(localized: "작업 중이에요") : r.stage
        case .setup: return r.hasGame
            ? String(localized: "처음 한 번 게임 실행 도구를 준비해요 (약 295MB)")
            : String(localized: "한 번 누르면 끝까지 설치해요: 실행 도구 → 공식 실행기 → 게임")
        case .install: return r.installer.isEmpty
            ? String(localized: "공식 사이트에서 설치 파일을 받아 공식 실행기를 설치하고, 이어서 게임(약 42GB)을 받아요")
            : String(localized: "받아 둔 실버 팰리스 설치 파일(.exe)") + ": " + short(r.installer)
        case .download: return String(localized: "공식 실행기가 창 없이 뒤에서 받아요 (약 42GB). 진행은 여기에 보여요.")
        // 얼마나 받았는지는 왼쪽 카드에 있어요. 같은 말을 되풀이하지 않고, 다음에 무엇을 하면 되는지 알려요
        case .downloading, .resume:
            if !showsDownload { return r.downloadDetail }
            if r.dlScheduled { return String(localized: "기다리지 않으려면 ‘지금 받기’를 누르세요.") }
            return r.dlResumable ? String(localized: "처음부터 다시 받지 않고, 받던 곳부터 이어서 받아요.")
                : String(localized: "공식 실행기가 뒤에서 하고 있어요. 다 되면 ‘게임시작’을 누를 수 있어요.")
        case .play where r.playedGames == 0: return String(localized: "처음 켜면 몇 분 동안 화면이 끊길 수 있어요. 고장이 아니에요.")
        case .play, .running:
            return r.game.isEmpty
                ? String(localized: "공식 실행기에서 게임을 받아요 · 런처 v\(r.appVersion)")
                : String(localized: "탐정 어드벤처 ARPG · 런처 v\(r.appVersion)")
        }
    }

    var primaryTitle: String {
        switch primary {
        case .loading: String(localized: "확인 중…")
        case .missing: String(localized: "디스크 없음")
        case .busy: r.verifyPercent.map { String(localized: "검증 중 \(String($0))%") }
            ?? r.progress.map { String(localized: "작업 중 \(Int($0 * 100))%") } ?? String(localized: "작업 중…")
        case .setup: r.hasGame ? String(localized: "준비 시작") : String(localized: "설치 시작")
        case .install: r.installer.isEmpty ? String(localized: "다운로드") : String(localized: "게임 설치")
        case .download: String(localized: "게임 받기")
        case .downloading: r.dlState == "installing" ? String(localized: "설치 중…")
            : r.dlFraction.map { String(localized: "받는 중 \(String(Int($0 * 100)))%") } ?? String(localized: "받는 중…")
        case .resume: r.dlScheduled ? String(localized: "지금 받기") : String(localized: "이어 받기")
        case .play: String(localized: "게임시작")
        case .running: String(localized: "게임 실행 중")
        }
    }
    var primaryEnabled: Bool { [.setup, .install, .download, .resume, .play].contains(primary) }
    func primaryAction() {
        switch primary {
        case .setup: r.startInstall()
        case .install: r.getGame()
        case .download: r.gameUpdate()
        case .resume: if r.dlScheduled { r.downloadNow() } else { r.resumeDownload() }
        case .play: r.play()
        default: break
        }
    }
}

extension Color {
    static let key = Color(red: 0.165, green: 0.145, blue: 0.235)      // 아래 막대 색 (영상의 밤빛에 맞춘 남보라)
}
