#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// A copy of the Windows folder, the registry and the settings from before an update: snapshots/<date>-<time>-<kind>/ with
/// windows/ reg/ state/ game/ and meta, which comes last. silverctl/snapshots.sh decides when one is made or put back.
struct Snapshot {
    let folder: Path
    let kind: Text, when: Text, game: Text, wine: Text, arch: Text
    private let wasWhole: Bool

    /// nil for one that isn't finished.
    init?(_ folder: Path) {
        let meta = folder / "meta"
        guard folder.isFolder, meta.read(limit: 1) != nil else { return nil }
        var about: [Text: Text] = [:]
        for line in meta.lines { if let (key, value) = line.cut(at: .equals) { about[key] = value } }   // the last one counts
        self.folder = folder
        kind = about["kind"] ?? ""; game = about["game"] ?? ""; wine = about["wine"] ?? ""; arch = about["arch"] ?? ""
        when = about["when"].flatMap { $0.isAllDigits ? $0 : nil } ?? "0"
        wasWhole = about["ok"] == "1"
    }
    var id: Text { folder.name }
    /// What it was made before: the kind in its name.
    static func occasion(of id: Text) -> Text { id.split(on: .minus).last ?? id }
    /// The versions it holds. Two with the same ones can stand in for each other.
    var versions: Text { game + "|" + wine }
    /// The system files of the arm64 Wine and the normal one don't mix.
    func fits(_ arch: Text) -> Bool { wasWhole && self.arch == arch && (folder / "windows/system32/kernel32.dll").hasContent }
}
private extension Text {
    var isAllDigits: Bool { !isEmpty && bytes.allSatisfy(\.isDigit) }
}

/// The files of the snapshots. Every step may be cut off anywhere and done again from the start, by this or by the shell.
struct SnapshotStore {
    let home: Home
    private var root: Path { home.snapshots }
    private var prefix: Path { home.prefix.folder }

    private static let registry: [Text] = ["system.reg", "user.reg", "userdef.reg", ".silver-applied"]
    /// settings.conf and the notes that only make sense together with it.
    private static let state: [Text] = ["settings.conf", "low-spec.saved", "low-spec.fsrmark", ".fsr-fg-applied", ".web-gpu-applied",
                                        ".dx-applied", ".dx-chosen", ".preset-battery", ".engine-auto", ".rec-fps"]
    private static let gameSettings: [Text] = ["Config/WindowsClient/GameUserSettings.ini", "Config/WindowsClient/Engine.ini",
                                               "LocalCache/GraphicsQuality.json"]

    /// The finished ones, newest first: the names are dates.
    var all: [Snapshot] {
        root.names.reversed().filter { $0.bytes.first?.isDigit == true }.compactMap { Snapshot(root / $0) }
    }

    /// Fills .part-<id>, which the shell has made, and gives it its name.
    func make(_ id: Text, about: Text, gameFolder: Path) throws {
        let part = root / (".part-" + id)
        if !part.isFolder, (root / id / "meta").isFile { return }   // cut off after the last step
        for name: Text in ["windows", "reg", "state", "game", "meta"] { try (part / name).removeAll() }
        guard part.withCPath({ chmod($0, 0o700) }) == 0 else { throw Path.Failed(path: part) }   // the registry can hold traces of a login
        for name: Text in ["reg", "state", "game"] { (part / name).makeFolder() }
        try home.windows.copy(to: part / "windows")
        for name in Self.registry { try keep(prefix / name, as: part / "reg" / name) }
        for name in Self.state { try keep(home.root / name, as: part / "state" / name) }
        for name in Self.gameSettings { try keep(gameFolder / name, as: part / "game" / name) }
        guard (part / "meta").replace(with: about + "\n") else { throw Path.Failed(path: part) }
        try part.move(to: root / id)
    }
    private func keep(_ file: Path, as copy: Path) throws {
        guard file.isFile else { return }
        copy.folder.makeFolder()
        try file.copyFile(to: copy)
    }

    /// Its name goes first: half of one must not stay in the list.
    private func drop(_ snapshot: Snapshot) throws {
        let dropped = root / (".drop-" + snapshot.id)
        try dropped.removeAll()
        try snapshot.folder.move(to: dropped)
        try dropped.removeAll()
    }

    /// From before a game update: the newest `top`, and behind them the newest one of each other version, up to `top` + 1
    /// versions in all. From before a new Wine and from before going back: two each. `keep` stays in any case, and so do the
    /// ones made by hand. One that can't be removed doesn't stop the rest.
    func prune(keep: Text, top: Int) {
        let all = self.all
        var seen: Set<Text> = [], count = 0
        for s in all where Snapshot.occasion(of: s.id) == "patch" {
            count += 1
            let isNewVersion = seen.insert(s.versions).inserted
            if count <= top || s.id == keep || (isNewVersion && seen.count <= top + 1) { continue }
            try? drop(s)
        }
        for occasion: Text in ["wine", "undo"] {
            for s in all.filter({ Snapshot.occasion(of: $0.id) == occasion }).dropFirst(2) where s.id != keep { try? drop(s) }
        }
        for name in root.names where name.hasPrefix(".part-") || name.hasPrefix(".drop-") {   // cut off while they were made or removed
            let leftover = root / name
            if leftover.isFolder, !isBeingMade(leftover) { try? leftover.removeAll() }
        }
    }
    private func isBeingMade(_ part: Path) -> Bool {
        (part / "pid").lines.contains { line in
            guard line.fields.count == 1, let n = line.fields[0].wholeNumber, let pid = pid_t(exactly: n) else { return false }
            return kill(pid, 0) == 0
        }
    }

    /// Puts the files back. Everything new is made beside the old first: when there is no room for it, nothing in use has
    /// changed. The kind of Wine stays as it is now, because it belongs to the Wine that is installed.
    func putBack(_ id: Text, wineKind: Text, gameFolder: Path) throws {
        let saved = root / id, windows = home.windows
        let new = Path(windows.text + ".snap-new"), old = Path(windows.text + ".snap-old")
        guard windows.folder.isFolder, (saved / "windows").isFolder else { throw Path.Failed(path: saved) }
        // cut off between the two names last time: what was in use goes back first, so that a disk that is full now doesn't
        // leave it without a Windows folder
        if !windows.isFolder, old.isFolder { try old.move(to: windows) }

        try new.removeAll()
        do {
            try (saved / "windows").copy(to: new)
            for name in Self.registry {
                let file = saved / "reg" / name, draft = prefix / (name + ".snap-new")
                draft.remove()
                if file.isFile { try file.copyFile(to: draft) }
            }
        } catch { try? new.removeAll(); throw error }

        if windows.isFolder { try old.removeAll(); try windows.move(to: old) }
        do { try new.move(to: windows) } catch { try? old.move(to: windows); throw error }
        for name in Self.registry {
            let draft = prefix / (name + ".snap-new")
            if draft.isFile { try draft.move(to: prefix / name) } else { (prefix / name).remove() }
        }
        for name: Text in [".update-timestamp", ".silver-broken"] { (prefix / name).remove() }   // wineboot fits it to the Wine again
        try? old.removeAll()

        for name in Self.state {
            let file = saved / "state" / name, mine = home.root / name
            if name == "settings.conf" { try putSettings(file, in: mine, wineKind: wineKind) }
            else if file.isFile { try swapIn(file, as: mine) }
            else { mine.remove() }
        }
        guard gameFolder.isFolder else { return }
        for name in Self.gameSettings {
            let file = saved / "game" / name, mine = gameFolder / name
            guard file.isFile else { continue }
            mine.folder.makeFolder()
            try swapIn(file, as: mine)
        }
    }
    private func swapIn(_ file: Path, as mine: Path) throws {
        let draft = Path(mine.text + ".snap-new")
        try file.copyFile(to: draft)
        try draft.move(to: mine)
    }
    /// Without the file everything was at its default then.
    private func putSettings(_ file: Path, in mine: Path, wineKind: Text) throws {
        let key: Text = "runtime_flavor="
        var lines: [Text] = []
        if file.isFile {
            guard let text = file.read() else { throw Path.Failed(path: file) }
            lines = text.split(on: .newline)
            if lines.last?.isEmpty == true { lines.removeLast() }
        }
        lines = lines.filter { !$0.hasPrefix(key) } + [key + wineKind]
        guard mine.replace(with: Text(lines.flatMap { $0.bytes + [.newline] })) else { throw Path.Failed(path: mine) }
    }
}

/// `silverctl snapshots`: snapshot=<id>|<kind>|<when>|<game version>|<Wine>|<1 when it can be put back>
func snapshotList(home: Home) -> Report {
    let arch: Text = home.wine.isArm64 ? "arm64" : "x86_64"
    var out = Report()
    for s in SnapshotStore(home: home).all {
        out.put("snapshot", .joined([s.id, s.kind, s.when, s.game, s.wine, s.fits(arch) ? "1" : "0"], by: "|"))
    }
    return out
}
// These say nothing. When one can't finish it ends with an error, and the shell version starts it again.
func makeSnapshot(_ facts: Facts, home: Home) throws -> Report {
    try SnapshotStore(home: home).make(facts.text("snapshot"), about: facts.text("about"), gameFolder: Path(facts.text("saved")))
    return Report()
}
func pruneSnapshots(_ facts: Facts, home: Home) throws -> Report {
    try SnapshotStore(home: home).prune(keep: facts.text("keep"), top: facts.number("top"))
    return Report()
}
func putSnapshot(_ facts: Facts, home: Home, settings: Settings) throws -> Report {
    try SnapshotStore(home: home).putBack(facts.text("snapshot"), wineKind: settings[.runtime_flavor], gameFolder: Path(facts.text("saved")))
    return Report()
}
