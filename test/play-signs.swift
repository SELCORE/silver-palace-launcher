// Checks app/PlaySigns.swift without the app. test/play-signs.sh compiles the two files together and runs this.
import Foundation

@main
enum PlaySignsTest {
    static func main() throws {
        var passed = 0, failed = 0
        func ok(_ what: String, _ got: Bool) {
            if got { passed += 1 } else { failed += 1; print("  FAIL \(what)") }
        }
        let folder = CommandLine.arguments[1], files = FileManager.default
        func put(_ name: String, _ text: String) throws { try text.write(toFile: folder + "/" + name, atomically: false, encoding: .utf8) }
        ok("no folder: nobody watches, nothing breaks", !PlaySigns(folder: folder).watched && PlaySigns.live(folder: folder).isEmpty)
        try files.createDirectory(atPath: folder, withIntermediateDirectories: true)

        let game = Process()
        game.executableURL = URL(fileURLWithPath: "/bin/sleep"); game.arguments = ["60"]
        try game.run()
        try put("watch.pid", "\(ProcessInfo.processInfo.processIdentifier)\n")
        ok("watcher but no game", !PlaySigns(folder: folder).watched)
        try put("game.pid", "\(game.processIdentifier)\n")
        let before = PlaySigns(folder: folder)
        ok("both there", before.watched)
        ok("nothing new: the same", PlaySigns(folder: folder) == before)
        try put("live", "1800000000 60 9000 70 65\n"); try put("open", "1 2\n")
        ok("files that change all the time don't count", PlaySigns(folder: folder) == before)
        for name in PlaySigns.files where !name.hasSuffix(".pid") {
            let was = PlaySigns(folder: folder)
            try put(name, "1 2\n")
            let new = PlaySigns(folder: folder)
            ok("\(name) appears", new != was)
            usleep(20_000); try put(name, "1 3\n")
            ok("\(name) says something else", PlaySigns(folder: folder) != new)
            try files.removeItem(atPath: folder + "/" + name)
            ok("\(name) goes", PlaySigns(folder: folder) == was)
        }
        game.terminate(); game.waitUntilExit()
        ok("the game is gone: different, and nobody watches", PlaySigns(folder: folder) != before && !PlaySigns(folder: folder).watched)
        for text in ["", "x\n", "-1\n", "0\n", "99999999999999999999\n"] {
            try put("game.pid", text)
            ok("game.pid with '\(text)' is no game", !PlaySigns(folder: folder).watched)
        }

        let now = Date(timeIntervalSince1970: 1_800_000_010)
        ok("the numbers for the menu bar", PlaySigns.live(folder: folder, now: now) == "60 9000 70 65")
        ok("not the ones from a minute ago", PlaySigns.live(folder: folder, now: now.addingTimeInterval(60)).isEmpty)
        for text in ["", "\n", "x y\n", "1800000000\n"] { try put("live", text); ok("live with '\(text)'", PlaySigns.live(folder: folder, now: now).isEmpty) }

        print("\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
