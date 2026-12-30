/// Numbers from what the watcher wrote down while a game ran (silverctl/perf.sh says what each file holds). These only read.
///
/// One minute of playtime/perf-series: "<minute> <clock> <phase> <in front, y/n> <game MB> <CPU %> <fps> <lowest second> <GPU ms>"
/// and, since the sensors are read, "<CPU W> <GPU W> <CPU C> <GPU C>". "-" is what couldn't be measured.
private struct Minute {
    let words: Fields
    init?(_ line: Text) {
        guard !line.hasPrefix("#") else { return nil }
        words = line.fields
        guard words.count >= 9 else { return nil }
    }
    var phase: Text { words[2] }
    var isInFront: Bool { words[3] == "y" }
    var memory: Double { words[4].leadingNumber }
    var cpu: Double { words[5].leadingNumber }
    var fps: Text { words[6] }
    var lowest: Double { words[7].leadingNumber }
    var gpuTime: Double { words[8].leadingNumber }
    /// A minute that counts for the averages: really playing, and not behind another window, where the game slows down by itself.
    var isPlaying: Bool { phase == "2" && isInFront && fps.isAllDigits }

    static func all(in file: Path) -> [Minute] { file.lines.compactMap(Minute.init) }
}

/// Power and heat of some lines: the average of the first two, the highest of the others.
private struct Sensors {
    private var cpuPower = Mean(), gpuPower = Mean(), cpuHeat = 0.0, gpuHeat = 0.0

    mutating func add(_ words: Fields, from i: Int) {
        if words[i] != "-" { cpuPower.add(words[i].leadingNumber) }
        if words[i + 1] != "-" { gpuPower.add(words[i + 1].leadingNumber) }
        if words[i + 2] != "-" { cpuHeat = max(cpuHeat, words[i + 2].leadingNumber) }
        if words[i + 3] != "-" { gpuHeat = max(gpuHeat, words[i + 3].leadingNumber) }
    }
    var power: (cpu: Text?, gpu: Text?) { (cpuPower.text("%.1f"), gpuPower.text("%.1f")) }
    var heat: (cpu: Double?, gpu: Double?) { (cpuHeat == 0 ? nil : cpuHeat, gpuHeat == 0 ? nil : gpuHeat) }
    /// "<CPU W> <GPU W> <CPU C> <GPU C>"
    var text: Text {
        .joined([power.cpu ?? "-", power.gpu ?? "-", heat.cpu.map { cFormat("%.0f", $0) } ?? "-", heat.gpu.map { cFormat("%.0f", $0) } ?? "-"], by: " ")
    }
}

/// Frames from the lines Metal's HUD writes into the launcher's log once a second:
/// "metal-HUD: <first frame's number>,<value>,<value>,<ms since the last frame>,<GPU ms>,<ms>,<GPU ms>,…"
func hudFPS(_ facts: Facts) throws -> Report {
    let last = try facts.text("last_frame"), lastFrame = last.leadingNumber
    let log = Path(try facts.text("file")).read(from: try facts.number("from")) ?? ""
    let mark: Text = "metal-HUD: "
    var frames = 0.0, time = 0.0, gpuTime = 0.0, newest = 0.0, lowest: Double?
    for line in log.split(on: .newline) {
        guard let start = line.firstPlace(of: mark) else { continue }
        let values = Text(line.bytes[(start + mark.bytes.count)...].filter { $0 != UInt8(ascii: "\r") }).split(on: UInt8(ascii: ",")).map(\.leadingNumber)
        guard values.count >= 5, values[0] > lastFrame else { continue }
        var count = 0.0, ms = 0.0, gpu = 0.0
        for i in stride(from: 3, to: values.count - 1, by: 2) where values[i] > 0 { ms += values[i]; gpu += values[i + 1]; count += 1 }
        guard count > 0 else { continue }
        if ms / count < 1 { ms *= 1000; gpu *= 1000 }   // some versions write seconds
        let fps = count * 1000 / ms
        lowest = min(lowest ?? fps, fps)
        frames += count; time += ms; gpuTime += gpu; newest = values[0] + count - 1
    }
    var out = Report()
    if let lowest {
        out.line(.joined([cFormat("%.0f", frames * 1000 / time), cFormat("%.0f", lowest), cFormat("%.1f", gpuTime / frames), cutNumber(newest)], by: " "))
    } else { out.line("- - - " + cutNumber(lastFrame)) }
    return out
}
private extension Text {
    /// Like places(of:), but stops at the first one: a log has many lines without it.
    func firstPlace(of piece: Text) -> Int? {
        guard let first = piece.bytes.first, bytes.count >= piece.bytes.count else { return nil }
        return (0...(bytes.count - piece.bytes.count)).first { bytes[$0] == first && bytes[$0...].starts(with: piece.bytes) }
    }
}

/// "<CPU W> <GPU W> <CPU C> <GPU C>" of the lines after a time in playtime/sensors-series.
func sensorsSince(_ facts: Facts, home: Home) throws -> Report {
    let since = try facts.text("since").leadingNumber
    var sensors = Sensors(), out = Report()
    for words in (home.play / "sensors-series").lines.map(\.fields) where words.count >= 5 && words[0].leadingNumber > since { sensors.add(words, from: 1) }
    out.line(sensors.text)
    return out
}

/// The line for fps-history, without its time: "<average fps> <lowest second> <minutes> <CPU W> <GPU W> <CPU C> <GPU C>". Nothing
/// for a game without a minute that counts.
func fpsHistory(home: Home) -> Report {
    var fps = Mean(), lowest: Double?, sensors = Sensors(), out = Report()
    for m in Minute.all(in: home.play / "perf-series") where m.isPlaying {
        fps.add(m.fps.leadingNumber); lowest = min(lowest ?? m.lowest, m.lowest)
        if m.words.count >= 13 { sensors.add(m.words, from: 9) }
    }
    if let average = fps.text("%.0f"), let lowest { out.line(.joined([average, cutNumber(lowest), Text(fps.games), sensors.text], by: " ")) }
    return out
}

/// One game's line in session-stats: "<when>|<Wine>|<engine>|<dx>|<D3DMetal>|<resolution>|<minutes>|<fps>|<lowest seconds>|
/// <memory MB>|<most memory>|<CPU %>|<safe mode>". What it was played with is in the first two lines of perf-series.
func sessionStats(_ facts: Facts) throws -> Report {
    let file = Path(try facts.text("file")), at = try facts.text("at"), safe = try facts.text("safe")
    let head = file.lines.prefix(2), about = head.first ?? ""
    var out = Report()
    guard about.hasPrefix("# ") else { return out }
    func field(_ name: Text) -> Text {
        about.fields.words.first { $0.hasPrefix(name + "=") }.map { Text($0.bytes.dropFirst(name.bytes.count + 1)) } ?? "-"
    }
    var fps = Mean(), lowest = Mean(), memory = Mean(), cpu = Mean(), mostMemory = 0.0
    for m in Minute.all(in: file) where m.isPlaying {
        fps.add(m.fps.leadingNumber); lowest.add(m.lowest); memory.add(m.memory); cpu.add(m.cpu)
        mostMemory = max(mostMemory, m.memory)
    }
    guard let f = fps.text("%.0f"), let l = lowest.text("%.0f"), let mb = memory.text("%.0f"), let c = cpu.text("%.0f") else { return out }
    let size = head.count == 2 ? resolution(in: head[1]) : nil
    out.line(.joined([at, field("runtime"), field("engine"), field("dx"), field("d3dmetal"), size ?? "-", Text(fps.games), f, l, mb,
                      cutNumber(mostMemory), c, safe], by: "|"))
    return out
}
/// "# in game: resolution 3456x2234, …"
private func resolution(in line: Text) -> Text? {
    let start: Text = "# in game: resolution "
    guard line.hasPrefix(start) else { return nil }
    let rest = line.bytes.dropFirst(start.bytes.count), width = rest.prefix(while: \.isDigit)
    guard rest.dropFirst(width.count).first == UInt8(ascii: "x") else { return nil }
    return Text(width) + "x" + Text(rest.dropFirst(width.count + 1).prefix(while: \.isDigit))
}

/// `silverctl compare`: games with the same Wine, engine, DirectX, D3DMetal and resolution together, the group played last first,
/// and then the last 30 games. The averages weigh each game by its minutes.
func compareGames(home: Home) -> Report {
    struct Group {
        let name: Text
        var games = 0, minutes = 0.0, fps = 0.0, lowest = 0.0, memory = 0.0, mostMemory = 0.0, cpu = 0.0, last = 0.0
    }
    var groups: [Group] = [], place: [Text: Int] = [:], games: [Text] = [], out = Report()
    for line in (home.play / "session-stats").lines {
        let words = line.split(on: .bar), n = words.map(\.leadingNumber)
        guard words.count >= 13, n[6] > 0 else { continue }
        let name: Text = .joined(Array(words[1...5]), by: "|")
        let i = place[name] ?? groups.count
        if i == groups.count { groups.append(Group(name: name)); place[name] = i }
        groups[i].games += 1; groups[i].minutes += n[6]
        groups[i].fps += n[7] * n[6]; groups[i].lowest += n[8] * n[6]; groups[i].memory += n[9] * n[6]; groups[i].cpu += n[11] * n[6]
        groups[i].mostMemory = max(groups[i].mostMemory, n[10]); groups[i].last = max(groups[i].last, n[0])
        games.append(line)
    }
    out.put("compare_games", games.count)
    // the same exchanges as the shell's, so that groups last played at the same time come in the same order
    for i in groups.indices {
        for j in groups.indices.dropFirst(i + 1) where groups[j].last > groups[i].last { groups.swapAt(i, j) }
    }
    for g in groups {
        func average(_ sum: Double) -> Text { cFormat("%.0f", sum / g.minutes) }
        out.put("cmp", .joined([g.name, Text(g.games), cutNumber(g.minutes), average(g.fps), average(g.lowest), average(g.memory),
                                cutNumber(g.mostMemory), average(g.cpu), cutNumber(g.last)], by: "|"))
    }
    for game in games.suffix(30).reversed() { out.put("game", game) }
    return out
}

/// One game in a few English sentences, for a problem report: a line for each phase it got to.
func gameSummary(_ facts: Facts) throws -> Report {
    let minutes = Minute.all(in: Path(try facts.text("file"))), early = try facts.text("early")
    let phases: [(number: Text, name: Text)] = [
        ("0", "Before the game window"), ("1", .joined(["First ", early, " min with the window (title and login, usually)"], by: "")),
        ("2", "After that (playing: field, combat)")]
    var out = Report()
    for phase in phases {
        let mine = minutes.filter { $0.phase == phase.number }
        guard !mine.isEmpty else { continue }
        let count = Double(mine.count), memory = mine.map(\.memory), withFPS = mine.filter { $0.isInFront && $0.fps != "-" }
        var sensors = Sensors()
        for m in mine where m.words.count >= 13 { sensors.add(m.words, from: 9) }
        var line: [Text] = [phase.name, ": ", Text(mine.count), " min, game memory avg ", cFormat("%.1f", memory.reduce(0, +) / count / 1024),
                            " GB, peak ", cFormat("%.1f", max(0, memory.max() ?? 0) / 1024), " GB, CPU avg ",
                            cutNumber(mine.map(\.cpu).reduce(0, +) / count), "% (100% = one core)"]
        let power = sensors.power, heat = sensors.heat
        if power.cpu != nil || power.gpu != nil { line += [", power avg CPU ", power.cpu ?? "?", " W GPU ", power.gpu ?? "?", " W"] }
        if heat.cpu != nil || heat.gpu != nil {
            line += [", hottest CPU ", heat.cpu.map { plainNumber($0) } ?? "?", " C GPU ", heat.gpu.map { plainNumber($0) } ?? "?", " C"]
        }
        if !withFPS.isEmpty {
            let n = Double(withFPS.count), fps = withFPS.map(\.fps.leadingNumber).reduce(0, +) / n
            let gpuTime = withFPS.map(\.gpuTime).reduce(0, +) / n, lowest = withFPS.map(\.lowest).min() ?? 0
            line += [", FPS avg ", cutNumber(fps), ", lowest second ", cutNumber(lowest), ", GPU ", cFormat("%.1f", gpuTime),
                     " ms a frame (", Text(withFPS.count), " min in front with Metal HUD)"]
        } else if phase.number != "0" {
            line += [", FPS not recorded (turn on Metal HUD in Settings > Graphics and keep the game in front)"]
        }
        out.line(.joined(line, by: ""))
    }
    return out
}

/// `silverctl playtime`: all, today, the last 7 days, games, the last game, and the averages of the last five.
func playtime(_ facts: Facts, home: Home) throws -> Report {
    let records = PlayRecords(home: home, now: try facts.number("now")), time = Playtime(records)
    var out = Report()
    time.write(to: &out)
    out.put("playtime_last", Text(time.last.end) + " " + Text(time.last.length))
    RecentGames(records.folder / "fps-history").write(to: &out)
    return out
}
