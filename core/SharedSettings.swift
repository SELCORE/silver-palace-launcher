/// Settings as one line people can pass on: "SPP1-" + base64url of key=value lines + "-" + the first 8 digits of its checksum.
/// silverctl/profile.sh says what may be in one and why.
enum SharedSettings {
    private static let shared: [Setting] = [.engine, .dx, .metalfx, .metal4, .vram_cap, .retina, .dxmt_fps, .refresh_hz]
    private static let gameKeys: [Text] = [
        "FrameRateLimit", "bUseVSync", "sg.ResolutionQuality", "sg.ViewDistanceQuality", "sg.AntiAliasingQuality", "sg.ShadowQuality",
        "sg.GlobalIlluminationQuality", "sg.ReflectionQuality", "sg.PostProcessQuality", "sg.TextureQuality", "sg.EffectsQuality",
        "sg.FoliageQuality", "sg.ShadingQuality", "sg.LandscapeQuality"]
    static func section(of key: Text) -> Text { key.hasPrefix("sg.") ? "ScalabilityGroups" : "/Script/Engine.GameUserSettings" }

    static func code(settings: Settings, gameFile: Path, chip: Text, memory: Text, macOS: Text) -> Text {
        var out = Report()
        out.put("v", "1"); out.put("chip", chip); out.put("mem", memory); out.put("macos", macOS)
        for s in shared { out.put(Text(stringLiteral: s.rawValue), settings[s]) }
        if gameFile.isFile {
            let ini = IniFile(gameFile)
            for key in gameKeys {
                let value = ini.value(key, in: section(of: key))
                if !value.isEmpty { out.put("g." + key, value) }
            }
        }
        let body = base64url(out.bytes)
        return "SPP1-" + body + "-" + checksum(body)
    }
    private static func checksum(_ body: Text) -> Text { Text(SHA256.of(body).bytes.prefix(8)) }

    struct Refused: Error { let why: Text }
    /// The lines of a code that are known and safe. Anything else in it is left out.
    static func items(of code: Text) throws -> [Text] {
        let code = Text(code.bytes.filter { ![.space, .tab, .newline, UInt8(ascii: "\r")].contains($0) })
        let start: Text = "SPP1-", bytes = code.bytes
        guard code.hasPrefix(start), 5 + 8 + 1 + 8...3020 ~= bytes.count, bytes[bytes.count - 9] == .minus else { throw notACode }
        let body = Text(bytes[5..<(bytes.count - 9)]), sum = Text(bytes.suffix(8))
        guard body.bytes.allSatisfy({ sixBits($0) != nil }),
              sum.bytes.allSatisfy({ $0.isDigit || UInt8(ascii: "a")...UInt8(ascii: "f") ~= $0 }) else { throw notACode }
        guard checksum(body) == sum else { throw Refused(why: "코드가 잘렸거나 바뀌었어요. 다시 복사해 주세요.") }
        guard let text = plain(body) else { throw Refused(why: "코드를 읽지 못했어요.") }
        return Text(text.filter { $0 != 0 }).split(on: .newline).compactMap(checked)
    }
    private static let notACode = Refused(why: "설정 코드가 아니에요. SPP1-로 시작하는 코드를 통째로 붙여 넣어 주세요.")

    private static func checked(_ line: Text) -> Text? {
        guard let (key, value) = line.cut(at: .equals) else { return nil }
        let b = value.bytes
        if key == "chip" { return "chip=" + Text(b.filter { $0.isLetter || $0.isDigit || $0 == .space }.prefix(24)) }
        guard !b.isEmpty, b.count <= 16 else { return nil }
        let isFine: Bool
        switch key {
        case "mem", "v": isFine = b.allSatisfy(\.isDigit)
        case "macos": isFine = b.allSatisfy { $0.isDigit || $0 == .dot }
        case _ where shared.contains(where: { Text(stringLiteral: $0.rawValue) == key }):
            isFine = b.allSatisfy { $0.isLetter || $0.isDigit || $0 == .dot }
        case _ where key.hasPrefix("g.") && gameKeys.contains(Text(key.bytes.dropFirst(2))):
            isFine = value == "True" || value == "False" || isNumber(value)
        default: isFine = false
        }
        return isFine ? line : nil
    }
    /// 12, -12 or 1.5
    private static func isNumber(_ text: Text) -> Bool {
        let number = text.hasPrefix("-") ? Text(text.bytes.dropFirst()) : text
        let parts = number.split(on: .dot)
        return parts.count <= 2 && parts.allSatisfy { !$0.isEmpty && $0.bytes.allSatisfy(\.isDigit) }
    }

    // base64 with - and _ for + and /, and without the = at the end
    private static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".utf8)
    private static func sixBits(_ letter: UInt8) -> UInt32? { letters.firstIndex(of: letter).map { UInt32($0) } }
    private static func base64url(_ bytes: [UInt8]) -> Text {
        var out: [UInt8] = []
        for start in stride(from: 0, to: bytes.count, by: 3) {
            let group = bytes[start..<min(start + 3, bytes.count)]
            let bits = group.reduce(UInt32(0)) { $0 << 8 | UInt32($1) } << UInt32(8 * (3 - group.count))
            for i in 0...group.count { out.append(letters[Int(bits >> UInt32(18 - 6 * i) & 63)]) }
        }
        return Text(out)
    }
    /// nil when a letter is missing at the end.
    private static func plain(_ body: Text) -> [UInt8]? {
        guard body.bytes.count % 4 != 1 else { return nil }
        var out: [UInt8] = [], bits: UInt32 = 0, count: UInt32 = 0
        for letter in body.bytes {
            guard let six = sixBits(letter) else { return nil }
            bits = (bits << 6 | six) & 0xFFFF; count += 6
            if count >= 8 { count -= 8; out.append(UInt8(truncatingIfNeeded: bits >> count)) }
        }
        return out
    }
}

func settingsCode(_ facts: Facts, settings: Settings) throws -> Report {
    let gameFile = Path(try facts.text("saved")) / "Config/WindowsClient/GameUserSettings.ini"
    var out = Report()
    out.put("profile", SharedSettings.code(settings: settings, gameFile: gameFile, chip: try facts.text("chip"),
                                           memory: try facts.text("mem"), macOS: try facts.text("macos")))
    return out
}
/// One line a setting, or "!" and why the code is no good.
func readSettingsCode(_ facts: Facts) throws -> Report {
    var out = Report()
    do { for item in try SharedSettings.items(of: facts.text("code")) { out.line(item) } }
    catch let refused as SharedSettings.Refused { out.line("!" + refused.why) }
    return out
}
/// The game's own graphics values, all in one write.
func putGameValues(_ facts: Facts) throws -> Report {
    var ini = IniFile(Path(try facts.text("file")))
    for line in try facts.text("values").split(on: .newline) {
        guard let (name, value) = line.cut(at: .equals), name.hasPrefix("g.") else { throw Facts.Missing(name: "values") }
        let key = Text(name.bytes.dropFirst(2))
        ini.change(key, in: SharedSettings.section(of: key), to: value)
    }
    try ini.save()
    return Report()
}
