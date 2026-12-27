/// What silverctl.sh found out before it handed over: the parts that have not moved to Swift yet (processes, free space, the
/// pinned Wine). Each one that moves disappears from here. A name that is missing stops the command before it prints
/// anything, and the shell answers instead.
struct Facts {
    /// Goes up when a fact changes its meaning, together with CORE_CONTRACT in silverctl/core.sh: an update can swap the app
    /// while a command runs, and an old script must not talk to a new program.
    static let contract: Text = "1"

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

/// The lines a command answers with. Nothing is written until all of them are there, so a command that fails has said nothing.
struct Report {
    private(set) var bytes: [UInt8] = []
    mutating func line(_ text: Text) { bytes += text.bytes; bytes.append(.newline) }
    mutating func put(_ key: Text, _ value: Text) { line(key + "=" + value) }
    mutating func put(_ key: Text, _ value: Int) { put(key, Text(value)) }
    mutating func put(_ key: Text, _ value: Bool) { put(key, value ? "1" : "0") }
}
