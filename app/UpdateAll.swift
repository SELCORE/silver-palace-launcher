import Foundation

/// One press of the update button: the launcher, then Wine, then the game. A new launcher restarts the app in the middle, so
/// this is written down before every step and the app that opens next goes on with what is left. A part that fails keeps its
/// reason and the ones after it still get their turn. No app code in here: test/update-all.sh checks it with a test program.
struct UpdateAll: Codable, Equatable {
    enum Part: String, Codable, CaseIterable { case launcher, wine, game }
    enum State: Codable, Equatable {
        case waiting, working
        case updated(String)   // the version that is in now
        case newest
        case skipped(String)   // left alone on purpose, and why
        case downloading       // the game: the official launcher has begun, the download card shows the rest
        case failed(String)    // why
    }
    private(set) var launcher = State.waiting, wine = State.waiting, game = State.waiting
    private(set) var started: Date
    /// The launcher this app is about to be replaced with.
    private(set) var target: String?
    /// How often Wine or the game were begun again after the app closed in the middle.
    private(set) var resumed = 0

    init(now: Date = Date()) { started = now }

    subscript(_ p: Part) -> State {
        get { switch p { case .launcher: return launcher; case .wine: return wine; case .game: return game } }
        set { switch p { case .launcher: launcher = newValue; case .wine: wine = newValue; case .game: game = newValue } }
    }
    /// The next part whose turn it is. nil: every part had its turn.
    var next: Part? { Part.allCases.first { self[$0] == .waiting } }
    /// Something still has to happen before the result is known.
    var active: Bool { Part.allCases.contains { self[$0] == .waiting || self[$0] == .working } }
    var failed: Bool { Part.allCases.contains { if case .failed = self[$0] { return true }; return false } }
    var changed: Bool { Part.allCases.contains { if case .updated = self[$0] { return true }; return false } }
    /// Nothing else may begin now: the launcher or Wine is being changed. While the official launcher only looks for a patch,
    /// Game Start is fine.
    var holds: Bool { active && game != .working }

    /// The app closes now and comes back as this version.
    mutating func restarts(as version: String) { target = version; launcher = .working }

    // MARK: over a restart
    static let key = "updateAll"
    /// Longer ago than this, the press is forgotten: the player doesn't expect it to go on any more.
    static let forgetAfter: TimeInterval = 3600

    static func save(_ u: UpdateAll?, _ d: UserDefaults = .standard) {
        if let u, u.active, let data = try? JSONEncoder().encode(u) { d.set(data, forKey: key) } else if d.object(forKey: key) != nil { d.removeObject(forKey: key) } else { return }
        d.synchronize()   // the app may be gone a moment later
    }
    /// What an app that closed in the middle left behind. Anything damaged or old is thrown away.
    static func saved(_ d: UserDefaults = .standard, now: Date = Date()) -> UpdateAll? {
        guard let data = d.data(forKey: key) else { return nil }
        guard let u = try? JSONDecoder().decode(UpdateAll.self, from: data), u.active,
              (0...forgetAfter).contains(now.timeIntervalSince(u.started)) else { d.removeObject(forKey: key); return nil }
        return u
    }
    /// The words for a part that didn't make it, already in the player's language.
    struct Words { var unknown: String, wentBack: (_ from: String, _ to: String) -> String, cutOff: String, reason: (String) -> String }
    /// Called once by the app that opens next. The launcher is never tried a second time, so a new version that can't get in
    /// can't restart the app over and over. Wine and the game get one more try.
    /// `result`: what update-finish.sh wrote: "ok <version>", "fail <why>" or "back <version now> <version that didn't start>".
    mutating func goOn(version: String, result: String?, _ say: Words) {
        if launcher == .working || launcher == .waiting {
            let f = (result ?? "").split(separator: " ", maxSplits: 2).map(String.init)
            // it also counts when the player quit in the middle and the swap at quit put the new one in
            if target == version || (f.first == "ok" && f.last == version) { launcher = .updated(version) }
            else if f.first == "back", f.count > 2 { launcher = .failed(say.wentBack(f[2], f[1])) }
            else if f.first == "fail" { launcher = .failed(say.reason(String((result ?? "").dropFirst(5)))) }
            else if target != nil { launcher = .failed(say.unknown) }
            else { launcher = .failed(say.cutOff) }
        }
        for p in [Part.wine, .game] where self[p] == .working {
            resumed += 1
            self[p] = resumed > 1 ? .failed(say.cutOff) : .waiting
        }
    }
}

/// Did the official launcher find a patch? It doesn't say so anywhere we can read: a patch shows as a download folder that
/// grows, and no patch shows as nothing at all. So this looks at what silverctl download-status says until one of them is clear.
struct GameUpdateWatch {
    enum Answer: Equatable { case wait, downloading, nothingNew, closed, tooLong }
    /// It checks for updates right after it opens (silverctl counts on 15 s, WARM_SETTLE). Four times that without a download: nothing.
    static let quiet: TimeInterval = 60
    /// It may restart itself, so it has to be gone this long. It also gets this long to appear.
    static let gone: TimeInterval = 40
    static let limit: TimeInterval = 300
    private let began: Date
    private var upSince: Date?
    private var goneSince: Date

    init(now: Date = Date()) { began = now; goneSince = now }

    mutating func saw(state: String, launcherUp: Bool, now: Date = Date()) -> Answer {
        if ["downloading", "installing", "scheduled"].contains(state) { return .downloading }
        if launcherUp {
            if upSince == nil { upSince = now }
            goneSince = now
        } else if now.timeIntervalSince(goneSince) >= Self.gone { return .closed }
        if launcherUp, state == "done", let upSince, now.timeIntervalSince(upSince) >= Self.quiet { return .nothingNew }
        return now.timeIntervalSince(began) >= Self.limit ? .tooLong : .wait
    }
}
