// Runner: after a crash, a GPU stall or too little memory: the cause, the fix on offer, safe mode.
import SwiftUI

extension Runner {
    // MARK: 꺼진 원인, 안전 모드
    /// 지난 판이 꺼진 원인 (silverctl crash_cause "<때> <원인>")을 한 번 알리고, 고칠 수 있으면 단추 하나로 고치게 해요.
    /// 런처가 닫혀 있던 동안의 일도 다음에 열 때 알려요 (사흘 안의 것만).
    func noteCrashCause(_ s: [String: String]) {
        let f = (s["crash_cause"] ?? "").split(separator: " ").map(String.init)
        let d = UserDefaults.standard
        guard f.count == 2, let t = Double(f[0]), t > d.double(forKey: "crashCauseSeen") else { return }
        d.set(t, forKey: "crashCauseSeen")
        // 같은 판을 두고 예전 알림(갑자기 꺼졌어요, GPU 멈춤)이 또 뜨지 않게 해요
        d.set(max(t, d.double(forKey: "crashSeen")), forKey: "crashSeen")
        d.set(max(t, d.double(forKey: "gpuCrashSeen")), forKey: "gpuCrashSeen")
        guard Date().timeIntervalSince1970 - t < 3 * 86400 else { return }
        cancelPlayRetry()
        var text: String
        var actions: [(title: String, run: () -> Void)] = []
        let report: (title: String, run: () -> Void) = (title: String(localized: "진단 보내기…"), run: { self.makeReport() })
        switch f[1] {
        case "rt":
            text = String(localized: "지난 게임은 레이 트레이싱 때문에 꺼졌어요. 그래픽 변환기(D3DMetal)가 레이 트레이싱 장면을 그리지 못하고 멈췄어요. 레이 트레이싱을 끌까요? 런처 설정과 게임 설정 파일에서 같이 꺼요.")
            actions = [(title: String(localized: "레이 트레이싱 끄기"), run: { self.crashFix("rt") }), report]
        case "oom":
            text = String(localized: "지난 게임은 메모리가 모자라서 꺼진 것 같아요. 다른 앱을 닫고 켜거나, 게임 안 그래픽 설정에서 해상도와 텍스처 품질을 낮춰 보세요.")
            actions = [(title: String(localized: "그래픽 설정 열기"), run: { self.settingsTabRequest = .graphics }), report]
        default:
            text = String(localized: "지난 게임이 갑자기 꺼졌어요. 남은 기록만으로는 원인을 알 수 없었어요. 또 꺼지면 안전 모드로 한 번 켜 보세요. 그 순간의 보고서는 런처가 떠 뒀어요.")
            actions = [(title: String(localized: "안전 모드로 게임시작"), run: { self.playSafe() }), report]
            addRollbackOffer(&text, &actions)
        }
        logLine(text)
        tellOnce(["rt", "oom"].contains(f[1]) ? "crash." + f[1] : "crash", text, actions)
    }
    /// 원인을 한 번에 고쳐요 (silverctl crash-fix)
    func crashFix(_ cause: String) {
        run(["crash-fix", cause], quiet: true) { out, ok in
            self.refresh()
            guard ok else { return }
            AskOnce.forget("crash." + cause)
            let later = (Runner.parse(out)["crash_fix"] ?? "").hasSuffix("later")   // 게임이 켜져 있어서 게임 설정 파일은 다음 게임시작 때 꺼요
            self.showNotice(later ? String(localized: "레이 트레이싱을 껐어요. 다음 게임시작부터 적용돼요.")
                                  : String(localized: "레이 트레이싱을 런처 설정과 게임 설정 파일에서 껐어요. 이제 게임시작을 눌러도 돼요."))
        }
    }
    /// 안전 모드가 평소와 다르게 끄는 것 가운데 지금 켜져 있는 것의 이름 (없으면 빈 목록: 안전 모드로 켜도 달라질 게 거의 없어요)
    var safeModeDiff: [String] {
        var a: [String] = []
        if settings["metal4"] == "1" && d3dmetalMajor >= 4 { a.append("Metal 4") }
        if settings["raytracing"] == "1" { a.append(String(localized: "레이 트레이싱")) }
        if (settings["metalfx"] ?? "1") != "0" { a.append("MetalFX") }
        if settings["fsr_metalfx"] == "1" { a.append(String(localized: "FSR 프레임 생성")) }
        if !(settings["env_vars"] ?? "").isEmpty { a.append(String(localized: "직접 넣은 환경 변수")) }
        return a
    }
    var safeRunning: Bool { gameRunning && status["safe_run"] == "1" }
    /// 안전 모드로 게임시작: 이번 한 판만 Metal 4, 레이 트레이싱, MetalFX, FSR 프레임 생성, 직접 넣은 환경 변수 없이 켜요 (설정은 그대로)
    func playSafe() {
        guard canPlay else { return }
        cancelPlayRetry()
        warmBlocked = false
        run(["play", "--safe"]) { out, ok in
            let res = Runner.parse(out)["play_result"] ?? ""
            if ok && (res == "ok" || res == "nogamewin") { self.startGameWatch() }
            self.refresh()
        }
    }
    /// 최근 하루 동안 보통 판이 두 번 넘게 잘못 끝났으면 (지난번에 고른 뒤로 센 것만) 그 횟수. 게임시작 때 안전 모드를 한 번 권해요
    var safeOfferCount: Int? {
        guard AskOnce.isNew("safeOffer", noticeAbout) else { return nil }   // 같은 Wine으로는 한 번만 권해요
        let ack = UserDefaults.standard.double(forKey: "safeOfferAck")
        let n = (status["bad_ends"] ?? "").split(separator: ",").filter { e in
            let f = e.split(separator: ":")
            guard f.count == 3, let t = Double(f[0]) else { return false }
            return t > ack && f[2] == "0"
        }.count
        return n >= 2 ? n : nil
    }
    /// 안전 모드 판이 끝났으면 한 번: 괜찮았으면 끈 채로 계속 쓸지 묻고, 그래도 꺼졌으면 그래픽 옵션 탓이 아닐 수 있다고 알려요
    func noteSafeResult(_ s: [String: String]) {
        let f = (s["safe_result"] ?? "").split(separator: " ").map(String.init)
        let d = UserDefaults.standard
        guard f.count == 3, let t = Double(f[0]), let secs = Int(f[1]), t > d.double(forKey: "safeResultSeen") else { return }
        d.set(t, forKey: "safeResultSeen")
        guard Date().timeIntervalSince1970 - t < 86400 else { return }
        if f[2] == "bad" {
            // 같은 판의 꺼진 원인 알림이 이미 떴을 수 있어서 덮지 않고 기록에만 남겨요
            let text = String(localized: "안전 모드에서도 게임이 잘못 꺼졌어요. 그래픽 옵션(Metal 4, 레이 트레이싱, MetalFX) 때문이 아닐 가능성이 커요. 진단을 보내 주면 원인을 찾는 데 도움이 돼요.")
            logLine(text)
            if notice == nil { tellOnce("safeBad", text, [(title: String(localized: "진단 보내기…"), run: { self.makeReport() })]) }
            return
        }
        let diff = safeModeDiff
        guard secs >= 180, !diff.isEmpty else { return }
        let names = diff.joined(separator: ", ")
        let text = String(localized: "안전 모드로는 \(Fmt.duration(secs)) 동안 문제없이 됐어요. 평소에 켜 둔 것(\(names)) 가운데 하나가 원인일 수 있어요. 이것들을 끈 채로 계속 쓸까요? 설정에서 언제든 다시 켤 수 있어요.")
        logLine(text)
        tellOnce("safeGood", about: noticeAbout + "|" + names, text, [
            (title: String(localized: "끈 채로 쓰기"), run: {
                self.run(["safe-keep"], quiet: true) { _, ok in
                    self.refresh()
                    if ok { self.showNotice(String(localized: "안전 모드의 그래픽 값을 설정에 넣었어요. 직접 넣은 환경 변수는 그대로 뒀어요.")) }
                }
            }),
            (title: String(localized: "원래대로 쓰기"), run: {}),
        ])
    }

    // MARK: 그래픽 멈춤과 메모리
    /// 그래픽 멈춤 뒤에 권하는 설정 끄기 단추: 지금 켜져 있는 것만, 멈춤과 엮인 순서대로 (Metal 4, MetalFX, FSR→MetalFX)
    func gpuStallFixes() -> [(title: String, run: () -> Void)] {
        var a: [(title: String, run: () -> Void)] = []
        if settings["metal4"] == "1" {
            a.append((title: String(localized: "Metal 4 끄기"), run: { self.turnOff("metal4", String(localized: "Metal 4를 껐어요. 다음 게임시작부터 Metal 3 방식으로 그려요.")) }))
        }
        if settings["metalfx"] != "0" {
            a.append((title: String(localized: "MetalFX 끄기"), run: { self.turnOff("metalfx", String(localized: "MetalFX를 껐어요. 다음에 게임을 켜면 게임 설정에서 안티에일리어싱을 TSR이나 FSR로 골라 주세요.")) }))
        }
        if settings["raytracing"] == "1" {   // 12/20 16:35 멈춤: 레이 트레이싱 판에서 D3DMetal이 "Unknown geometry type"으로 멈췄어요
            a.append((title: String(localized: "레이 트레이싱 끄기"), run: { self.turnOff("raytracing", String(localized: "레이 트레이싱을 껐어요. 다음 게임시작부터 적용돼요.")) }))
        }
        if settings["fsr_metalfx"] == "1" {
            a.append((title: String(localized: "FSR→MetalFX 끄기"), run: { self.turnOff("fsr_metalfx", String(localized: "FSR→MetalFX를 껐어요. 다음 게임시작부터 적용돼요.")) }))
        }
        return a
    }
    /// 마지막 판에서 맥 메모리가 거의 찼고 ‘그래픽 메모리 줄이기’가 꺼져 있으면 그걸 켜는 단추
    var memoryFix: (title: String, run: () -> Void)? {
        guard settings["vram_cap"] == "0", MemLow.parse(status["mem_low"]) != nil else { return nil }
        return (title: String(localized: "그래픽 메모리 줄이기 켜기"), run: {
            self.change("vram_cap", to: "1", String(localized: "그래픽 메모리 줄이기를 켰어요. 다음 게임시작부터 적용돼요. 설정 > 그래픽에서 다시 끌 수 있어요."))
        })
    }
    /// 노는 동안 맥 메모리가 거의 찼으면 한 번 알려요. 켤지는 사용자가 골라요. 그래픽 멈춤 띠나 알림이 이미 같은 단추를
    /// 보여 주는 판이면 따로 띄우지 않고, 다른 알림이 떠 있으면 그게 닫힌 뒤에 띄워요.
    func noteMemLow(_ s: [String: String]) {
        let d = UserDefaults.standard, now = Date().timeIntervalSince1970
        guard let fix = memoryFix,
              let low = MemLow.due(s["mem_low"], cap: settings["vram_cap"], seen: d.double(forKey: "memLowSeen"),
                                   shown: d.double(forKey: "memLowShown"), muted: d.bool(forKey: "memLowMuted"), now: now) else { return }
        if gpuStalled || (Double((s["gpu_crash"] ?? "").split(separator: " ").first ?? "") ?? 0) >= low.at {
            d.set(low.at, forKey: "memLowSeen")
            return
        }
        guard notice == nil else { return }
        d.set(low.at, forKey: "memLowSeen"); d.set(now, forKey: "memLowShown")
        let text = String(localized: "게임하는 동안 맥 메모리가 거의 찼어요 (게임이 쓴 메모리 \(Fmt.memory(low.mb * 1_048_576))). 브라우저 같은 다른 앱을 닫으면 여유가 생겨요. ‘16GB 맥 그래픽 메모리 줄이기’를 켜면 게임이 메모리를 덜 쓸 수 있어요. 대신 그림이 조금 흐려질 수 있고, 다음 게임시작부터 적용돼요.")
        logLine(text)
        showNotice(text, actions: [fix, (title: String(localized: "다시 알리지 않기"), run: { d.set(true, forKey: "memLowMuted") })])
        if gameRunning, GameAlerts.enabled {   // 게임이 화면을 덮고 있어서 런처 창은 안 보여요
            GameAlerts.post("mem-low", title: String(localized: "맥 메모리가 거의 찼어요"),
                            body: String(localized: "다른 앱을 닫아 보세요. 런처를 열면 그래픽 메모리를 줄이는 설정을 켤 수 있어요."))
        }
    }
    /// 게임이 멈칫거리기 쉬운 크기까지 커졌으면 껐다 켜라고 한 번 알려요. 게임을 끄는 단추는 두지 않아요: 싸우는 중일 수도 있어서
    /// 언제 끌지는 사용자가 골라요. 게임이 꺼지면 창도 거둬요 (gameEnded).
    func noteMemBig(_ s: [String: String]) {
        let d = UserDefaults.standard, now = Date().timeIntervalSince1970
        guard gameRunning, !shaderWarming, !gpuStalled, notice == nil,
              let big = MemBig.due(s["mem_big"], gameSince: Double(s["play_open"] ?? ""), seen: d.double(forKey: "memBigSeen"),
                                   shown: d.double(forKey: "memBigShown"), muted: d.bool(forKey: "memBigMuted"), now: now) else { return }
        d.set(big.at, forKey: "memBigSeen"); d.set(now, forKey: "memBigShown")
        let text = String(localized: "게임이 쓰는 메모리가 \(Fmt.memory(big.mb * 1_048_576))까지 늘었어요. 이쯤부터 가끔 1초 가까이 멈칫할 수 있어요. 쉬어 갈 때 게임을 껐다가 다시 켜면 메모리가 줄어요.")
        logLine(text)
        restartHint = text
        showNotice(text, actions: [(title: String(localized: "다시 알리지 않기"), run: { d.set(true, forKey: "memBigMuted") })])
        if GameAlerts.enabled { GameAlerts.post("mem-big", title: String(localized: "쉬어 갈 때 게임을 껐다 켜 보세요"), body: text) }
    }
}
