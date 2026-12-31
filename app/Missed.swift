import Foundation

/// A step that failed while the launcher went on: one English line in logs/soft-errors.txt, the file that `missed` in silverctl/base.sh
/// writes too. It goes into the problem report. Use this instead of try? for a write, a copy or a start.
enum Missed {
    @discardableResult
    nonisolated static func log(_ what: String, _ body: () throws -> Void) -> Bool {
        do { try body(); return true } catch { note(what, error); return false }
    }
    nonisolated static func note(_ what: String, _ error: Error) {
        let logs = AppChannel.home.appendingPathComponent("logs"), file = logs.appendingPathComponent("soft-errors.txt")
        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US_POSIX"); time.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let e = error as NSError
        let line = Data("\(time.string(from: Date())) app could not \(what) (\(e.domain) \(e.code))\n".utf8)
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        // O_APPEND: silverctl may be writing its own line at the same time. Nothing more to do when even this fails.
        let fd = open(file.path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard fd >= 0 else { return }
        _ = line.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        close(fd)
    }
}
