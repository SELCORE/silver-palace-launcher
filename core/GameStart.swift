#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Follows a game start: what spwin.exe says about the official launcher's window and the game comes in line by line, and the
/// app hears at once how far it is. What it all came to goes in a file for the shell, which decides what to tell the player.
struct GameStart {
    let log: Path, windowSeen: Path, outcome: Path
    let startedAt: Double   // Game Start was pressed, in milliseconds like all the times here
    let isForApp: Bool

    private var windowAt: Text = "", clickAt: Text = "", gameAt: Text = "", gameWindowAt: Text = ""
    private var clicks = 0, dialogs = 0, result: Text = ""

    init(log: Path, home: Home, startedAt: Double, isForApp: Bool) {
        self.log = log; self.startedAt = startedAt; self.isForApp = isForApp
        windowSeen = home.play / "gamewin"; outcome = home.play / "start-outcome"
    }

    /// Until the lines end. Each one is in the log before anything else is done with it: when this stops half way, the shell
    /// takes them from there. So nothing is read ahead: a line that is out of the pipe and not in the log would be lost.
    /// A disk that fills up meanwhile only costs the log: the game is opening anyway, so this listens to the end.
    mutating func follow(_ input: Int32) throws {
        let logging = log.withCPath { open($0, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0o666) }
        defer { if logging >= 0 { close(logging) } }
        var waiting: [UInt8] = [], buffer = [UInt8](repeating: 0, count: 1)
        while true {
            let n = read(input, &buffer, buffer.count)
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else { break }
            waiting += buffer[..<n].filter { $0 != 0 }
            var lines = Text(waiting).split(on: .newline)
            waiting = lines.removeLast().bytes
            for line in lines.map({ $0.hasSuffix("\r") ? Text($0.bytes.dropLast()) : $0 }) {
                if logging >= 0 { _ = writeAll((line + "\n").bytes, to: logging) }
                take(line)
            }
        }
        let words = [windowAt, clickAt, gameAt, gameWindowAt].map { $0.isEmpty ? "-" : $0 } + [Text(clicks), Text(dialogs), result]
        guard outcome.replace(with: .joined(words, by: " ") + "\n") else { throw Path.Failed(path: outcome) }
    }

    private mutating func take(_ line: Text) {
        let time = Self.time(in: line)
        if line.hasPrefix("event=window") {
            windowAt = time; tell(40, Message("게임 시작을 누르는 중"))
        } else if line.hasPrefix("event=click") {
            if clickAt.isEmpty { clickAt = time }
            clicks += 1
        } else if line.hasPrefix("event=dialog"), line.hasSuffix(" n=1") {
            dialogs += 1   // pressing the same window again doesn't count
        } else if line.hasPrefix("event=game ") {
            gameAt = time; tell(70, Message("게임을 여는 중"))
        } else if line.hasPrefix("event=gamewin") {
            gameWindowAt = time; windowSeen.replace(with: "")
            let seconds = time.isEmpty ? "-" : cFormat("%.1f", (time.leadingNumber - startedAt) / 1000)
            tell(100, Message("게임 창까지 %s초 걸렸어요", seconds))
        } else if line.hasPrefix("result=") {
            result = Text(line.bytes.dropFirst(7))
        }
    }
    private func tell(_ percent: Int, _ message: Message) {
        _ = writeAll((Text("progress=".utf8) + Text(percent) + " " + (isForApp ? "@" + message.text : message.plain) + "\n").bytes, to: STDOUT_FILENO)
    }
    /// The digits after the first "ms=" that has some.
    private static func time(in line: Text) -> Text {
        line.places(of: "ms=").lazy.map { Text(line.bytes[($0 + 3)...].prefix { $0.isDigit }) }.first { !$0.isEmpty } ?? ""
    }
}

func followStart(_ facts: Facts, home: Home) throws -> Report {
    var start = GameStart(log: Path(try facts.text("log")), home: home, startedAt: try facts.text("started_at").leadingNumber,
                          isForApp: try facts.flag("for_app"))
    try start.follow(STDIN_FILENO)
    return Report()
}
