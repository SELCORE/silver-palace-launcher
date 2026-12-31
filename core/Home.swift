/// The data folder and the files in it that Swift reads. The names have to match the ones in silverctl/*.sh.
struct Home {
    let root: Path
    init(_ root: Path) { self.root = root }

    var settings: Path { root / "settings.conf" }
    var wine: Wine { Wine(folder: root / "wine") }
    var previousWine: Wine { Wine(folder: root / "wine-previous") }
    var heldWine: Path { root / ".runtime-hold" }
    var wineChangedAt: Path { root / ".runtime-updated" }
    var executables: Path { root / "exes.conf" }
    var prefix: WindowsFolder { WindowsFolder(folder: root / "prefix", pending: root / ".prefix-bring-back") }
    var windows: Path { prefix.folder / "drive_c/windows" }
    var snapshots: Path { root / "snapshots" }
    var d3dmetal: Path { root / "engines/d3dmetal" }
    var appleTranslator: Path { root / "engines/crossarch" }   // for the arm64 Wine (silverctl/translator.sh)
    var engineChosenForUser: Path { root / ".engine-auto" }
    var lowSpec: Path { root / "low-spec.saved" }
    var launcherPaused: Path { root / ".launcher-paused" }
    var metal4Reset: Path { root / ".metal4-reset" }
    var safeRun: Path { root / ".safe-run" }
    var safeResult: Path { root / ".safe-result" }
    var recordingRate: Path { root / ".rec-fps" }
    var incidents: Path { root / "logs/incidents" }
    var play: Path { root / "playtime" }
    var launcherShown: Path { root / ".launcher-shown" }
    var cache: Path { root / "cache" }
    var downloadSample: Path { cache / "download-sample" }
    var downloadApplying: Path { cache / "download-applying" }
    var updateResult: Path { cache / "game-update.result" }
}

/// One Wine folder: the one in use, or the one kept for going back.
struct Wine {
    let folder: Path
    enum Kind { case standard, lite, arm64, custom }

    var runs: Bool { (folder / "bin/wine").isExecutable }
    var name: Text? { (folder / ".silver-runtime").firstLine }
    var engine: Text { (folder / ".silver-engine").firstLine ?? "none" }
    var isCustom: Bool { (folder / ".silver-custom").isFile }
    private var about: Path { folder / ".silver-wine" }
    var isArm64: Bool { about.value(of: "arch") == "arm64" }
    var hasACEPatch: Bool { about.value(of: "ace") == "builtin" }
    var kind: Kind {
        if isCustom { return .custom }
        if about.lines.contains("arch=arm64") { return .arm64 }
        return (name ?? "").hasSuffix("-lite") ? .lite : .standard
    }
}

/// The Windows folder Wine works in.
struct WindowsFolder {
    let folder: Path, pending: Path

    /// Complete enough to start a program. An install that was cut off leaves a drive_c without system files (issue #17).
    var isWhole: Bool {
        (folder / "drive_c/windows/system32/kernel32.dll").hasContent && !(folder / ".silver-broken").exists
            && ["system.reg", "user.reg"].allSatisfy { registryIsWhole(folder / $0) }
    }
    var isReady: Bool { isWhole && !pending.isFile }

    private func registryIsWhole(_ file: Path) -> Bool {
        guard file.exists else { return true }
        let start = (file.read(limit: 64)?.bytes ?? []).prefix { $0 != 0 }
        return Text(start).split(on: .newline).contains { $0.hasPrefix("WINE REGISTRY Version") }
    }
}

/// The Wine this launcher version comes with, after the kind in the settings and the beta server had their say.
struct PinnedWine {
    let name: Text
    let canInstall: Bool   // it has a checksum
}

extension Home {
    func holds(_ pinned: PinnedWine) -> Bool { heldWine.firstLine == pinned.name }

    /// A newer Wine is due: not for one the user built, and not for the version that was just taken back.
    func wineIsOutdated(_ pinned: PinnedWine) -> Bool {
        wine.runs && pinned.canInstall && !wine.isCustom && (wine.name ?? "") != pinned.name && !holds(pinned)
    }
    /// The Wine from before the last change, when going back to it is possible: another version of the same kind.
    var wineToGoBackTo: Text? {
        guard previousWine.runs, wine.runs, let old = previousWine.name, !old.isEmpty, old != (wine.name ?? ""),
              previousWine.kind == wine.kind else { return nil }
        return old
    }
    /// Why the game is drawn with DXMT, empty when it isn't (or won't be from the next start on).
    func reasonForDXMT(_ settings: Settings) -> Text {
        guard wine.runs else { return "" }
        if wine.isArm64 { return "arm64" }
        if settings[.engine] == "dxmt" { return engineChosenForUser.isFile ? "auto" : "chosen" }
        return (d3dmetal / "external/D3DMetal.framework").isFolder ? "" : "missing"
    }
}
