#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// A file or folder, asked the way the shell's [ -f ], [ -x ] and friends ask: links are followed, and one that can't be
/// read is simply not there.
struct Path: Hashable {
    let text: Text
    init(_ text: Text) { self.text = text }

    static func / (dir: Path, name: Text) -> Path { Path(dir.text + "/" + name) }

    func withCPath<R>(_ body: (UnsafePointer<CChar>) -> R) -> R {
        (text.bytes + [0]).withUnsafeBufferPointer { b in
            b.baseAddress!.withMemoryRebound(to: CChar.self, capacity: b.count, body)
        }
    }
    private var info: stat? {
        var s = stat()
        return withCPath { stat($0, &s) } == 0 ? s : nil
    }
    private func has(_ type: mode_t, _ s: stat?) -> Bool { s.map { $0.st_mode & mode_t(S_IFMT) == type } ?? false }

    var exists: Bool { info != nil }
    var isFile: Bool { has(mode_t(S_IFREG), info) }
    var isFolder: Bool { has(mode_t(S_IFDIR), info) }
    var isLink: Bool {
        var s = stat()
        return withCPath { lstat($0, &s) } == 0 && has(mode_t(S_IFLNK), s)
    }
    var hasContent: Bool { byteCount > 0 }
    var byteCount: Int { Int(info?.st_size ?? 0) }
    var isExecutable: Bool { withCPath { access($0, X_OK) } == 0 }

    /// When it was last written, whole seconds and the rest.
    var modified: (seconds: Int, nanoseconds: Int)? {
        guard let s = info else { return nil }
        #if canImport(Darwin)
        return (Int(s.st_mtimespec.tv_sec), Int(s.st_mtimespec.tv_nsec))
        #else
        return (Int(s.st_mtim.tv_sec), Int(s.st_mtim.tv_nsec))
        #endif
    }

    /// The names in this folder, in byte order. Empty when it can't be read.
    var names: [Text] {
        guard let dir = withCPath({ opendir($0) }) else { return [] }
        defer { closedir(dir) }
        var out: [Text] = []
        while let entry = readdir(dir) {
            // the name runs past the struct's own array on some systems: read it from where it starts, up to its end
            let start = UnsafeRawPointer(entry) + MemoryLayout<dirent>.offset(of: \dirent.d_name)!
            out.append(Text(UnsafeRawBufferPointer(start: start, count: strlen(start.assumingMemoryBound(to: CChar.self)))))
        }
        return out.sorted { $0.bytes.lexicographicallyPrecedes($1.bytes) }
    }

    /// The whole file, or `limit` bytes of it from `start` on. nil when it isn't a file we may read.
    func read(from start: Int = 0, limit: Int = .max) -> Text? {
        guard isFile else { return nil }
        let fd = withCPath { open($0, O_RDONLY | O_CLOEXEC) }
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        if start > 0 { lseek(fd, off_t(start), SEEK_SET) }
        var out: [UInt8] = [], buffer = [UInt8](repeating: 0, count: 16384)
        while out.count < limit {
            let want = min(buffer.count, limit - out.count)
            #if canImport(Darwin)
            let n = Darwin.read(fd, &buffer, want)
            #else
            let n = Glibc.read(fd, &buffer, want)
            #endif
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else { break }
            out += buffer[..<n]
        }
        return Text(out)
    }
    /// Its lines without their ends. A last line without one counts too. NUL bytes are dropped, like the shell does.
    var lines: [Text] {
        guard let all = read(), !all.isEmpty else { return [] }
        var lines = Text(all.bytes.filter { $0 != 0 }).split(on: .newline)
        if lines.last?.isEmpty == true { lines.removeLast() }
        return lines
    }
    /// The first line: empty for an empty file, nil for one that isn't there or can't be read.
    var firstLine: Text? { read() == nil ? nil : lines.first ?? "" }
    /// The words of the first line.
    var record: Fields { (firstLine ?? "").fields }
    /// The value of the first `key=value` line with this key.
    func value(of key: Text) -> Text? {
        for line in lines {
            if line == key { return line }
            if let (head, tail) = line.cut(at: .equals), head == key { return tail }
        }
        return nil
    }
}

/// C's printf for one number: "%.1f" and the like.
func cFormat(_ format: String, _ value: Double) -> Text {
    var out = [CChar](repeating: 0, count: 400)
    let n = withVaList([value]) { vsnprintf(&out, out.count, format, $0) }
    return Text(out.prefix(max(0, min(Int(n), out.count - 1))).map { UInt8(bitPattern: $0) })
}

/// The number a word starts with, written like awk writes it: whole numbers as they are, others with six digits.
func plainNumber(_ word: Text) -> Text { plainNumber(word.leadingNumber) }
func plainNumber(_ v: Double) -> Text {
    return Int(exactly: v).map { Text($0) } ?? cFormat("%.6g", v)
}

/// Without what is behind the dot, like awk's %d.
func cutNumber(_ value: Double) -> Text {
    let whole = value.rounded(.towardZero)
    return whole == 0 ? "0" : cFormat("%.0f", whole)   // never "-0"
}

/// 0:00 today, on this Mac's clock.
func midnight(before now: Int) -> Int {
    var t = time_t(now), day = tm()
    localtime_r(&t, &day)
    day.tm_hour = 0; day.tm_min = 0; day.tm_sec = 0; day.tm_isdst = -1
    return Int(mktime(&day))
}
