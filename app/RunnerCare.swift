// Runner: the check-up, Fix Automatically, repair, the game file check and what this Mac can do.
import SwiftUI

extension Runner {
    // MARK: 게임 파일 검사 (읽기만 해요. 고치기는 공식 실행기의 복구)
    func gameCheck() {
        run(["game-check"]) { out, _ in
            var lines: [String] = []
            var result = "ok"
            for l in out.split(separator: "\n") where l.hasPrefix("gc=") || l.hasPrefix("gc_result=") {
                if l.hasPrefix("gc_result=") { result = String(l.dropFirst(10)); continue }
                let f = l.dropFirst(3).split(separator: "|", maxSplits: 2).map(String.init)
                guard f.count == 3, f[1] != "ok" else { continue }
                lines.append("• " + Runner.gameCheckText(f[0], f[2]))
            }
            let repair: (title: String, run: () -> Void) = (title: String(localized: "공식 실행기에서 복구"), run: { self.openOfficialRepair() })
            if result == "ok" {
                self.showNotice(String(localized: "겉으로 보이는 문제는 없어요. 그래도 게임이 튕기거나 화면이 깨지면 공식 실행기의 복구로 파일을 하나하나 검사해서 깨진 것만 다시 받을 수 있어요."),
                                actions: [repair, (title: String(localized: "닫기"), run: {})])
            } else {
                self.showNotice(String(localized: "게임 파일에서 문제를 찾았어요:") + "\n" + lines.joined(separator: "\n") + "\n\n"
                                + String(localized: "공식 실행기의 복구로 깨진 파일만 다시 받을 수 있어요. 런처는 게임 파일을 직접 지우거나 받지 않아요."),
                                actions: [repair, (title: String(localized: "닫기"), run: {})])
            }
        }
    }
    static func gameCheckText(_ item: String, _ v: String) -> String {
        switch item {
        case "exe": return String(localized: "게임 실행 파일이 없어요")
        case "paks": return String(localized: "게임 데이터(Paks) 폴더가 없거나 비어 있어요")
        case "empty": return String(localized: "크기가 0인 게임 데이터 파일: \(v)")
        case "partial": return String(localized: "받다 만 업데이트 조각이 남아 있어요 (\(v)개). ‘이어 받기’나 공식 실행기의 복구로 마저 받아요.")
        case "space": return String(localized: "디스크 자리가 \(v) GB밖에 안 남았어요. 업데이트를 받으려면 더 비워 주세요.")
        default: return item + " " + v
        }
    }
    /// 공식 실행기 창을 열어 그 실행기의 복구(파일 검사)를 쓰게 해요. 우리는 누르지 않아요: 단추 자리가 판마다 다를 수 있어요
    func openOfficialRepair() {
        warmBlocked = false
        run(["game-update", "--show", "--force"]) { _, ok in
            self.poll()
            guard ok else { return }
            self.showNotice(String(localized: "공식 실행기 창을 열었어요. 실행기의 설정 메뉴에서 ‘복구’(파일 검사)를 눌러 주세요. 파일을 모두 검사하고 깨진 파일만 다시 받아요. 게임 타이틀 화면의 ‘복구’ 단추도 같은 일을 해요."))
        }
    }

    // MARK: 맥 사양 진단과 추천 설정
    func macCheck(then: (() -> Void)? = nil) {
        run(["mac-check"], quiet: true) { out, _ in self.macSpec = Runner.parse(out); then?() }
    }
    /// then은 넣기가 끝난 뒤에(실패해도) 불러요. Wine 종류를 바꿔 끼우게 되면 그것까지 끝난 뒤예요
    func applyMacCheck(quietly: Bool = false, then: (() -> Void)? = nil) {
        run(["mac-check", "--apply"], quiet: quietly) { out, ok in
            guard ok else { self.refresh(); then?(); return }
            let m = Runner.parse(out)
            if let f = m["runtime_suggest"], f != (self.status["runtime_flavor"] ?? "standard"), self.wineReady {
                self.setRuntimeFlavor(f, then: then)
            } else {
                self.refresh()
                then?()
            }
            if !quietly { self.showNotice(String(localized: "이 맥에 맞춘 추천 설정을 넣었어요. 설정에서 하나씩 다시 바꿀 수 있어요.")) }
        }
    }

    // MARK: 고치기
    /// 고치기: 남은 Wine 프로세스를 끄고 Wine, Windows 환경 설정, 그래픽 파일을 다시 맞춰요 (게임 파일은 그대로)
    func repair() {
        warmBlocked = true
        run(["repair"]) { _, ok in
            self.warmBlocked = false
            if ok { self.showNotice(String(localized: "다 고쳤어요. 하던 걸 다시 해 보세요. 그래도 안 되면 ‘문제 보고…’로 알려 주세요.")) }
        }
    }

    // MARK: 한 번에 점검, 자동으로 고치기
    /// 한 번에 점검: Wine, 게임 파일, 남은 공간, 공식 실행기 상태를 읽기만 해요
    func diagnose() {
        diagnosing = true
        run(["diagnose"], quiet: true) { out, _ in
            self.diagnosis = out.split(separator: "\n").compactMap { DiagItem(line: String($0)) }
            self.diagnosing = false
        }
    }
    /// 자동으로 고치기: 점검(diagnose)하고, 고칠 수 있는 건 알맞은 순서로 이어서 고친 뒤 다시 점검해서 결과를 알려요.
    /// 순서: Rosetta → (없으면) 게임 실행 도구 준비 또는 (오래됐으면) 새 실버 와인 → 런처 고치기(남은 프로그램 끄기, 설정과
    /// 그래픽 파일 다시 맞추기) → 멈춘 받기 이어 받기. 하나라도 실패하면 거기서 멈추고, 그 오류의 해결 단추가 남아요.
    /// 직접 해야 하는 것(디스크 연결, 인터넷, 공간, macOS 업데이트)은 마지막 알림에 적어요. 게임 파일은 건드리지 않아요.
    func autoFix() {
        guard !busy, !fixing else { return }
        if gameRunning { showNotice(String(localized: "게임을 끈 뒤에 다시 눌러 주세요.")); return }
        fixing = true
        warmBlocked = true   // 고치는 동안 공식 실행기를 미리 켜지 않아요 (Wine 바꾸기와 고치기를 막아요)
        diagnosing = true
        run(["diagnose"], quiet: true) { out, _ in
            let items = out.split(separator: "\n").compactMap { DiagItem(line: String($0)) }
            self.diagnosis = items; self.diagnosing = false
            func bad(_ id: String) -> DiagItem? { items.first { $0.id == id && $0.state != "ok" } }
            if bad("disk") != nil {
                self.fixing = false; self.warmBlocked = false
                self.showNotice(String(localized: "데이터 폴더가 있는 디스크가 연결되어 있지 않아요. 디스크를 연결한 뒤 다시 눌러 주세요."))
                return
            }
            var steps: [(@escaping (Bool) -> Void) -> Void] = []
            if bad("rosetta") != nil { steps.append { done in self.installRosetta(then: done) } }
            let needSetup = bad("runtime")?.state == "fail" || bad("prefix") != nil
            if needSetup {
                steps.append { done in self.run(["setup"] + self.licenseArgs) { _, ok in done(ok) } }
            } else {
                // 받는 중(멈췄거나 예약을 기다리는 중도)에는 silverctl이 고치기와 Wine 바꾸기를 막아요. 건너뛰고 이어 받기로 넘어가요.
                // 고치기가 공식 실행기를 꺼 두어서 그다음 새 실버 와인으로 바꾸기가 막히지 않아요
                if !self.downloading {
                    steps.append { done in self.run(["repair"]) { _, ok in done(ok) } }
                    if bad("runtime")?.state == "warn" && !self.runtimeCustom {
                        steps.append { done in self.updateRuntime(then: done) }
                    }
                }
            }
            if bad("download") != nil { steps.append { done in self.run(["download-resume"]) { _, ok in self.poll(); done(ok) } } }
            var manual: [String] = []
            if bad("network") != nil { manual.append(String(localized: "인터넷 연결을 확인해 주세요.")) }
            if bad("space")?.state == "fail" { manual.append(String(localized: "저장 공간을 비우거나 설정 > 저장 공간에서 외장 디스크로 옮겨 주세요.") + self.heldSpaceText()) }
            if bad("macos") != nil { manual.append(String(localized: "macOS를 최신으로 업데이트하면 더 잘 돌아요.")) }
            let noGame = bad("game") != nil && bad("launcher") != nil
            let finish = {
                self.diagnose()
                self.fixing = false; self.warmBlocked = false
                self.warmTried = .distantPast   // 고치느라 꺼 둔 공식 실행기를 바로 다시 미리 켜요
                var text = steps.isEmpty ? String(localized: "점검해 보니 고칠 게 없어요.") : String(localized: "다 고쳤어요. 하던 걸 다시 해 보세요.")
                if !manual.isEmpty { text += " " + String(localized: "직접 해 주세요:") + " " + manual.joined(separator: " ") }
                if noGame {
                    self.showNotice(text + " " + String(localized: "게임은 아직 설치되어 있지 않아요."),
                                    action: String(localized: "설치 시작")) { self.startInstall() }
                } else {
                    self.showNotice(text + " " + String(localized: "그래도 안 되면 ‘문제 보고…’로 알려 주세요."))
                }
            }
            self.autoFixStep(steps, 0, finish: finish)
        }
    }
    /// 자동으로 고치기의 단계를 차례로 돌려요. 하나가 실패하면 멈춰요 (그 오류 줄과 해결 단추가 남아요)
    private func autoFixStep(_ steps: [(@escaping (Bool) -> Void) -> Void], _ i: Int, finish: @escaping () -> Void) {
        guard i < steps.count else { return finish() }
        let step = steps[i]
        step { ok in
            if ok { self.autoFixStep(steps, i + 1, finish: finish) } else { self.fixing = false; self.warmBlocked = false }
        }
    }
}
