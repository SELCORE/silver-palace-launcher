// Checks app/LogCopy.swift without the app. test/log-copy.sh compiles the two files together and runs this.
import Foundation

@main
enum LogCopyTest {
    static func main() {
        var passed = 0, failed = 0
        func ok(_ what: String, _ got: Bool) {
            if got { passed += 1; print("  ok   \(what)") } else { failed += 1; print("  FAIL \(what)") }
        }
        let real = CommandLine.arguments[1], fakes = CommandLine.arguments[2], home = ProcessInfo.processInfo.environment["HOME"]!
        func fake(_ name: String, _ text: String, _ seconds: Double = 10) -> String? { LogCopy.masked(text, script: "\(fakes)/\(name).sh", seconds: seconds) }

        ok("masked, the rest as it was", LogCopy.masked("열기 \(home)/a\n\n-Key=abc123 me@example.com\n끝 😀", script: real) == "열기 ~/a\n\n-Key=<hidden> <email>\n끝 😀")
        // the longest log the app keeps, in korean
        let line = "[오후 12:00:00] 게임 받는 중 me@example.com\n", full = String(repeating: line, count: 200_000 / line.count)
        let start = Date(), got = LogCopy.masked(full, script: real)
        ok("a full log, every line (\(full.utf8.count) bytes, \(Int(Date().timeIntervalSince(start) * 1000)) ms)",
           got == full.replacingOccurrences(of: "me@example.com", with: "<email>").trimmingCharacters(in: .newlines))

        for name in ["fails", "silent", "half", "killed", "gone"] { ok("\(name): nothing to copy, the app lives", fake(name, full) == nil) }
        let before = Date()
        ok("hangs: gives up", fake("hangs", full, 1) == nil && Date().timeIntervalSince(before) < 8)

        ok("tail: short stays", LogCopy.tail("a\nb\n", 10) == "a\nb\n")
        ok("tail: half a line goes", LogCopy.tail("x -Key=abc123\nnext\n", 10) == "next\n")
        ok("tail: a whole line stays", LogCopy.tail("x\nabc\nnext\n", 9) == "abc\nnext\n")
        ok("tail: one endless line is still cut", LogCopy.tail(String(repeating: "a", count: 50), 10).count == 10)
        print("\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
