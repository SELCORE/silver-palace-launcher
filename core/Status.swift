/// `silverctl status`: everything the app shows about the launcher, asked again every few seconds. It only reads.
/// The app takes the lines by name, but they stay in the shell's order so that the two versions can be compared as they are.
func status(_ facts: Facts, home: Home, settings: Settings) throws -> Report {
    let none: Text = "없음", present: Text = "있음"
    let now = try facts.number("now")
    let gameRuns = try facts.flag("game_running")
    let wine = home.wine
    let pinned = PinnedWine(name: try facts.text("runtime_latest"), canInstall: try facts.flag("runtime_pinned"))
    let play = PlayRecords(home: home, now: now)
    var out = Report()

    out.put("runtime", wine.name ?? none)
    out.put("engine", wine.engine + " (설정 " + settings[.engine] + ")")
    out.put("d3dmetal", (home.d3dmetal / "VERSION").firstLine ?? none)
    out.put("vram_cap_mb", try facts.text("vram_cap_mb"))
    out.put("d3dmetal_dl", try facts.text("d3dmetal_dl"))
    out.put("d3dmetal_chosen", (home.d3dmetal / ".chosen").isFile)
    out.put("ace", wine.hasACEPatch ? "내장" : none)
    out.put("runtime_latest", pinned.name)
    out.put("runtime_flavor", settings[.runtime_flavor])
    out.put("low_spec", home.lowSpec.isFile)
    out.put("runtime_lite", try facts.flag("runtime_lite"))
    out.put("runtime_arm64", try facts.text("runtime_arm64"))
    out.put("crossarch", (home.appleTranslator / "VERSION").firstLine ?? "")
    out.put("disk_need", try facts.text("disk_need"))
    out.put("disk_free", try facts.text("disk_free"))
    out.put("runtime_update", home.wineIsOutdated(pinned))
    out.put("runtime_custom", wine.isCustom)
    out.put("runtime_rollback", home.wineToGoBackTo ?? "")
    out.put("runtime_held", home.holds(pinned))
    out.put("dxmt_why", home.reasonForDXMT(settings))
    out.put("snapshot_before", try facts.text("snapshot_before"))
    out.put("moving", try facts.flag("moving"))
    out.put("runtime_updated_at", home.wineChangedAt.firstLine ?? "0")
    out.put("prefix", home.prefix.isReady ? present : none)

    let executables = home.executables.lines.filter { $0.hasPrefix("game=") || $0.hasPrefix("launcher=") }
    for line in executables { out.line(line) }
    if executables.isEmpty { out.put("game", ""); out.put("launcher", "") }
    out.put("installer", try facts.text("installer"))

    out.put("game_running", gameRuns)
    out.put("launcher_running", try facts.flag("launcher_running"))
    out.put("launcher_paused", home.launcherPaused.isFile)
    switch try facts.text("wine") {
    case "busy": out.put("running", true); out.put("wine_busy", true)
    case "idle": out.put("running", true); out.put("wine_busy", false)
    case "leftover": out.put("running", true); out.put("wine_busy", false); out.put("leftover", true)
    case "off": out.put("running", false); out.put("wine_busy", false)
    default: throw Facts.Missing(name: "wine")
    }
    out.put("home_moved", home.root.isLink)

    out.put("play_open", play.openSince)
    out.put("game_hung", play.isHung)
    out.put("gpu_stall", play.isGPUStalled)
    out.put("gpu_stall_after", play.gpuStallAfter)
    out.put("auto_quit_at", play.autoQuitAt)
    out.put("mem_quit", play.memoryQuit)
    out.put("mem_low", play.memoryLow)
    out.put("gpu_crash", play.gpuCrash)
    out.put("gpu_hangs", play.gpuHangs)
    out.put("metal4_reset", play.metal4ResetAt)
    out.put("crash", play.crash)
    out.put("crash_cause", play.crashCause)
    out.put("bad_ends", play.badEnds)
    out.put("safe_run", gameRuns && home.safeRun.isFile)
    out.put("safe_result", play.safeResult)
    out.put("shader_prep", gameRuns ? play.shaderPreparation : "")
    out.put("rec_fps_applied", play.recordingRate)
    out.put("game_mode_forced", play.isGameModeForced)
    out.put("incident", play.latestIncident)
    out.put("live", gameRuns ? play.live : "")
    out.put("shader_warm_due", try facts.flag("shader_warm_due"))
    out.put("shader_warm_running", try facts.flag("shader_warm_running"))

    let time = Playtime(play)
    out.put("playtime_total", time.total)
    out.put("playtime_today", time.today)
    out.put("playtime_week", time.week)
    out.put("playtime_sessions", time.sessions)
    RecentGames(play.folder / "fps-history").write(to: &out)
    return out
}

/// `silverctl settings`: every setting with its value now.
func settingsReport(_ facts: Facts, settings: Settings) throws -> Report {
    var out = Report()
    for s in Setting.allCases { out.put(Text(stringLiteral: s.rawValue), settings[s]) }
    out.put("game_mode_tool", try facts.flag("game_mode_tool"))   // not a setting: is Xcode's gamepolicyctl here
    return out
}
