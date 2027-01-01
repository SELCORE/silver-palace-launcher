// Checks app/Poll.swift without the app. test/poll-gate.sh compiles the two files together and runs this.
import Foundation

@main
enum PollGateTest {
    static func main() {
        var passed = 0, failed = 0
        func ok(_ what: String, _ got: Bool) {
            if got { passed += 1 } else { failed += 1; print("  FAIL \(what)") }
        }
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        func at(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

        var g = PollGate()
        ok("the first run is due", g.begin(every: 6, now: at(0)))
        ok("no second run while the first is still going", !g.begin(every: 6, now: at(6)))
        ok("still none after 59 s", !g.begin(every: 6, now: at(59)))
        ok("a run lost for 60 s no longer blocks", g.begin(every: 6, now: at(60)))
        ok("it ended, nobody asked meanwhile", !g.finished())
        ok("not due 3 s after the last start", !g.begin(every: 6, now: at(63)))
        ok("due when the timer fires a little early", g.begin(every: 6, now: at(65.6)))
        ok("ended", !g.finished())

        ok("read now starts at once", g.beginNow(now: at(66)))
        ok("read now while one is going is not started twice", !g.beginNow(now: at(66.2)))
        ok("the timer doesn't start one either", !g.begin(every: 3, now: at(69)))
        ok("but the end asks for one more", g.finished())
        ok("that one starts", g.beginNow(now: at(69.5)))
        ok("and the end asks only once", !g.finished())

        var back = PollGate()
        ok("first run", back.begin(every: 30, now: at(1000)))
        ok("ended", !back.finished())
        ok("clock set back an hour: due, not stuck for an hour", back.begin(every: 30, now: at(-2600)))
        var stuck = PollGate()
        ok("first run", stuck.begin(every: 30, now: at(1000)))
        ok("clock set back while one is going: the next may start", stuck.begin(every: 30, now: at(-2600)))

        var r = PollGate()
        r.ranElsewhere(now: at(200))
        ok("the command just ran elsewhere: not due yet", !r.begin(every: 6, now: at(203)))
        ok("due 6 s after that", r.begin(every: 6, now: at(206)))

        // one hour, the timer every 3 s, each run takes 10 s: never two at once, and it keeps going
        var slow = PollGate()
        var inFlight = 0, most = 0, starts = 0
        var ends: [TimeInterval] = []
        var t: TimeInterval = 0
        while t <= 3600 {
            while let e = ends.first, e <= t { ends.removeFirst(); inFlight -= 1; _ = slow.finished() }
            if slow.begin(every: 3, now: at(t)) { starts += 1; inFlight += 1; most = max(most, inFlight); ends.append(t + 10) }
            t += 3
        }
        ok("slow runs: never two at once (most at once: \(most))", most == 1)
        ok("slow runs: one starts right after the other (\(starts) in an hour)", starts >= 290 && starts <= 310)

        // one hour, every run hangs for good: one start a minute instead of one every 3 s
        var hung = PollGate()
        starts = 0; t = 0
        while t <= 3600 { if hung.begin(every: 3, now: at(t)) { starts += 1 }; t += 3 }
        ok("hung runs: about one start a minute (\(starts) in an hour)", starts >= 59 && starts <= 62)

        let active = PollPace(atRest: false, windowOpen: false)
        let restOpen = PollPace(atRest: true, windowOpen: true), restClosed = PollPace(atRest: true, windowOpen: false)
        ok("something is going on: 3 s and 6 s, window open or not",
           active.download == 3 && active.status == 6 && PollPace(atRest: false, windowOpen: true).status == 6)
        ok("at rest it is slower, slowest with the window closed",
           restOpen.download > active.download && restOpen.status > active.status
               && restClosed.download > restOpen.download && restClosed.status > restOpen.status)
        let playing = PollPace(atRest: false, windowOpen: true, playing: true)
        ok("while playing: the download seldom, the status as often as before", playing.download == 15 && playing.status == active.status)
        let watched = PollPace(atRest: false, windowOpen: false, playing: true, watched: true)
        ok("with the watcher there: both seldom", watched.download == 30 && watched.status == 30)
        ok("a watcher without a game changes nothing", PollPace(atRest: false, windowOpen: false, watched: true).status == 6)
        ok("the timer is as fast as the fastest pace", PollPace.tick <= active.download)
        ok("a lost run is given more time than the slowest pace", PollGate.lostAfter > restClosed.status)

        print("\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
