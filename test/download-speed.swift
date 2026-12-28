// Checks app/Download.swift without the app. test/download-speed.sh compiles the two files together and runs this.
import Foundation

@main
enum DownloadSpeedTest {
    static func main() {
        var passed = 0, failed = 0
        func ok(_ what: String, _ got: Bool, _ why: String = "") {
            if got { passed += 1 } else { failed += 1; print("  FAIL \(what) \(why)") }
        }
        func at(_ s: Double) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + s) }
        let mb: Int64 = 1 << 20
        func speed(_ d: DownloadSpeed) -> Double { (d.bytesPerSecond ?? -1) / Double(mb) }
        func near(_ a: Double, _ b: Double, _ by: Double) -> Bool { abs(a - b) <= by }

        // 8 MB/s that reach the disk in one go every 12 s, looked at every 3 s. between two looks: 0, 0, 0, 32 MB/s
        var d = DownloadSpeed(), least = Double.infinity, most = 0.0, zeros = 0, looks = 0, quiet = false
        for i in 0...200 {
            let s = Double(i) * 3
            d.saw(Int64(s / 12) * 96 * mb, at: at(s))
            quiet = quiet || d.isQuiet
            if s >= 60 { looks += 1; least = min(least, speed(d)); most = max(most, speed(d)); if i % 4 != 0 { zeros += 1 } }
        }
        ok("bursts: near 8 MB/s all the time", least > 6 && most < 10, "\(least) to \(most)")
        ok("bursts: never called quiet", !quiet)
        print("  bursts at 8 MB/s: shows \(String(format: "%.1f to %.1f", least, most)), two looks 3 s apart would show 0 in \(zeros) of \(looks)")

        d = DownloadSpeed()
        ok("nothing seen", d.bytesPerSecond == nil && !d.isQuiet)
        d.saw(5 * mb, at: at(0)); ok("one look", d.bytesPerSecond == nil && !d.isQuiet)
        d.saw(29 * mb, at: at(3)); ok("3 s is too early to tell", d.bytesPerSecond == nil)
        d.saw(85 * mb, at: at(10)); ok("10 s is enough", near(speed(d), 8, 0.01), "\(speed(d))")
        d.saw(85 * mb, at: at(39)); ok("29 s of silence is not quiet yet", !d.isQuiet && d.bytesPerSecond != nil)
        d.saw(85 * mb, at: at(40)); ok("30 s is: no speed, waiting", d.isQuiet && d.bytesPerSecond == nil)
        d.saw(93 * mb, at: at(43)); ok("it goes on", !d.isQuiet)
        for i in 1...4 { d.saw((93 + Int64(i) * 24) * mb, at: at(43 + Double(i) * 3)) }
        ok("the silence doesn't slow the new speed", near(speed(d), 7, 1), "\(speed(d))")

        d.saw(50 * mb, at: at(60)); ok("parts taken away: starts over", d.bytesPerSecond == nil && !d.isQuiet)
        d.saw(150 * mb, at: at(72)); ok("and measures again", near(speed(d), 100.0 / 12, 0.01), "\(speed(d))")
        d.saw(160 * mb, at: at(-3600)); ok("clock set back: starts over", d.bytesPerSecond == nil && !d.isQuiet)
        d.saw(260 * mb, at: at(-3588)); ok("and measures again", d.bytesPerSecond != nil)
        d.saw(260 * mb, at: at(4000)); ok("the mac slept: not quiet, no speed", d.bytesPerSecond == nil && !d.isQuiet)
        d.saw(260 * mb, at: at(4000)); ok("two looks at the same moment", d.bytesPerSecond == nil)
        d.saw(nil, at: at(4003)); ok("not downloading", d.bytesPerSecond == nil && !d.isQuiet)

        d = DownloadSpeed()   // fast, then slow: the old speed is gone after a minute
        for i in 0...20 { d.saw(Int64(i) * 300 * mb, at: at(Double(i) * 3)) }
        for i in 1...21 { d.saw((6000 + Int64(i) * 3) * mb, at: at(60 + Double(i) * 3)) }
        ok("a minute after it slowed down", near(speed(d), 1, 0.01), "\(speed(d))")

        let all = FirstDownload.bytes, gb: Int64 = 1 << 30, m8 = Double(8 * mb)
        ok("half", FirstDownload.fraction(all / 2) == 0.5); ok("nothing yet", FirstDownload.fraction(0) == 0)
        ok("as much as we know of, or more", FirstDownload.fraction(all) == nil && FirstDownload.left(all + gb, bytesPerSecond: m8) == nil)
        ok("41 GB at 8 MB/s: 87.5 minutes, says 90", FirstDownload.left(all - 41 * gb, bytesPerSecond: m8) == 41 * 1024 / 8 / 60 / 5 * 5 * 60 + 300)
        ok("the last bit: a minute, not 0", FirstDownload.left(all - 1, bytesPerSecond: m8) == 60)
        ok("days: says nothing", FirstDownload.left(0, bytesPerSecond: 1000) == nil)
        ok("no speed: says nothing", FirstDownload.left(0, bytesPerSecond: 0) == nil)
        print("download-speed: \(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
