#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

extension stat {
    var isFolder: Bool { st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR) }
    var isFile: Bool { st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) }
    /// When its contents, name or date last changed. Giving an unpacked file its old date back doesn't hide it from this.
    var changedAt: Int {
        #if canImport(Darwin)
        return Int(st_ctimespec.tv_sec)
        #else
        return Int(st_ctim.tv_sec)
        #endif
    }
}

extension Path {
    /// About this name itself: a link stays a link.
    var ownInfo: stat? {
        var s = stat()
        return withCPath { lstat($0, &s) } == 0 ? s : nil
    }
    /// Without links on the way; itself when it isn't there.
    var real: Path {
        guard let found = withCPath({ realpath($0, nil) }) else { return self }
        defer { free(found) }
        return Path(Text(UnsafeRawBufferPointer(start: found, count: strlen(found))))
    }
    var name: Text { text.split(on: .slash).last { !$0.isEmpty } ?? "/" }

    var folder: Path {
        guard let i = text.bytes.lastIndex(of: .slash) else { return Path(".") }
        return Path(i == 0 ? "/" : Text(text.bytes[..<i]))
    }

    enum Step { case into, over, stop }
    /// Everything below this folder, links not followed. What disappears on the way is left out: the official launcher works
    /// in there at the same time. Answers false when `visit` stopped it.
    @discardableResult
    func walk(_ visit: (Text, stat) -> Step) -> Bool {
        for name in names where name != "." && name != ".." {
            let path = self / name
            guard let info = path.ownInfo else { continue }
            switch visit(name, info) {
            case .stop: return false
            case .over: continue
            case .into: if info.isFolder, !path.walk(visit) { return false }
            }
        }
        return true
    }

    /// Makes the folder and the ones above it.
    func makeFolder() {
        guard !isFolder, !text.isEmpty else { return }
        if text.bytes.contains(.slash) { folder.makeFolder() }
        _ = withCPath { mkdir($0, 0o777) }
    }
    /// Swaps the whole file in one step: a reader gets the old text or the new one, never half of it. When it fails the old
    /// file stays.
    @discardableResult
    func replace(with new: Text) -> Bool {
        let draft = Path(text + ".tmp." + Text(Int(getpid())))
        let fd = draft.withCPath { open($0, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0o666) }
        guard fd >= 0 else { return false }
        let written = writeAll(new.bytes, to: fd)
        if close(fd) == 0, written, draft.withCPath({ from in withCPath { rename(from, $0) } }) == 0 { return true }
        draft.remove()
        return false
    }
    /// Makes this one folder; false when something is there already. Only one of many programs at once gets true.
    func claim() -> Bool { withCPath { mkdir($0, 0o777) } == 0 }
    func release() { _ = withCPath { rmdir($0) } }
    func remove() { _ = withCPath { unlink($0) } }
}

func writeAll(_ bytes: [UInt8], to fd: Int32) -> Bool {
    var sent = 0
    while sent < bytes.count {
        let n = bytes[sent...].withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
        if n < 0 && errno == EINTR { continue }
        guard n > 0 else { return false }
        sent += n
    }
    return true
}
