import AppKit
import SwiftUI

/// The links under the title in the main window: do they fit in every language, with the real words and the real font?
@main struct WrapRowTest {
    static func main() {
        var failed = 0
        func ok(_ name: String, _ good: Bool, _ got: String = "") { print(good ? "  ok   \(name)" : "  FAIL \(name) \(got)"); if !good { failed += 1 } }
        func lines(_ w: [CGFloat], _ room: CGFloat) -> [[Int]] { WrapRow.lines(w, room: room, spacing: 10) }
        ok("nothing", lines([], 100) == [])
        ok("all in one line", lines([20, 20, 20], 80) == [[0, 1, 2]])
        ok("the third doesn't fit", lines([20, 20, 21], 79) == [[0, 1], [2]])
        ok("one wider than the room gets its own line", lines([90, 200, 90], 100) == [[0], [1], [2]])
        ok("no limit", lines([500, 500], .infinity) == [[0, 1]])
        ok("a later one fills a gap when that saves a line", lines([50, 60, 30, 30], 100) == [[0, 2], [1, 3]])
        ok("order stays when it saves nothing", lines([50, 60, 20], 100) == [[0], [1, 2]])

        // 960 wide, minus the padding, the card, the two buttons and the gaps between them (bottomBar in MainBar.swift)
        let room: CGFloat = 960 - 44 - 330 - 300 - 40, bar: CGFloat = 124
        func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight) -> CGFloat {
            (s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width
        }
        // how many lines a text needs at the smallest size the app shrinks it to (0.85, a bit more here to be safe)
        func rows(_ s: String) -> Int {
            let font = NSFont.systemFont(ofSize: 12.5 * 0.87)
            let box = (s as NSString).boundingRect(with: CGSize(width: room, height: 1000), options: [.usesLineFragmentOrigin], attributes: [.font: font])
            let one = ("Ag" as NSString).size(withAttributes: [.font: font]).height
            return Int((box.height / one).rounded())
        }
        let hints = ["공식 실행기가 창 없이 뒤에서 받아요 (약 42GB). 진행은 여기에 보여요.",
                     "공식 사이트에서 설치 파일을 받아 공식 실행기를 설치하고, 이어서 게임(약 42GB)을 받아요",
                     "한 번 누르면 끝까지 설치해요: 실행 도구 → 공식 실행기 → 게임", "처음 한 번 게임 실행 도구를 준비해요 (약 295MB)",
                     "공식 실행기에서 게임을 받아요 · 런처 v%@", "탐정 어드벤처 ARPG · 런처 v%@",
                     "공식 실행기가 뒤에서 하고 있어요. 다 되면 ‘게임시작’을 누를 수 있어요.", "처음부터 다시 받지 않고, 받던 곳부터 이어서 받아요.",
                     "기다리지 않으려면 ‘지금 받기’를 누르세요."]
        let other = ["종료", "문제 해결", "커뮤니티", "기록"]
        let sets = [["모두 업데이트"] + other, ["모두 업데이트", "실행기 숨기기", "실행기 끄기"] + other, ["모두 업데이트", "실행기 보기", "실행기 끄기"] + other]
        let dirs = (try? FileManager.default.contentsOfDirectory(atPath: "app/Localization"))?.filter { $0.hasSuffix(".lproj") }.sorted() ?? []
        ok("12 languages found", dirs.count == 12, "\(dirs.count)")
        for d in dirs {
            let words = NSDictionary(contentsOfFile: "app/Localization/\(d)/Localizable.strings") as? [String: String] ?? [:]
            var most = 0, widest: CGFloat = 0
            for s in sets {
                let w = s.map { text(words[$0] ?? $0, 12.5, .medium) }
                most = max(most, WrapRow.lines(w, room: room, spacing: 12).count); widest = max(widest, w.max() ?? 0)
            }
            // title, two lines of text below it, the links, and the gaps
            let high = 34 + 32 + CGFloat(most) * 16 + CGFloat(most - 1) * 2 + 6
            ok("\(d): \(most) lines, widest word \(Int(widest)) of \(Int(room))", widest <= room && high <= bar, "needs \(Int(high)) of \(Int(bar)) high")
            for h in hints {
                let t = (words[h] ?? h).replacingOccurrences(of: "%@", with: "0.5.0.10")
                if rows(t) > 2 { ok("\(d): hint in two lines", false, "'\(t)' needs \(rows(t))") }
            }
            let button = text(words["설정"] ?? "설정", 16, .bold)
            ok("\(d): settings button", button * 0.6 <= 84 - 8, "\(Int(button)) wide")
        }
        print(failed == 0 ? "passed" : "failed \(failed)"); exit(failed == 0 ? 0 : 1)
    }
}
