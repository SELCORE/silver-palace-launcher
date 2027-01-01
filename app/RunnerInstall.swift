// Runner: installing the game, downloading it, and picking files by hand.
import SwiftUI
import UniformTypeIdentifiers

extension Runner {
    // MARK: 받기 카드의 글
    /// 받기 카드의 제목
    var downloadTitle: String {
        switch dlState {
        case "installing": return String(localized: "게임 파일을 푸는 중")
        case "stalled", "paused": return String(localized: "받기가 멈췄어요")
        case "scheduled": return String(localized: "받기 예약됨")
        default: return dlTarget.isEmpty || game.isEmpty ? String(localized: "게임 받는 중") : String(localized: "새 버전 \(dlTarget) 받는 중")
        }
    }
    /// 받기 카드의 설명 (받은 크기, 속도, 남은 시간)
    var downloadDetail: String {
        let gb = dl["gb"] ?? "0"
        switch dlState {
        case "stalled", "paused": return String(localized: "\(gb)GB에서 멈춰 있어요. 이어 받기를 누르면 공식 실행기에서 계속 받아요.")
        case "scheduled":
            let h = (dl["dl_hours"] ?? "").split(separator: "-").first.map(String.init) ?? "?"
            return String(localized: "정해 둔 시간에만 받아요. \(h)시가 되면 이어서 받아요 · \(gb)GB 받음")
        case "installing" where dl["bytes"] == "0":   // 받은 조각은 다 없어졌고 마무리하는 중이에요
            return String(localized: "공식 실행기가 받은 파일을 풀고 있어요. 끝날 때까지 기다려 주세요.")
        case "installing": return String(localized: "받은 파일을 게임 폴더에 풀고 있어요 · \(gb)GB 남음")
        default:
            var parts = [dlFraction == nil ? String(localized: "\(gb)GB 받음")
                : String(localized: "약 \(String(FirstDownload.gigabytes))GB 중 \(gb)GB 받음")]
            if dlSpeed.isQuiet { parts.append(String(localized: "새로 들어오는 게 없어서 기다리는 중")) }
            if let speed = dlSpeed.bytesPerSecond {
                let mb = max(0.1, speed / 1_048_576), mbText = String(format: mb < 9.95 ? "%.1f" : "%.0f", mb)
                parts.append(String(localized: "초당 \(mbText)MB"))
                if dlFraction != nil, let left = FirstDownload.left(dlBytes, bytesPerSecond: speed) {
                    parts.append(String(localized: "약 \(Fmt.duration(left)) 남음"))
                }
            }
            return parts.joined(separator: " · ")
        }
    }
    /// Download progress goes into the log as well: on every state change, and every 30 s while it downloads.
    func logDownload() {
        let st = dlState
        guard ["downloading", "installing", "stalled", "paused", "done"].contains(st), !(st == "done" && dlLogged.state.isEmpty) else {
            dlLogged.state = st; return
        }
        // 상태가 바뀔 때마다, 받는 중에는 30초마다 한 줄
        guard st != dlLogged.state || (st == "downloading" && dlLogged.at.timeIntervalSinceNow < -30) else { return }
        logLine(st == "done" ? String(localized: "게임을 다 받았어요") : st == "downloading" ? downloadTitle + dlVersions + " · " + downloadDetail : downloadDetail)
        dlLogged = (st, Date())
    }

    // MARK: 게임 받기와 설치
    /// 받기를 시작하는 명령(get-game, game-update)을 돌려요. silverctl이 남은 공간이 공식 PC 요구 사양보다 모자라다고 하면
    /// (space_short=남은|필요|요구 사양 GiB) 알리고, ‘그래도 받기’를 누르면 공간 검사 없이(--force) 다시 해요.
    private func runDownload(_ args: [String], then: @escaping (String, Bool) -> Void) {
        run(args) { out, ok in
            then(out, ok)
            let n = (Runner.parse(out)["space_short"] ?? "").split(separator: "|").map(String.init)
            guard n.count == 3 else { return }
            self.showNotice(String(localized: "저장 공간이 모자라요. 남은 공간은 \(Fmt.bytes(n[0]))인데 게임을 받으려면 \(Fmt.bytes(n[1]))가 필요해요 (공식 PC 요구 사양 \(n[2])GiB). 공간을 비우거나 설정 > 저장 공간에서 외장 디스크로 옮겨 주세요.") + self.heldSpaceText(snapshots: Int(Runner.parse(out)["space_snapshots"] ?? "") ?? 0),
                            actions: [(String(localized: "외장 SSD로 옮기기…"), { self.settingsTabRequest = .storage }),
                                      (String(localized: "그래도 받기"), { self.runDownload(args + ["--force"], then: then) })])
        }
    }
    /// 공식 실행기를 창 없이 띄워 게임을 받거나 패치해요
    func gameUpdate() {
        runDownload(["game-update"]) { out, ok in
            self.firstDownloadNotice(out, ok)
            self.poll()
        }
    }
    /// 받기가 바로 시작되지 않았으면 silverctl이 실행기 창을 열어 뒀어요. 사용자가 거기서 마저 진행해요
    private func firstDownloadNotice(_ out: String, _ ok: Bool) {
        guard ok && out.contains("first_download=manual") else { return }
        showNotice(String(localized: "공식 실행기 창을 열었어요. 거기서 설치 위치를 확인하고 게임 다운로드를 마저 진행해 주세요."),
                   action: String(localized: "실행기 보기")) { self.launcherWindow(true) }
    }
    /// 다운로드 단추: 공식 실행기가 없으면 설치 파일(다운로드 폴더에 없으면 공식 사이트에서 받아요)로 설치하고, 이어서
    /// 공식 실행기가 뒤에서 게임을 받아요. 설치는 끝났는데 실행 파일을 못 찾았으면 직접 고르게 물어요 (askExe).
    func getGame() {
        runDownload(["get-game"]) { out, ok in
            self.refresh { if ok && out.contains("launcher_missing=1") && !self.hasGame { self.askExe = true } }
            self.firstDownloadNotice(out, ok)
            self.poll()
        }
    }
    /// 단추 한 번 설치: 게임 실행 도구 준비 → 공식 실행기 설치 → 게임 받기를 이어서 해요 (silverctl install-all).
    /// 끝난 단계는 건너뛰고, 결과는 getGame과 같이 다뤄요 (공간 부족 알림, 실행 파일을 못 찾으면 askExe, 첫 받기 안내).
    /// 게임이 이미 있으면 준비만 하고 끝나요. Apple 사용권에 동의했으면 D3DMetal까지 받아요.
    func installAll() {
        runDownload(["install-all"] + licenseArgs) { out, ok in
            self.refresh { if ok && out.contains("launcher_missing=1") && !self.hasGame { self.askExe = true } }
            self.firstDownloadNotice(out, ok)
            self.poll()
        }
    }
    func installRosetta(then: ((Bool) -> Void)? = nil) {
        run(["install-rosetta"]) { _, ok in then?(ok) }
    }

    /// 게임을 처음 받는 데 더 필요한 공간과 게임이 놓일 볼륨의 남은 공간 (바이트, silverctl status). 게임이 깔려 있거나
    /// 공식 실행기가 떠 있으면 필요한 공간은 0이고, 남은 공간은 재지 않아요 (nil).
    var diskNeed: Int64 { Int64(status["disk_need"] ?? "") ?? 0 }
    var diskFree: Int64? { Int64(status["disk_free"] ?? "") }
    func launcherWindow(_ show: Bool) {
        warmBlocked = show
        run(["launcher-window", show ? "show" : "hide"], quiet: true) { _, _ in self.poll() }
    }
    func launcherQuit() { warmBlocked = true; run(["launcher-quit"], quiet: true) { _, _ in self.poll(); self.refresh() } }
    var driveC: String { (status["home"] ?? "") + "/prefix/drive_c" }

    // MARK: 파일 고르기와 동작
    func pick(folder: Bool, types: [UTType] = [], prompt: String, start: String? = nil) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = folder
        panel.canChooseFiles = !folder
        if !types.isEmpty { panel.allowedContentTypes = types }
        panel.message = prompt
        if let start, FileManager.default.fileExists(atPath: start) { panel.directoryURL = URL(fileURLWithPath: start) }
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
    static let exeType = UTType(filenameExtension: "exe") ?? .data

    /// 설치 파일을 돌리고, 끝나고도 실행 파일을 못 찾았으면 직접 고르게 물어요 (askExe).
    func install(_ path: String?) {
        var exe = path
        if exe == nil || exe!.isEmpty {
            exe = pick(folder: false, types: [Runner.exeType], prompt: String(localized: "받아 둔 실버 팰리스 설치 파일(.exe)"),
                       start: NSHomeDirectory() + "/Downloads")
        }
        guard let exe else { return }
        run(["install", exe]) { _, _ in self.refresh { if !self.hasGame { self.askExe = true } } }
    }
    func linkGame() {
        if let p = pick(folder: true, prompt: String(localized: "윈도우에서 받아 둔 실버 팰리스 폴더")) { importGame(p) }
    }
    func pickExe(_ kind: String) {
        let prompt = kind == "game" ? String(localized: "게임 실행 파일(.exe)") : String(localized: "공식 실행기(.exe)")
        if let p = pick(folder: false, types: [Runner.exeType], prompt: prompt, start: driveC) { run(["set-exe", kind, p]) }
    }
    /// Apple 개발자 사이트의 내려받기 목록에서 GPTK(Evaluation environment for Windows games)를 찾아 줘요
    static let gptkPage = URL(string: "https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games")!
    func importGPTK() {
        // 처음 가져올 때 받은 디스크 이미지를 이미 열어 두었으면 고를 것 없이 거기서 가져와요
        // (다시 가져올 때는 새로 받은 파일을 고를 수 있게 늘 물어요)
        if !gptkOK, let v = (try? FileManager.default.contentsOfDirectory(atPath: "/Volumes"))?
            .first(where: { $0.hasPrefix("Evaluation environment for Windows games") }) {
            run(["gptk-import", "/Volumes/" + v])
            return
        }
        if let p = pick(folder: false, types: [UTType(filenameExtension: "dmg") ?? .diskImage],
                        prompt: String(localized: "Evaluation environment for Windows games 디스크 이미지"), start: NSHomeDirectory() + "/Downloads") {
            run(["gptk-import", p])
        }
    }
}
