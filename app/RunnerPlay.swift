// Runner: Game Start, its retries, watching the game come up, and what happens when it ends.
import SwiftUI

extension Runner {
    // MARK: 게임 전후
    /// 숨긴 공식 실행기가 게임을 켜요 (게임이 실행기의 일회용 실행 확인 값을 요구해서). silverctl이 게임 창이 뜰 때까지
    /// 단계를 보내서 카드에 진행이 보여요. 실행기가 게임 대신 업데이트를 받기 시작하면 알려요.
    func play() {
        // 처음에 알려 줄 것은 한 창에 모아서 한 번만 보여 줘요 (예전에는 최대 네 창이 차례로 떴어요)
        if let first = firstPlayNotice() {
            first.seen()   // 닫기를 누르거나 설정을 열어도 본 거예요 (예전에는 ‘그래도 게임시작’만 쳐서, 닫으면 누를 때마다 다시 떴어요)
            showNotice(first.text, actions: first.fixes + [
                (title: String(localized: "그래도 게임시작"), run: { self.play() }),
            ])
            return
        }
        // MetalFX나 Metal 4를 켠 판에서 GPU 멈춤이 두 번 쌓였으면 한 번 눌러 끄고 시작하게 해요 (지난번에 고른 뒤로 센 것만)
        // 안전 모드 권유와 한 번에 하나만: 이걸 보여 준 판에는 안전 모드도 권한 걸로 쳐요
        if let offer = gpuHangOffer() {
            let now = Date().timeIntervalSince1970
            UserDefaults.standard.set(now, forKey: "gpuHangAck"); AskOnce.mark("gpuHangs", offer.about)
            UserDefaults.standard.set(now, forKey: "safeOfferAck")
            showNotice(offer.text, actions: [
                (title: String(localized: "끄고 게임시작"), run: { self.turnOffForHangs(offer.keys) { self.play() } }),
                (title: String(localized: "그대로 게임시작"), run: { self.play() }),
            ])
            return
        }
        // 최근 하루 동안 두 번 넘게 잘못 꺼졌으면 안전 모드를 한 번 권해요
        if let n = safeOfferCount {
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "safeOfferAck"); AskOnce.mark("safeOffer", noticeAbout)
            showNotice(String(localized: "최근 하루 동안 게임이 \(String(n))번 잘못 꺼졌어요. 안전 모드로 한 번 켜 볼까요? 이번 한 판만 Metal 4, 레이 트레이싱, MetalFX, FSR 프레임 생성, 직접 넣은 환경 변수 없이 켜요. 설정은 바뀌지 않아요."), actions: [
                (title: String(localized: "안전 모드로 게임시작"), run: { self.playSafe() }),
                (title: String(localized: "그대로 게임시작"), run: { self.play() }),
            ])
            return
        }
        cancelPlayRetry()
        watchGameUpdate(playing: true)
        playAttempt(0)
    }
    /// 게임시작 전에 한 번만 알려 줄 것들 (macOS 27보다 낮음, 메모리 16GB보다 적음, 기본 브라우저가 사파리, 메모리를 많이 쓰는 앱). 없으면 nil.
    /// macOS와 메모리는 처음 설정 화면(Setup.swift)에서 이미 보여 줬으면 빠져요.
    func firstPlayNotice() -> (text: String, fixes: [(title: String, run: () -> Void)], seen: () -> Void)? {
        let d = UserDefaults.standard
        var texts = MacNotice.unseen, fixes: [(title: String, run: () -> Void)] = []
        if MacNotice.osUnseen { fixes.append((title: String(localized: "소프트웨어 업데이트 열기"), run: { MacNotice.openSoftwareUpdate() })) }
        // 게임 로그인이 사파리에서 실패했어요 (이슈 #7)
        let safari = BrowserNotice.isSafari && !d.bool(forKey: "safariAck")
        if safari {
            texts.append(BrowserNotice.text)
            fixes.append((title: String(localized: "기본 브라우저 설정 열기"), run: { BrowserNotice.openSettings() }))
        }
        let heavy = heavyApps(), names = heavy.map { "\($0.name) (\(Fmt.memory(Int64($0.bytes))))" }.joined(separator: ", ")
        let tellHeavy = HeavyApps.worthAWindow(heavy, told: d.stringArray(forKey: "heavyAppsTold") ?? [], shown: d.double(forKey: "heavyAppsShown"),
                                               muted: d.bool(forKey: "heavyAppsMuted"), now: Date().timeIntervalSince1970)
        if tellHeavy {
            texts.append(String(localized: "메모리를 많이 쓰는 앱이 켜져 있어요: \(names). 게임이 쓸 메모리가 모자라면 끊기거나 멈칫할 수 있어요. 안 쓰는 앱은 닫고 시작하는 게 좋아요."))
            fixes.append((title: String(localized: "다시 알리지 않기"), run: { d.set(true, forKey: "heavyAppsMuted") }))
        } else if !heavy.isEmpty { logLine(String(localized: "메모리를 많이 쓰는 앱: \(names)")) }   // 창은 앱마다 한 번, 그 뒤에는 기록에만
        if texts.isEmpty { return nil }
        return (texts.joined(separator: "\n\n"), fixes, {
            MacNotice.markSeen()
            if safari { d.set(true, forKey: "safariAck") }
            if tellHeavy {
                d.set(Array(Set((d.stringArray(forKey: "heavyAppsTold") ?? []) + heavy.map(\.id))).sorted(), forKey: "heavyAppsTold")
                d.set(Date().timeIntervalSince1970, forKey: "heavyAppsShown")
            }
        })
    }
    private func heavyApps() -> [HeavyApps.Use] {
        HeavyApps.crowding(otherApps(), mac: ProcessInfo.processInfo.physicalMemory)
    }
    /// 최근 2주 GPU 멈춤 가운데 지난번에 고른 뒤의 것, MetalFX나 Metal 4를 켠 판만 (status gpu_hangs "<때>:<MetalFX>:<Metal 4>,…")
    /// 같은 Wine과 같은 설정으로는 한 번만 물어요.
    func gpuHangOffer() -> (text: String, keys: [String], about: String)? {
        let ack = UserDefaults.standard.double(forKey: "gpuHangAck")
        let hangs = (status["gpu_hangs"] ?? "").split(separator: ",").compactMap { e -> (Double, Bool, Bool)? in
            let f = e.split(separator: ":"); guard f.count == 3, let t = Double(f[0]) else { return nil }
            return (t, f[1] == "1", f[2] == "1")
        }.filter { $0.0 > ack && ($0.1 || $0.2) }
        guard hangs.count >= 2 else { return nil }
        var keys: [String] = []
        if settings["metalfx"] == "1" { keys.append("metalfx") }
        if settings["metal4"] == "1" { keys.append("metal4") }
        let about = noticeAbout + "|" + keys.joined(separator: "+")
        guard !keys.isEmpty, AskOnce.isNew("gpuHangs", about) else { return nil }
        let names = keys.map { $0 == "metalfx" ? "MetalFX" : "Metal 4" }.joined(separator: ", ")
        return (String(localized: "최근 게임에서 그래픽 멈춤(GPU 응답 없음)이 \(String(hangs.count))번 있었어요. 멈춘 판은 모두 MetalFX나 Metal 4를 켠 상태였어요. 끄고 시작할까요? (\(names), 설정에서 언제든 다시 켤 수 있어요)"), keys, about)
    }
    private func turnOffForHangs(_ keys: [String], then: @escaping () -> Void) {
        guard let k = keys.first else { then(); return }
        settings[k] = "0"
        run(["set", k, "0"], quiet: true) { _, _ in self.turnOffForHangs(Array(keys.dropFirst()), then: then) }
    }

    // MARK: 게임 창이 뜨는지 지켜보기
    func startGameWatch() {
        stopGameWatch()
        gameWatch = true
        gameWatchStart = Date(); gameWatchLine = Date(); gameWatchSeen = nil; gameWatchHinted = false
        let gen = gameWatchGen, usage = GameUsage()
        gameWatchTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            MainActor.assumeIsolated {
                let r = Runner.shared
                guard !r.gameWatchBusy else { return }
                r.gameWatchBusy = true
                r.gameWatchQueue.async {
                    let pids = WineProcess.game()
                    let place = Screenshot.gameWindowPlace(pids)
                    let use = usage.sample(pids)   // 5초마다 재서 CPU는 지난 5초 몫이에요
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            Runner.shared.gameWatchBusy = false
                            Runner.shared.gameWatchTick(gen: gen, running: !pids.isEmpty, place: place, use: use)
                        }
                    }
                }
            }
        }
    }
    private func gameWatchTick(gen: Int, running: Bool, place: (onScreen: Bool, elsewhere: Bool), use: (memory: Int64, cpu: Int)) {
        guard gen == gameWatchGen else { return }
        let secs = Int(-gameWatchStart.timeIntervalSinceNow)
        guard running else {
            logLine(String(localized: "게임이 꺼졌어요 (\(String(secs))초)")); stopGameWatch(); return
        }
        if place.onScreen && gameWatchSeen == nil {
            gameWatchSeen = Date()
            logLine(String(localized: "게임 창이 화면에 떴어요 (\(String(secs))초)"))
        }
        if gameWatchLine.timeIntervalSinceNow < -14 {   // 첫 줄은 15초 뒤 (그때까지 CPU를 재 둬요)
            gameWatchLine = Date()
            let mem = Fmt.memory(use.memory), cpu = String(use.cpu) + "%"
            logLine(place.onScreen
                ? String(localized: "게임 창이 화면에 있어요 · 메모리 \(mem) · CPU \(cpu)")
                : place.elsewhere
                ? String(localized: "게임 창이 다른 데스크톱이나 전체 화면에 있거나 Dock에 내려가 있어요 · 메모리 \(mem) · CPU \(cpu)")
                : String(localized: "게임은 켜져 있고 창을 준비하는 중이에요 · 메모리 \(mem) · CPU \(cpu)"))
        }
        if secs >= 60 && !place.onScreen && !gameWatchHinted {
            gameWatchHinted = true
            logLine(place.elsewhere
                ? String(localized: "Mission Control(F3)이나 Dock의 게임 아이콘으로 게임 창을 찾을 수 있어요.")
                : String(localized: "처음 켤 때는 그래픽 셰이더를 만드느라 몇 분 걸릴 수 있어요. 메모리나 CPU가 움직이고 있으면 조금 더 기다려 주세요."))
        }
        if secs >= 600 || (gameWatchSeen.map { $0.timeIntervalSinceNow < -60 } ?? false) { stopGameWatch() }
    }
    func stopGameWatch() {
        gameWatchTimer?.invalidate(); gameWatchTimer = nil
        gameWatchGen += 1; gameWatchBusy = false; gameWatch = false
    }

    // MARK: 공식 실행기 검증 진행 (게임시작 중)
    private func startVerifyWatch() {
        stopVerifyWatch()
        let gen = verifyGen, queue = gameWatchQueue   // 첫 표본은 기준만 잡아요 (verifySample)
        verifyTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            queue.async {
                let read = LauncherIO.bytesRead()
                DispatchQueue.main.async { MainActor.assumeIsolated { Runner.shared.verifySample(gen: gen, read: read) } }
            }
        }
    }
    private func verifySample(gen: Int, read: UInt64) {
        guard gen == verifyGen else { return }
        guard let base = verifyBase else { verifyBase = read; verifyLast = read; return }
        let rate = read >= verifyLast ? (read - verifyLast) / 2 : 0   // 바이트/초
        verifyLast = read
        if gameRunning { stopVerifyWatch(); return }
        if rate > 50_000_000 {
            let pct = verifyTotal > 0 ? min(99, Int((read - min(read, base)) * 100 / verifyTotal)) : 0
            if verifyPercent == nil { logLine(String(localized: "공식 실행기가 게임 파일을 검증하는 중이에요")) }
            verifyPercent = pct
        } else if verifyPercent != nil && rate < 5_000_000 {
            verifyPercent = nil
            logLine(String(localized: "공식 실행기가 검증을 마쳤어요. 게임 시작을 누르는 중이에요"))
        }
    }
    private func stopVerifyWatch() {
        verifyTimer?.invalidate(); verifyTimer = nil
        verifyGen += 1; verifyBase = nil; verifyPercent = nil
    }

    // MARK: 게임시작 자동 재시도
    static let playRetryKey = "autoPlayRetry"
    static let playRetryDelays = [5, 10, 20]   // 1, 2, 3번째 다시 시도 전에 기다리는 초
    /// When Game Start fails because the official launcher's window or the game didn't come up (busy servers, a slow
    /// first start), it tries again by itself after 5, 10 and 20 s. It doesn't retry when the launcher is downloading
    /// an update, when the user opened the launcher window, or when the setting is off. It only presses Game Start
    /// again: a queue inside the game is the game's.
    private func playAttempt(_ n: Int) {
        warmBlocked = false
        verifyTotal = 0
        startVerifyWatch()
        run(["play"]) { out, ok in
            self.stopVerifyWatch()
            let res = Runner.parse(out)["play_result"] ?? ""
            if ok && (res == "ok" || res == "nogamewin") { self.startGameWatch() }
            if res == "download" {
                self.showNotice(String(localized: "업데이트를 받는 중이에요. 다 받으면 게임시작을 다시 눌러 주세요."))
                return
            }
            guard !ok, ["gameexit", "nowindow", "nogame", "none"].contains(res), n < Self.playRetryDelays.count,
                  UserDefaults.standard.object(forKey: Self.playRetryKey) as? Bool ?? true,
                  !self.gameRunning, !self.launcherShown else { return }
            self.playRetry = (Self.playRetryDelays[n], n + 1)
            let countdown = {
                guard self.playRetry != nil else { return }   // 그사이 ‘그만’
                self.playRetryTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                    MainActor.assumeIsolated { Runner.shared.playRetryTick() }
                }
            }
            // 실행기 창이 뜨지 않았으면 멈춘 실행기일 수 있어서, 다 끈 뒤에 세기 시작해요 (그동안 미리 켜기도 쉬어요)
            if res == "nowindow" { self.run(["launcher-quit"], quiet: true) { _, _ in countdown() } } else { countdown() }
        }
    }
    private func playRetryTick() {
        guard let p = playRetry else { cancelPlayRetry(); return }
        // 그동안 게임이 켜졌거나, 다른 일을 시작했거나, 실행기 창을 열었으면 그만둬요
        if gameRunning || busy || launcherShown || downloading { cancelPlayRetry(); return }
        if p.left > 1 { playRetry = (p.left - 1, p.attempt); return }
        retryPlayNow()
    }
    func retryPlayNow() {
        guard let p = playRetry else { return }
        cancelPlayRetry()
        playAttempt(p.attempt)
    }
    func cancelPlayRetry() {
        playRetryTimer?.invalidate(); playRetryTimer = nil
        playRetry = nil
    }

    /// The game on the player's Discord profile. Warming up shaders runs the game too, but nobody plays then.
    func syncDiscord() {
        DiscordPresence.shared.update(playing: gameRunning && !shaderWarming, enabled: DiscordPresence.enabled) { WineProcess.game().first }
    }
    func gameStarted() {
        if !shaderWarming { bringGameForward(tries: 45) }
    }
    /// The hidden official launcher starts the game, so macOS may open the game window behind other windows, where
    /// the game stops drawing and looks black or frozen. While the launcher is the active app, it hands the focus
    /// to the game once the game window is on screen (checks every second, about 45 s), and only then moves its own
    /// window to the Dock (setting "afterGame"). Minimizing first could pass the focus to the next app, such as a
    /// browser, and the game would open behind it. It never takes the focus from another app the user switched to;
    /// then it only moves its window out of the way. A game window on another Space (full screen) is not "on screen",
    /// so after three tries it also takes a game window on any Space. A game process without a window can't take the
    /// focus (it isn't a regular app until it shows one), so it waits for the window.
    private func bringGameForward(tries: Int) {
        guard gameRunning else { return }
        guard tries > 0, NSApp.isActive else { moveWindowAsideForGame(); return }
        if let pid = Screenshot.gameWindowAndOwner(anySpace: tries <= 42)?.pid,
           let game = NSRunningApplication(processIdentifier: pid), game.activationPolicy == .regular {
            NSApp.yieldActivation(to: game)
            _ = game.activate(from: NSRunningApplication.current, options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                MainActor.assumeIsolated { Runner.shared.moveWindowAsideForGame() }
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated { Runner.shared.bringGameForward(tries: tries - 1) }
        }
    }
    private func moveWindowAsideForGame() {
        guard gameRunning, (UserDefaults.standard.string(forKey: "afterGame") ?? "restore") != "none",
              let w = window, w.isVisible, !w.isMiniaturized else { return }
        w.miniaturize(nil)
    }
    func gameEnded() {
        if let hint = restartHint {   // 이미 껐으니 껐다 켜라는 말은 필요 없어요
            restartHint = nil
            if notice == hint { notice = nil; noticeActions = [] }
        }
        if shaderWarming { return }   // 셰이더 미리 데우기가 닫은 게임이에요: 런처를 끄거나 창을 바꾸지 않아요
        switch UserDefaults.standard.string(forKey: "afterGame") ?? "restore" {
        case "quit": NSApp.terminate(nil)
        case "restore": showMainWindow()
        default: break
        }
    }
}
