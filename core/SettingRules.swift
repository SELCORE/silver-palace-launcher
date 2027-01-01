#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

extension Setting {
    /// Why this value can't be kept, nil when it can. `ready` says which kinds of Wine this Mac can use.
    func refusal(of v: Text, ready: (lite: Bool, arm64: Bool)) -> Message? {
        func only(_ allowed: [Text], _ message: Message) -> Message? { allowed.contains(v) ? nil : message }
        switch self {
        case .metal_hud, .retina, .left_cmd_ctrl, .left_opt_alt, .metalfx, .game_hangul, .game_mode_force, .auto_quit, .tpshell, .launcher_bg,
             .launcher_close, .launcher_warm, .power_preset, .mem_guard, .web_gpu, .metal4, .vram_cap, .raytracing, .fsr_metalfx,
             .accounts, .pad_sdl, .display_auto, .rec_mode, .rec_hud, .notch_fit:
            return only(["0", "1"], Message("%s는 0 또는 1", Text(rawValue.utf8)))
        case .engine: return only(["d3dmetal", "dxmt"], Message("engine은 d3dmetal 또는 dxmt"))
        case .dx: return only(["auto", "11", "12"], Message("dx는 auto, 11, 12"))
        case .bg_fps: return only(["auto", "0", "15", "20", "30", "45", "60"], Message("bg_fps는 auto, 0, 15, 20, 30, 45, 60"))
        case .rec_fps: return only(["off", "30", "60", "120"], Message("rec_fps는 off, 30, 60, 120"))
        case .dxmt_fps: return only(["off", "auto", "30", "40", "60", "90", "120"], Message("dxmt_fps는 off, auto, 30, 40, 60, 90, 120"))
        case .fsr_fps: return only(["off", "30", "40", "60", "90", "120"], Message("fsr_fps는 off, 30, 40, 60, 90, 120"))
        case .record: return only(["full", "light"], Message("record는 full 또는 light"))
        case .wine_log: return only(["0", "1", "2"], Message("wine_log는 0, 1, 2"))
        case .log_keep_days: return only(["0", "1", "3", "5", "14"], Message("log_keep_days는 0, 1, 3, 5, 14"))
        case .log_max_gb: return only(["0", "1", "2", "5", "10"], Message("log_max_gb는 0, 1, 2, 5, 10"))
        case .pad_icons: return only(["game", "ps", "xbox"], Message("pad_icons는 game, ps, xbox"))
        case .start_preset:
            return only(["", "quiet", "balanced", "performance"], Message("start_preset은 비우거나 quiet, balanced, performance"))
        case .shader_warm: return only(["off", "ask", "auto"], Message("shader_warm은 off, ask, auto"))
        case .dl_limit: return only(["0", "1", "2", "5", "10", "20", "50"], Message("dl_limit은 0, 1, 2, 5, 10, 20, 50 (MB/s)"))
        case .game_lang: return v.isEmpty || Self.gameLanguages.contains(v) ? nil : Message("모르는 언어 코드예요: %s", v)
        case .runtime_flavor:
            if v == "lite", !ready.lite { return Message("저사양 Wine은 아직 준비 중이에요.") }
            if v == "arm64", !ready.arm64 { return Message("arm64 Wine은 아직 준비 중이거나 이 macOS에서는 쓸 수 없어요.") }
            return only(["standard", "lite", "arm64"], Message("runtime_flavor는 standard, lite, arm64"))
        case .refresh_hz:
            if let n = v.wholeNumber, n == 0 || 24...500 ~= n { return nil }
            return Message("refresh_hz는 0(자동) 또는 24~500")
        case .dl_hours: return v.isEmpty || Self.isHours(v) ? nil : Message("dl_hours는 비우거나 시작-끝 시각(0~23, 예: 1-7)")
        case .proxy:
            return v.isEmpty || Self.isProxy(v) ? nil : Message("프록시는 주소:포트 꼴로 넣어 주세요 (예: 127.0.0.1:7890, socks5://127.0.0.1:1080).")
        case .env_vars: return Self.refusal(ofVariables: v)
        case .extra_args: return nil
        }
    }

    static let gameLanguages: [Text] = ["zh_CN", "zh_TW", "en_US", "ja_JP", "ko_KR", "fr_FR", "de_DE", "ru_RU", "th_TH", "es_LA", "id_ID", "pt_BR"]

    /// "1-7": from one o'clock to seven, not the same hour twice.
    private static func isHours(_ v: Text) -> Bool {
        guard let (from, to) = v.cut(at: .minus), let a = from.count(digits: 2), let b = to.count(digits: 2) else { return false }
        return a <= 23 && b <= 23 && a != b
    }
    /// [http://|https://|socks5://|socks5h://]address:port
    private static func isProxy(_ v: Text) -> Bool {
        let kinds: [Text] = ["http://", "https://", "socks5://", "socks5h://"]
        let start = kinds.first { v.hasPrefix($0) }?.bytes.count ?? 0
        guard let (host, port) = Text(v.bytes[start...]).cut(at: .colon), port.count(digits: 5) != nil else { return false }
        return !host.isEmpty && host.bytes.allSatisfy { $0.isLetter || $0.isDigit || $0 == .dot || $0 == .minus }
    }
    /// Names Wine finds its own files with, and names that load other libraries into the game.
    private static let blocked: Set<Text> = ["WINEPREFIX", "WINESERVER", "WINELOADER", "WINEDLLPATH", "WINEARCH", "PATH", "HOME", "TMPDIR",
                                             "USER", "SHELL", "SILVER_HOME"]
    private static func refusal(ofVariables v: Text) -> Message? {
        for word in v.fields.words {
            guard let (name, _) = word.cut(at: .equals), let first = name.bytes.first, !first.isDigit,
                  name.bytes.allSatisfy({ $0.isLetter || $0.isDigit || $0 == .underscore })
            else { return Message("환경 변수는 이름=값 꼴로 띄어 써 주세요: %s", word) }
            if blocked.contains(name) || name.hasPrefix("DYLD_") || name.hasPrefix("LD_") {
                return Message("이 이름은 런처가 직접 맞춰서 바꿀 수 없어요: %s", name)
            }
        }
        return nil
    }
}

extension Settings {
    /// Puts one setting in the file and leaves every other line as it is. The app sends each switch on its own, so several
    /// of these can run at once: a folder next to the file lets one in at a time.
    static func keep(_ setting: Setting, _ value: Text, in file: Path) -> Bool {
        file.folder.makeFolder()
        let lock = Path(file.text + ".lock")
        guard take(lock) else { return false }
        defer { lock.release() }
        guard !file.exists || file.read() != nil else { return false }   // can't be read: writing it would lose the rest
        let name = Text(setting.rawValue.utf8) + "="
        let lines = file.lines.filter { !$0.hasPrefix(name) } + [name + value]
        return file.replace(with: .joined(lines, by: "\n") + "\n")
    }
    /// After 5 s the lock is one that a killed command left behind.
    private static func take(_ lock: Path) -> Bool {
        for round in 0..<2 {
            for _ in 0..<50 {
                if lock.claim() { return true }
                usleep(100_000)
            }
            if round == 0 { lock.release() }
        }
        return false
    }
}

/// `silverctl set`: says nothing when the setting is kept, otherwise why not. What has to happen after a change (closing the
/// official launcher and so on) is still the shell's (cmd_set).
func set(_ facts: Facts, home: Home) throws -> Report {
    let name = try facts.text("setting"), value = try facts.text("value")
    let ready = (lite: try facts.flag("lite_ready"), arm64: try facts.flag("arm64_ready"))
    var out = Report()
    guard let setting = Setting(rawValue: String(decoding: name.bytes, as: UTF8.self)) else {
        out.line(Message("모르는 설정이에요: %s", name).text)
        return out
    }
    if let no = setting.refusal(of: value, ready: ready) { out.line(no.text); return out }
    out.changes.append(.setting(setting, value, home.settings))
    out.ifUnchanged = Message("설정 파일을 쓸 수 없어요: %s", home.settings.text)
    return out
}
