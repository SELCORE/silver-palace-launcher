import AppKit

final class Count: @unchecked Sendable { var n = 0 }   // only touched on the one queue

@main struct Test {
    static func main() {
        setlinebuf(stdout); alarm(180)   // a hang ends here, with what was seen so far in the log
        let program = URL(fileURLWithPath: CommandLine.arguments[1]), top = URL(fileURLWithPath: CommandLine.arguments[2])
        var failed = 0, n = 0
        func ok(_ what: String, _ good: Bool, _ seen: @autoclosure () -> Any = "") {
            if good { print("  ok   \(what)") } else { failed += 1; print("  FAIL \(what): \(seen())") }
        }
        func soon(_ what: () -> Bool) -> Bool { for _ in 0..<100 { if what() { return true }; usleep(50_000) }; return false }
        func folder() -> URL { n += 1; return top.appendingPathComponent("\(n)/discord") }
        func game() -> Process { let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sleep"); p.arguments = ["120"]; try! p.run(); return p }
        /// Process ids that run the copy in this folder
        func copies(_ f: URL) -> [pid_t] {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep"); p.standardOutput = out
            // Foundation starts /private/var/... as /var/...
            p.arguments = ["-f", "^(/private)?" + (f.path.hasPrefix("/private") ? String(f.path.dropFirst(8)) : f.path) + "/"]
            try! p.run(); let d = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
            return String(decoding: d, as: UTF8.self).split(separator: "\n").compactMap { pid_t($0) }
        }
        func tick(_ d: DiscordPresence, _ g: Process?, on: Bool = true) {
            let pid = g?.processIdentifier
            d.update(playing: g != nil, enabled: on) { pid }; d.settle()
        }

        do {
            let f = folder(), d = DiscordPresence(program: program, folder: f, lookAgainAfter: 0), g = game()
            tick(d, nil); ok("no game: nothing starts", copies(f).isEmpty)
            for _ in 0..<5 { tick(d, g) }
            ok("game on: one copy, however often the state is read", soon { copies(f).count == 1 }, copies(f))
            guard let pid = copies(f).first else {
                let ps = Process(); ps.executableURL = URL(fileURLWithPath: "/bin/sh"); ps.arguments = ["-c", "ps -axo pid,command | grep silverpalace.ex[e]"]
                try! ps.run(); ps.waitUntilExit()
                let p = Process(); p.executableURL = program; p.arguments = [String(g.processIdentifier)]; try! p.run(); usleep(2_000_000)
                print("  started by hand it \(p.isRunning ? "runs" : "ended with \(p.terminationStatus), reason \(p.terminationReason.rawValue)")"); exit(1)
            }
            var app: NSRunningApplication?
            ok("macOS lists it as an app", soon { app = NSRunningApplication(processIdentifier: pid); return app != nil })
            ok("  outside any .app, under the name from Discord's list", app?.bundleURL?.pathExtension != "app"
                && app?.executableURL?.lastPathComponent == "silverpalace.exe", [app?.bundleURL as Any, app?.executableURL as Any])
            ok("  with a window", soon {
                (CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []).contains { $0[kCGWindowOwnerPID as String] as? pid_t == pid }
            })
            ok("  and no Dock icon", app?.activationPolicy == .accessory, app?.activationPolicy.rawValue ?? -1)
            let second = DiscordPresence(program: program, folder: f, lookAgainAfter: 0)
            for _ in 0..<3 { tick(second, g); usleep(200_000) }
            ok("the launcher was reopened during the game: still the same one", copies(f) == [pid], copies(f))
            g.terminate(); ok("game over: it goes", soon { copies(f).isEmpty }, copies(f))
            let next = game(); tick(d, next); ok("the next game gets one", soon { copies(f).count == 1 }, copies(f))
            tick(d, next, on: false); ok("switched off during the game: it goes, file and all", soon { copies(f).isEmpty } && !FileManager.default.fileExists(atPath: f.path + "/silverpalace.exe"))
            tick(d, next); ok("switched on again: it is back", soon { copies(f).count == 1 }, copies(f))
            if let one = copies(f).first { kill(one, SIGKILL) }; ok("  killed", soon { copies(f).isEmpty })
            ok("  back while the game goes on", soon { tick(d, next); return copies(f).count == 1 }, copies(f))
            next.terminate(); ok("  and gone with it", soon { copies(f).isEmpty })
        }
        do {   // what an older launcher left there, during a game and between two
            let f = folder(), g = game(), copy = f.appendingPathComponent("silverpalace.exe")
            tick(DiscordPresence(program: program, folder: f, lookAgainAfter: 0), g); _ = soon { copies(f).count == 1 }
            let old = copies(f), changed = top.appendingPathComponent("other-version")
            try! (Data(contentsOf: program) + Data([0])).write(to: changed)
            tick(DiscordPresence(program: changed, folder: f, lookAgainAfter: 0), g)
            ok("another launcher version: the old copy ends", soon { !copies(f).contains(old.first ?? 0) }, copies(f))
            g.terminate(); _ = soon { copies(f).isEmpty }
            try! Data("half".utf8).write(to: copy); let g2 = game()
            tick(DiscordPresence(program: program, folder: f, lookAgainAfter: 0), g2)
            ok("a broken copy is written again", soon { copies(f).count == 1 }, copies(f))
            g2.terminate(); _ = soon { copies(f).isEmpty }
        }
        do {
            let f = folder(), d = DiscordPresence(program: program, folder: f), g = game(); g.terminate(); g.waitUntilExit(); let pid = g.processIdentifier, asked = Count()
            for _ in 0..<20 { d.update(playing: true, enabled: true) { asked.n += 1; return pid }; d.settle() }
            ok("the game just ended: nothing stays, and it is looked up once, not 20 times", soon { copies(f).isEmpty } && asked.n == 1, asked.n)
        }
        do {
            let g = game(), f = folder()
            tick(DiscordPresence(program: nil, folder: f), g); tick(DiscordPresence(program: top.appendingPathComponent("missing"), folder: f), g)
            let locked = top.appendingPathComponent("locked"); try! FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o500])
            tick(DiscordPresence(program: program, folder: locked.appendingPathComponent("discord")), g)
            ok("no program, or nowhere to write: nothing happens", copies(f).isEmpty && copies(locked).isEmpty); g.terminate()
        }
        do {
            let f = folder(), g = game(), all = (0..<10).map { _ in DiscordPresence(program: program, folder: f, lookAgainAfter: 0) }
            for d in all { let pid = g.processIdentifier; d.update(playing: true, enabled: true) { pid } }
            all.forEach { $0.settle() }
            ok("ten launchers at once: one copy", soon { copies(f).count == 1 }, copies(f))
            usleep(500_000); ok("  and it stays", copies(f).count == 1, copies(f)); g.terminate(); _ = soon { copies(f).isEmpty }
        }
        do {   // the copy needs a moment to start: whatever happens to its file or the game in it must not be missed
            let f = folder(), d = DiscordPresence(program: program, folder: f, lookAgainAfter: 0), g = game()
            for ms in stride(from: UInt32(0), to: 300, by: 5) { tick(d, g); usleep(ms * 1000); tick(d, g, on: false) }
            ok("switched off while it starts, 60 times: none stays", soon { copies(f).isEmpty }, copies(f)); g.terminate(); _ = soon { copies(f).isEmpty }
            let h = folder(), e = DiscordPresence(program: program, folder: h, lookAgainAfter: 0)
            for ms in stride(from: UInt32(0), to: 300, by: 10) { let g = game(); tick(e, g); usleep(ms * 1000); g.terminate(); g.waitUntilExit() }
            ok("the game ends while it starts, 30 times: none stays", soon { copies(h).isEmpty }, copies(h)); tick(e, nil, on: false)
        }
        print(failed == 0 ? "passed" : "\(failed) failed"); exit(failed == 0 ? 0 : 1)
    }
}
