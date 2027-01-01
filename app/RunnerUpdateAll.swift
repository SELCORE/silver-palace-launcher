// Runner: the one update button. The launcher, Wine and the game in turn (UpdateAll.swift), what each step runs, and the card with the result.
import SwiftUI

extension Runner {
    // MARK: 한 번에 업데이트
    /// The button is doing its work: nothing starts by itself meanwhile (pre-start, patch check, shader warm-up, auto update).
    var updatingAll: Bool { updateAll?.active ?? false }
    var updateHolds: Bool { updateAll?.holds ?? false }
    var updateAllBlocked: Bool { updateBlocked || updatingAll || fixing || homeMissing || !loaded }

    /// First only looks. A running game is asked about once, and only when there is something to put in.
    func updateEverything() {
        guard !updateAllBlocked else { return }
        lastError = nil; lastErrorKey = nil
        var u = UpdateAll(); u[.launcher] = .working; updateAll = u
        let shown = newVersion   // a version the player went back from only goes in when they looked for it themselves
        lastUpdateCheck = Date()
        run(["check-update", "--app", appPath], quiet: true) { out, _ in
            let found = Runner.parse(out)["update"] ?? "unknown"
            self.refresh {   // the check may have brought another Wine (beta), and the game may have been started
                let held = found == UserDefaults.standard.string(forKey: "skippedUpdate") && found != shown
                let new = !["none", "unknown"].contains(found) && !held
                guard self.gameRunning, new || self.runtimeUpdate else { self.beginUpdateAll(found, held: held, stop: ["--stop-wine"]); return }
                self.updateAll = nil   // the player may just close the question
                self.closingWine { self.beginUpdateAll(found, held: held, stop: $0) }
            }
        }
    }
    private func beginUpdateAll(_ found: String, held: Bool, stop: [String]) {
        var u = UpdateAll(); u[.launcher] = .working; updateAll = u
        switch found {
        case "unknown": endPart(.launcher, .failed(String(localized: "업데이트를 확인하지 못했어요. 잠시 뒤에 다시 해 보세요.")), stop)
        case "none": endPart(.launcher, .newest, stop)
        case _ where held: endPart(.launcher, .skipped(String(localized: "되돌린 버전(v\(found))이라 그대로 뒀어요")), stop)
        default:
            startUpdate(stop: stop, restarting: { self.updateAll?.restarts(as: found) }) { ok in   // comes back only when the app stays open
                self.endPart(.launcher, ok ? .newest : .failed(self.takeError()), stop)
            }
        }
    }
    /// The reason goes into its line of the card, not into the red line as well.
    private func takeError() -> String {
        defer { lastError = nil; lastErrorKey = nil }
        return lastError ?? String(localized: "자세한 진행은 ‘기록’에서 볼 수 있어요")
    }
    private func endPart(_ p: UpdateAll.Part, _ s: UpdateAll.State, _ stop: [String]) {
        guard updateAll != nil else { return }
        updateAll?[p] = s
        logLine(partName(p) + ": " + partText(p, s))
        guard let next = updateAll?.next else { return }
        refresh { if next == .wine { self.updateAllWine(stop) } else { self.updateAllGame() } }
    }
    private func updateAllWine(_ stop: [String]) {
        guard updateAll?.wine == .waiting else { return }
        updateAll?[.wine] = .working
        guard runtimeOK else { return endPart(.wine, .skipped(String(localized: "아직 설치하지 않았어요")), stop) }
        if runtimeCustom { return endPart(.wine, .skipped(String(localized: "직접 깐 Wine이에요. 런처가 알아서 바꾸지 않아요.")), stop) }
        if status["runtime_held"] == "1" { return endPart(.wine, .skipped(String(localized: "Wine을 되돌려 둔 상태예요. 이 런처 판의 새 Wine으로 알아서 바꾸지 않아요.")), stop) }
        guard runtimeUpdate else { return endPart(.wine, .newest, stop) }
        runtimeUpdateTried = true
        updateRuntime(stop: stop, tell: false) { ok in
            self.endPart(.wine, ok ? .updated(CompareRow.build(of: self.runtimeLatest)) : .failed(self.takeError()), stop)
        }
    }
    private func updateAllGame() {
        guard updateAll?.game == .waiting else { return }
        updateAll?[.game] = .working
        if launcher.isEmpty || game.isEmpty { return endPart(.game, .skipped(String(localized: "아직 설치하지 않았어요")), []) }
        if gameRunning { return endPart(.game, .skipped(String(localized: "게임이 켜져 있어서 확인하지 않았어요")), []) }
        warmBlocked = false
        // a patch that was cut off goes on where it stopped, the official launcher doesn't do that by itself
        let cutOff = dlResumable
        run(cutOff ? ["download-resume"] : ["game-update", "--check"]) { _, ok in
            guard self.updateAll?.game == .working else { return }   // Game Start came first
            if !ok { return self.endPart(.game, .failed(self.takeError()), []) }
            if cutOff { self.poll(); return self.endPart(.game, .downloading, []) }
            self.gameUpdateWatch = GameUpdateWatch(); self.poll()
        }
    }
    /// After every download-status, and when Game Start is pressed.
    func watchGameUpdate(playing: Bool = false) {
        if updateAll?.game == .downloading, dlState == "done" { updateAll?[.game] = .updated("") }
        guard updateAll?.game == .working else { gameUpdateWatch = nil; return }
        if playing || gameRunning {
            gameUpdateWatch = nil
            return endPart(.game, .skipped(String(localized: "게임이 켜져 있어서 확인하지 않았어요")), [])
        }
        guard let answer = gameUpdateWatch?.saw(state: dlState, launcherUp: launcherRunning), answer != .wait else { return }
        gameUpdateWatch = nil
        switch answer {
        case .downloading: endPart(.game, .downloading, [])
        case .nothingNew:
            endPart(.game, .newest, [])
            // it stays for the next Game Start, paused, as if it had been pre-started
            if windowOpen, settings["launcher_warm"] != "0" { run(["launcher-warm", String(ProcessInfo.processInfo.processIdentifier)], quiet: true) { _, _ in self.poll() } }
        case .closed, .tooLong: endPart(.game, .failed(String(localized: "공식 실행기가 답하지 않아서 확인하지 못했어요")), [])
        case .wait: break
        }
    }

    // MARK: 런처가 바뀐 뒤 이어서
    /// Before anything else at start, so that nothing begins by itself before the rest had its turn.
    func loadUpdateAll() { updateAll = UpdateAll.saved() }
    /// `result`: what the swap left behind. True: this app goes on with an update from before the restart.
    func continueUpdateAll(result: String?) -> Bool {
        guard updatingAll, var u = updateAll else { return false }
        u.goOn(version: appVersion, result: result, .init(
            unknown: String(localized: "새 런처로 바뀌지 않았어요"),
            wentBack: { String(localized: "v\($0)이 켜지지 않아서 v\($1)로 되돌렸어요") },
            cutOff: String(localized: "하는 도중에 런처가 꺼졌어요"),
            reason: { L10n.lookup($0.trimmingCharacters(in: .whitespaces)) }))
        updateAll = u
        logLine(partName(.launcher) + ": " + partText(.launcher, u.launcher))
        // the game was closed before the restart. One that runs now was started since then, so it isn't ours to close
        refresh { if self.updateAll?.wine == .waiting { self.updateAllWine(["--stop-wine"]) } else { self.updateAllGame() } }
        return true
    }

    // MARK: 결과 카드의 글
    func partName(_ p: UpdateAll.Part) -> String {
        switch p { case .launcher: String(localized: "런처"); case .wine: "Wine"; case .game: String(localized: "게임") }
    }
    func partText(_ p: UpdateAll.Part, _ s: UpdateAll.State) -> String {
        switch s {
        case .waiting: String(localized: "차례를 기다리는 중")
        case .working: p == .wine && busy ? String(localized: "바꾸는 중…") : String(localized: "확인하는 중…")
        case .updated(let v): v.isEmpty ? String(localized: "업데이트를 다 받았어요") : String(localized: "새 버전으로 바꿨어요: \(v)")
        case .newest: p == .game ? String(localized: "새로 받을 게 없어요")
            : String(localized: "이미 최신이에요: \(p == .launcher ? appVersion : CompareRow.build(of: status["runtime"] ?? ""))")
        case .downloading: dlResumable ? String(localized: "받기가 멈췄어요") : String(localized: "새 버전을 받고 있어요. 진행은 아래 카드에 보여요")
        case .skipped(let why), .failed(let why): why
        }
    }
    var updateAllTitle: String {
        guard let u = updateAll else { return "" }
        if u.active { return String(localized: "차례로 업데이트하는 중") }
        if u.failed { return String(localized: "업데이트하지 못한 것이 있어요") }
        if u.game == .downloading { return String(localized: "게임 받는 중") }
        return u.changed ? String(localized: "업데이트를 마쳤어요") : String(localized: "바꿀 것이 없어요")
    }
}

/// The card over the art: one line for each part, what went in, what didn't and why.
struct UpdateAllCard: View {
    @ObservedObject var r: Runner
    var body: some View {
        if let u = r.updateAll {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 10) {
                    if u.active { ProgressView().controlSize(.small) }
                    else { Image(systemName: u.failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(u.failed ? Ink.waiting : Ink.ready) }
                    Text(verbatim: r.updateAllTitle).font(.system(size: 12.5, weight: .bold)).lineLimit(1)
                    Spacer(minLength: 12)
                    if u.failed && !u.active {
                        Button("다시 시도") { r.updateEverything() }.disabled(r.updateAllBlocked)
                        Button("문제 보고…") { r.makeReport() }.buttonStyle(.link).tint(.white.opacity(0.85))
                    }
                    if !u.active {
                        Button { r.updateAll = nil } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                            .buttonStyle(.plain).foregroundStyle(.white.opacity(0.7)).help("닫기")
                    }
                }
                ForEach(UpdateAll.Part.allCases, id: \.self) { line($0, u[$0]) }
            }
            .controlSize(.small)
            .frame(width: 440, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Ink.well.opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
    }
    private func line(_ p: UpdateAll.Part, _ s: UpdateAll.State) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol(s)).font(.system(size: 10)).foregroundStyle(color(s)).frame(width: 14)
            Text(verbatim: r.partName(p)).font(.system(size: 11.5, weight: .semibold)).fixedSize()
            Text(verbatim: r.partText(p, s)).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.75))
                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func symbol(_ s: UpdateAll.State) -> String {
        switch s {
        case .waiting: "circle.dotted"
        case .working: "arrow.triangle.2.circlepath"
        case .updated, .newest: "checkmark"
        case .downloading: "arrow.down"
        case .skipped: "minus"
        case .failed: "xmark"
        }
    }
    private func color(_ s: UpdateAll.State) -> Color {
        switch s {
        case .updated, .newest, .downloading: Ink.ready
        case .failed: Ink.waiting
        default: .white.opacity(0.6)
        }
    }
}
