// test/heavy-apps.sh runs this as the test ("check") and as the fake apps ("hold").
import AppKit

@main
enum HeavyAppsTest {
    static var held: [UnsafeMutableRawPointer] = []
    static var passed = 0, failed = 0
    static func ok(_ what: String, _ good: Bool, _ got: String = "") {
        if good { passed += 1 } else { failed += 1; print("  FAIL \(what) \(got)") }
    }
    /// Holds so many MB of memory that can't be compressed away, says so with its pid, and ends by itself.
    static func hold(_ mb: Int, _ note: String) {
        let size = mb << 20, p = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 16384)
        arc4random_buf(p, size); held.append(p)
        try! "\(getpid())".write(toFile: note + ".pid", atomically: true, encoding: .utf8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(0) }
    }
    static func start(_ path: String, _ args: [String]) {
        let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args; try! p.run()
    }
    static func up(_ notes: [String]) -> Bool {
        for _ in 0..<150 {
            if notes.allSatisfy({ FileManager.default.fileExists(atPath: $0 + ".pid") }) { Thread.sleep(forTimeInterval: 0.5); return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }
    static func main() {
        let a = CommandLine.arguments
        if a[1] == "hold" { hold(Int(a[2])!, a[3]); dispatchMain() }
        if a[1] == "app" {   // app <folder> <name> <note>: 100 MB itself, 150 in the helper inside, 250 in the one outside
            hold(100, a[4])
            start("\(a[2])/\(a[3]).app/Contents/Helpers/Inner.app/Contents/MacOS/Inner", ["hold", "150", a[4] + "-inner"])
            start("\(a[2])/loose", ["hold", "250", a[4] + "-loose"])
            NSApplication.shared.setActivationPolicy(.accessory); NSApplication.shared.run()
        }
        decide()
        measure(a[2])
        print("\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }

    static func decide() {
        let gb = HeavyApps.gb, now = 1_800_000_000.0, day = 86400.0
        func app(_ id: String, _ tenths: UInt64) -> HeavyApps.Use { .init(id: id, name: id, bytes: tenths * gb / 10) }
        func named(_ mac: UInt64, _ apps: [HeavyApps.Use]) -> [String] { HeavyApps.crowding(apps, mac: mac * gb).map(\.id) }
        let roblox = app("roblox", 35), browser = app("browser", 42), chat = app("chat", 6)
        ok("24 GB, a game and a browser: both, biggest first", named(24, [chat, roblox, browser]) == ["browser", "roblox"])
        ok("24 GB, only the browser: enough room", named(24, [browser]) == [])
        ok("16 GB, only the browser: told", named(16, [browser]) == ["browser"])
        ok("48 GB, both: enough room", named(48, [roblox, browser]) == [])
        ok("48 GB, a huge one", named(48, [app("vm", 300)]) == ["vm"])
        ok("many small ones: nobody to name", named(16, (0..<20).map { app("s\($0)", 6) }) == [])
        ok("never more than three", named(24, (0..<9).map { app("s\($0)", 20) }).count == 3)
        ok("same size: always the same order", named(24, [app("b", 30), app("a", 30)]) == named(24, [app("a", 30), app("b", 30)]))
        ok("nothing runs", named(8, []) == [])
        for mac: UInt64 in [0, 1, 8, 16, 18, 24, 32, 36, 48, 64, 128, 512] {
            ok("\(mac) GB: room is sane", HeavyApps.room(mac * gb) >= gb && HeavyApps.room(mac * gb) <= max(mac, 2) * gb)
        }
        func window(_ apps: [HeavyApps.Use], told: [String] = [], shown: Double = 0, muted: Bool = false) -> Bool {
            HeavyApps.worthAWindow(apps, told: told, shown: shown, muted: muted, now: now)
        }
        ok("the first time", window([roblox]))
        ok("nothing heavy", !window([]))
        ok("same app at the next start", !window([roblox], told: ["roblox"], shown: now - 60))
        ok("same app a month later", !window([roblox], told: ["roblox"], shown: now - 30 * day))
        ok("another app an hour later: wait", !window([browser], told: ["roblox"], shown: now - 3600))
        ok("another app two days later", window([browser], told: ["roblox"], shown: now - 2 * day))
        ok("don't tell me again", !window([browser], muted: true))
        ok("clock was set back: not quiet forever", window([browser], told: ["roblox"], shown: now + 90 * day))
        for (path, app) in [("/A/B.app/Contents/MacOS/B", "/A/B.app"), ("/A/B.app", "/A/B.app"), ("/A/B.app/Contents/H/C.app/Contents/MacOS/C", "/A/B.app"),
                            ("/A/B.app/Contents/H/C.app", "/A/B.app"), ("/usr/bin/x", nil), ("", nil), ("/A/x.apple/y", nil)] as [(String, String?)] {
            ok("whose is '\(path)'", HeavyApps.outerApp(path) == app)
        }
    }

    static func measure(_ t: String) {
        func open(_ folder: String, _ name: String, _ note: String) { start("/usr/bin/open", ["-g", "-n", "\(folder)/\(name).app", "--args", "app", folder, name, note]) }
        open(t, "Hog", t + "/hog"); open(t + "/ours", "OurWine", t + "/ow")
        let all = ["/hog", "/hog-inner", "/hog-loose", "/ow", "/ow-inner", "/ow-loose"].map { t + $0 }
        guard up(all) else { ok("the fake apps came up", false); return }
        RunLoop.main.run(until: Date().addingTimeInterval(1))   // the list of apps is brought up to date by the run loop
        let began = Date(), found = HeavyApps.running(except: [t + "/ours"]), took = Date().timeIntervalSince(began)
        for u in found { print("  \(u.name): \(u.bytes >> 20) MB") }
        print("  measured in \(Int(took * 1000)) ms")
        ok("fast enough for the main thread", took < 0.25, "\(took) s")
        let hog = found.filter { $0.id == "io.github.selcore.test.Hog" }
        ok("one line for the app with its helpers", hog.count == 1 && !found.contains { $0.name == "Inner" || $0.name == "loose" })
        let mb = Int((hog.first?.bytes ?? 0) >> 20)
        ok("itself 100 + the helper inside 150 + the one outside 250", mb >= 500 && mb < 600, "\(mb) MB")
        ok("ours is left out", !found.contains { $0.id == "io.github.selcore.test.OurWine" })
        ok("and counts when it isn't ours", HeavyApps.running(except: []).contains { $0.id == "io.github.selcore.test.OurWine" })
        ok("a folder that only starts the same isn't ours", HeavyApps.running(except: [t + "/ou"]).contains { $0.id == "io.github.selcore.test.OurWine" })
    }
}
