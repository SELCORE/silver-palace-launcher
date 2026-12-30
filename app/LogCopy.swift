import Foundation

/// The text the copy button of the log window puts on the clipboard. It gets pasted in public chats, so it goes through the
/// same masking as a problem report (redact in silverctl/report.sh), and no text comes back when that didn't work.
enum LogCopy {
    /// The end of a log that got too long, from the start of a line: half a line could have lost the "-Key=" in front of a key.
    static func tail(_ log: String, _ limit: Int) -> String {
        let end = log.suffix(limit)
        guard end.startIndex > log.startIndex, log[log.index(before: end.startIndex)] != "\n",
              let cut = end.firstIndex(of: "\n") else { return String(end) }
        return String(end[end.index(after: cut)...])
    }

    /// Blocks until silverctl answered, so not on the main thread. nil: it couldn't be masked.
    static func masked(_ text: String, script: String, seconds: Double = 10) -> String? {
        let p = Process(), input = Pipe(), output = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [script, "redact"]
        p.standardInput = input; p.standardOutput = output; p.standardError = FileHandle.nullDevice
        let to = input.fileHandleForWriting
        _ = fcntl(to.fileDescriptor, F_SETNOSIGPIPE, 1)   // a script that ends before it read everything must not take the app with it
        do { try p.run() } catch { return nil }
        // A log is bigger than a pipe holds: written on the side, or both would wait for each other.
        DispatchQueue.global(qos: .userInitiated).async { try? to.write(contentsOf: Data(text.utf8)); try? to.close() }   // lint: ok swift-try a script that ended early closes the pipe, its exit code is checked below
        let late = DispatchWorkItem { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: late)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit(); late.cancel()
        guard p.terminationReason == .exit, p.terminationStatus == 0, !data.isEmpty else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
    }
}
