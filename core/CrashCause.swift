/// Why a game ended, in one word, from what it, Wine and macOS left behind. silverctl/crash.sh says what each word means.
struct CrashCause {
    let since: Int, home: Home, crashes: [Path]
    let rayTracing: Pattern, gpuError: Pattern, noMemory: Pattern

    init(_ facts: Facts, home: Home) throws {
        since = try facts.number("since"); self.home = home
        rayTracing = try Pattern("ray_tracing_pattern", in: facts)
        gpuError = try Pattern("gpu_error_pattern", in: facts)
        noMemory = try Pattern("no_memory_pattern", in: facts, ignoringCase: true)
        var all: [Path] = []
        for folder in try GameSaves(facts, home: home).folders.map({ $0 / "Crashes" }) {
            for name in folder.names where !name.hasPrefix(".") { all.append(folder / name / "CrashContext.runtime-xml") }
        }
        crashes = all
    }
    var word: Text? {
        if gpuLive.linesToMatch().contains(where: rayTracing.matches) || gpuErrors.contains(where: rayTracing.matches) || leftRayTracing { return "rt" }
        // closed by hand, or ended by something that says so itself
        for flag in ["stopped", "gpu-crash", "auto-quit", "mem-quit"] as [Text] where happened(flag) { return nil }
        guard happened("crash") else { return nil }
        let report = Path(.joined(Array((home.play / "crash").record.words.dropFirst()), by: " ")), lines = report.linesToMatch()
        guard report.isFile else { return "game" }
        if lines.contains(where: { $0.lowercased.hasPrefix("errormessage:") && noMemory.matches($0) }) { return "oom" }
        return lines.contains { $0.hasPrefix("macOS crash report:") } ? "wine" : "game"
    }

    private var gpuLive: Path { home.play / "gpu-live.log" }
    private func happened(_ flag: Text) -> Bool { ((home.play / flag).record[0].count(digits: 12) ?? -1) >= since }
    private func isNew(_ file: Path) -> Bool { (file.modified?.seconds ?? 0) >= since }

    /// What Metal and D3DMetal said in Wine's logs since the game started, the last 20 lines. How long each log was then is in
    /// gpu-log-marks; one that is shorter now started over.
    private var gpuErrors: [Text] {
        let logs = home.root / "logs", names = logs.names
        let kinds: [(Text) -> Bool] = [
            { $0.hasPrefix("launcher-") && $0.hasSuffix(".log") },
            { $0.hasPrefix("launcher-") && ($0.hasSuffix(".log.tail-a") || $0.hasSuffix(".log.tail-b")) },
            { $0.hasPrefix("play-") && $0.hasSuffix(".log") }]
        let files = kinds.flatMap { names.filter($0) }.map { logs / $0 } + [gpuLive]
        var marks: [Text: Int] = [:]
        for line in (home.play / "gpu-log-marks").lines {
            guard let (size, file) = line.cut(at: .tab), marks[file] == nil else { continue }
            marks[file] = size.wholeNumber ?? 0
        }
        var found: [Text] = []
        for file in files where file.isFile && isNew(file) {
            let seen = marks[file.text] ?? 0, size = file.byteCount
            found += file.linesToMatch(from: seen <= size ? seen : 0).filter(gpuError.matches)
        }
        return found.suffix(20).map { Text($0.bytes.prefix(400)) }
    }
    /// The launcher's own GPU records, and what Unreal wrote: CreateStateObject is only called for ray tracing.
    private var leftRayTracing: Bool {
        let logs = home.root / "logs"
        for name in logs.names where name.hasPrefix("gpu-crash-") && name.hasSuffix(".txt") {
            let file = logs / name
            if file.isFile, isNew(file), file.linesToMatch().contains(where: rayTracing.matches) { return true }
        }
        for file in crashes where isNew(file) {   // these can be UTF-16: without the zeros they can be read
            guard let text = file.read() else { continue }
            let lines = Text(text.bytes.filter { $0 != 0 && $0 != UInt8(ascii: "\r") }).split(on: .newline)
            if lines.contains(where: { rayTracing.matches($0) || $0.contains("CreateStateObject") }) { return true }
        }
        return false
    }
}

extension Path {
    /// Its lines from this byte on. A zero byte would end the line for the pattern matcher: it gets another byte there.
    func linesToMatch(from start: Int = 0) -> [Text] {
        guard let text = read(from: start) else { return [] }
        return Text(text.bytes.map { (b: UInt8) -> UInt8 in b == 0 ? 1 : b }).split(on: .newline)
    }
}

func crashCause(_ facts: Facts, home: Home) throws -> Report {
    var out = Report()
    if let word = try CrashCause(facts, home: home).word { out.line(word) }
    return out
}
