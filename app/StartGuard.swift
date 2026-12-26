import Foundation

/// Goes back to the previous launcher by itself when a new version keeps dying before it is ready.
/// The updater (update-finish.sh) watches the new app only when it reopens it. A small patch goes in while the app quits
/// and nobody watches the next start, so the app counts its own starts: two of the same version that never got ready,
/// and the third one goes back instead of trying again.
struct StartGuard {
    static let limit = 2
    var defaults = UserDefaults.standard
    var version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    /// Returns true when the previous launcher is about to replace this one (this app has to quit then).
    var goBack: () -> Bool = StartGuard.rollBack

    /// First thing at start, before anything that could crash. True: quit now.
    func begin() -> Bool {
        let unfinished = defaults.string(forKey: "startVersion") == version ? defaults.integer(forKey: "startsUnfinished") : 0
        defaults.set(version, forKey: "startVersion")
        if unfinished >= Self.limit {
            // counted from zero again either way: without a previous launcher this must not run at every start
            defaults.set(0, forKey: "startsUnfinished"); defaults.synchronize()
            if goBack() { return true }
        }
        defaults.set(unfinished >= Self.limit ? 1 : unfinished + 1, forKey: "startsUnfinished"); defaults.synchronize()
        return false
    }
    /// The window is up and silverctl answered, or the player quit normally.
    func ready() { defaults.set(0, forKey: "startsUnfinished") }

    /// silverctl.sh waits for this app to be gone, puts the previous one back and opens it. It says no (no previous
    /// launcher, a game is running) without changing anything.
    static func rollBack() -> Bool {
        guard let script = Bundle.main.path(forResource: "silverctl", ofType: "sh") else { return false }
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script, "self-rollback", "--app", Bundle.main.bundlePath, "--wait-pid", String(ProcessInfo.processInfo.processIdentifier)]
        p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return out.contains("update-ready=")
    }
}
