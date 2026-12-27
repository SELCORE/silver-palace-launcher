import AppKit
import SwiftUI

/// The links under the title in the main window: do they fit in every language, with the real words and the real font?
@main struct WrapRowTest {
    static func main() {
        var failed = 0
        func ok(_ name: String, _ good: Bool, _ got: String = "") { print(good ? "  ok   \(name)" : "  FAIL \(name) \(got)"); if !good { failed += 1 } }
        func lines(_ w: [CGFloat], _ room: CGFloat) -> [Range<Int>] { WrapRow.lines(w, room: room, spacing: 10) }
        ok("nothing", lines([], 100) == [])
        ok("all in one line", lines([20, 20, 20], 80) == [0..<3])
        ok("the third doesn't fit", lines([20, 20, 21], 79) == [0..<2, 2..<3])
        ok("one wider than the room gets its own line", lines([20, 200, 20], 100) == [0..<1, 1..<2, 2..<3])
        ok("no limit", lines([500, 500], .infinity) == [0..<2])

        // 960 wide, minus the padding, the card, the two buttons and the gaps between them (bottomBar in Launcher.swift)
        let room: CGFloat = 960 - 44 - 330 - 288 - 40, bar: CGFloat = 124
        func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight) -> CGFloat {
            (s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width
        }
        let other = ["종료", "문제 해결", "커뮤니티", "기록"]
        let sets = [["게임 업데이트 확인"] + other, ["실행기 숨기기", "실행기 끄기"] + other, ["실행기 보기", "실행기 끄기"] + other]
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
        }
        print(failed == 0 ? "passed" : "failed \(failed)"); exit(failed == 0 ? 0 : 1)
    }
}
