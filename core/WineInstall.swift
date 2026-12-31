/// Unpacks a Wine package into a new folder and labels it, ready to be tried and put in (WineSwap). Nothing in use is touched, so
/// a try that was cut off is simply made again. The shell has checked the package's checksum.
struct WinePackage {
    let archive: Path
    /// The file the user picked. nil: the version this launcher comes with.
    let pickedFile: Text?
    let name: Text

    func unpack(into folder: Path) throws {
        try folder.removeAll()
        folder.makeFolder()
        guard succeeds(["tar", "-xJf", archive.text, "-C", folder.text], within: 1800) else { throw Path.Failed(path: archive) }
        let wine = folder / "wine"
        guard (wine / "bin/wine").isExecutable else { throw Path.Failed(path: wine) }
        #if canImport(Darwin)
        _ = succeeds(["xattr", "-dr", "com.apple.quarantine", wine.text], within: 600)   // macOS would refuse to start it
        #endif
        if let pickedFile { try label(wine, ".silver-custom", pickedFile) }   // the launcher doesn't replace this one by itself
        try label(wine, ".silver-runtime", pickedFile.map { ownName(of: wine) ?? $0.withoutTarEnding } ?? name)
        try label(wine, ".silver-engine", "dxmt")
    }
    private func ownName(of wine: Path) -> Text? {
        guard let name = (wine / ".silver-wine").value(of: "name"), !name.isEmpty else { return nil }
        return name
    }
    private func label(_ wine: Path, _ file: Text, _ text: Text) throws {
        guard (wine / file).replace(with: text + "\n") else { throw Path.Failed(path: wine / file) }
    }
}

private extension Text {
    /// "mine.tar.xz" is "mine".
    var withoutTarEnding: Text { places(of: ".tar.").last.map { Text(bytes[..<$0]) } ?? self }
}

func unpackWine(_ facts: Facts, home: Home) throws -> Report {
    let picked = try facts.text("picked_file")
    let package = WinePackage(archive: Path(try facts.text("archive")), pickedFile: picked.isEmpty ? nil : picked, name: try facts.text("name"))
    try package.unpack(into: Path(facts.text("folder")))
    return Report()
}
