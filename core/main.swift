// silvercore: the parts of silverctl that have moved from shell to Swift. silverctl/core.sh starts it, hands over what the
// shell knows in SILVER_FACTS, and answers with the shell version whenever this ends with anything but 0.
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

func environment(_ name: String) -> Text {
    guard let v = getenv(name) else { return "" }
    return Text(UnsafeRawBufferPointer(start: v, count: strlen(v)))
}
/// An answer that takes this long never comes (a disk that doesn't answer): end, so that the shell answers. Only for the
/// commands that just look. The ones that change files may need long, and following a start does.
func limitTime(_ command: String) {
    let looking: Set = ["status", "settings", "download-status", "processes", "snapshots", "settings-code", "read-settings-code",
                        "hud-fps", "sensors-since", "fps-history", "session-stats", "compare", "game-summary", "playtime", "crash-cause", "watch-look", "memory-use", "game-patching", "update-settled", "hang"]
    guard looking.contains(command) else { return }
    signal(SIGALRM, SIG_DFL)
    alarm(20)
}
func run(_ command: String, _ facts: Facts) throws -> Report {
    let home = Home(Path(try facts.text("home")))
    let settings = Settings(file: home.settings, overrides: environment("SILVER_OVERRIDE"))
    switch command {
    case "status": return try status(facts, home: home, settings: settings)
    case "settings": return try settingsReport(facts, settings: settings)
    case "download-status": return try downloadStatus(facts, home: home, settings: settings)
    case "set": return try set(facts, home: home)
    case "processes": return try processes(facts, home: home)
    case "recover-wine": return try recoverWine(facts, home: home)
    case "follow-start": return try followStart(facts, home: home)
    case "game-settings": return try applyGameSettings(facts, home: home, settings: settings)
    case "crash-cause": return try crashCause(facts, home: home)
    case "memory-use": return try memoryUse(facts)
    case "watch-look": return try watchLook(facts, home: home)
    case "game-patching": return try gamePatching(facts, home: home)
    case "update-settled": return try updateSettled(facts, home: home)
    case "hud-fps": return try hudFPS(facts)
    case "sensors-since": return try sensorsSince(facts, home: home)
    case "fps-history": return fpsHistory(home: home)
    case "session-stats": return try sessionStats(facts)
    case "compare": return compareGames(home: home)
    case "game-summary": return try gameSummary(facts)
    case "playtime": return try playtime(facts, home: home)
    case "settings-code": return try settingsCode(facts, settings: settings)
    case "read-settings-code": return try readSettingsCode(facts)
    case "put-game-values": return try putGameValues(facts)
    case "snapshots": return snapshotList(home: home)
    case "make-snapshot": return try makeSnapshot(facts, home: home)
    case "prune-snapshots": return try pruneSnapshots(facts, home: home)
    case "put-snapshot": return try putSnapshot(facts, home: home, settings: settings)
    case "unpack-wine": return try unpackWine(facts, home: home)
    case "swap-wine": return try swapWine(facts, home: home)
    case "keep-old-wine": return try keepOldWine(facts, home: home)
    case "end-wine-swap": return try endWineSwap(facts, home: home)
    case "hang": while true { pause() }   // test/core-parity.sh: does the time limit work
    default: throw Facts.Missing(name: "command")
    }
}

if CommandLine.arguments.count == 4, CommandLine.arguments[1] == "exchange" {   // update-finish.sh, with the launcher app itself
    exit(Path(Text(CommandLine.arguments[2].utf8)).exchange(with: Path(Text(CommandLine.arguments[3].utf8))))
}
do {
    let facts = try Facts(environment("SILVER_FACTS"))
    let onlyLook = try facts.flag("only_look")   // the shell answers this time, and changes the files itself
    let command = CommandLine.arguments.dropFirst().first ?? ""
    limitTime(command)
    let report = try run(command, facts)
    alarm(0)   // from here on it prints: no half answers
    exit(writeAll(onlyLook ? report.bytes : report.carryOut(), to: STDOUT_FILENO) ? 0 : 1)
} catch {
    let what = (error as? Facts.Missing)?.name ?? (error is Process.Unreadable ? "process list" : error is Path.Failed ? "a file command failed" : "unknown")
    _ = writeAll((Text("silvercore: missing or wrong: ".utf8) + what + "\n").bytes, to: STDERR_FILENO)
    exit(64)
}
