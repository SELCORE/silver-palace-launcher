// Checks app/ToolOutput.swift without the app. test/tool-output.sh compiles the two files together and runs this.
import Foundation

final class Got: @unchecked Sendable {
    private let lock = NSLock(); private var text: [String] = [], ends = 0, late = 0
    func add(_ l: [String]) { lock.lock(); text += l; if ends > 0 { late += 1 }; lock.unlock() }
    func end(_ l: [String]) { lock.lock(); text += l; ends += 1; lock.unlock() }
    func all() -> (text: [String], ends: Int, late: Int) { lock.lock(); defer { lock.unlock() }; return (text, ends, late) }
}

/// how the app did it before 12/30: reading and handing over are two steps
func oldWay(_ p: Process, _ got: Got, _ done: DispatchGroup) {
    let pipe = Pipe(); p.standardOutput = pipe
    pipe.fileHandleForReading.readabilityHandler = { h in
        let d = h.availableData
        if !d.isEmpty { got.add(String(decoding: d, as: UTF8.self).split(separator: "\n").map(String.init)) }
    }
    p.terminationHandler = { _ in
        pipe.fileHandleForReading.readabilityHandler = nil
        got.end(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n").map(String.init)); done.leave()
    }
}
func newWay(_ p: Process, _ got: Got, _ done: DispatchGroup) {
    let out = ToolOutput(); p.standardOutput = out.pipe
    out.start { got.add($0) }
    p.terminationHandler = { _ in out.finish { got.end($0) }; done.leave() }
}

/// Runs a short program many times, a few at once like the app at its start. Counts the runs whose lines weren't all there, in order, at the end.
func broken(_ rounds: Int, _ script: String, _ want: [String], _ way: (Process, Got, DispatchGroup) -> Void) -> Int {
    var bad = 0
    for _ in 0..<rounds / 4 {
        let done = DispatchGroup(); var runs: [(Process, Got)] = []
        for _ in 0..<4 {
            let p = Process(), got = Got(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-c", script]
            way(p, got, done); done.enter(); try! p.run(); runs.append((p, got))
        }
        done.wait(); usleep(2000)   // a line that comes after the end has time to show up
        for (_, g) in runs { let a = g.all(); if a.text != want || a.ends != 1 || a.late > 0 { bad += 1 } }
    }
    return bad
}

@main struct ToolOutputTest {
    static func main() {
        var failed = 0
        func ok(_ name: String, _ good: Bool, _ got: String = "") { print(good ? "  ok   \(name)" : "  FAIL \(name) \(got)"); if !good { failed += 1 } }
        let short = "printf 'a=1\\nb=2\\nc=3\\n'", want = ["a=1", "b=2", "c=3"], rounds = 2000
        print("  the old way broke \(broken(rounds, short, want, oldWay)) of \(rounds) short runs (only to compare)")
        var bad = broken(rounds, short, want, newWay); ok("short answer: whole, in order, the end is last, \(rounds) times", bad == 0, "\(bad) broken")
        bad = broken(200, "printf 'a=1\\nb'; printf '=2\\nc=3'", want, newWay); ok("a line in two pieces, no newline at the end", bad == 0, "\(bad) broken")
        bad = broken(200, "exit 1", [], newWay); ok("prints nothing: still ends", bad == 0, "\(bad) broken")
        let many = (1...20000).map { "line \($0) 한글" }
        bad = broken(20, "i=0; while [ $i -lt 20000 ]; do i=$((i+1)); echo \"line $i 한글\"; done", many, newWay); ok("20000 lines", bad == 0, "\(bad) broken")
        print(failed == 0 ? "all good" : "\(failed) failed"); exit(failed == 0 ? 0 : 1)
    }
}
