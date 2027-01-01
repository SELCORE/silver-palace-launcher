import Foundation

/// What the watcher next to a running game (silverctl/play-watch.sh) tells the app without the app starting a program: it leaves
/// a file in playtime/ for everything that needs an answer, and the numbers for the menu bar. Looking at them costs the game
/// nothing, so the app does it every 3 s and runs `silverctl status` only when something is different.
/// test/play-signs.sh checks it without the app.
struct PlaySigns: Equatable {
    /// The files the status is made of that can change during a game. Not in here: open, live and the series, they always change.
    static let files = ["hung", "gpu-stall", "auto-quit", "mem-quit", "mem-low", "mem-big", "gpu-crash", "gpu-hangs", "crash",
                        "crash-cause", "bad-ends", "shader-prep", "game-mode-forced", "warm-run", "stopped", "watch.pid", "game.pid"]
    /// The game and its watcher both run. When not, nobody writes these files and the app has to look for itself.
    let watched: Bool
    private let stamps: [Stamp?]
    private struct Stamp: Equatable { let seconds, parts, size: Int }

    init(folder: String) {
        watched = Self.runs(folder + "/watch.pid") && Self.runs(folder + "/game.pid")
        stamps = Self.files.map { name in
            var info = stat()
            guard stat(folder + "/" + name, &info) == 0 else { return nil }
            #if canImport(Darwin)
            let at = info.st_mtimespec
            #else
            let at = info.st_mtim
            #endif
            return Stamp(seconds: Int(at.tv_sec), parts: Int(at.tv_nsec), size: Int(info.st_size))
        }
    }
    private static func text(_ path: String) -> String? { FileManager.default.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) } }
    private static func runs(_ pidFile: String) -> Bool {
        guard let t = text(pidFile), let pid = pid_t(t.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 1 else { return false }
        return kill(pid, 0) == 0 || errno == EPERM
    }
    /// The live= value of `silverctl status`: "<FPS|-> <game MB|-> <CPU C|-> <GPU C|->", empty when older than 30 s.
    static func live(folder: String, now: Date = Date()) -> String {
        guard let line = text(folder + "/live")?.split(separator: "\n").first, let gap = line.firstIndex(of: " "),
              let at = Double(line[..<gap]), now.timeIntervalSince1970 - at <= 31 else { return "" }
        return String(line[line.index(after: gap)...])
    }
}
