// Runner: shaders: getting ready in the first minutes, warming up ahead, the cache and its backups.
import SwiftUI
import UniformTypeIdentifiers

extension Runner {
    // MARK: 셰이더 준비
    /// 셰이더를 새로 만드는 판 (처음, 업데이트 뒤 첫 판): silverctl이 10초마다 재는 저장분 크기 (status shader_prep)
    var shaderPrep: (settled: Bool, totalMB: Int, grownMB: Int, lastMinMB: Int, long: Bool)? {
        guard gameRunning else { return nil }
        let f = (status["shader_prep"] ?? "").split(separator: " ").map(String.init)
        guard f.count == 5, let kb = Int(f[1]), let g = Int(f[2]), let m = Int(f[3]) else { return nil }
        return (f[0] == "settled", kb / 1024, max(0, g) / 1024, max(0, m) / 1024, f[4] == "1")
    }
    var shaderPrepLine: String? {
        guard let p = shaderPrep else { return nil }
        return p.settled ? String(localized: "셰이더 준비가 잦아들었어요 (이번 판에 \(String(p.grownMB)) MB)")
                         : String(localized: "셰이더 만드는 중 · 이번 판에 \(String(p.grownMB)) MB, 지난 1분 \(String(p.lastMinMB)) MB")
    }
    func noteShaderPrep() {
        guard let p = shaderPrep else { if !gameRunning { shaderPrepNoted = 0 }; return }
        if shaderPrepNoted == 0 {
            shaderPrepNoted = 1
            let body = p.long ? String(localized: "ARM64 Wine은 첫 준비가 20분 넘게 걸릴 수 있고, 그동안 많이 끊겨요. 고장이 아니에요. 타이틀 화면에 켜 두면 돼요. 한 번 만들어 두면 다음부터는 덜 끊겨요.")
                              : String(localized: "처음 몇 분은 화면이 끊길 수 있어요. 고장이 아니에요. 한 번 만들어 두면 다음부터는 덜 끊겨요.")
            logLine(String(localized: "셰이더를 만드는 중이에요") + ": " + body)
            if !RecordingMode.quietNow { GameAlerts.post("shader-prep", title: String(localized: "셰이더를 만드는 중이에요"), body: body) }
        }
        if p.settled && shaderPrepNoted == 1 {
            shaderPrepNoted = 2
            let body = String(localized: "지난 1분 동안 새로 만든 셰이더가 거의 없어요. 이제 덜 끊길 거예요. 새 지역에 가면 잠깐 다시 끊길 수 있어요.")
            logLine(String(localized: "셰이더 준비가 잦아들었어요") + ": " + body)
            if !RecordingMode.quietNow { GameAlerts.post("shader-prep", title: String(localized: "셰이더 준비가 잦아들었어요"), body: body) }
        }
    }

    // MARK: 셰이더 미리 데우기
    /// After an update (game patch, Wine, D3DMetal, macOS) silverctl says shader_warm_due=1. Setting shader_warm: ask
    /// (default) asks once per update, auto starts it by itself on AC power, off never. Only while the window is open
    /// and nothing else runs, so it never starts the game behind the user's back unless they chose auto.
    func tryShaderWarm() {
        let mode = settings["shader_warm"] ?? "ask"
        guard status["shader_warm_due"] == "1", playedGames > 0, mode != "off", !shaderWarmAsked, windowOpen, canPlay, !updatingAll, !wineBusy,
              playRetry == nil, dlState == "done", notice == nil, newVersion == nil else { return }
        shaderWarmAsked = true
        if mode == "auto" { if Power.onAC { startShaderWarm() }; return }   // 배터리면 묻지 않고, 다음에 런처를 켤 때 다시 봐요
        run(["shader-warm", "--skip"], quiet: true)   // 업데이트마다 한 번만 물어요: 닫기를 눌러도 물어본 거예요
        showNotice(String(localized: "업데이트가 있었어요. 첫 게임이 끊기지 않게 게임을 타이틀까지만 한 번 켰다가 닫아서 셰이더를 미리 만들어 둘까요? 2분쯤 걸리고, 그동안 게임 창이 잠깐 떠요. 로그인은 하지 않아요."), actions: [
            (title: String(localized: "미리 데우기"), run: { self.startShaderWarm() }),
            (title: String(localized: "이번엔 넘기기"), run: {}),
        ])
    }
    func startShaderWarm() {
        shaderWarming = true; warmBlocked = false
        run(["shader-warm"]) { out, ok in
            // 게임이 닫힌 걸 상태가 알아챌 때까지 (gameEnded가 런처 창을 건드리지 않게) 조금 더 둬요
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { MainActor.assumeIsolated { Runner.shared.shaderWarming = false } }
            if ok && out.contains("shader_warm=done") {
                self.showNotice(String(localized: "셰이더를 미리 데워 뒀어요. 이제 게임시작을 눌러도 돼요."))
            }
        }
    }

    // MARK: 셰이더 캐시 (D3DMetal, DXMT가 번역해 둔 게임 셰이더, macOS 캐시 폴더)
    func loadShaderInfo() {
        run(["shader-cache", "info"], quiet: true) { out, _ in
            var total: Int64 = 0, base: Int64 = 0, backup: String?
            if let t = Runner.parse(out)["shader_tag"] { self.shaderTag = t }
            for l in out.split(separator: "\n") {
                if l.hasPrefix("shader_cache="), let n = l.split(separator: "|").last.flatMap({ Int64($0) }) { total += n; if !l.hasPrefix("shader_cache=kosmickrisp|") { base += n } }
                if l.hasPrefix("shader_backup=") { backup = l.dropFirst("shader_backup=".count).split(separator: "|").first.map(String.init) }
            }
            self.shaderBytes = total; self.shaderBackupBytes = base; self.shaderBackup = backup
        }
    }
    func shaderCache(_ args: [String], done: String) {
        run(["shader-cache"] + args) { _, ok in
            self.loadShaderInfo()
            if ok { self.showNotice(done) }
        }
    }
    func exportShaders() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "SilverPalace-shaders-\(shaderTag.isEmpty ? "mac" : shaderTag).tar.gz"
        panel.message = String(localized: "셰이더 캐시를 저장할 곳")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        shaderCache(["backup", "--to", url.path], done: String(localized: "셰이더 캐시를 내보냈어요."))
    }
    func importShaders() {
        guard let p = pick(folder: false, prompt: String(localized: "이 런처에서 내보낸 셰이더 캐시 파일 (.tar.gz)")) else { return }
        shaderCache(["import", p], done: String(localized: "셰이더 캐시를 가져왔어요. 다음 게임시작부터 쓰여요."))
    }
}
