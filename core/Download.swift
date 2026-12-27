/// How far the official launcher is with a download.
enum DownloadState: String {
    case none, downloading, installing, paused, stalled, scheduled, done
}

/// What the last look at the download folder saw: "<when> <bytes> <when the size last changed>". All 0 when there was none.
struct DownloadSample {
    var time = 0, bytes = 0, changed = 0
    private static let pauseAfter = 30, stallAfter = 90   // seconds without a change, launcher closed and open

    init(time: Int, bytes: Int, changed: Int) { self.time = time; self.bytes = bytes; self.changed = changed }
    init(_ record: Fields) {
        guard let t = record[0].count(digits: 12), let b = record[1].count(digits: 18) else { return }
        time = t; bytes = b
        changed = record.count == 3 ? record[2].count(digits: 12) ?? 0 : 0
    }
    var record: Text { .joined([Text(time), Text(bytes), Text(changed)], by: " ") + "\n" }

    /// The state now that the folder holds this many bytes. `isUnpacking` is slow, and only asked when nothing else tells.
    func state(bytes new: Int, now: Int, launcherRuns: Bool, isUnpacking: () -> Bool) -> DownloadState {
        guard time > 0 else { return .downloading }   // nothing to compare with yet
        if new != bytes { return new > bytes ? .downloading : .installing }
        let still = now - changed
        guard launcherRuns else { return still > Self.pauseAfter ? .paused : .downloading }
        guard still > Self.stallAfter else { return .downloading }
        // with everything received, the official launcher reads the parts through before it unpacks them, and the folder keeps
        // its size meanwhile. that is not a stall (reported 2026-12-16 at 44.1 GB)
        return isUnpacking() ? .installing : .stalled
    }
    /// The sample to keep for the next look.
    func next(bytes new: Int, now: Int) -> DownloadSample {
        let moved = time > 0 && new != bytes
        return DownloadSample(time: now, bytes: new, changed: moved || changed <= 0 ? now : changed)
    }
    /// MB per second since this sample.
    func rate(bytes new: Int, now: Int) -> Int {
        time > 0 && new > bytes && now > time ? (new - bytes) / (now - time) / 1_048_576 : 0
    }
}

/// The download folder measured in one pass.
struct ReceivedFiles {
    private(set) var bytes = 0, parts = 0
    private struct FileID: Hashable { let device, number: UInt64 }

    init(_ folder: Path) {
        guard let own = folder.ownInfo else { return }
        var blocks = Int(own.st_blocks), parts = 0, counted: Set<FileID> = []
        if own.isFolder {
            folder.walk { name, info in
                if !info.isFolder, info.st_nlink > 1 {   // a file with two names takes its space once
                    let id = FileID(device: UInt64(truncatingIfNeeded: info.st_dev), number: UInt64(truncatingIfNeeded: info.st_ino))
                    if counted.insert(id).inserted { blocks += Int(info.st_blocks) }
                } else { blocks += Int(info.st_blocks) }
                if info.isFile, Self.isPart(name) { parts += 1 }
                return .into
            }
        }
        bytes = (blocks + 1) / 2 * 1024   // blocks are 512 bytes, du counts in 1024
        self.parts = parts
    }
    /// *.zip.[0-9]*
    static func isPart(_ name: Text) -> Bool {
        let mark: Text = ".zip."
        return name.places(of: mark).contains { i in
            let next = i + mark.bytes.count
            return next < name.bytes.count && name.bytes[next].isDigit
        }
    }
}

/// The game folder while the official launcher may be working in it.
struct GameFolder {
    let folder: Path, launcherPIDs: Text, now: Int
    var download: Path { folder / "Downloading" }

    /// The download folder stands still, but the launcher reads the parts, or something appeared next to them.
    var isUnpacking: Bool {
        let open = output(of: ["lsof", "-Fa", "+D", download.text], within: 5)
        if open.split(on: .newline).contains("ar") { return true }
        return hasFile(changedWithin: 120) { name, atTop in atTop && name == "Downloading" }
    }
    /// The download folder is gone: are game files still being written? Settings and logs don't count.
    var isBeingWritten: Bool {
        hasFile(changedWithin: 60, unlike: ".log") { name, atTop in
            name == "Saved" || name.lowercased == "logs" || (atTop && name == "Downloading")
        }
    }
    /// The official launcher holds a game file open (it checks files without writing them).
    var isHeldOpen: Bool {
        guard !launcherPIDs.isEmpty else { return false }
        let inside = "/" + folder.name + "/"
        var isFile = false
        for line in output(of: ["lsof", "-a", "-p", launcherPIDs, "-d", "^cwd,^txt", "-Ftn"], within: 5).split(on: .newline) {
            if line.hasPrefix("t") { isFile = line == "tREG" }
            guard isFile, line.hasPrefix("n"), line.contains(inside), !line.contains("/Saved/") else { continue }
            let low = line.lowercased
            if !low.contains("/logs/"), !low.hasSuffix(".log") { return true }
        }
        return false
    }

    private func hasFile(changedWithin seconds: Int, unlike ending: Text? = nil, skipping skip: (Text, Bool) -> Bool) -> Bool {
        var found = false
        func look(in folder: Path, atTop: Bool) {
            for name in folder.names where !found && name != "." && name != ".." && !skip(name, atTop) {
                let path = folder / name
                guard let info = path.ownInfo else { continue }
                if info.isFolder { look(in: path, atTop: false) }
                else if info.isFile, info.changedAt > now - seconds, ending.map({ !name.lowercased.hasSuffix($0) }) ?? true { found = true }
            }
        }
        look(in: folder, atTop: true)
        return found
    }
}

/// The note that a download was seen: "<when its folder went away> <when unpacking was last seen>", 0 0 while the folder is
/// there. Without it the launcher was closed right after a download, before the update was in place (reported 12/22).
struct Unpacking {
    static let longest = 7200, openLongest = 600, pause = 120   // seconds
    static let folderStillThere: Text = "0 0"

    /// Is the official launcher still putting files in place? `changes` gets what the note has to become.
    static func goesOn(_ note: Path, game: GameFolder, gameRuns: Bool, launcherRuns: Bool, changes: inout [Change]) -> Bool {
        guard note.isFile else { return false }
        if gameRuns { changes.append(.remove(note)); return false }   // it runs, so all of it is in place
        guard launcherRuns else { return false }
        let record = note.record, now = game.now
        var gone = 0, seen = 0
        if record.count == 2, let g = record[0].count(digits: 12), let s = record[1].count(digits: 12) { gone = g; seen = s }
        func keep() { changes.append(.write(note, Text(gone) + " " + Text(seen) + "\n")) }
        if gone == 0 || gone > now || seen > now { gone = now; seen = now; keep() }
        if now - gone < longest {
            if game.isBeingWritten { seen = now; keep(); return true }
            if now - seen < openLongest, game.isHeldOpen { return true }
            if now - seen <= pause { return false }   // may only be a short break: keep the note
        }
        changes.append(.remove(note))
        return false
    }
}

/// `silverctl download-status`: asked every few seconds while the app is open. It keeps its own sample to compare with.
func downloadStatus(_ facts: Facts, home: Home, settings: Settings) throws -> Report {
    let now = try facts.number("now")
    let launcherRuns = try facts.flag("launcher_running"), gameRuns = try facts.flag("game_running")
    let game = GameFolder(folder: Path(try facts.text("game_dir")), launcherPIDs: try facts.text("launcher_pids"), now: now)
    let isHeld = try facts.flag("download_held")
    var out = Report()
    var state: DownloadState, bytes = 0, parts = 0, rate = 0
    var sample = DownloadSample(time: now, bytes: 0, changed: now)

    if game.download.isFolder {
        let before = DownloadSample(home.downloadSample.record), received = ReceivedFiles(game.download)
        bytes = received.bytes; parts = received.parts
        state = before.state(bytes: bytes, now: now, launcherRuns: launcherRuns) { game.isUnpacking }
        rate = before.rate(bytes: bytes, now: now)
        sample = before.next(bytes: bytes, now: now)
        if launcherRuns, home.downloadApplying.firstLine != Unpacking.folderStillThere {
            out.changes.append(.write(home.downloadApplying, Unpacking.folderStillThere + "\n"))
        }
        if isHeld { state = .scheduled; sample.changed = now }   // outside the hours the user allows
    } else if Unpacking.goesOn(home.downloadApplying, game: game, gameRuns: gameRuns, launcherRuns: launcherRuns, changes: &out.changes) {
        state = .installing
    } else {
        state = (game.folder / "SilverPalaceClient.exe").isFile ? .done : .none
    }
    out.changes.append(.write(home.downloadSample, sample.record))

    out.put("state", Text(state.rawValue.utf8))
    out.put("dl_hours", settings[.dl_hours])
    out.put("dl_limit", settings[.dl_limit])
    out.put("bytes", bytes)
    let tenths = (bytes * 10 + 536_870_912) / 1_073_741_824
    out.put("gb", Text(tenths / 10) + "." + Text(tenths % 10))
    out.put("parts", parts)
    out.put("rate_mb", rate)
    out.put("launcher", launcherRuns ? "running" : "off")
    out.put("window", home.launcherShown.isFile ? "shown" : "hidden")
    out.put("game_dir", game.folder.text)
    // a new version comes into Downloading/<version now>_<new version>/
    let patch = game.download.names.first { !$0.hasPrefix(".") && $0.cut(at: UInt8(ascii: "_")) != nil && (game.download / $0).isFolder }
    out.put("target", patch?.cut(at: UInt8(ascii: "_"))?.tail ?? "")
    if home.updateResult.isFile { out.put("last_result", home.updateResult.firstLine ?? "") }
    return out
}
