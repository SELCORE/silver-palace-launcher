/// Every setting in settings.conf, in the order `silverctl settings` prints them. A new one doesn't compile until it has a
/// default. The shell still keeps its own list (silverctl/settings.sh) for the commands that have not moved here;
/// test/core-parity.sh fails when the two answer differently.
enum Setting: String, CaseIterable {
    case engine, metalfx, metal4, raytracing, vram_cap, fsr_metalfx, dx, metal_hud, record, retina, left_cmd_ctrl, extra_args,
         env_vars, game_hangul, game_mode_force, auto_quit, tpshell, launcher_bg, launcher_close, launcher_warm, power_preset,
         runtime_flavor, game_lang, log_keep_days, log_max_gb, mem_guard, wine_log, pad_icons, web_gpu, start_preset, accounts,
         proxy, dxmt_fps, fsr_fps, refresh_hz, pad_sdl, shader_warm, dl_limit, dl_hours, bg_fps, display_auto, rec_mode, rec_hud,
         rec_fps, notch_fit, left_opt_alt

    var standard: Text {
        switch self {
        case .engine: return "d3dmetal"
        case .dx: return "auto"
        case .dxmt_fps, .fsr_fps: return "off"
        case .runtime_flavor: return "standard"
        case .pad_icons: return "game"
        case .record: return "full"
        case .shader_warm: return "ask"
        case .rec_fps: return "60"
        case .bg_fps: return "30"
        case .metalfx, .left_cmd_ctrl, .left_opt_alt, .game_hangul, .tpshell, .launcher_bg, .launcher_close, .launcher_warm, .mem_guard,
             .rec_hud, .display_auto: return "1"
        case .metal4, .raytracing, .vram_cap, .fsr_metalfx, .metal_hud, .retina, .game_mode_force, .auto_quit, .power_preset,
             .wine_log, .web_gpu, .accounts, .pad_sdl, .rec_mode, .notch_fit, .refresh_hz, .log_keep_days, .log_max_gb, .dl_limit: return "0"
        case .extra_args, .env_vars, .game_lang, .start_preset, .proxy, .dl_hours: return ""
        }
    }
}

/// The settings as one command sees them: a one-game override first (safe mode), then settings.conf, then the default.
struct Settings {
    private var saved: [Text: Text] = [:]
    private var overrides: [Text: Text] = [:]

    init(file: Path, overrides text: Text) {
        for line in file.lines {
            let (key, value) = line.cut(at: .equals) ?? (line, line)
            if saved[key] == nil { saved[key] = value }   // the first line of a name counts
        }
        for word in text.split(on: .space) {
            if let (key, value) = word.cut(at: .equals), overrides[key] == nil { overrides[key] = value }
        }
    }
    subscript(_ s: Setting) -> Text {
        let key = Text(stringLiteral: s.rawValue)
        if let v = overrides[key] { return v }
        if let v = saved[key], !v.isEmpty { return v }
        return s.standard
    }
}
