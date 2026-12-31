import Foundation

/// When to tell the player that the Mac ran out of memory while they played (status mem_low="<when> <game MB>", written
/// by silverctl's watcher, once a game). Only the decision, no app in it: test/mem-low.sh checks it by itself.
enum MemLow {
    /// Not again for a week, so it doesn't turn into something you click away every evening.
    static let quietFor: TimeInterval = 7 * 86400
    /// Older than this it is no longer news.
    static let staleAfter: TimeInterval = 14 * 86400

    static func parse(_ status: String?) -> (at: Double, mb: Int64)? {
        let f = (status ?? "").split(separator: " ")
        guard f.count == 2, let t = Double(f[0]), let mb = Int64(f[1]), t > 0, mb > 0 else { return nil }
        return (t, mb)
    }
    /// The game's memory in MB when there is something to say. cap: the setting vram_cap, nil while it isn't read yet.
    static func due(_ status: String?, cap: String?, seen: Double, shown: Double, muted: Bool, now: Double) -> (at: Double, mb: Int64)? {
        guard !muted, cap == "0", let low = parse(status), low.at > seen,
              low.at <= now + 60, now - low.at < staleAfter else { return nil }
        // a clock that was set back (shown in the future) doesn't keep it quiet
        if shown > 0, now >= shown, now - shown < quietFor { return nil }
        return low
    }
}
