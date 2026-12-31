// Runner: Silver Wine (update, go back, arm64) and the official launcher that waits hidden in the background.
import SwiftUI

extension Runner {
    // MARK: 공식 실행기 미리 켜 두기
    /// While the window is open, keeps the hidden official launcher pre-started so Game Start only has to press its
    /// Start button (setting launcher_warm). Checked on every poll: it starts one when none runs and the game could
    /// start right now, at most once a minute. silverctl pauses it once its update check is done, and quits it when
    /// the window closes or this app quits (it watches the app's pid).
    func tryWarm() {
        // Only with the game fully there ("done"): a half-finished download left behind would keep the launcher busy
        // and Game Start greyed out.
        guard windowOpen, !warmBlocked, playRetry == nil, canPlay, !launcherRunning, dlState == "done", settings["launcher_warm"] != "0",
              !(runtimeUpdate && !runtimeUpdateTried), warmTried.timeIntervalSinceNow < -60 else { return }
        warmTried = Date()
        run(["launcher-warm", String(ProcessInfo.processInfo.processIdentifier)], quiet: true) { _, _ in self.poll() }
    }
    func windowOpened() {
        windowOpen = true; windowOpenedAt = Date(); warmBlocked = false; tryWarm(); tryAutoUpdate()
        pollDue()   // closed, the state may be up to 30 s old
    }

    // MARK: 게임 패치 자동 확인
    static let patchCheckKey = "autoPatchCheck"
    static let patchCheckInterval: TimeInterval = 6 * 3600
    static let maintPatchCheckInterval: TimeInterval = 15 * 60   // 새 점검 공지를 본 뒤 12시간 동안
    /// Window closed but the app still running (menu bar icon): every 6 hours, on AC power, opens the hidden official
    /// launcher once so it downloads a patch if there is one (it quits by itself after 5 minutes when there is
    /// nothing to get). With the window open the pre-started launcher already checks.
    func tryPatchCheck() {
        let d = UserDefaults.standard
        guard !windowOpen, !updatingAll, let closed = windowClosedAt, closed.timeIntervalSinceNow < -60,
              d.object(forKey: Self.patchCheckKey) as? Bool ?? true, canPlay, !launcherRunning,
              dlState == "done", !wineBusy, Power.onAC,
              Date().timeIntervalSince1970 - d.double(forKey: "lastPatchCheck") > (maintWatching ? Self.maintPatchCheckInterval : Self.patchCheckInterval) else { return }
        d.set(Date().timeIntervalSince1970, forKey: "lastPatchCheck")
        run(["game-update"], quiet: true) { _, _ in self.poll() }
    }
    /// Closing the launcher window without a game quits a pre-started official launcher too.
    func windowClosed() {
        windowOpen = false; windowClosedAt = Date()
        run(["launcher-quit", "--warm"], quiet: true) { _, _ in self.poll() }
    }
    /// Stops every Wine process, the game too. No pre-start until the window opens again.
    /// 처음 준비가 도는 동안에는 끄지 않아요: Windows 환경을 만들다 끊기면 망가져요 (이슈 #17). 걸렸을 때는 끌 수 있게 15분까지만 막아요
    func stopWine() {
        if busy, lastCommand == "setup" || (lastCommand == "install-all" && installStep?.hasPrefix("1/") == true), Date().timeIntervalSince(runStarted) < 900 {
            showNotice(String(localized: "Windows 환경을 만드는 중이에요. 중간에 끊으면 망가질 수 있어서, 끝날 때까지 1~2분 기다려 주세요."), actions: [])
            return
        }
        warmBlocked = true; run(["stop"])
    }
    /// 기본/저사양/arm64 Wine을 고르면 설정을 바꾸고 그 Wine으로 그 자리에서 바꿔요 (받은 압축 파일이 있으면 그걸 써요).
    /// 새 Wine을 못 받으면 쓰던 Wine이 그대로 남아서, 고른 값도 원래대로 돌려요.
    /// 저사양 호환: 문제가 잦은 그래픽 기능을 끄고 가벼운 값으로 한 번에 바꿔요. 끄면 켜기 전 값으로 돌려요.
    /// 저사양 Wine이 준비돼 있으면 그것도 바꿔 끼워요 (내려받기가 있어서 silverctl이 알려 주면 여기서 해요).
    func setLowSpec(_ on: Bool) {
        status["low_spec"] = on ? "1" : "0"
        run(["low-spec", on ? "on" : "off"]) { out, ok in
            guard ok else { self.refresh(); return }
            let m = Runner.parse(out)
            if let f = m["runtime_suggest"], f != (self.status["runtime_flavor"] ?? "standard") {
                self.setRuntimeFlavor(f)
            } else {
                self.refresh()
            }
            self.showNotice(on ? (m["preset"] == "quiet"
                                  ? String(localized: "저사양 호환을 켰어요. 게임 그래픽도 ‘조용히’로 바꿨어요.")
                                  : String(localized: "저사양 호환을 켰어요. 게임 그래픽은 게임을 한 번 켰다 끈 뒤에 ‘조용히’로 바꿀 수 있어요."))
                               : String(localized: "저사양 호환을 끄고 전에 쓰던 설정으로 돌렸어요."))
        }
    }
    func setRuntimeFlavor(_ f: String, then: (() -> Void)? = nil) {
        let old = status["runtime_flavor"] ?? "standard"
        guard f != old else { then?(); return }
        status["runtime_flavor"] = f
        run(["set", "runtime_flavor", f]) { _, ok in
            guard ok else { self.refresh(); then?(); return }
            self.updateRuntime { done in
                if !done { self.run(["set", "runtime_flavor", old], quiet: true) { _, _ in self.refresh() } }
                then?()
            }
        }
    }
    /// Before an update the user asked for: silverctl closes what is left of Wine and the official launcher by itself
    /// (--stop-wine). Only a running game is asked about first, because closing it loses what isn't saved.
    func closingWine(_ go: @escaping (_ stop: [String]) -> Void) {
        guard gameRunning else { go(["--stop-wine"]); return }
        showNotice(String(localized: "게임이 켜져 있어요. 계속하면 게임을 끄고 진행해요. 저장하지 않은 진행은 사라져요."),
                   action: String(localized: "게임 끄고 계속")) { go(["--stop-game"]) }
    }
    /// The buttons that put in this version's Silver Wine.
    func updateRuntimeNow() { closingWine { self.updateRuntime(stop: $0) } }
    /// Installs this version's Silver Wine in place of the current Wine (download, checksum, swap).
    /// tell: false when the update card says how it went.
    func updateRuntime(auto: Bool = false, stop: [String] = ["--stop-wine"], tell: Bool = true, then: ((Bool) -> Void)? = nil) {
        let expected = runtimeLatest
        run(["install-runtime"] + (auto ? [] : stop)) { out, ok in
            // 실행기가 막 켜지던 참이라 못 바꿨으면(12/20 베타 앱): 자동 시도는 알리지 않고 다음 새로고침 때 한 번 더 해요
            if !ok, auto, !self.runtimeUpdateRetried, self.lastErrorKey == "게임과 공식 실행기를 끈 뒤에 Wine을 바꿔 주세요." {
                self.runtimeUpdateRetried = true; self.runtimeUpdateTried = false; self.lastError = nil; self.lastErrorKey = nil
                then?(false); return
            }
            // 종류를 막 바꿨으면 상태의 이름이 아직 예전 것이라, 실제로 깔린 이름(runtime_name=)을 읽어요
            let line = out.split(separator: "\n").last { $0.hasPrefix("runtime_name=") }
            let latest = line.map { String($0.dropFirst("runtime_name=".count)) } ?? expected
            self.warmTried = .distantPast   // 바꾸려고 꺼 둔 공식 실행기를 바로 다시 미리 켜요
            // 실패하면 silverctl이 말한 진짜 이유를 같이 보여 줘요 (받기 말고도 실행기가 켜져 있거나 체크섬이 틀려도 실패해요)
            let why = self.lastError.map { String(localized: "Wine을 바꾸지 못했어요: \($0)") + " " + String(localized: "설정 > 고급에서 다시 해 볼 수 있어요.") }
            let text = ok ? String(localized: "Wine을 새 실버 와인으로 바꿨어요: \(latest)")
                          : why ?? String(localized: "새 Wine을 받지 못했어요. 설정 > 고급에서 다시 해 볼 수 있어요.")
            // 저절로 바꾼 건 잘 됐으면 기록에만 남겨요. 안 됐으면 그 판에 한 번만 알려요 (켤 때마다 다시 해 보거든요)
            if !tell { self.logLine(text) } else if !auto { self.showNotice(text) } else {
                self.logLine(text)
                if !ok {
                    if AskOnce.first("wineUpdate", expected) { self.showNotice(text) } else { self.lastError = nil; self.lastErrorKey = nil }
                }
            }
            then?(ok)
        }
    }

    // MARK: 업데이트 되돌리기 (런처, Wine)
    var runtimeRollbackName: String? { let v = status["runtime_rollback"] ?? ""; return v.isEmpty ? nil : v }
    func rollbackRuntime() {
        closingWine { stop in
            self.warmBlocked = true
            self.run(["runtime-rollback"] + stop) { out, ok in
                self.warmBlocked = false; self.warmTried = .distantPast
                if ok, let n = Runner.parse(out)["runtime_rolled"] {
                    self.showNotice(String(localized: "Wine을 \(n)(으)로 되돌렸어요. 이 판은 런처가 알아서 다시 바꾸지 않아요. 새 판이 나오면 다시 알려 줘요."))
                }
            }
        }
    }
    /// 업데이트한 지 사흘이 안 됐으면 멈춤·크래시 알림에 되돌리기 단추를 더해요
    func addRollbackOffer(_ text: inout String, _ actions: inout [(title: String, run: () -> Void)]) {
        let now = Date().timeIntervalSince1970, recent = 3 * 86400.0
        var any = false
        if let n = runtimeRollbackName, now - (Double(status["runtime_updated_at"] ?? "") ?? 0) < recent {
            actions.append((title: String(localized: "Wine 되돌리기 (\(n))"), run: { self.rollbackRuntime() })); any = true
        }
        if let v = rollbackVersion, now - UserDefaults.standard.double(forKey: "launcherUpdatedAt") < recent {
            actions.append((title: String(localized: "런처 v\(v)로 되돌리기"), run: { self.rollback() })); any = true
        }
        if let s = snapshotBefore, now - s.when.timeIntervalSince1970 < recent {
            actions.append((title: String(localized: "업데이트 전 Windows 환경으로 되돌리기"), run: { self.askRestoreSnapshot(s.id, s.when) })); any = true
        }
        if any { text += " " + String(localized: "최근 업데이트 뒤에 생긴 일이면 이전 버전으로 되돌려 볼 수 있어요.") }
    }
}
