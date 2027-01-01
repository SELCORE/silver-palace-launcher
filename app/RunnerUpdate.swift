// Runner: finding, downloading and installing a new launcher, and going back to the one before.
import SwiftUI

extension Runner {
    // MARK: 새 런처 확인
    /// 켤 때마다 GitHub 릴리스에 새 런처가 있는지 봐요 (설정에서 끌 수 있어요). force면 결과를 알려 줘요.
    func checkUpdate(force: Bool = false) {
        if !force && !autoUpdateOn { return }
        lastUpdateCheck = Date()
        run(["check-update", "--app", appPath], quiet: true) { out, _ in
            let info = Runner.parse(out)
            let u = info["update"] ?? "unknown"
            // 확인하지 못했으면(네트워크, GitHub 제한) 보이던 배너를 그대로 둬요
            if u != "unknown" {
                var v: String? = u == "none" ? nil : u
                // 되돌린 버전은 저절로 다시 권하지 않아요 (설정에서 직접 확인하면 보여요)
                if !force, let x = v, x == UserDefaults.standard.string(forKey: "skippedUpdate") { v = nil }
                self.latestUpdate = v
                self.latestQuiet = v != nil && info["update_quiet"] == "1"
                if force { self.newVersion = v } else { self.showUpdateBanner() }
                if !force { self.prepareUpdate() }
            }
            if force {
                if u == "none" { self.showNotice(String(localized: "최신 버전이에요 (v\(self.appVersion)).")) }
                else if u == "unknown" { self.showNotice(String(localized: "업데이트를 확인하지 못했어요. 잠시 뒤에 다시 해 보세요.")) }
            }
        }
    }

    // MARK: 런처 자동 업데이트
    static let autoInstallKey = "autoUpdateInstall"
    /// Hotfixes should reach people without a click, so look often (one small GitHub API call).
    static let updateCheckInterval: TimeInterval = 30 * 60
    static let autoUpdateMaxTries = 3
    func dismissUpdate() { dismissedUpdate = newVersion; newVersion = nil }
    var autoUpdateOn: Bool {
        let d = UserDefaults.standard
        return (d.object(forKey: "autoUpdateCheck") as? Bool ?? true) && (d.object(forKey: Self.autoInstallKey) as? Bool ?? true)
    }
    private func autoTries(_ v: String) -> Int {
        let d = UserDefaults.standard
        return d.string(forKey: "autoUpdateTried") == v ? d.integer(forKey: "autoUpdateTries") : 0
    }
    /// Downloading it, or swapping it in, failed 3 times: it won't get in by itself any more.
    func autoUpdateStuck(_ v: String) -> Bool {
        let d = UserDefaults.standard
        let fails = d.string(forKey: "autoUpdateFetchTried") == v ? d.integer(forKey: "autoUpdateFetchFails") : 0
        return autoTries(v) >= Self.autoUpdateMaxTries || fails >= Self.autoUpdateMaxTries
    }
    /// Banner for the new version. Small patches (0.4.5 -> 0.4.6) go in without one, unless auto update is off or
    /// stuck, because then nobody would get them. "Later" only hides the banner; the swap still happens.
    private func showUpdateBanner() {
        guard let v = latestUpdate, v != dismissedUpdate, !(latestQuiet && autoUpdateOn && !autoUpdateStuck(v)) else {
            newVersion = nil; return
        }
        newVersion = v
    }
    /// Remembers that the swap about to happen is a small patch, so the relaunched app doesn't talk about it.
    private func noteQuietSwap(_ v: String) {
        if latestQuiet { UserDefaults.standard.set(v, forKey: "autoUpdateQuiet") }
        else { UserDefaults.standard.removeObject(forKey: "autoUpdateQuiet") }
    }
    /// As soon as a new launcher is found, download and check it in the background (a few MB, fine during play), so
    /// the swap later takes a second and needs no network.
    private func prepareUpdate() {
        guard autoUpdateOn, let v = latestUpdate, v != preparedUpdate, !preparingUpdate, !updating else { return }
        preparingUpdate = true
        run(["self-update", "--app", appPath, "--prepare"], quiet: true) { out, _ in
            self.preparingUpdate = false
            let d = UserDefaults.standard
            if let p = Runner.parse(out)["update-prepared"] {
                d.removeObject(forKey: "autoUpdateFetchTried")
                if p == self.latestUpdate { self.preparedUpdate = p; d.set(p, forKey: "autoUpdatePrepared") }
            } else {
                d.set((d.string(forKey: "autoUpdateFetchTried") == v ? d.integer(forKey: "autoUpdateFetchFails") : 0) + 1, forKey: "autoUpdateFetchFails")
                d.set(v, forKey: "autoUpdateFetchTried")
                if self.newVersion == nil { self.showUpdateBanner() }
            }
            self.tryAutoUpdate()
        }
    }
    /// Swaps in a downloaded launcher by itself, only at moments it can't get in the way and only while nothing runs
    /// (no game, Game Start, download, launcher window, command):
    /// - right after the window opens (app start, or opened from the menu bar): restart with the window. Small patches
    ///   only do this when the last run already had it downloaded and couldn't swap it when it quit
    /// - while the window has been closed for a minute and the app only sits in the menu bar: restart without a window
    /// - when the app quits (installOnQuit): swap after it's gone, no restart
    /// The window is never restarted under the user's hands; then the banner says it swaps when closed.
    /// Each version is tried at most 3 times, 10 minutes apart, so a broken update doesn't loop.
    func tryAutoUpdate() {
        let d = UserDefaults.standard
        guard autoUpdateOn, !updatingAll, let v = latestUpdate, v == preparedUpdate, v != d.string(forKey: "skippedUpdate"), !updating,
              !busy, !gameRunning, !downloading, !launcherShown, !wineBusy, playRetry == nil else { return }
        let tries = autoTries(v)
        guard tries < Self.autoUpdateMaxTries, Date().timeIntervalSince1970 - d.double(forKey: "autoUpdateLastTry") > 600 else { return }
        let justOpened = windowOpen && windowOpenedAt.timeIntervalSinceNow > -60 && (!latestQuiet || preparedBefore == v)
        let menuBarOnly = !windowOpen && (windowClosedAt?.timeIntervalSinceNow ?? 0) < -60 && !launcherRunning
            && (d.object(forKey: "menuBarIcon") as? Bool ?? true)
        guard justOpened || menuBarOnly else { return }
        d.set(v, forKey: "autoUpdateTried"); d.set(tries + 1, forKey: "autoUpdateTries")
        d.set(Date().timeIntervalSince1970, forKey: "autoUpdateLastTry")
        startUpdate(background: menuBarOnly, auto: true)
    }
    /// Every 30 minutes (poll): look for a new launcher again, so a fix released while the app stays open shows up.
    func tryUpdateCheck() {
        guard lastUpdateCheck.timeIntervalSinceNow < -Self.updateCheckInterval, !busy, !gameRunning, !updatingAll else { return }
        checkUpdate()
    }

    /// Quits also while a sheet is open (the update window, the controller check, a settings code): by default macOS holds a
    /// quit back then, and an update would wait forever for this app to go away.
    static func quit() {
        for w in NSApp.windows { w.preventsApplicationTerminationWhenModal = false }
        NSApp.terminate(nil)
    }
    /// 새 런처를 받아 검사하고, 이 런처가 꺼지면 바꿔서 다시 열어요. background면 창 없이 다시 열어요.
    /// The Update button comes here through updateEverything. An update that starts by itself never closes something in use.
    /// restarting: right before the app quits. stays: it doesn't quit, true when there was nothing newer.
    func startUpdate(background: Bool = false, auto: Bool = false, stop: [String] = [], restarting: (() -> Void)? = nil, stays: ((Bool) -> Void)? = nil) {
        let pid = String(ProcessInfo.processInfo.processIdentifier)
        UserDefaults.standard.removeObject(forKey: "skippedUpdate")
        if auto, let v = latestUpdate { noteQuietSwap(v) } else { UserDefaults.standard.removeObject(forKey: "autoUpdateQuiet") }
        run(["self-update", "--app", appPath, "--wait-pid", pid] + (background ? ["--background"] : []) + stop, quiet: background) { out, ok in
            guard out.contains("update-ready=") else { stays?(ok); return }
            // 준비하는 몇 초 사이에 사람이 창을 열었거나 게임을 켰으면 끄지 않고 다음으로 미뤄요
            if background, self.windowOpen || self.busy || self.gameRunning || self.downloading || self.launcherShown || self.playRetry != nil {
                self.run(["update-cancel"], quiet: true)
                let d = UserDefaults.standard
                d.set(max(0, d.integer(forKey: "autoUpdateTries") - 1), forKey: "autoUpdateTries")   // 실패가 아니니 세지 않아요
                return
            }
            restarting?()
            self.updating = true; Self.quit()
        }
    }
    /// App quitting (Quit in the menu, Cmd-Q, window closed without the menu bar icon) with a downloaded launcher
    /// waiting: hand the swap to silverctl, which waits until this app is gone, swaps, and doesn't reopen it. Not
    /// at logout or shutdown, where macOS could stop the swap halfway.
    func installOnQuit() {
        guard autoUpdateOn, !updating, !poweringOff, let v = latestUpdate, v == preparedUpdate,
              v != UserDefaults.standard.string(forKey: "skippedUpdate"), autoTries(v) < Self.autoUpdateMaxTries,
              !gameRunning, !downloading else { return }
        updating = true
        noteQuietSwap(v)
        UserDefaults.standard.set(v, forKey: "autoUpdateOnQuit")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script, "self-update", "--app", appPath, "--wait-pid", String(ProcessInfo.processInfo.processIdentifier), "--on-quit"]
        // 이 앱이 먼저 꺼져도 계속 돌게 출력은 버려요 (읽는 쪽이 없으면 쓰다가 멈춰요)
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        Missed.log("start the launcher update at quit", p.run)
    }
    func noteWillPowerOff() { poweringOff = true }
    /// 지난 업데이트나 되돌리기 결과 (새로 켜진 런처가 읽어요)
    func readUpdateResult(then: (() -> Void)? = nil) {
        run(["update-result"], quiet: true) { out, _ in
            StartGuard().ready()
            let result = Runner.parse(out)["update_result"]
            let goesOn = self.continueUpdateAll(result: result)   // then its card says how the launcher went, and it looks for updates itself
            defer { if !goesOn { then?() } }
            guard let r = result else { return }
            let f = r.split(separator: " ", maxSplits: 2).map(String.init)
            let d = UserDefaults.standard
            let quiet = d.string(forKey: "autoUpdateQuiet"), onQuit = d.string(forKey: "autoUpdateOnQuit")
            d.removeObject(forKey: "autoUpdateQuiet"); d.removeObject(forKey: "autoUpdateOnQuit")
            if f.first == "fail", let v = onQuit {   // 끌 때 바꾸다 실패한 것도 세요 (3번이면 배너로 알려요)
                d.set(self.autoTries(v) + 1, forKey: "autoUpdateTries"); d.set(v, forKey: "autoUpdateTried")
            }
            switch f.first {
            // 알리지 않고 바꾼 작은 패치는 결과도 말하지 않아요
            case "ok":
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "launcherUpdatedAt")
                if !goesOn, f.count < 2 || f[1] != quiet { self.showNotice(String(localized: "v\(f.count > 1 ? f[1] : "?") 으로 업데이트했어요.")) }
            case "back":
                if f.count > 2 { UserDefaults.standard.set(f[2], forKey: "skippedUpdate") }
                if !goesOn { self.showNotice(String(localized: "v\(f.count > 1 ? f[1] : "?")로 되돌렸어요. 새 버전은 설정 > 일반에서 다시 받을 수 있어요.")) }
            case "fail":
                if quiet != nil || goesOn { return }
                let why = r.dropFirst(5).trimmingCharacters(in: .whitespaces)
                self.showNotice(String(localized: "업데이트하지 못했어요: \(L10n.lookup(why))"))
            default: break
            }
        }
    }
    /// 업데이트 전 런처가 남아 있으면 그 버전 (설정의 되돌리기 단추)
    func checkRollback() {
        run(["self-rollback", "--check"], quiet: true) { out, _ in
            let v = Runner.parse(out)["rollback"] ?? "none"
            self.rollbackVersion = v == "none" || v.isEmpty ? nil : v
        }
    }
    func rollback() {
        let pid = String(ProcessInfo.processInfo.processIdentifier)
        closingWine { stop in
            self.run(["self-rollback", "--app", self.appPath, "--wait-pid", pid] + stop) { out, _ in
                if out.contains("update-ready=") { self.updating = true; Self.quit() }
            }
        }
    }
    /// GitHub 릴리스의 변경 사항 (업데이트 창)
    func loadReleaseNotes() async {
        if AppChannel.isBeta { await loadBetaNotes(); return }
        guard let url = URL(string: "https://api.github.com/repos/SELCORE/silver-palace-launcher/releases/latest") else { return }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (d, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else {
            releaseNotes = String(localized: "변경 사항을 불러오지 못했어요.")
            return
        }
        let body = (j["body"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        releaseNotes = body.isEmpty ? String(localized: "변경 사항이 적혀 있지 않아요.") : body
        releaseURL = j["html_url"] as? String
        releaseVersion = (j["tag_name"] as? String).map { $0.hasPrefix("v") ? String($0.dropFirst()) : $0 }
    }
    /// 베타 앱: 베타 서버 목록(silverctl beta-code가 cache/beta-manifest.json에 받아 둬요)의 app.version과 app.notes
    func loadBetaNotes() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in run(["beta-code"], quiet: true) { _, _ in c.resume() } }
        let f = AppChannel.home.appendingPathComponent("cache/beta-manifest.json")
        guard let d = try? Data(contentsOf: f), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let app = j["app"] as? [String: Any] else {
            releaseNotes = String(localized: "변경 사항을 불러오지 못했어요.")
            return
        }
        let body = (app["notes"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        releaseNotes = body.isEmpty ? String(localized: "변경 사항이 적혀 있지 않아요.") : body
        releaseURL = nil
        releaseVersion = app["version"] as? String
    }
}
