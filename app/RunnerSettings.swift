// Runner: reading and writing settings: switches, presets, game settings backups, profiles, accounts.
import SwiftUI

extension Runner {
    // MARK: 녹화 모드, 판별 비교
    /// 녹화 모드 (설정 rec_mode): 게임을 켤 때 HUD와 프레임 고정은 silverctl이, 커서 숨기기와 알림은 앱이 해요
    var recMode: Bool { settings["rec_mode"] == "1" }
    var recSummary: String {
        var a: [String] = []
        if let f = Int(settings["rec_fps"] ?? "60") { a.append(String(localized: "\(String(f)) FPS 고정")) }
        if (settings["rec_hud"] ?? "1") == "1" { a.append(String(localized: "HUD 보임")) }
        if RecordingMode.hideCursor { a.append(String(localized: "커서 숨김")) }
        if RecordingMode.quiet { a.append(String(localized: "알림 끔")) }
        return a.joined(separator: " · ")
    }

    func loadCompare() {
        run(["compare"], quiet: true) { out, _ in
            var g: [CompareRow] = [], s: [CompareRow] = []
            for line in out.split(separator: "\n") {
                if line.hasPrefix("cmp="), let r = CompareRow(group: String(line.dropFirst(4))) { g.append(r) }
                if line.hasPrefix("game="), let r = CompareRow(game: String(line.dropFirst(5))) { s.append(r) }
            }
            self.compareGroups = g; self.compareGames = s
        }
    }

    // MARK: 설정 프로필 (코드 하나로 나누기)
    func exportProfile() {
        run(["profile", "export"], quiet: true) { out, _ in
            guard let c = Runner.parse(out)["profile"] else { self.showNotice(String(localized: "설정 코드를 만들지 못했어요.")); return }
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(c, forType: .string)
            self.showNotice(String(localized: "지금 설정을 코드로 복사했어요. 디스코드 같은 곳에 붙여 넣어 나눠 주세요. 칩과 메모리, macOS 버전이 함께 들어가고 계정이나 경로는 들어가지 않아요."))
        }
    }
    func previewProfile(_ code: String, done: @escaping ([(String, String)]?, String?) -> Void) {
        run(["profile", "show", code], quiet: true) { out, ok in
            if !ok {
                let msg = out.split(separator: "\n").last(where: { $0.hasPrefix("오류: ") }).map { L10n.message(String($0.dropFirst(4))) }
                done(nil, msg ?? String(localized: "코드를 읽지 못했어요.")); return
            }
            let items = out.split(separator: "\n").compactMap { l -> (String, String)? in
                guard l.hasPrefix("profile_item=") else { return nil }
                let kv = l.dropFirst("profile_item=".count); guard let i = kv.firstIndex(of: "=") else { return nil }
                return (String(kv[..<i]), String(kv[kv.index(after: i)...]))
            }
            done(items, nil)
        }
    }
    func importProfile(_ code: String, done: @escaping (Bool) -> Void) {
        run(["profile", "import", code]) { out, ok in
            let p = Runner.parse(out)
            if ok { self.showNotice(String(localized: "설정 \(p["profile_applied"] ?? "0")개를 불러왔어요. 다음 게임시작부터 적용돼요. 게임 그래픽은 그 전에 백업해 뒀어요.")) }
            self.refresh(); done(ok)
        }
    }

    // MARK: 게임 그래픽 프리셋, 설정 백업
    func applyPreset(_ p: String) {
        run(["preset", p]) { _, ok in
            self.loadBackups()
            if ok { self.showNotice(String(localized: "그래픽 설정을 바꿨어요. 다음에 게임을 켜면 적용돼요. 이전 설정은 백업해 뒀어요.")) }
        }
    }
    func loadBackups() {
        run(["config-backups"], quiet: true) { out, _ in
            self.configBackups = out.split(separator: "\n").compactMap { l in l.hasPrefix("backup=") ? String(l.dropFirst(7)) : nil }
        }
    }
    func backupConfig() { run(["config-backup"]) { _, _ in self.loadBackups() } }
    func restoreConfig(_ id: String) {
        run(["config-restore", id]) { _, ok in
            self.loadBackups()
            if ok { self.showNotice(String(localized: "게임 설정을 \(Runner.backupLabel(id)) 백업으로 되돌렸어요.")) }
        }
    }
    /// "20261212-095600-auto" → "12월 12일 09:56 · 자동" (이 앱의 언어로)
    static func backupLabel(_ id: String) -> String {
        let parts = id.split(separator: "-", maxSplits: 2).map(String.init)
        guard parts.count == 3 else { return id }
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; f.locale = Locale(identifier: "en_US_POSIX")
        let when = f.date(from: parts[0] + "-" + parts[1])?.formatted(.dateTime.month(.abbreviated).day().hour().minute()) ?? id
        let kind: String
        switch parts[2] {
        case "auto": kind = String(localized: "바꾸기 전 자동")
        case "battery": kind = String(localized: "배터리 전환 전")
        default: kind = String(localized: "직접")
        }
        return when + " · " + kind
    }

    // MARK: 설정 하나 바꾸기
    /// quiet면 바쁨 표시 없이 바꾸고, 실패하면 설정을 다시 읽어요. then은 끝난 뒤에 불러요
    func binding(_ k: String, quiet: Bool = false, then: (() -> Void)? = nil) -> Binding<String> {
        Binding(get: { self.settings[k] ?? "" },
                set: { v in
                    self.settings[k] = v
                    self.run(k == "engine" ? ["engine", v] : ["set", k, v], quiet: quiet) { _, ok in
                        if quiet && !ok { self.refresh() }
                        then?()
                    }
                })
    }
    /// 설정 하나를 끄고, 되면 알려요 (GPU 멈춤 알림의 단추)
    func turnOff(_ k: String, _ done: String) { change(k, to: "0", done) }
    func change(_ k: String, to v: String, _ done: String) {
        settings[k] = v
        run(["set", k, v], quiet: true) { _, ok in
            if !ok { self.refresh(); return }
            self.showNotice(done)
        }
    }

    // MARK: 계정 전환 (실험)
    struct Account { let id: String, name: String, saved: String }
    func loadAccounts() {
        run(["account", "list"], quiet: true) { out, _ in
            self.accounts = out.split(separator: "\n").compactMap { l in
                guard l.hasPrefix("account=") else { return nil }
                let f = l.dropFirst("account=".count).split(separator: "|", omittingEmptySubsequences: false).map(String.init)
                return f.count >= 3 ? Account(id: f[0], name: f[1], saved: f[2]) : nil
            }.sorted { $0.id > $1.id }
        }
    }
    func saveAccount(_ name: String) {
        run(["account", "save", name.trimmingCharacters(in: .whitespaces)]) { _, ok in
            self.loadAccounts(); if ok { self.showNotice(String(localized: "지금 로그인된 계정을 저장했어요.")) }
        }
    }
    func useAccount(_ id: String) {
        warmBlocked = true
        run(["account", "use", id]) { _, ok in
            self.warmBlocked = false
            self.loadAccounts(); if ok { self.showNotice(String(localized: "계정을 바꿨어요. 게임시작을 눌러 확인해 보세요.")) }
        }
    }
    func deleteAccount(_ id: String) { run(["account", "delete", id], quiet: true) { _, _ in self.loadAccounts() } }

    // MARK: 프록시, 환경 변수, 스위치
    func setProxy(_ v: String, revert: @escaping (String) -> Void) {
        let t = v.trimmingCharacters(in: .whitespaces)
        run(["set", "proxy", t], quiet: true) { out, ok in
            if ok { self.settings["proxy"] = t; revert(t); return }
            let msg = out.split(separator: "\n").last(where: { $0.hasPrefix("오류: ") }).map { L10n.message(String($0.dropFirst(4))) }
            self.showNotice(msg ?? String(localized: "환경 변수를 저장하지 못했어요."))
            revert(self.settings["proxy"] ?? "")
        }
    }
    /// 고급 탭의 환경 변수 칸: silverctl이 이름을 확인해요. 틀리면 알리고 칸을 저장된 값으로 되돌려요.
    func setEnvVars(_ v: String, revert: @escaping (String) -> Void) {
        let t = v.trimmingCharacters(in: .whitespaces)
        run(["set", "env_vars", t], quiet: true) { out, ok in
            if ok { self.settings["env_vars"] = t; revert(t); return }
            let msg = out.split(separator: "\n").last(where: { $0.hasPrefix("오류: ") }).map { L10n.message(String($0.dropFirst(4))) }
            self.showNotice(msg ?? String(localized: "환경 변수를 저장하지 못했어요."))
            revert(self.settings["env_vars"] ?? "")
        }
    }
    var hasAppleTranslator: Bool { !(status["crossarch"] ?? "").isEmpty }
    /// 사용권에 동의한 다음: 받아서 바로 켜요 (못 받으면 꺼진 채로 둬요)
    func getAppleTranslator() {
        run(["get-translator", "--accept"]) { _, ok in
            self.refresh()
            if ok { self.toggle("arm64_apple").wrappedValue = true }
        }
    }
    func toggle(_ k: String) -> Binding<Bool> {
        Binding(get: { self.settings[k] == "1" },
                set: { v in self.settings[k] = v ? "1" : "0"; self.run(["set", k, v ? "1" : "0"], quiet: true) })
    }
}
