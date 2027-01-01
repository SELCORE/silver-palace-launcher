import AppKit

/// Other apps that leave the game too little memory, told before Game Start.
enum HeavyApps {
    struct Use: Equatable { let id, name: String, bytes: UInt64 }

    // MARK: the decision, checked by test/heavy-apps.sh
    static let gb: UInt64 = 1 << 30
    /// An app below this isn't worth closing.
    static let worthNaming = gb
    /// Another window at the earliest after this, even when it would be about another app.
    static let quietFor: TimeInterval = 86400
    /// What the other apps can have together. The game was seen with 14-18 GB on a 24 GB Mac and 14 GB on a 16 GB one, macOS
    /// itself takes about 4. An estimate: it only decides whether to mention the apps, nothing is closed or blocked.
    static func room(_ mac: UInt64) -> UInt64 {
        let game = min(mac / 100 * 65, 17 * gb), left = mac > game + 4 * gb ? mac - game - 4 * gb : 0
        return max(left, gb * 3 / 2)
    }
    /// The apps to name, biggest first. Empty when the game has enough room, or when it's many small ones.
    static func crowding(_ all: [Use], mac: UInt64) -> [Use] {
        guard all.reduce(0, { $0 + $1.bytes }) > room(mac) else { return [] }
        return Array(all.filter { $0.bytes >= worthNaming }.sorted { ($0.bytes, $1.id) > ($1.bytes, $0.id) }.prefix(3))
    }
    /// A window comes once for each app that is the biggest one, not at every Game Start.
    static func worthAWindow(_ apps: [Use], told: [String], shown: Double, muted: Bool, now: Double) -> Bool {
        guard !muted, let biggest = apps.first, !told.contains(biggest.id) else { return false }
        return !(shown > 0 && now >= shown && now - shown < quietFor)   // a clock that was set back doesn't keep it quiet
    }

    // MARK: measuring
    /// The apps with a window or a menu bar icon, each with its helper processes. ours: folders whose programs don't count
    /// (this launcher and its Wine). Reads only sizes and paths, never what an app was started with.
    static func running(except ours: [String]) -> [Use] {
        var apps: [pid_t: NSRunningApplication] = [:], byPath: [String: pid_t] = [:]
        for a in NSWorkspace.shared.runningApplications where a.activationPolicy != .prohibited {
            guard a.processIdentifier != getpid(), let path = a.bundleURL?.path, outerApp(path) == path, a.bundleIdentifier != "com.apple.finder",
                  a.activationPolicy == .regular || !path.hasPrefix("/System/"), !ours.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) else { continue }
            apps[a.processIdentifier] = a
            byPath[path] = a.processIdentifier
        }
        var sizes: [pid_t: UInt64] = [:]
        for pid in pids() {
            guard let app = apps[pid] != nil ? pid : responsible(pid).flatMap({ apps[$0] != nil ? $0 : nil }) ?? outerApp(program(pid)).flatMap({ byPath[$0] }),
                  let size = GameUsage.footprint(pid) else { continue }
            sizes[app, default: 0] += size
        }
        return sizes.compactMap { pid, size in
            guard let a = apps[pid], let name = a.localizedName else { return nil }
            return Use(id: a.bundleIdentifier ?? a.bundleURL?.path ?? name, name: name, bytes: size)
        }
    }
    /// "/Applications/A.app/Contents/Helpers/B.app/…" -> "/Applications/A.app"
    static func outerApp(_ path: String) -> String? {
        if path.hasSuffix(".app"), !path.contains(".app/") { return path }
        return path.range(of: ".app/").map { String(path[..<$0.lowerBound]) + ".app" }
    }
    private static func pids() -> [pid_t] {
        var list = [pid_t](repeating: 0, count: Int(max(proc_listallpids(nil, 0), 0)) + 64)
        let n = proc_listallpids(&list, Int32(list.count * MemoryLayout<pid_t>.stride))
        return list.prefix(Int(max(n, 0))).filter { $0 > 0 }
    }
    private static func program(_ pid: pid_t) -> String {
        var buffer = [UInt8](repeating: 0, count: 4096)
        let n = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return String(decoding: buffer.prefix(Int(max(n, 0))), as: UTF8.self)
    }
    /// The app a process works for, as Activity Monitor and the privacy settings see it. Safari's pages are processes of the
    /// system, only this knows whose they are. Apple doesn't document it: without it, the path has to do.
    private static let responsible: (pid_t) -> pid_t? = {
        guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return { _ in nil } }
        let ask = unsafeBitCast(f, to: (@convention(c) (pid_t) -> pid_t).self)
        return { let p = ask($0); return p > 0 ? p : nil }
    }()
}
