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
func writeAll(_ bytes: [UInt8], to fd: Int32) -> Bool {
    var sent = 0
    while sent < bytes.count {
        let n = bytes[sent...].withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        if n < 0 && errno == EINTR { continue }
        guard n > 0 else { return false }
        sent += n
    }
    return true
}
func run(_ command: String) throws -> Report {
    let facts = try Facts(environment("SILVER_FACTS"))
    let home = Home(Path(try facts.text("home")))
    let settings = Settings(file: home.settings, overrides: environment("SILVER_OVERRIDE"))
    switch command {
    case "status": return try status(facts, home: home, settings: settings)
    case "settings": return try settingsReport(facts, settings: settings)
    default: throw Facts.Missing(name: "command")
    }
}

do {
    let report = try run(CommandLine.arguments.dropFirst().first ?? "")
    exit(writeAll(report.bytes, to: STDOUT_FILENO) ? 0 : 1)
} catch {
    let what = (error as? Facts.Missing)?.name ?? "unknown"
    _ = writeAll((Text("silvercore: missing or wrong: ".utf8) + what + "\n").bytes, to: STDERR_FILENO)
    exit(64)
}
