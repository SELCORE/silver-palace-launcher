// Checks app/MemLow.swift without the app. test/mem-low.sh compiles the two files together and runs this.
import Foundation

@main
enum MemLowTest {
    static func main() {
        var passed = 0, failed = 0
        func ok(_ what: String, _ got: Bool) {
            if got { passed += 1 } else { failed += 1; print("  FAIL \(what)") }
        }
        let now = 1_800_000_000.0, day = 86400.0
        func due(_ s: String?, cap: String? = "0", seen: Double = 0, shown: Double = 0, muted: Bool = false) -> Int64? {
            MemLow.due(s, cap: cap, seen: seen, shown: shown, muted: muted, now: now)?.mb
        }
        let fresh = "\(Int(now) - 100) 14349"
        ok("said once", due(fresh) == 14349)
        ok("switch on: nothing to say", due(fresh, cap: "1") == nil)
        ok("settings not read yet: wait", due(fresh, cap: nil) == nil)
        ok("already said", due(fresh, seen: now - 100) == nil)
        ok("muted", due(fresh, muted: true) == nil)
        ok("another game the next day: quiet", due(fresh, seen: now - day, shown: now - day) == nil)
        ok("8 days later: again", due(fresh, seen: now - 8 * day, shown: now - 8 * day) == 14349)
        ok("clock was set back: not quiet forever", due(fresh, shown: now + 90 * day) == 14349)
        ok("15 days old: no news", due("\(Int(now - 15 * day)) 14349") == nil)
        ok("from the future", due("\(Int(now + day)) 14349") == nil)
        for bad in [nil, "", " ", "100", "x y", "1 2 3", "0 0", "-5 100", "100 -5", "nan 5"] {
            ok("odd value \(bad ?? "nil")", due(bad) == nil)
        }
        func big(_ s: String?, since: Double? = now - 3600, seen: Double = 0, shown: Double = 0, muted: Bool = false) -> Int64? {
            MemBig.due(s, gameSince: since, seen: seen, shown: shown, muted: muted, now: now)?.mb
        }
        let grown = "\(Int(now) - 100) 18000"
        ok("big: said once", big(grown) == 18000)
        ok("big: already said", big(grown, seen: now - 100) == nil)
        ok("big: muted", big(grown, muted: true) == nil)
        ok("big: the next evening quiet", big(grown, seen: now - day, shown: now - day) == nil)
        ok("big: 8 days later again", big(grown, seen: now - 8 * day, shown: now - 8 * day) == 18000)
        ok("big: from the game before this one", big(grown, since: now - 50) == nil)
        ok("big: no game", big(grown, since: nil) == nil)
        ok("big: the launcher was opened much later", big("\(Int(now) - 700) 18000") == nil)
        for bad in [nil, "", "x y", "1 2 3"] { ok("big: odd value \(bad ?? "nil")", big(bad) == nil) }
        print("\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
