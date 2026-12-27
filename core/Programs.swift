#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Seconds since the Mac started: a clock nobody sets.
private func uptime() -> Double {
    var t = timespec()
    clock_gettime(CLOCK_MONOTONIC, &t)
    return Double(t.tv_sec) + Double(t.tv_nsec) / 1e9
}

/// What a program prints, given at most this many seconds. One that takes longer is stopped together with everything it
/// started, and what it had printed by then counts: lsof can hang on a network disk that doesn't answer. Empty when the
/// program isn't there.
func output(of words: [Text], within seconds: Double) -> Text { run(words, within: seconds).output }

/// Whether a program ended by itself and well.
func succeeds(_ words: [Text], within seconds: Double) -> Bool { run(words, within: seconds).ended == 0 }

/// `ended` is what waitpid gives: 0 only for a program that said it went well. -1 when it never started.
private func run(_ words: [Text], within seconds: Double) -> (output: Text, ended: Int32) {
    var ends: [Int32] = [-1, -1]
    guard pipe(&ends) == 0 else { return ("", -1) }
    let reading = ends[0], writing = ends[1]
    defer { close(reading) }
    _ = fcntl(reading, F_SETFD, FD_CLOEXEC)
    _ = fcntl(writing, F_SETFD, FD_CLOEXEC)

    #if canImport(Darwin)
    var files: posix_spawn_file_actions_t?, how: posix_spawnattr_t?
    #else
    var files = posix_spawn_file_actions_t(), how = posix_spawnattr_t()
    #endif
    posix_spawn_file_actions_init(&files)
    posix_spawnattr_init(&how)
    defer { posix_spawn_file_actions_destroy(&files); posix_spawnattr_destroy(&how) }
    posix_spawn_file_actions_adddup2(&files, writing, STDOUT_FILENO)
    posix_spawn_file_actions_addopen(&files, STDERR_FILENO, "/dev/null", O_WRONLY, 0)
    posix_spawnattr_setflags(&how, Int16(POSIX_SPAWN_SETPGROUP))   // a group of its own, so that all of it can be stopped
    posix_spawnattr_setpgroup(&how, 0)

    var arguments: [UnsafeMutablePointer<CChar>?] = words.map { word in
        (word.bytes + [0]).withUnsafeBytes { strdup($0.baseAddress!.assumingMemoryBound(to: CChar.self)) }
    }
    arguments.append(nil)
    defer { for a in arguments { free(a) } }
    var pid: pid_t = 0
    let started = posix_spawnp(&pid, arguments[0]!, &files, &how, arguments, environ) == 0
    close(writing)
    guard started else { return ("", -1) }

    let deadline = uptime() + seconds
    var out: [UInt8] = [], buffer = [UInt8](repeating: 0, count: 16384)
    while true {
        let left = deadline - uptime()
        guard left > 0 else { break }
        var wait = pollfd(fd: reading, events: Int16(POLLIN), revents: 0)
        let ready = poll(&wait, 1, Int32(left * 1000) + 1)
        if ready < 0 && errno == EINTR { continue }
        guard ready > 0 else { break }
        let n = read(reading, &buffer, buffer.count)
        if n < 0 && errno == EINTR { continue }
        guard n > 0 else { break }
        out += buffer[..<n]
    }
    var status: Int32 = 0
    while waitpid(pid, &status, WNOHANG) == 0 {
        if uptime() >= deadline { kill(-pid, SIGKILL) }
        usleep(5000)
    }
    return (Text(out), status)
}
