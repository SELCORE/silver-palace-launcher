import Foundation

/// Memory and CPU of the game's processes, for the live log after Game Start. Reads them with proc_pidinfo, which
/// needs no permission for the user's own processes. CPU is the share since the last sample (100 = one core), counted
/// per process so a process that starts or ends between samples doesn't skew it. One instance per watch, used only on
/// the watch's own queue.
final class GameUsage: @unchecked Sendable {
    private var prev: [pid_t: UInt64] = [:], prevAt: UInt64 = 0
    func sample(_ pids: [pid_t]) -> (memory: Int64, cpu: Int) {
        var mem: UInt64 = 0, delta: UInt64 = 0, now: [pid_t: UInt64] = [:]
        var tb = mach_timebase_info_data_t(); mach_timebase_info(&tb)
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        for pid in pids {
            var info = proc_taskinfo()
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { continue }
            mem += GameUsage.footprint(pid) ?? info.pti_resident_size
            // Mach time units on Apple silicon -> ns
            let ns = (info.pti_total_user + info.pti_total_system) * UInt64(tb.numer) / UInt64(max(tb.denom, 1))
            now[pid] = ns
            if let p = prev[pid], ns >= p { delta += ns - p }
        }
        let at = DispatchTime.now().uptimeNanoseconds
        let pct = prevAt > 0 && at > prevAt ? Int(delta * 100 / (at - prevAt)) : 0
        prev = now; prevAt = at
        return (Int64(mem), pct)
    }
    /// The memory Activity Monitor shows (phys_footprint: compressed and swapped-out pages count too, unlike RSS, which
    /// shrinks exactly when memory runs short).
    static func footprint(_ pid: pid_t) -> UInt64? {
        var info = rusage_info_v2()
        let rc = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
        }
        return rc == 0 ? info.ri_phys_footprint : nil
    }
}
