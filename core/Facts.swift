/// What silverctl.sh found out before it handed over: the parts that have not moved to Swift yet (processes, free space, the
/// pinned Wine). Each one that moves disappears from here. A name that is missing stops the command before it prints
/// anything, and the shell answers instead.
struct Facts {
    /// Goes up when a fact changes its meaning, together with CORE_CONTRACT in silverctl/core.sh: an update can swap the app
    /// while a command runs, and an old script must not talk to a new program.
    static let contract: Text = "2"

    struct Missing: Error { let name: Text }
    private var values: [Text: Text] = [:]

    init(_ text: Text) throws {
        for part in text.split(on: .unit) {
            if let (key, value) = part.cut(at: .equals) { values[key] = value }
        }
        guard values["contract"] == Self.contract else { throw Missing(name: "contract") }
    }
    func text(_ name: Text) throws -> Text {
        guard let v = values[name] else { throw Missing(name: name) }
        return v
    }
    func flag(_ name: Text) throws -> Bool {
        switch try text(name) {
        case "0": return false
        case "1": return true
        default: throw Missing(name: name)
        }
    }
    func number(_ name: Text) throws -> Int {
        guard let n = try text(name).wholeNumber else { throw Missing(name: name) }
        return n
    }
}

/// A sentence for the user: a fixed template, which is the key in the 12 language files, and what goes in place of its %s.
struct Message {
    let template: Text, arguments: [Text]
    init(_ template: Text, _ arguments: Text...) { self.template = template; self.arguments = arguments }
    var text: Text { .joined([template] + arguments, by: Text([.unit])) }
    /// In Korean, for the terminal.
    var plain: Text {
        var parts = arguments[...], out: [UInt8] = [], i = 0
        while i < template.bytes.count {
            if template.bytes[i...].starts(with: [UInt8(ascii: "%"), UInt8(ascii: "s")]) { out += parts.popFirst()?.bytes ?? []; i += 2 } else { out.append(template.bytes[i]); i += 1 }
        }
        return Text(out)
    }
}

/// One file a command leaves different.
enum Change {
    case write(Path, Text), remove(Path)
    case setting(Setting, Text, Path)   // the last one is the settings file

    /// Whether it worked. A disk that is full or gone doesn't stop the answer: the next run tries again.
    func apply() -> Bool {
        switch self {
        case .write(let file, let text): file.folder.makeFolder(); return file.replace(with: text)
        case .remove(let file): file.remove(); return true
        case .setting(let setting, let value, let file): return Settings.keep(setting, value, in: file)
        }
    }
}

/// The lines a command answers with, and the files it wants changed. Nothing is written until all of it is there, so a
/// command that fails has said and changed nothing, and one that is only compared can be asked without touching anything.
struct Report {
    private(set) var bytes: [UInt8] = []
    var changes: [Change] = []
    /// The answer instead, when a change could not be made. nil: it makes no difference to the answer.
    var ifUnchanged: Message?

    /// Makes the changes, and gives what there is to say then.
    func carryOut() -> [UInt8] {
        let failed = changes.map { $0.apply() }.contains(false)
        guard failed, let ifUnchanged else { return bytes }
        return ifUnchanged.text.bytes
    }
    mutating func line(_ text: Text) { bytes += text.bytes; bytes.append(.newline) }
    mutating func put(_ key: Text, _ value: Text) { line(key + "=" + value) }
    mutating func put(_ key: Text, _ value: Int) { put(key, Text(value)) }
    mutating func put(_ key: Text, _ value: Bool) { put(key, value ? "1" : "0") }
}
