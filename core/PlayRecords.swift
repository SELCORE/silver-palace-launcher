/// What the watcher and the last games left in playtime/ (silverctl/play-state.sh says what each file holds). Every one of
/// these can be missing, empty or half written; then its value is empty, and the app shows nothing.
struct PlayRecords {
    let folder: Path, home: Home, now: Int
    static let day = 86400

    init(home: Home, now: Int) { self.home = home; folder = home.play; self.now = now }

    /// The records of a file that start with a time, from `since` on.
    private func recent(_ name: Text, since: Int) -> [Fields] {
        (folder / name).lines.map(\.fields).filter { ($0[0].count(digits: 12) ?? -1) >= since }   // longer: two times that ran together
    }
    /// An empty record stays empty, a short one keeps its place for the words that are missing.
    private func words(_ n: Int, of record: Fields) -> Text {
        record[0].isEmpty ? "" : .joined((0..<n).map { record[$0] }, by: " ")
    }

    var openSince: Text { (folder / "open").record[0] }
    /// Where the open game's play time counts from: its start, or when the Mac last woke up (the time before that is in sessions.log).
    var openCountedFrom: Text {
        let woke = (folder / "open").record[2]
        return woke.count(digits: 12) == nil ? openSince : woke
    }
    var isHung: Bool { (folder / "hung").isFile }
    private var gpuStall: Path { folder / "gpu-stall" }
    var isGPUStalled: Bool { gpuStall.isFile }
    /// Seconds from Game Start to the stall. Empty without both times.
    var gpuStallAfter: Text {
        guard let stall = gpuStall.record[0].wholeNumber, let start = openSince.wholeNumber else { return "" }
        return Text(stall - start)
    }
    var autoQuitAt: Text { (folder / "auto-quit").firstLine ?? "0" }
    var memoryQuit: Text { words(2, of: (folder / "mem-quit").record) }
    /// "<when> <game MB>": this Mac's memory ran nearly full while the last game was played.
    var memoryLow: Text { (folder / "mem-low").firstLine ?? "" }
    /// "<when> <game MB>": the last game grew to a size where it tends to stutter.
    var memoryBig: Text { (folder / "mem-big").firstLine ?? "" }
    var gpuCrash: Text { words(3, of: (folder / "gpu-crash").record) }
    var gpuHangs: Text {
        .joined(recent("gpu-hangs", since: now - 14 * Self.day).map { .joined([$0[0], $0[1], $0[2]], by: ":") }, by: ",")
    }
    var crash: Text { (folder / "crash").record[0] }
    var crashCause: Text { recent("crash-cause", since: now - 14 * Self.day).first.map { words(2, of: $0) } ?? "" }
    var badEnds: Text {
        .joined(recent("bad-ends", since: now - Self.day).map {
            .joined([$0[0], $0[1], plainNumber($0[2])], by: ":")
        }, by: ",")
    }
    /// "<when>" when Metal 4 was on and got switched off once.
    var metal4ResetAt: Text {
        let r = home.metal4Reset.record
        return r[1] == "1" ? r[0] : ""
    }
    var safeResult: Text {
        let r = home.safeResult.record
        return r[0].wholeNumber != nil && r[1].wholeNumber != nil && (r[2] == "ok" || r[2] == "bad") ? words(3, of: r) : ""
    }
    /// The frame limit recording mode put into the game's settings, without its decimals.
    var recordingRate: Text {
        let whole = home.recordingRate.record[0]
        guard let (head, tail) = whole.cut(at: .dot) else { return whole.wholeNumber != nil ? whole : "" }
        return head.wholeNumber != nil && tail.wholeNumber != nil ? head : ""
    }
    var isGameModeForced: Bool { (folder / "game-mode-forced").isFile }

    // these two only mean something while the game runs, and only when they are fresh
    var shaderPreparation: Text {
        let r = (folder / "shader-prep").record
        func isWhole(_ t: Text) -> Bool { (t.hasPrefix("-") ? Text(t.bytes.dropFirst()) : t).wholeNumber != nil }
        guard let at = r[0].wholeNumber, r[1] == "building" || r[1] == "settled", r[2].wholeNumber != nil, isWhole(r[3]), isWhole(r[4]),
              now - at <= 60 else { return "" }
        return .joined([r[1], r[2], r[3], r[4], plainNumber(r[5])], by: " ")
    }
    var live: Text {
        let line = (folder / "live").firstLine ?? ""
        let (at, rest) = line.cut(at: .space) ?? (line, line)
        guard let at = at.wholeNumber, now - at <= 30 else { return "" }
        return rest
    }

    /// "<when> <kind> <zip>" of the newest report that was put together when a game hung or crashed.
    var latestIncident: Text {
        var newest: (name: Text, seconds: Int, nanoseconds: Int)?
        for name in home.incidents.names where name.hasPrefix("report-") && name.hasSuffix(".zip") {
            guard let m = (home.incidents / name).modified else { continue }
            if let n = newest, (n.seconds, n.nanoseconds) >= (m.seconds, m.nanoseconds) { continue }
            newest = (name, m.seconds, m.nanoseconds)
        }
        guard let newest else { return "" }
        var kind = Text(newest.name.bytes.dropLast(4))   // report-20261224-101010-hang
        let b = kind.bytes, stamp = 7 + 8 + 1 + 6 + 1
        if b.count >= stamp, b[15] == .minus, b[22] == .minus { kind = Text(b[stamp...]) }
        return .joined([Text(newest.seconds), kind, (home.incidents / newest.name).text], by: " ")
    }
}

/// How long was played, from sessions.log ("<start> <end>" a line, with "slept" when the Mac went to sleep and the game went on later) and the game that is still open.
struct Playtime {
    private(set) var total = 0, today = 0, week = 0, sessions = 0
    private(set) var last = (end: 0, length: 0)

    init(_ records: PlayRecords) {
        let now = records.now, dayStart = midnight(before: now), weekStart = now - 7 * PlayRecords.day
        for line in (records.folder / "sessions.log").lines { add(line.fields[0], line.fields[1], dayStart, weekStart, goesOn: line.fields[2] == "slept") }
        if !records.openSince.isEmpty { add(records.openCountedFrom, Text(now), dayStart, weekStart) }
    }
    private mutating func add(_ from: Text, _ to: Text, _ dayStart: Int, _ weekStart: Int, goesOn: Bool = false) {
        guard let a = from.count(digits: 12), let b = to.count(digits: 12), b > a else { return }
        if b > last.end { last = (b, b - a) }
        total &+= b - a; sessions += goesOn ? 0 : 1   // &+: absurd times in a damaged file must not stop the status
        today &+= max(0, b - max(a, dayStart))
        week &+= max(0, b - max(a, weekStart))
    }
    func write(to out: inout Report) {
        out.put("playtime_total", total)
        out.put("playtime_today", today)
        out.put("playtime_week", week)
        out.put("playtime_sessions", sessions)
    }
}

/// An average that knows whether it has seen anything.
struct Mean {
    private var sum = 0.0, weight = 0.0
    private(set) var games = 0
    mutating func add(_ value: Double, weight w: Double = 1) { sum += value * w; weight += w; games += 1 }
    func text(_ format: String) -> Text? { games > 0 ? cFormat(format, sum / weight) : nil }
}

/// FPS, power and temperature of the last five games, from fps-history: "<when> <avg fps> <lowest second> <minutes>
/// <cpu W> <gpu W> <cpu C> <gpu C>" a line, "-" for what this Mac can't measure.
struct RecentGames {
    private var fps = Mean(), low = Mean(), cpuPower = Mean(), gpuPower = Mean(), cpuHeat = Mean(), gpuHeat = Mean()

    init(_ history: Path) {
        for r in history.lines.suffix(5).map(\.fields) {
            guard let minutes = r[3].wholeNumber.map(Double.init), minutes > 0 else { continue }
            if let f = r[1].wholeNumber { fps.add(Double(f), weight: minutes); low.add(r[2].leadingNumber) }
            guard r.count >= 8 else { continue }
            if r[4] != "-" { cpuPower.add(r[4].leadingNumber, weight: minutes) }
            if r[5] != "-" { gpuPower.add(r[5].leadingNumber, weight: minutes) }
            if r[6] != "-" { cpuHeat.add(r[6].leadingNumber) }
            if r[7] != "-" { gpuHeat.add(r[7].leadingNumber) }
        }
    }
    func write(to out: inout Report) {
        if let v = fps.text("%.0f") { out.put("fps_avg", v) }
        if let v = low.text("%.0f") { out.put("fps_low", v) }
        out.put("fps_games", fps.games)
        if let v = cpuPower.text("%.1f") { out.put("power_cpu_w", v) }
        if let v = gpuPower.text("%.1f") { out.put("power_gpu_w", v) }
        let power = max(cpuPower.games, gpuPower.games), sensors = max(power, cpuHeat.games, gpuHeat.games)
        if power > 0 { out.put("power_games", power) }
        if let v = cpuHeat.text("%.0f") { out.put("temp_cpu_c", v) }
        if let v = gpuHeat.text("%.0f") { out.put("temp_gpu_c", v) }
        out.put("sensor_games", sensors > 0 ? Text(sensors) : "")
    }
}
