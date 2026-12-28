import Foundation

/// How fast the download folder grows, from the sizes download-status reports every few seconds. The official launcher writes
/// in bursts, so between two looks nothing may have arrived although the download is fine: the speed is an average over the
/// last minute, and only a longer silence counts as waiting. test/download-speed.sh checks it without the app.
struct DownloadSpeed {
    static let window: TimeInterval = 60, shortest: TimeInterval = 10, quietAfter: TimeInterval = 30
    private var looks: [(at: Date, bytes: Int64)] = []
    private var grew = Date.distantPast

    /// What the last look saw. nil: nothing is being downloaded now.
    mutating func saw(_ bytes: Int64?, at now: Date = Date()) {
        guard let bytes else { looks = []; return }
        // the first look, parts taken away, a clock that was set back, or a mac that slept: count from here
        guard let last = looks.last, bytes >= last.bytes, now >= last.at, now.timeIntervalSince(last.at) <= Self.window else {
            looks = [(now, bytes)]; grew = now; return
        }
        if bytes > last.bytes {
            if now.timeIntervalSince(grew) >= Self.quietAfter { looks = [last] }   // goes on after a silence, which isn't its speed
            grew = now
        }
        looks.append((now, bytes))
        while looks.count > 2, now.timeIntervalSince(looks[1].at) >= Self.window { looks.removeFirst() }
    }
    /// Nothing arrived for a while.
    var isQuiet: Bool { looks.last.map { $0.at.timeIntervalSince(grew) >= Self.quietAfter } ?? false }
    /// nil while it is too early to tell, or nothing arrives.
    var bytesPerSecond: Double? {
        guard !isQuiet, let a = looks.first, let b = looks.last, b.bytes > a.bytes else { return nil }
        let time = b.at.timeIntervalSince(a.at)
        return time >= Self.shortest ? Double(b.bytes - a.bytes) / time : nil
    }
}

/// The whole game, downloaded for the first time. Only the official launcher knows the exact size (its list is encrypted), so
/// this is about right and no more: past it there is no percentage and no time left. Nobody knows the size of a patch.
enum FirstDownload {
    static let gigabytes = 42
    static let bytes = Int64(gigabytes) << 30

    static func fraction(_ got: Int64) -> Double? { got >= 0 && got < bytes ? Double(got) / Double(bytes) : nil }
    /// Seconds left: whole minutes, steps of 5 minutes when it is more than 10. nil when that is days.
    static func left(_ got: Int64, bytesPerSecond: Double) -> Int? {
        guard got < bytes, bytesPerSecond > 0 else { return nil }
        let minutes = Double(bytes - got) / bytesPerSecond / 60
        guard minutes < 48 * 60 else { return nil }
        let step = minutes > 10 ? 5.0 : 1.0
        return Int((minutes / step).rounded(.up) * step) * 60
    }
}
