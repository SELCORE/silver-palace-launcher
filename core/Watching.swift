#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Where the game keeps what it writes: next to its programs, and in the Windows user folders.
struct GameSaves {
    let folders: [Path]

    init(_ facts: Facts, home: Home) throws {
        let users = home.prefix.folder / "drive_c/users"
        var all = [Path(try facts.text("game_folder")) / "SilverPalace/Saved"]
        for name in users.names where !name.hasPrefix(".") { all.append(users / name / "AppData/Local/SilverPalace/Saved") }
        folders = all.filter(\.isFolder)
    }
    /// The game's log that was written to last.
    var latestLog: (file: Path, writtenAt: Int)? {
        var latest: (file: Path, writtenAt: Int)?
        for folder in folders.map({ $0 / "Logs" }) {
            for name in folder.names where name.hasSuffix(".log") && !name.hasPrefix(".") {
                let file = folder / name
                guard file.isFile, let at = file.modified?.seconds, at > latest?.writtenAt ?? 0 else { continue }
                latest = (file, at)
            }
        }
        return latest
    }
    /// Whether a file of a game update came in during the last seconds.
    func gotUpdateFiles(within seconds: Int, now: Int) -> Bool {
        for saved in folders {
            for part in ["PersistentDownloadDir", "StartupDownloadDir", "Paks"] as [Text] {
                let folder = saved / part
                guard !folder.isLink else { continue }
                let nothingNew = folder.walk { _, info in
                    info.isFile && now - info.modifiedAt < seconds ? .stop : .into
                }
                if !nothingNew { return true }
            }
        }
        return false
    }
    /// The running game has looked for an update and got none, so nobody has to start it again. It writes Version.txt when it
    /// has looked, and also when a download begins: that one gets 20 seconds to show.
    func isSettled(age: Int, now: Int, quiet: Int) -> Bool {
        guard age > 0, !gotUpdateFiles(within: min(age, quiet), now: now) else { return false }
        guard age < quiet else { return true }
        let written = folders.map { $0 / "Version/Version.txt" }.filter(\.isFile).map { now - ($0.modified?.seconds ?? 0) }
        return written.isEmpty || written.contains { $0 < age && $0 >= 20 }   // a game without that file: only the time counts
    }
}

extension stat {
    var modifiedAt: Int {
        #if canImport(Darwin)
        return Int(st_mtimespec.tv_sec)
        #else
        return Int(st_mtim.tv_sec)
        #endif
    }
}

extension Text {
    /// How many lines have this in them. For logs of many megabytes.
    func lineCount(with piece: Text) -> Int {
        guard !piece.isEmpty, bytes.count >= piece.bytes.count else { return 0 }
        return bytes.withUnsafeBytes { (all: UnsafeRawBufferPointer) -> Int in
            piece.bytes.withUnsafeBytes { (wanted: UnsafeRawBufferPointer) -> Int in
                let start = all.baseAddress!, lastPlace = all.count - wanted.count
                var from = 0, count = 0
                while from <= lastPlace, let hit = memchr(start + from, Int32(wanted[0]), lastPlace - from + 1) {
                    let place = start.distance(to: UnsafeRawPointer(hit))
                    guard memcmp(hit, wanted.baseAddress!, wanted.count) == 0 else { from = place + 1; continue }
                    count += 1
                    guard let end = memchr(start + place, Int32(UInt8.newline), all.count - place) else { break }
                    from = start.distance(to: UnsafeRawPointer(end)) + 1
                }
                return count
            }
        }
    }
}

/// What the watcher next to a running game looks at every few seconds: the game's process, how long its log has been quiet,
/// and the GPU errors macOS wrote down. What to do about it is decided in silverctl/play-watch.sh.
func watchLook(_ facts: Facts, home: Home) throws -> Report {
    let withWindow = try Pattern("window_pattern", in: facts), starter = try Pattern("starter_pattern", in: facts)
    let now = try facts.number("now"), running = try Process.all()
    func oldest(_ wanted: Pattern) -> Int? { running.filter { wanted.matches($0.command) }.map(\.pid).min() }   // the one pgrep names first
    let game = oldest(withWindow) ?? oldest(starter)
    var out = Report()
    out.put("pid", game.map { Text($0) } ?? "")
    let log = try GameSaves(facts, home: home).latestLog
    out.put("log", log?.file.text ?? "")
    out.put("log_quiet", log.map { Text(now - $0.writtenAt) } ?? "")
    let errors = try facts.flag("gpu_live") ? (home.play / "gpu-live.log").read() ?? "" : ""
    out.put("gpu_fault", errors.lineCount(with: "[D3DMetal]") + errors.lineCount(with: "[D3DMetal:") > 0)
    out.put("gpu_ignored", errors.lineCount(with: "SubmissionsIgnored"))
    out.put("gpu_bytes", errors.bytes.count)
    return out
}
func gamePatching(_ facts: Facts, home: Home) throws -> Report {
    var out = Report()
    out.put("yes", try GameSaves(facts, home: home).gotUpdateFiles(within: try facts.number("within"), now: try facts.number("now")))
    return out
}
func updateSettled(_ facts: Facts, home: Home) throws -> Report {
    var out = Report()
    out.put("yes", try GameSaves(facts, home: home).isSettled(age: try facts.number("age"), now: try facts.number("now"), quiet: try facts.number("quiet")))
    return out
}
