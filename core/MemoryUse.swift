#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// The memory of some processes, the number Activity Monitor shows: with what is compressed, swapped out or used for graphics.
struct MemoryUse {
    let bytes: UInt64, threads: Int

    struct Unreadable: Error {}

    /// nil when the process is gone. Throws when it is there and can't be asked: a guard that takes "no answer" for "little
    /// memory" doesn't guard.
    static func of(_ pid: Int) throws -> MemoryUse? {
        #if canImport(Darwin)
        var usage = rusage_info_v0()
        let failed = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid_t(pid), RUSAGE_INFO_V0, $0) }
        }
        guard failed == 0 else {
            if errno == ESRCH { return nil }
            throw Unreadable()
        }
        var task = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.stride)
        let known = proc_pidinfo(pid_t(pid), PROC_PIDTASKINFO, 0, &task, size) == size
        return MemoryUse(bytes: usage.ri_phys_footprint, threads: known ? Int(task.pti_threadnum) : 0)
        #else   // what ps calls rss, and no threads: like the shell without mac's top
        let status = Path("/proc") / Text(pid) / "status"
        guard let line = status.lines.first(where: { $0.hasPrefix("VmRSS:") }), let kb = line.fields[1].wholeNumber else { return nil }
        return MemoryUse(bytes: UInt64(kb) * 1024, threads: 0)
        #endif
    }
}

/// "<all MB> <the game's MB> <processes> <threads of the game>", what wine_mem_sample in silverctl/memory.sh answers.
func memoryUse(_ facts: Facts) throws -> Report {
    let isGame = try Pattern("game_pattern", in: facts)
    var all: UInt64 = 0, game: UInt64 = 0, count = 0, threads = 0
    for word in try facts.text("pids").fields.words {
        guard let pid = word.count(digits: 9), pid > 0 else { throw Facts.Missing(name: "pids") }
        guard let use = try MemoryUse.of(pid) else { continue }
        all += use.bytes; count += 1
        guard let command = Process.command(of: pid), isGame.matches(command) else { continue }
        game += use.bytes; threads = max(threads, use.threads)
    }
    var out = Report()
    out.line(.joined([Text(Int(all >> 20)), Text(Int(game >> 20)), Text(count), Text(threads)], by: " "))
    return out
}
