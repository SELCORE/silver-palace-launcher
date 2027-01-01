#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// An extended regular expression, matched by the same C library that pgrep and bash use. The patterns stay in one place,
/// silverctl/process.sh, and come over as facts.
final class Pattern {
    private var compiled = regex_t()

    init(_ name: Text, in facts: Facts, ignoringCase: Bool = false) throws {
        let source = try facts.text(name)
        let failed = (source.bytes + [0]).withUnsafeBytes {
            regcomp(&compiled, $0.baseAddress!.assumingMemoryBound(to: CChar.self), REG_EXTENDED | REG_NOSUB | (ignoringCase ? REG_ICASE : 0))
        }
        guard failed == 0, !source.isEmpty else { throw Facts.Missing(name: name) }
    }
    deinit { regfree(&compiled) }
    func matches(_ text: Text) -> Bool {
        (text.bytes + [0]).withUnsafeBytes {
            regexec(&compiled, $0.baseAddress!.assumingMemoryBound(to: CChar.self), 0, nil, 0) == 0
        }
    }
}

struct Process {
    let pid: Int, command: Text   // the arguments with a space between, like ps and pgrep show them

    struct Unreadable: Error {}

    /// Every process whose arguments we may read. Throws when the list itself can't be had: "nothing runs" has to be known,
    /// not assumed, because Wine gets changed and closed on that answer.
    static func all() throws -> [Process] {
        let me = Int(getpid())
        return try numbers().filter { $0 > 0 && $0 != me }.compactMap { pid in
            command(of: pid).map { Process(pid: pid, command: $0) }
        }
    }

    #if canImport(Darwin)
    private static func numbers() throws -> [Int] {
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        let one = MemoryLayout<kinfo_proc>.stride
        for _ in 0..<5 {   // the list can grow between asking for its size and reading it
            var size = 0
            guard sysctl(&name, 3, nil, &size, nil, 0) == 0 else { break }
            var list = [kinfo_proc](repeating: kinfo_proc(), count: size / one + 32)
            size = list.count * one
            if sysctl(&name, 3, &list, &size, nil, 0) == 0, size >= one { return list[..<(size / one)].map { Int($0.kp_proc.p_pid) } }
        }
        throw Unreadable()
    }
    private static let longest: Int = {
        var name: [Int32] = [CTL_KERN, KERN_ARGMAX], value: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctl(&name, 2, &value, &size, nil, 0) == 0 && value > 0 ? Int(value) : 1_048_576
    }()
    private static var buffer = [UInt8](repeating: 0, count: longest)

    /// The system gives: how many arguments, the program's path, some zeros, then each argument with a zero after it.
    static func command(of pid: Int) -> Text? {
        var name: [Int32] = [CTL_KERN, KERN_PROCARGS2, Int32(pid)], size = longest
        guard sysctl(&name, 3, &buffer, &size, nil, 0) == 0, size > 4 else { return nil }   // another user's, or gone
        let count = buffer.withUnsafeBytes { Int($0.load(as: Int32.self)) }
        var i = 4
        while i < size, buffer[i] != 0 { i += 1 }
        while i < size, buffer[i] == 0 { i += 1 }
        var words: [Text] = []
        while words.count < count, i < size {
            let from = i
            while i < size, buffer[i] != 0 { i += 1 }
            words.append(Text(buffer[from..<i]))
            i += 1
        }
        return .joined(words, by: " ")
    }
    #else
    private static func numbers() throws -> [Int] {
        let all = Path("/proc").names.compactMap(\.wholeNumber)
        guard !all.isEmpty else { throw Unreadable() }
        return all
    }
    static func command(of pid: Int) -> Text? {
        guard var bytes = (Path("/proc") / Text(pid) / "cmdline").read()?.bytes, !bytes.isEmpty else { return nil }
        if bytes.last == 0 { bytes.removeLast() }
        return Text(bytes.map { (b: UInt8) -> UInt8 in b == 0 ? .space : b })
    }
    #endif
}

extension Home {
    /// This launcher's wineserver, also when the data folder is a link to another disk. The arm64 Wine keeps its programs
    /// inside wine.app.
    var wineservers: [Text] {
        let apps: [Text] = ["", "wine.app/Contents/SharedSupport/wine/"], ways: [Text] = ["", "lib/wine/../../"]
        var out: [Text] = []
        for folder in [wine.folder, root.real / "wine"] {
            for app in apps { for way in ways { out.append(folder.text + "/" + app + way + "bin/wineserver") } }
        }
        return out
    }
}

/// What proc_snap in silverctl/process.sh wants to know: does the game run, which processes are the official launcher, does
/// this launcher's Wine run.
func processes(_ facts: Facts, home: Home) throws -> Report {
    let isGame = try Pattern("game_pattern", in: facts), isLauncher = try Pattern("launcher_pattern", in: facts)
    let servers = home.wineservers
    var game = false, wine = false, launchers: [Int] = []
    for p in try Process.all() {
        if isGame.matches(p.command) { game = true }   // the game's own command line can hold the launcher's name too
        else if isLauncher.matches(p.command) { launchers.append(p.pid) }
        if !wine { wine = servers.contains { p.command.contains($0) } }
    }
    var out = Report()
    out.put("game", game)
    out.put("wine", wine)
    for pid in launchers.sorted() { out.put("launcher", pid) }
    return out
}
