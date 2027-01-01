import Foundation

/// One gate for each status command the app repeats in the background (silverctl download-status and status).
/// It says when the next run is due, and keeps a second run from starting while one is still going, so a slow
/// Mac or a sleeping disk can't pile them up. test/poll-gate.sh checks it without the app.
struct PollGate {
    /// A run that hasn't come back after this long is taken for lost, and the next one may start.
    static let lostAfter: TimeInterval = 60
    /// The timer fires a little early or late: a run this close to due counts as due.
    static let slack: TimeInterval = 0.5
    private var started = Date.distantPast
    private var running = false
    private var again = false

    /// Seconds since the last run started. A clock that was set back counts as long ago.
    private func age(_ now: Date) -> TimeInterval {
        let t = now.timeIntervalSince(started)
        return t < 0 ? .infinity : t
    }
    private func inFlight(_ now: Date) -> Bool { running && age(now) < Self.lostAfter }

    /// The timer asks. True when a run is due: the last one started at least `every` seconds ago and has come
    /// back. The caller then starts the run, and calls `finished()` when it ends.
    mutating func begin(every: TimeInterval, now: Date = Date()) -> Bool {
        guard !inFlight(now), age(now) + Self.slack >= every else { return false }
        started = now; running = true
        return true
    }
    /// Something just changed, so read now. While a run is still going it isn't started twice: `finished()` then
    /// answers true once, and the caller reads again.
    mutating func beginNow(now: Date = Date()) -> Bool {
        if inFlight(now) { again = true; return false }
        started = now; running = true
        return true
    }
    /// The run ended. True when a read was asked for while it ran: start one more with `beginNow()`.
    mutating func finished() -> Bool {
        let more = again
        running = false; again = false
        return more
    }
    /// The same command just ran outside the gate (the refresh after a task): the next timed run counts from now.
    mutating func ranElsewhere(now: Date = Date()) { started = now }
}

/// How often the two commands run, in seconds. At rest they slow down, more so with the window closed.
/// While a game is just being played every look takes a bit of CPU from the game. The download can't change without the
/// official launcher. The status is read seldom while the watcher next to the game is there: it leaves a file for everything
/// the app has to know (PlaySigns), and the app then reads at once. Without the watcher the status stays quick.
/// Anything the app starts itself reads the state right away, whatever the pace.
enum PollPace {
    case active, playing, watched, restOpen, restClosed
    /// The timer fires at the fastest pace; the gates decide what is due.
    static let tick: TimeInterval = 3

    init(atRest: Bool, windowOpen: Bool, playing: Bool = false, watched: Bool = false) {
        if playing && watched { self = .watched } else if playing { self = .playing } else if !atRest { self = .active } else if windowOpen { self = .restOpen } else { self = .restClosed }
    }
    var download: TimeInterval {
        switch self {
        case .active: return 3
        case .playing: return 15
        case .watched: return 30
        case .restOpen: return 6
        case .restClosed: return 15
        }
    }
    var status: TimeInterval {
        switch self {
        case .active, .playing: return 6
        case .restOpen: return 12
        case .watched, .restClosed: return 30
        }
    }
}
