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
    /// Two names on the same disk change places in one step: at no moment is one of them missing.
    /// 0: done, 1: not now (the caller may try again), 3: this disk or system can't do it.
    func exchange(with other: Path) -> Int32 {
        #if canImport(Darwin)
        if withCPath({ a in other.withCPath { renamex_np(a, $0, UInt32(RENAME_SWAP)) } }) == 0 { return 0 }
        return [ENOTSUP, EINVAL, EXDEV, ENOENT].contains(errno) ? 3 : 1
        #else
        return 3   // only a mac has the launcher app
        #endif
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

extension Path {
    /// A copy with dates and rights. A clone where the disk can do that: no time, no space.
    func copy(to new: Path) throws {
        #if canImport(Darwin)
        if succeeds(["cp", "-cRp", text, new.text], within: 600) { return }
        if isFolder { try new.removeAll() }
        #endif
        guard succeeds(["cp", "-Rp", text, new.text], within: 3600) else { throw Failed(path: new) }
    }
    /// One file with its date and rights. A link gives the file it points to.
    func copyFile(to new: Path) throws {
        guard succeeds(["cp", "-p", text, new.text], within: 600) else { throw Failed(path: new) }
    }
    /// Are the system programs in this Windows folder arm64 ones? The machine value in kernel32.dll's PE header says so.
    var isForArm64: Bool {
        guard let head = (self / "system32/kernel32.dll").read(limit: 65536)?.bytes, head.count >= 64 else { return false }
        let at = (0..<4).reduce(0) { $0 | Int(head[60 + $1]) << (8 * $1) } + 4
        return at + 1 < head.count && head[at] == 0x64 && head[at + 1] == 0xAA
    }
}
private extension Wine {
    var isArm64Build: Bool { (folder / ".silver-wine").lines.contains("arch=arm64") }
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

/// Changing Wine, the part that is only files: names change and leftovers go, no program is started. Every step may be cut off
/// anywhere (killed, no power, disk full) and done again from the start, by this or by the shell version: it goes on from what
/// is there. The caller holds the lock (silverctl/change.sh).
struct WineSwap {
    let home: Home
    let owner: Text, keep: Bool   // who writes the record from here on

    private var wine: Path { home.wine.folder }
    private var previous: Path { home.previousWine.folder }
    private var old: Path { home.root / ".runtime-old" }
    private var record: Path { home.root / ".runtime-swap" }
    private var shadersBuilt: Path { home.root / "shader-built" }
    private var shaders: Path { home.cache / "kosmickrisp" }
    private var oldShaders: Path { home.cache / "kosmickrisp.old" }

    /// The new Wine goes in, the one in use is put beside it.
    func putIn(_ new: Path, oldRan: Text, oldKind: Text) throws {
        if new.isFolder {
            // no Wine but an old one: cut off between the two names. That old one may be the only Wine there is
            let isFirstTry = wine.isFolder || !old.isFolder
            if isFirstTry { try old.removeAll() }
            try note(.swap, oldRan: oldRan, oldKind: oldKind, keep: keep)
            if isFirstTry { try dropShaders(unlessDriverOf: new) }
            if wine.isFolder { try wine.move(to: old) }
            try new.move(to: wine)
        }
        guard wine.isFolder else { throw Path.Failed(path: new) }
        try note(.fit, oldRan: oldRan, oldKind: oldKind, keep: keep)
    }

    /// The new Wine is in: the old one is kept for going back. One that didn't run doesn't replace one that does.
    func keepOld(ran: Bool, now: Int) throws {
        if oldShaders.exists { shadersBuilt.remove(); try oldShaders.removeAll() }   // they are gone, so they are made again
        guard old.isFolder else { return }
        guard ran || !home.previousWine.runs else { return try old.removeAll() }
        try previous.removeAll()
        home.wineChangedAt.replace(with: Text(now) + "\n")   // before the move: after it a second try would find nothing to do
        try old.move(to: previous)
    }

    /// The new Wine was tried and runs: what was only kept for the case that it doesn't goes, and the change is over.
    func end(spaceIsLow: Bool) throws {
        let name = home.wine.name ?? "", dropped = home.root / ".runtime-new.drop"
        try dropped.removeAll()
        if previous.isFolder, home.previousWine.name ?? "" == name || (spaceIsLow && !keep) {
            // its name goes first: half of a Wine must not be taken for one to go back to. the next install clears it too
            try previous.move(to: dropped)
            try dropped.removeAll()
        }
        if home.heldWine.firstLine == name { home.heldWine.remove() }
        try dropAsideEnvironment()
        record.remove()
    }

    /// Puts things right after a change that was cut off.
    func recover(wineRuns: Bool) throws {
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
        if wine.isFolder && previous.isFolder {
            try environmentAsBefore()
            if !home.previousWine.isArm64Build { try environmentForIntel() }
            try dropShaders(unlessDriverOf: previous)
            try old.removeAll(); try wine.move(to: old)
        }
        if !wine.isFolder { try previous.move(to: wine) }
        try dropAsideEnvironment()
        try old.removeAll(); try oldShaders.removeAll()
    }
    /// The environment that was put aside isn't needed any more. It loses its name first: one that is only half removed must
    /// not be taken for a whole one and put back.
    private func dropAsideEnvironment() throws {
        if home.asideWindows.isFolder {
            try home.droppedWindows.removeAll()
            try home.asideWindows.move(to: home.droppedWindows)
        }
        try home.droppedWindows.removeAll(); home.asideRegistry.remove()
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
    /// Going back from the arm64 Wine: the Windows folder and system.reg from before it come back, and the arm64 ones are put
    /// aside until the change is through. Without a copy only the folder goes, and Wine makes a new one.
    private func environmentForIntel() throws {
        guard home.windows.isForArm64 else { return }
        for leftover in [home.asideWindows, home.newWindows, home.droppedWindows, home.asideRegistry] { try leftover.removeAll() }
        let registry = home.prefix.folder / "system.reg"
        if home.savedWindows.isFolder { try home.savedWindows.copy(to: home.newWindows) }
        if registry.isFile { try registry.copy(to: home.asideRegistry) }
        try home.windows.move(to: home.asideWindows)
        if home.newWindows.isFolder {
            do {
                try home.newWindows.move(to: home.windows)
                if home.savedRegistry.isFile { try home.savedRegistry.copy(to: registry) }
            } catch { try environmentAsBefore(); throw error }
        }
        (home.prefix.folder / ".update-timestamp").remove(); home.settingsApplied.remove()   // wineboot and the launcher fit both again
    }
    /// The shaders the arm64 Wine saved are only good for the very same driver.
    private func dropShaders(unlessDriverOf other: Path) throws {
        guard shaders.exists else { return }   // put aside already, maybe by a try that was cut off
        try oldShaders.removeAll()
        let driver: Text = "lib/external/libvulkan_kosmickrisp.dylib"
        if (wine / driver).hasContent, let now = (wine / driver).read(), now == (other / driver).read() { return }
        do { try shaders.move(to: oldShaders) } catch { try shaders.removeAll() }
    }
    private func note(_ stage: WineChange.Stage, _ change: WineChange, oldRan: Text) throws {
        try note(stage, oldRan: oldRan, oldKind: change.oldKind, keep: keep || change.keep)
    }
    private func note(_ stage: WineChange.Stage, oldRan: Text, oldKind: Text, keep: Bool) throws {
        let line: Text = .joined([Text(stage.rawValue.utf8), oldRan, oldKind, owner, keep ? "1" : "0"], by: " ")
        guard record.replace(with: line + "\n") else { throw Path.Failed(path: record) }
    }
}

private extension Home {
    var asideWindows: Path { prefix.folder / "drive_c/windows.arm64" }
    var newWindows: Path { prefix.folder / "drive_c/windows.new" }
    var droppedWindows: Path { prefix.folder / "drive_c/windows.drop" }
    var asideRegistry: Path { prefix.folder / "system.reg.arm64" }
    var savedWindows: Path { root / "prefix-before-arm64/windows" }
    var savedRegistry: Path { root / "prefix-before-arm64/system.reg" }
    var settingsApplied: Path { prefix.folder / ".silver-applied" }
}

/// These say nothing. When one can't finish it ends with an error, and the shell version goes on from wherever it got to.
extension WineSwap {
    init(_ facts: Facts, home: Home) throws {
        self.init(home: home, owner: try facts.text("owner"), keep: try facts.flag("keep"))
    }
}
func recoverWine(_ facts: Facts, home: Home) throws -> Report {
    try WineSwap(facts, home: home).recover(wineRuns: facts.flag("wine_running"))
    return Report()
}
func swapWine(_ facts: Facts, home: Home) throws -> Report {
    try WineSwap(facts, home: home).putIn(Path(facts.text("new")), oldRan: facts.text("old_ran"), oldKind: facts.text("old_kind"))
    return Report()
}
func keepOldWine(_ facts: Facts, home: Home) throws -> Report {
    try WineSwap(facts, home: home).keepOld(ran: facts.flag("old_ran"), now: Int(time(nil)))
    return Report()
}
func endWineSwap(_ facts: Facts, home: Home) throws -> Report {
    try WineSwap(facts, home: home).end(spaceIsLow: facts.flag("low_space"))
    return Report()
}
