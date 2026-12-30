// Runner: the data folder: sizes, cleanup, moving to another disk, uninstall.
import SwiftUI

extension Runner {
    // MARK: 저장 공간
    func loadStorage() {
        run(["home-info"], quiet: true) { out, _ in self.homeInfo = Runner.parse(out) }
        loadCleanItems()
    }
    /// 정리 항목 크기만 다시 읽어요 (데이터 폴더 전체 크기는 무거워서 따로)
    func loadCleanItems() {
        run(["cleanup"], quiet: true) { out, _ in
            self.cleanItems = out.split(separator: "\n").compactMap { line in
                guard line.hasPrefix("cleanup=") else { return nil }
                let f = line.dropFirst(8).split(separator: "|").map(String.init)
                guard f.count == 2 else { return nil }
                return CleanItem(name: f[0], bytes: Int64(f[1]) ?? 0)
            }
        }
    }
    func cleanup(_ names: [String]) {
        guard !names.isEmpty else { return }
        run(["cleanup", "--apply", names.sorted().joined(separator: ",")]) { out, ok in
            if ok { self.showNotice(String(localized: "\(Fmt.bytes(Runner.parse(out)["freed"])) 비웠어요.")) }
            self.loadStorage()
            self.warmTried = .distantPast   // 그동안 꺼 둔 공식 실행기를 바로 다시 미리 켜요
        }
    }
    /// 고른 자리의 포맷, 남은 공간, SSD인지를 먼저 봐요 (읽기만 해요). 결과는 MoveSheet가 보여 줘요
    func checkMove(_ path: String) {
        run(["move-check", path], quiet: true) { out, _ in self.moveCheck = MoveCheck(path: path, v: Runner.parse(out)) }
    }
    func moveHome(_ target: String) {
        warmBlocked = true
        run(["move-home", target]) { _, ok in
            self.warmBlocked = false
            if ok {
                self.showNotice(target == "--internal" ? String(localized: "데이터 폴더를 이 맥으로 되돌렸어요.")
                    : String(localized: "데이터 폴더를 옮겼어요. 게임할 때는 이 디스크를 연결해 두고, 뺄 때는 게임과 런처를 끈 뒤에 추출해 주세요."))
            }
            self.loadStorage()
            self.warmTried = .distantPast   // 그동안 꺼 둔 공식 실행기를 바로 다시 미리 켜요
        }
    }
    /// 런처 데이터를 지우고 앱을 휴지통으로 옮긴 뒤 꺼요.
    func uninstall(keepGame: Bool) {
        run(["uninstall", keepGame ? "--keep-game" : "--all"]) { _, ok in
            guard ok else { return }
            if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
            NSWorkspace.shared.recycle([URL(fileURLWithPath: self.appPath)]) { _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { NSApp.terminate(nil) } }
            }
        }
    }
}
