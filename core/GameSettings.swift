#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// One of the game's .ini files. Every line that isn't changed stays as it is, bytes and line ends included.
struct IniFile {
    let file: Path
    private var lines: [Text]
    private let isUnreadable: Bool
    init(_ file: Path) {
        self.file = file
        let text = file.read()
        isUnreadable = text == nil && file.exists
        lines = text?.split(on: .newline) ?? []
        if lines.last?.isEmpty == true { lines.removeLast() }
    }

    /// The game counts the last one when a key is there twice.
    func value(_ key: Text, in section: Text) -> Text {
        var isInside = false, value: Text = ""
        for line in lines.map(\.withoutReturn) {
            if line.hasPrefix("[") { isInside = line == "[" + section + "]" }
            if isInside, line.hasPrefix(key + "=") { value = Text(line.bytes.dropFirst(key.bytes.count + 1)) }
        }
        return value
    }
    /// The sections with this key, SystemSettings when there is none.
    func sections(with key: Text) -> [Text] {
        var section: Text = "", found: [Text] = []
        for line in lines.map(\.withoutReturn) {
            if line.hasPrefix("[") { section = Text(line.bytes.dropFirst().dropLast()) }
            if line.hasPrefix(key + "="), !found.contains(section) { found.append(section) }
        }
        return found.isEmpty ? ["SystemSettings"] : found
    }
    /// Changes the key where it is, or adds it at the end of its section, or the section at the end of the file. nil takes the
    /// key out. A second line with the same key goes.
    mutating func set(_ key: Text, in section: Text, to value: Text?) throws {
        change(key, in: section, to: value)
        try save()
    }
    func save() throws {
        guard !isUnreadable else { throw Path.Failed(path: file) }   // writing it would lose the rest
        guard file.replace(with: Text(lines.flatMap { $0.bytes + [.newline] })) else { throw Path.Failed(path: file) }
    }
    /// The same, not written yet.
    mutating func change(_ key: Text, in section: Text, to value: Text?) {
        let end: Text = lines.contains { $0.hasSuffix("\r") } ? "\r" : ""
        var isInside = false, missing = value.map { key + "=" + $0 + end }, out: [Text] = []
        func add() { if let line = missing { out.append(line); missing = nil } }
        for line in lines {
            let plain = line.withoutReturn
            if plain.hasPrefix("[") {
                if isInside { add() }
                isInside = plain == "[" + section + "]"
            }
            if isInside, plain.hasPrefix(key + "=") { add() } else { out.append(line) }
        }
        if !isInside, missing != nil { out.append("[" + section + "]" + end) }
        add()
        lines = out
    }
}
private extension Text {
    var withoutReturn: Text { hasSuffix("\r") ? Text(bytes.dropLast()) : self }
    var isTrue: Bool { ["True", "true", "1"].contains(self) }
}

/// What is set in the game's own settings files before it starts. Only files the game's menus write too, and only while it is
/// closed. A step that changes nothing writes nothing. What was there before is noted first and changed after: a cut in between
/// doesn't lose it.
struct GameSettings {
    let home: Home, settings: Settings
    let saved: Path             // the game's Saved folder
    let bridgesFSR: Bool        // the game's FSR frame generation is handed to MetalFX
    let isRecording: Bool

    enum Step: String { case dx, rt_off, hdr_off, game_lang, pad_icons, web_gpu, fsr_fg, rec }

    private var userSettings: Path { saved / "Config/WindowsClient/GameUserSettings.ini" }
    private var engine: Path { saved / "Config/WindowsClient/Engine.ini" }
    private var backups: Path { home.root / "backups" }
    private let main: Text = "/Script/Engine.GameUserSettings", system: Text = "SystemSettings"

    init(home: Home, settings: Settings, saved: Path, bridgesFSR: Bool, isRecording: Bool) {
        self.home = home; self.settings = settings; self.saved = saved
        self.bridgesFSR = bridgesFSR; self.isRecording = isRecording
    }

    func run(_ step: Step) throws {
        switch step {
        case .dx: try chooseDirectX()
        case .rt_off:
            guard settings[.raytracing] != "1", home.wine.engine == "d3dmetal", !home.wine.isArm64 else { return }
            try switchOff("r.RayTracing.EnableinGame", in: "RayTracing")
        case .hdr_off: try switchOff("bUseHDRDisplayOutput", in: main)
        case .game_lang: try chooseLanguage()
        case .pad_icons: try chooseButtonPictures()
        case .web_gpu: try drawWebPagesWithoutGPU()
        case .fsr_fg: try letFSRFramesIn()
        case .rec: try holdFrameRate()
        }
    }

    /// The official launcher can't be told which DirectX to use, the game's settings can. Automatic takes only our value back out.
    private func chooseDirectX() throws {
        guard userSettings.isFile else { return }
        let key: Text = "PreferredRHI", section: Text = "D3DRHIPreference", mark = home.root / ".dx-applied"
        var ini = IniFile(userSettings), want: Text?
        switch settings[.dx] {
        case "11": want = "dx11"
        case "12": want = !home.wine.isArm64 && settings[.engine] == "dxmt" ? "dx11" : "dx12"   // DXMT draws only DirectX 11
        default: want = nil
        }
        if let want {
            let now = ini.value(key, in: section), before = mark.isFile ? mark.record[1] : now
            try write(want + (before.isEmpty ? "" : " " + before) + "\n", to: mark)
            if now != want { try ini.set(key, in: section, to: want) }
        } else if mark.isFile {
            let before = mark.record[1]
            try ini.set(key, in: section, to: before.isEmpty ? nil : before)
            mark.remove()
        }
    }
    private func switchOff(_ key: Text, in section: Text) throws {
        guard userSettings.isFile else { return }
        var ini = IniFile(userSettings)
        guard ini.value(key, in: section).isTrue else { return }
        backUp()
        try ini.set(key, in: section, to: "False")
    }

    /// The language is a number in a file that is changed in this one place only, and only when it is there exactly once.
    private func chooseLanguage() throws {
        let file = saved / "LocalCache/Common.json"
        guard let want = Setting.gameLanguages.firstIndex(of: settings[.game_lang]).map({ Text($0 + 1) }),
              let text = file.read(), let place = Self.languageNumber(in: text), Text(text.bytes[place]) != want else { return }
        try keepOriginal(file, as: "Common.json.original")
        try? file.copy(to: backups / "Common.json.before-lang")
        try write(Text(text.bytes[..<place.lowerBound]) + want + Text(text.bytes[place.upperBound...]), to: file)
    }
    /// "140000":{ "value": <number>, with line breaks or not.
    private static func languageNumber(in text: Text) -> Range<Int>? {
        let b = text.bytes, value: Text = "\"value\":"
        func blanks(from i: Int) -> Int { b[i...].firstIndex { $0 != .space && !(9...13 ~= $0) } ?? b.count }
        let head: Text = "\"140000\":{"
        let found = text.places(of: head).compactMap { start -> Range<Int>? in
            let v = blanks(from: start + head.bytes.count)
            guard b[v...].starts(with: value.bytes) else { return nil }
            let from = blanks(from: v + value.bytes.count), to = b[from...].firstIndex { !$0.isDigit } ?? b.count
            return from < to ? from..<to : nil
        }
        return found.count == 1 ? found[0] : nil
    }

    private func chooseButtonPictures() throws {
        guard engine.folder.isFolder else { return }   // the game makes it on its first start
        let key: Text = "SP.KeyIcon.ForceDeviceSet", want: Text?
        switch settings[.pad_icons] {
        case "ps": want = "2"
        case "xbox": want = "1"
        default: want = nil
        }
        var ini = IniFile(engine)
        guard ini.value(key, in: system) != want ?? "" else { return }
        try keepOriginal(engine, as: "Engine.ini.original")
        try ini.set(key, in: system, to: want)
    }

    /// The web pages in the game crash it under Wine when they are drawn with the GPU (#12).
    private func drawWebPagesWithoutGPU() throws {
        guard engine.folder.isFolder else { return }
        let key: Text = "r.CEFGPUAcceleration", mark = home.root / ".web-gpu-applied"
        var ini = IniFile(engine)
        if settings[.web_gpu] == "1" {
            guard mark.isFile else { return }
            if engine.isFile { try ini.set(key, in: system, to: nil) }
            return mark.remove()
        }
        guard ini.value(key, in: system) != "0" else { return }
        try keepOriginal(engine, as: "Engine.ini.original")
        if !mark.exists { try write("", to: mark) }
        try ini.set(key, in: system, to: "0")
    }

    /// The game asks for FSR frames only with these two lines, in every section that has them.
    private func letFSRFramesIn() throws {
        guard engine.folder.isFolder else { return }
        let mark = home.root / ".fsr-fg-applied"
        guard bridgesFSR else {
            guard mark.isFile else { return }
            for line in mark.lines {
                guard let (section, rest) = line.cut(at: .bar), let (key, before) = rest.cut(at: .bar), !key.isEmpty else { continue }
                if before.isEmpty && !engine.isFile { continue }
                var ini = IniFile(engine)
                try ini.set(key, in: section, to: before.isEmpty ? nil : before)
            }
            return mark.remove()
        }
        if !engine.isFile { try write("", to: engine) }
        for (key, want) in [("r.FidelityFX.FI.Load", "1"), ("r.Streamline.DLSSG.Load", "0")] as [(Text, Text)] {
            var ini = IniFile(engine)
            for section in ini.sections(with: key) where !section.isEmpty {
                let before = ini.value(key, in: section)
                guard before != want else { continue }
                try keepOriginal(engine, as: "Engine.ini.original")
                let noted = mark.read() ?? "", entry = section + "|" + key + "|"
                if !noted.contains(entry) { try write(noted + entry + before + "\n", to: mark) }
                try ini.set(key, in: section, to: want)
            }
        }
    }

    /// Recording mode holds the frame limit, and gives the old one back, unless it was changed in the game since.
    private func holdFrameRate() throws {
        guard userSettings.isFile else { return }
        let key: Text = "FrameRateLimit", mark = home.recordingRate, rate = settings[.rec_fps]
        var ini = IniFile(userSettings)
        let now = ini.value(key, in: main), noted = mark.record
        let ours = noted[0], before = Text.joined(Array(noted.words.dropFirst()), by: " ")
        if isRecording, ["30", "60", "120"].contains(rate) {
            let want = rate + ".000000"
            try write(want + " " + (ours.isEmpty || now != ours ? now : before) + "\n", to: mark)
            if now != want { backUp(); try ini.set(key, in: main, to: want) }
            return
        }
        if !ours.isEmpty, now == ours, before != ours { try ini.set(key, in: main, to: before.isEmpty ? nil : before) }
        mark.remove()
    }

    private func write(_ text: Text, to file: Path) throws {
        guard file.replace(with: text) else { throw Path.Failed(path: file) }
    }
    /// The file as it was before the launcher changed it for the first time.
    private func keepOriginal(_ file: Path, as name: Text) throws {
        guard !(backups / name).isFile, file.isFile else { return }
        backups.makeFolder()
        let draft = backups / (name + ".tmp")
        do { try file.copy(to: draft); try draft.move(to: backups / name) } catch { draft.remove(); throw error }
    }
    /// The three settings files in a folder named after the time. The newest ten stay. The start goes on without it.
    private func backUp() {
        var folder = backups / (Self.timeName + "-auto")
        while folder.exists { usleep(100_000); folder = backups / (Self.timeName + "-auto") }
        for name in ["Config/WindowsClient/GameUserSettings.ini", "Config/WindowsClient/Engine.ini", "LocalCache/GraphicsQuality.json"] as [Text]
        where (saved / name).isFile {
            (folder / name).folder.makeFolder()
            try? (saved / name).copy(to: folder / name)
        }
        for old in backups.names.filter({ $0.hasSuffix("-auto") && !$0.hasPrefix(".") }).reversed().dropFirst(10) {
            try? (backups / old).removeAll()
        }
    }
    private static var timeName: Text {
        var now = time(nil), day = tm(), out = [CChar](repeating: 0, count: 32)
        localtime_r(&now, &day)
        let n = strftime(&out, out.count, "%Y%m%d-%H%M%S", &day)
        return Text(out.prefix(n).map { UInt8(bitPattern: $0) })
    }
}

/// Every step is tried, then it fails if one did. The shell does them again then: the ones that are done have nothing left to do.
func applyGameSettings(_ facts: Facts, home: Home, settings: Settings) throws -> Report {
    let game = GameSettings(home: home, settings: settings, saved: Path(try facts.text("saved")),
                            bridgesFSR: try facts.flag("fsr_bridge"), isRecording: try facts.flag("recording"))
    var failed: Error?
    for word in try facts.text("steps").fields.words {
        guard let step = GameSettings.Step(rawValue: String(decoding: word.bytes, as: UTF8.self)) else { throw Facts.Missing(name: "steps") }
        do { try game.run(step) } catch { failed = error }
    }
    if let failed { throw failed }
    return Report()
}
