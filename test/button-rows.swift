// Checks app/ButtonRows.swift without the app. test/button-rows.sh compiles the two files together and runs this.
import SwiftUI

@main
enum ButtonRowsTest {
    static func main() {
        var passed = 0, failed = 0
        func ok(_ what: String, _ got: Bool) {
            if got { passed += 1 } else { failed += 1; print("  FAIL \(what)") }
        }
        func rows(_ widths: [CGFloat], _ width: CGFloat) -> (frames: [CGRect], size: CGSize) {
            ButtonRows.place(widths.map { CGSize(width: $0, height: 20) }, width: width, spacing: 8)
        }
        let one = rows([100, 100], 300)
        ok("fits: one row", one.frames.map(\.minY) == [0, 0] && one.frames[1].minX == 108)
        ok("fits: only as big as needed", one.size == CGSize(width: 208, height: 20))
        ok("exactly full: still one row", rows([100, 100], 208).size.height == 20)
        ok("one point short: second row", rows([100, 100], 207).frames[1].origin == CGPoint(x: 0, y: 28))
        ok("no width given: one row", rows([100, 100, 100], .infinity).size.height == 20)
        ok("no buttons", rows([], 300).size == .zero)
        ok("wider than the row: gets the row", rows([400, 50], 300).frames[0].width == 300)
        // the worst banner: every setting on, long words, all widths the banner can have
        let many: [CGFloat] = [80, 130, 150, 190, 170, 240, 130]
        for width in stride(from: CGFloat(240), through: 1100, by: 20) {
            let p = rows(many, width)
            ok("\(width): nothing cut off", zip(p.frames, many).allSatisfy { $0.width == $1 })
            ok("\(width): stays inside", p.frames.allSatisfy { $0.maxX <= width && $0.maxY <= p.size.height })
            ok("\(width): no overlap", !p.frames.indices.contains { i in p.frames[..<i].contains { $0.intersects(p.frames[i]) } })
        }
        print("\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
