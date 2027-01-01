import Foundation

/// What the one update button remembers and decides (app/UpdateAll.swift): the order, going on after the launcher replaced
/// itself, a press that was cut off anywhere, and when "no patch" may be said.
@main struct UpdateAllTest {
    static func main() {
        var failed = 0
        func ok(_ name: String, _ good: Bool, _ got: Any = "") { print(good ? "  ok   \(name)" : "  FAIL \(name) \(got)"); if !good { failed += 1 } }
        let suite = "update-all-test-\(ProcessInfo.processInfo.processIdentifier)", d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let say = UpdateAll.Words(unknown: "unknown", wentBack: { "\($0) didn't start, \($1) is back" }, cutOff: "cut", reason: { "why: " + $0 })
        /// the app closes and another one opens this much later
        func reopen(_ u: UpdateAll, _ version: String, _ result: String?, after: TimeInterval = 5) -> UpdateAll? {
            UpdateAll.save(u, d)
            guard var v = UpdateAll.saved(d, now: t0.addingTimeInterval(after)) else { return nil }
            v.goOn(version: version, result: result, say); return v
        }

        var u = UpdateAll(now: t0)
        ok("the launcher goes first", u.next == .launcher && u.active && u.holds)
        u[.launcher] = .failed("x"); ok("it failed: Wine has its turn anyway", u.next == .wine)
        u[.wine] = .newest; ok("then the game", u.next == .game)
        u[.game] = .working; ok("looking for a patch: Game Start is free again", u.active && !u.holds)
        u[.game] = .downloading; ok("the patch comes: this is over", !u.active && u.next == nil && u.failed && !u.changed)
        UpdateAll.save(u, d); ok("what is over isn't kept", UpdateAll.saved(d, now: t0) == nil && d.object(forKey: UpdateAll.key) == nil)

        var r = UpdateAll(now: t0); r.restarts(as: "0.5.4")
        var v = reopen(r, "0.5.4", "ok 0.5.4"); ok("the new launcher opened: goes on with Wine", v?.launcher == .updated("0.5.4") && v?.next == .wine, v as Any)
        v = reopen(r, "0.5.4", nil); ok("same without a result file: the version says it", v?.launcher == .updated("0.5.4"), v as Any)
        v = reopen(r, "0.5.3", "fail no room for it"); ok("the swap failed: says why, goes on", v?.launcher == .failed("why: no room for it") && v?.next == .wine, v as Any)
        v = reopen(r, "0.5.3", "back 0.5.3 0.5.4"); ok("the new one died twice: says so, never tried again", v?.launcher == .failed("0.5.4 didn't start, 0.5.3 is back") && v?.next == .wine, v as Any)
        v = reopen(r, "0.5.3", nil); ok("still the old one and nobody knows why", v?.launcher == .failed("unknown"), v as Any)
        v = reopen(r, "0.5.3", "\u{fffd}"); ok("a damaged result", v?.launcher == .failed("unknown"), v as Any)
        v = reopen(r, "0.5.3", ""); ok("an empty result", v?.launcher == .failed("unknown"), v as Any)

        var early = UpdateAll(now: t0); early[.launcher] = .working
        v = reopen(early, "0.5.3", nil); ok("quit while the launcher was downloading", v?.launcher == .failed("cut") && v?.next == .wine, v as Any)
        v = reopen(early, "0.5.4", "ok 0.5.4"); ok("same, but the swap at quit put it in", v?.launcher == .updated("0.5.4"), v as Any)

        var w = UpdateAll(now: t0); w[.launcher] = .newest; w[.wine] = .working
        v = reopen(w, "0.5.3", nil); ok("quit while Wine was changing: once more", v?.launcher == .newest && v?.wine == .waiting && v?.next == .wine, v as Any)
        v![.wine] = .working; v = reopen(v!, "0.5.3", nil); ok("again: not a third time", v?.wine == .failed("cut") && v?.next == .game, v as Any)
        v![.game] = .working; v = reopen(v!, "0.5.3", nil); ok("an app that always dies here comes to an end", v?.active == false, v as Any)

        ok("an hour later nobody waits for it any more", reopen(r, "0.5.4", nil, after: 3601) == nil && d.object(forKey: UpdateAll.key) == nil)
        ok("a clock that was set back", reopen(r, "0.5.4", nil, after: -60) == nil)
        d.set(Data("{\"launcher\":".utf8), forKey: UpdateAll.key); ok("half a note", UpdateAll.saved(d, now: t0) == nil && d.object(forKey: UpdateAll.key) == nil)
        d.set("text", forKey: UpdateAll.key); ok("something else under that name", UpdateAll.saved(d, now: t0) == nil)

        /// one line per read: seconds, state, launcher up
        func watch(_ reads: [(Double, String, Bool)]) -> (GameUpdateWatch.Answer, Double) {
            var g = GameUpdateWatch(now: t0)
            for (s, state, up) in reads { let a = g.saw(state: state, launcherUp: up, now: t0.addingTimeInterval(s)); if a != .wait { return (a, s) } }
            return (.wait, reads.last?.0 ?? 0)
        }
        func every3(_ to: Double, _ f: (Double) -> (String, Bool)) -> [(Double, String, Bool)] { stride(from: 0.0, through: to, by: 3).map { let r = f($0); return ($0, r.0, r.1) } }
        var a = watch(every3(400) { ("done", $0 >= 9) }); ok("no patch: a minute after it opened", a.0 == .nothingNew && a.1 == 69, a)
        a = watch(every3(400) { ($0 >= 30 ? "downloading" : "done", true) }); ok("a patch", a.0 == .downloading && a.1 == 30, a)
        a = watch(every3(400) { ($0 >= 30 ? "scheduled" : "done", true) }); ok("a patch outside the download hours", a.0 == .downloading, a)
        a = watch(every3(400) { _ in ("done", false) }); ok("it never opens: not called up to date", a.0 == .closed && a.1 <= 42, a)
        a = watch(every3(400) { ("done", $0 < 30) }); ok("it closes before the minute is over", a.0 == .closed, a)
        a = watch(every3(400) { ("done", !(12...24).contains($0)) }); ok("it restarts itself: waited for", a.0 == .nothingNew, a)
        a = watch(every3(400) { _ in ("", true) }); ok("no answer from silverctl: not forever", a.0 == .tooLong && a.1 == 300, a)
        a = watch([]); ok("nothing read yet", a.0 == .wait, a)
        print(failed == 0 ? "passed" : "failed \(failed)"); exit(failed == 0 ? 0 : 1)
    }
}
