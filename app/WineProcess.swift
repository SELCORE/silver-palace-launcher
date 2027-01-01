import Foundation

/// Finds the game and the official launcher by their command lines, the same way silverctl/process.sh does: the exe has to
/// be the program that runs, not a name in the arguments of a terminal, an editor or a search.
/// test/who-is-the-game.sh takes the two patterns from here and checks them next to the script's.
enum WineProcess {
    static let at = #"^"?([A-Za-z]:[\\/].*|/(Users|Volumes|System|private|var|tmp|home)/([^ ]| [^/])*/|/([^ ]| [^/-])*/wine[a-z0-9-]* "?(/|[A-Za-z]:[\\/]).*)"#
    static let gameWindow = at + #"SilverPalaceClient-Win64-Shipping\.exe"#
    static let gameStarter = at + #"SilverPalaceClient\.exe"#
    static let launcher = at + #"SilverPalaceLauncherGlobal\.exe"#

    /// The game (the Shipping exe owns the window; the starter only counts when it is alone).
    nonisolated static func game() -> [pid_t] {
        let window = pids(gameWindow)
        return window.isEmpty ? pids(gameStarter) : window
    }
    nonisolated static func pids(_ pattern: String) -> [pid_t] {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        p.arguments = ["-f", pattern]
        p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return out.split(separator: "\n").compactMap { pid_t($0.trimmingCharacters(in: .whitespaces)) }
    }
}
