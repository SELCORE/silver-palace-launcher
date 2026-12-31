import Foundation

// app/StartGuard.swift with throwaway settings and a fake "go back"
@main struct Test {
    static func main() {
        var failed = 0
        func ok(_ what: String, _ got: [Bool], _ want: [Bool]) {
            if got == want { print("  ok   \(what)") } else { failed += 1; print("  FAIL \(what): got \(got), want \(want)") }
        }
        let name = "start-guard-test-\(ProcessInfo.processInfo.processIdentifier)"
        let d = UserDefaults(suiteName: name)!
        defer { d.removePersistentDomain(forName: name) }
        var calls = 0
        func app(_ v: String, back: Bool) -> StartGuard { StartGuard(defaults: d, version: v, goBack: { calls += 1; return back }) }
        func fresh() { d.removePersistentDomain(forName: name); calls = 0 }

        fresh(); ok("good starts never go back", (0..<6).map { _ in let a = app("1", back: true), r = a.begin(); a.ready(); return r }, Array(repeating: false, count: 6))
        fresh(); ok("the third bad start in a row goes back", (0..<3).map { _ in app("1", back: true).begin() }, [false, false, true])
        fresh(); _ = app("1", back: true).begin(); _ = app("1", back: true).begin()
        ok("a new version starts counting again", [app("2", back: true).begin()], [false])
        fresh(); _ = app("1", back: true).begin(); let a = app("1", back: true); _ = a.begin(); a.ready()
        ok("a good start in between clears it", [app("1", back: true).begin(), app("1", back: true).begin()], [false, false])
        fresh(); ok("nothing to go back to: it goes on", (0..<4).map { _ in app("1", back: false).begin() }, [false, false, false, false])
        ok("  and asked only once", [calls == 1], [true])
        print(failed == 0 ? "passed" : "\(failed) failed"); exit(failed == 0 ? 0 : 1)
    }
}
