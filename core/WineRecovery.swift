#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

extension Path {
    struct Failed: Error { let path: Path }

    /// Renames, over a file that is there already. Both sides are in the data folder, so it happens whole or not at all.
    func move(to new: Path) throws {
        guard withCPath({ from in new.withCPath { rename(from, $0) } }) == 0 else { throw Failed(path: self) }
    }
    /// Removes a file or a folder with all that is in it. A link goes, what it points to stays. Nothing there is fine.
    func removeAll() throws {
        guard let info = ownInfo else { return }
        if info.isFolder {
            for name in names where name != "." && name != ".." { try (self / name).removeAll() }
            release()
        } else { remove() }
        guard ownInfo == nil else { throw Failed(path: self) }
    }
}

/// How far a change of Wine got, in .runtime-swap: "<stage> <old Wine ran, 1|0> <old kind> <pid> <script> <keep the old one, 1|0>".
struct WineChange {
    enum Stage: String {
        case prefix     // the Windows folder is being put back to the other kind of Wine
        case swap       // the names are being changed: the old Wine is in .runtime-old
        case fit        // the new Wine is in, it still has to be tried
        case back = "return"   // the new one doesn't run, the old one is on its way back
    }
    var stage: Stage?   // nil: nobody knows this word
    let oldRan: Text, oldKind: Text, keep: Bool

    /// Without a record it was a launcher version that didn't write one yet, and there was only the change of names.
    init(_ file: Path) {
        let words = (file.firstLine ?? "swap 1 none").fields
        stage = Stage(rawValue: String(decoding: words[0].bytes, as: UTF8.self))
        oldRan = words[1]; oldKind = words[2]; keep = words.count == 6 && words[5] == "1"
    }
}

/// Puts things right after a change of Wine was cut off (killed, no power, disk full). Only names change and leftovers go;
/// it starts no program. It may be cut off itself at any point: the record is changed last, and the next command does the
/// rest. The caller holds the lock (silverctl/change.sh).
struct WineRecovery {
    let home: Home, wineRuns: Bool
    let owner: Text, keep: Bool   // who writes the record from here on

    struct NotMovedYet: Error {}

    private var wine: Path { home.wine.folder }
    private var previous: Path { home.previousWine.folder }
    private var old: Path { home.root / ".runtime-old" }
    private var record: Path { home.root / ".runtime-swap" }
    private var shaders: Path { home.cache / "kosmickrisp" }
    private var oldShaders: Path { home.cache / "kosmickrisp.old" }

    func run() throws {
        let change = WineChange(record)
        switch change.stage {
        case .prefix:
            if !wineRuns { try environmentAsBefore(); record.remove() }
        case .swap:
            if wine.isFolder && old.isFolder { return try note(.fit, change, oldRan: change.oldRan) }   // the new Wine made it in
            if !wine.isFolder && old.isFolder { try old.move(to: wine) }
            if !wineRuns {
                if !shaders.exists && oldShaders.exists { try? oldShaders.move(to: shaders) }
                try environmentAsBefore(); record.remove()
            }
        case .fit: break   // the next start or repair tries it
        case .back:
            if !wineRuns { try finishGoingBack(); try note(.fit, change, oldRan: "0") }
        case nil: record.remove()
        }
    }

    private func finishGoingBack() throws {
        // with both there, the environment may have to be copied for the other kind of Wine: still the shell's
        if wine.isFolder && previous.isFolder { throw NotMovedYet() }
        if !wine.isFolder { try previous.move(to: wine) }
        // the environment that was put aside isn't needed any more. it loses its name first: one that is only half removed
        // must not be taken for a whole one and put back
        if home.asideWindows.isFolder {
            try home.droppedWindows.removeAll()
            try home.asideWindows.move(to: home.droppedWindows)
        }
        try home.droppedWindows.removeAll(); home.asideRegistry.remove()
        try old.removeAll(); try oldShaders.removeAll()
    }
    /// The Windows folder as it was before the change, when it was put aside.
    private func environmentAsBefore() throws {
        if home.asideWindows.isFolder {
            try home.newWindows.removeAll()
            if home.windows.isFolder { try home.windows.removeAll() }
            // the registry first: with the folder moved and this cut off, the next run would find nothing put aside and throw
            // the registry that belongs to it away
            if home.asideRegistry.isFile { try home.asideRegistry.move(to: home.prefix.folder / "system.reg") }
            try home.asideWindows.move(to: home.windows)
        }
        try home.newWindows.removeAll(); try home.droppedWindows.removeAll(); home.asideRegistry.remove()
    }
    private func note(_ stage: WineChange.Stage, _ change: WineChange, oldRan: Text) throws {
        let line: Text = .joined([Text(stage.rawValue.utf8), oldRan, change.oldKind, owner, keep || change.keep ? "1" : "0"], by: " ")
        guard record.replace(with: line + "\n") else { throw Path.Failed(path: record) }
    }
}

private extension Home {
    var windows: Path { prefix.folder / "drive_c/windows" }
    var asideWindows: Path { prefix.folder / "drive_c/windows.arm64" }
    var newWindows: Path { prefix.folder / "drive_c/windows.new" }
    var droppedWindows: Path { prefix.folder / "drive_c/windows.drop" }
    var asideRegistry: Path { prefix.folder / "system.reg.arm64" }
}

/// Says nothing. When it can't finish it ends with an error, and the shell version goes on from wherever this one got to.
func recoverWine(_ facts: Facts, home: Home) throws -> Report {
    try WineRecovery(home: home, wineRuns: facts.flag("wine_running"), owner: facts.text("owner"), keep: facts.flag("keep")).run()
    return Report()
}
