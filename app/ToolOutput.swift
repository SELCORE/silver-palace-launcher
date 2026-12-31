import Foundation

/// What one run of silverctl prints, line by line. The lines come while it runs, on a background thread, and the end comes from
/// another one. Taking bytes out of the pipe and handing them over is one step under the lock: otherwise the end can overtake
/// lines that are already read but not handed over yet, and a short answer like `status` arrives empty.
/// test/tool-output.sh checks it without the app.
final class ToolOutput: @unchecked Sendable {
    let pipe = Pipe()
    private var pending = Data()
    private let lock = NSLock()

    /// Calls `lines` for whole lines as they come, in order.
    func start(_ lines: @escaping @Sendable ([String]) -> Void) {
        pipe.fileHandleForReading.readabilityHandler = { [self] h in
            lock.lock(); defer { lock.unlock() }
            let got = split(h.availableData)
            if !got.isEmpty { lines(got) }
        }
    }
    /// The program ended: calls `last` once, with what is left. Nothing comes after it.
    func finish(_ last: ([String]) -> Void) {
        pipe.fileHandleForReading.readabilityHandler = nil
        lock.lock(); defer { lock.unlock() }
        var got = split(pipe.fileHandleForReading.readDataToEndOfFile())
        if !pending.isEmpty { got.append(String(decoding: pending, as: UTF8.self)); pending = Data() }
        last(got)
    }

    private func split(_ d: Data) -> [String] {
        pending.append(d)
        var out: [String] = []
        while let i = pending.firstIndex(of: 0x0A) {
            out.append(String(decoding: pending[pending.startIndex..<i], as: UTF8.self))
            pending.removeSubrange(pending.startIndex...i)
        }
        return out
    }
}
