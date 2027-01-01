// The upper part of the main window: art or video, state, banners with their fix buttons.
import SwiftUI

extension ContentView {
    // MARK: 위: 영상과 상태
    /// 배경 그림(공식 실행기 그림이나 영상)이 창 전체를 채우고, 아래 막대는 그 위에 얹혀요 (공식 실행기처럼).
    /// 창 전체에 까는 그림. 제목 막대 자리(창 버튼 줄)까지 포함한 실제 창 크기를 재서 채워요.
    /// 내용(위 그림 자리 + 아래 막대)은 제목 막대 아래에 놓이므로, 내용 높이로만 그리면 창 맨 아래에 검은 띠가 남아요.
    var heroArt: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                if motionBackground, let v = art.video {
                    LoopingVideo(url: v, playing: !r.gameRunning && !showSettings)
                        .id(art.generation)
                        .frame(width: w, height: h)
                        .clipped()
                } else if let bg = official.background {
                    // 공식 실행기 배경을 창 너비에 맞춰 창 위아래 끝까지 그려요 (제목 막대 자리도 그림이에요, 띠 없음).
                    let ih = bg.size.width > 0 ? w * bg.size.height / bg.size.width : h
                    ZStack(alignment: .top) {
                        Image(nsImage: bg).resizable()
                            .frame(width: w, height: ih)
                            .scaleEffect(x: 1, y: -1)
                            .offset(y: Self.artTop - ih)   // 맨 위 artTop만큼은 그림 윗부분을 비춘 것
                        Image(nsImage: bg).resizable()
                            .frame(width: w, height: ih)
                            .offset(y: Self.artTop)
                    }
                    .frame(width: w, height: h, alignment: .top)
                    .clipped()
                } else {
                    Backdrop().frame(width: w, height: h)
                }
                // 위는 창 버튼과 글자가 잘 보이게, 아래 막대 자리는 글자가 잘 읽히게 어둡게 (그림은 비쳐 보여요)
                LinearGradient(colors: [.black.opacity(0.3), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.08))
                LinearGradient(stops: [.init(color: .clear, location: 0.62),
                                       .init(color: Color.key.opacity(0.3), location: 0.82),
                                       .init(color: Color.key.opacity(0.5), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(width: w, height: h)
        }
    }

    var stateText: String {
        if r.gameRunning { return String(localized: "게임 실행 중") }
        if r.launcherPaused { return String(localized: "게임시작 준비됨") }
        if r.launcherRunning { return r.launcherShown ? String(localized: "공식 실행기 열림") : String(localized: "공식 실행기 (뒤에서)") }
        if r.running { return String(localized: "Wine 실행 중") }
        return r.wineReady ? String(localized: "대기 중") : String(localized: "준비 전")
    }

    var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                // 공식 그림에는 로고가 있어서 글자 제목은 영상·기본 바탕일 때만 써요
                if official.background == nil || motionBackground {
                    Text(verbatim: "SILVER PALACE LAUNCHER")
                        .font(.system(size: 12, weight: .heavy)).tracking(1.6)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                if newsHidden {
                    Button("공지") { newsHidden = false }
                        .buttonStyle(.plain).focusable(false)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.black.opacity(0.45), in: Capsule())
                        .help("공식 공지와 패치 노트를 다시 열어요")
                }
                Text("비공식").font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.white.opacity(0.14), in: Capsule())
                HStack(spacing: 6) {
                    Circle().fill(r.hung || r.gpuStalled ? Ink.waiting : r.gameRunning ? Color.green : (r.launcherRunning ? Color.blue : (r.running ? Color.green : Color.gray)))
                        .frame(width: 7, height: 7)
                    Text(verbatim: stateText).font(.system(size: 12, weight: .medium))
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.black.opacity(0.45), in: Capsule())
                if r.running {
                    Button("강제 종료") { r.stopWine() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.red.opacity(0.85), in: Capsule())
                        .help("게임, 공식 실행기, Wine을 모두 꺼요. 저장하지 않은 진행은 사라져요.")
                }
            }
            .padding(.leading, 84).padding(.trailing, 16).padding(.top, 8)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    heroBanners
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                // 오른쪽: 공식 공지와 패치 노트 (불러오기 전에도 자리를 지켜서 화면이 흔들리지 않아요)
                if !newsHidden {
                    NewsPanel(news: news)
                        .padding(.top, 10).padding(.trailing, 16)
                }
            }
        }
        .frame(width: Self.width, height: Self.heroHeight)
    }

    /// 그림 왼쪽 아래에 쌓이는 띠들: 멈춤, 서버 오픈, 실시간 로그, 다시 시도, 런처 업데이트, 오류
    @ViewBuilder var heroBanners: some View {
            if r.gpuStalled {
                banner {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Ink.waiting)
                            Text("게임 화면이 그래픽 멈춤(GPU 응답 없음)으로 멈췄어요. 소리는 나도 기다려서는 풀리지 않아요. 강제 종료한 뒤 다시 켜 주세요.")
                                .font(.system(size: 12, weight: .medium))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        // 권하는 설정이 많으면 단추가 여섯 개도 넘어요: 글자를 자르지 않고 다음 줄로 넘겨요
                        ButtonRows {
                            Button("강제 종료") { r.stopWine() }
                            // 또 멈추지 않게 권하는 설정 (다음 게임시작부터 적용)
                            ForEach(Array(r.gpuStallFixes().enumerated()), id: \.offset) { _, f in Button(f.title) { f.run() } }
                            if let f = r.memoryFix { Button(f.title) { f.run() } }
                            Button("문제 보고…") { r.makeReport() }
                        }
                    }
                }
            } else if r.hung {
                banner {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Ink.waiting)
                    Text(r.settings["auto_quit"] == "1"
                         ? "게임이 멈춘 것 같아요. 1분 안에 풀리지 않으면 자동으로 꺼요."
                         : "게임이 멈춘 것 같아요. 조금 기다려도 그대로면 강제 종료해 주세요.")
                        .font(.system(size: 12, weight: .medium))
                    Button("강제 종료") { r.stopWine() }
                    Button("문제 보고…") { r.makeReport() }
                }
            }
            if r.movingElsewhere {
                banner {
                    ProgressView().controlSize(.small)
                    Text("데이터 폴더를 옮기는 중이에요. 끝나면 게임을 켤 수 있어요.").font(.system(size: 12, weight: .medium))
                }
            }
            DXMTBanner(r: r) { openSettings(tab: .graphics) }
            if r.safeRunning {
                banner {
                    Image(systemName: "cross.case.fill")
                    Text("안전 모드로 켠 게임이에요. 이번 판만 Metal 4, 레이 트레이싱, MetalFX, FSR 프레임 생성 없이 돌아요.")
                        .font(.system(size: 12, weight: .medium))
                }
            }
            if let line = r.shaderPrepLine {
                banner {
                    if r.shaderPrep?.settled == true { Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.ready) }
                    else { ProgressView().controlSize(.small) }
                    Text(verbatim: line).font(.system(size: 12, weight: .medium)).monospacedDigit()
                    if r.shaderPrep?.settled != true {
                        Text(verbatim: r.shaderPrep?.long == true ? String(localized: "20분 넘게 걸릴 수 있어요. 고장이 아니니 타이틀 화면에 켜 두세요.")
                                                                  : String(localized: "처음엔 끊길 수 있어요. 고장이 아니에요."))
                            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            if r.recMode && !r.safeRunning {
                banner {
                    Image(systemName: "record.circle").foregroundStyle(Ink.danger)
                    Text(verbatim: String(localized: "녹화 모드") + (r.recSummary.isEmpty ? "" : " · " + r.recSummary))
                        .font(.system(size: 12, weight: .medium))
                    Button("녹화 모드 끄기") { r.toggle("rec_mode").wrappedValue = false }
                    Button("설정") { openSettings(tab: .game) }.buttonStyle(.link).tint(.white.opacity(0.8))
                }
            }
            if !serverOpened {
                // 서버 오픈 카운트다운: 30초마다 (시·분·초로 볼 때는 1초마다) 다시 그려요
                TimelineView(.periodic(from: .now, by: countdownExact ? 1 : 30)) { ctx in
                    if ctx.date < ServerOpen.date {
                        banner {
                            Image(systemName: "hourglass")
                            Button { countdownExact.toggle() } label: {
                                Text("서버 오픈까지 \(ServerOpen.left(from: ctx.date, exact: countdownExact))")
                                    .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                            }
                            .buttonStyle(.plain)
                            .help(countdownExact ? LocalizedStringKey("누르면 일과 시간으로 보여요") : LocalizedStringKey("누르면 시·분·초로 보여요"))
                            Text(verbatim: ServerOpen.localTime).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                            Button { toggleServerAlert() } label: {
                                Label(serverAlert ? LocalizedStringKey("알림 켜짐") : LocalizedStringKey("열리면 알림"),
                                      systemImage: serverAlert ? "bell.fill" : "bell")
                            }
                            .help(serverAlert ? LocalizedStringKey("누르면 알림을 꺼요") : LocalizedStringKey("서버가 열리는 시간에 macOS 알림을 보내요"))
                        }
                    } else {
                        Color.clear.frame(height: 0).onAppear { serverOpened = true }
                    }
                }
            }
            if liveLog && liveLogActive {
                LiveLogPanel(r: r, showAll: { showLog = true }, hide: { liveLog = false })
            }
            if let p = r.playRetry {
                banner {
                    Image(systemName: "arrow.clockwise.circle.fill")
                    Text("게임이 켜지지 않아서 \(String(p.left))초 뒤에 다시 시도해요 (\(String(p.attempt))/\(String(Runner.playRetryDelays.count)))")
                        .font(.system(size: 12, weight: .medium)).monospacedDigit()
                    Button("지금 다시") { r.retryPlayNow() }
                    Button("그만") { r.cancelPlayRetry() }.buttonStyle(.link).tint(.white.opacity(0.8))
                }
            }
            UpdateAllCard(r: r)
            if let v = r.newVersion, r.updateAll == nil {
                banner {
                    Image(systemName: "arrow.down.circle.fill")
                    if r.preparedUpdate == v && r.autoUpdateOn && !r.autoUpdateStuck(v) {
                        Text("새 런처 v\(v)을 받아 뒀어요. 창을 닫아 두거나 런처를 끄면 저절로 바뀌어요.").font(.system(size: 12, weight: .medium))
                    } else {
                        Text("새 런처 v\(v)이 있어요 (지금 v\(r.appVersion))").font(.system(size: 12, weight: .medium))
                    }
                    Button("업데이트") { r.updateEverything() }.disabled(r.updateAllBlocked)
                        .help("런처, Wine, 게임을 차례로 업데이트해요. 런처가 바뀌면 다시 열고 이어서 해요.")
                    Button("변경 사항 보기") { r.showUpdate = true }
                    Button("나중에") { r.dismissUpdate() }.buttonStyle(.link).tint(.white.opacity(0.8))
                }
            }
            if let e = r.lastError, !r.busy, r.playRetry == nil {
                // 무슨 일인지(오류 문장) + 할 일 하나(해결 단추) + 문제 보고
                HStack(spacing: 10) {
                    Label(e, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12)).lineLimit(2)
                    if let fix = errorFix {
                        Button(fix.title, action: fix.run).buttonStyle(.borderedProminent).tint(.white.opacity(0.25))
                    }
                    Button("문제 보고…") { r.makeReport() }.buttonStyle(.link).tint(.white.opacity(0.85))
                    Button { r.lastError = nil } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                        .buttonStyle(.plain).foregroundStyle(.white.opacity(0.7)).help("닫기")
                }
                .controlSize(.small)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 16).padding(.bottom, 8)
            }
    }

    func toggleServerAlert() {
        let want = !serverAlert
        Task { @MainActor in
            let on = await ServerOpen.setAlert(want)
            if want && !on {   // 켜려고 했는데 macOS가 막았어요
                r.showNotice(String(localized: "알림이 꺼져 있어요. 시스템 설정 > 알림에서 Silver Palace Launcher를 켜 주세요."),
                             action: String(localized: "시스템 설정 열기")) {
                    if let u = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                        NSWorkspace.shared.open(u)
                    }
                }
            }
        }
    }

    /// 오류 틀(번역 전 한국어 문장)에 맞는 해결 단추 하나
    var errorFix: (title: LocalizedStringKey, run: () -> Void)? {
        guard let fix = r.lastErrorKey.flatMap({ ErrorFix(key: $0) }) else {
            // 따로 고칠 길을 모르는 게임시작 오류는 고치기를 권해요
            // 따로 고칠 길을 모르는 오류는 점검하고 고칠 수 있는 걸 다 고치는 자동으로 고치기를 권해요
            if ["diagnose", "move-home", "snapshot"].contains(r.lastCommand ?? "") { return nil }
            return ("자동으로 고치기", { r.autoFix() })
        }
        switch fix {
        case .setup: return (r.hasGame ? "준비 시작" : "설치 시작", { r.startInstall() })
        case .stop: return ("종료", { r.stopWine() })
        case .showLauncher: return ("실행기 보기", { r.launcherWindow(true) })
        case .log: return ("기록", { showLog = true })
        case .moveDisk: return ("외장 SSD로 옮기기…", { openSettings(tab: .storage) })
        case .graphics: return ("그래픽 설정 열기", { openSettings(tab: .graphics) })
        case .retry:
            if r.lastCommand == nil { return nil }
            return ("다시 시도", { r.retryLast() })
        case .repair: return ("자동으로 고치기", { r.autoFix() })
        }
    }

    func banner<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 10) { content() }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Ink.well.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 16).padding(.bottom, 8)
    }
}

/// silverctl 오류 틀(번역 전 한국어 문장)의 한 조각으로 고르는 해결 방법
enum ErrorFix {
    case stop, showLauncher, log, moveDisk, graphics, retry, repair, setup
    init?(key k: String) {
        if k.hasPrefix("게임 실행 도구가 아직") { self = .setup }                       // l10n: ignore
        else if k.contains("kernel32") || k.hasPrefix("Windows 환경을 만들지") { self = .repair }   // l10n: ignore (이슈 #17)
        else if k.contains("끈 뒤에") { self = .stop }                                        // l10n: ignore
        else if k.contains("‘실행기 보기’") { self = .showLauncher }                      // l10n: ignore
        else if k.contains("‘기록’") { self = .log }                                     // l10n: ignore
        else if k.hasPrefix("공간이 모자라요") || k.hasPrefix("저장 공간이 가득") { self = .moveDisk }                        // l10n: ignore
        else if k.hasPrefix("GPTK") || k.hasPrefix("D3DMetal이 없어요") { self = .graphics } // l10n: ignore
        else if k.contains("인터넷") || k.contains("받지 못했어요") { self = .retry }         // l10n: ignore
        else { return nil }
    }
}
