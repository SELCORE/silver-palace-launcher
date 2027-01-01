/// Text the launcher keeps in small files: raw bytes, never decoded. A path or a damaged file can hold bytes that are not
/// UTF-8, and Swift's String would replace them, and would also take "\r\n" for one character. What goes in comes out.
struct Text: Hashable, ExpressibleByStringLiteral {
    var bytes: [UInt8]

    init(_ bytes: some Sequence<UInt8>) { self.bytes = Array(bytes) }
    init(stringLiteral value: String) { bytes = Array(value.utf8) }
    init(_ n: Int) { bytes = Array(String(n).utf8) }

    var isEmpty: Bool { bytes.isEmpty }
    static func + (a: Text, b: Text) -> Text { Text(a.bytes + b.bytes) }
    static func joined(_ parts: [Text], by separator: Text) -> Text { Text(parts.map(\.bytes).joined(separator: separator.bytes)) }

    func hasPrefix(_ p: Text) -> Bool { bytes.starts(with: p.bytes) }
    func hasSuffix(_ s: Text) -> Bool { bytes.count >= s.bytes.count && bytes.suffix(s.bytes.count).elementsEqual(s.bytes) }

    func split(on byte: UInt8) -> [Text] {
        bytes.split(separator: byte, omittingEmptySubsequences: false).map { Text($0) }
    }
    /// Where this piece starts, every time it is in there.
    func places(of piece: Text) -> [Int] {
        guard !piece.isEmpty, bytes.count >= piece.bytes.count else { return [] }
        return (0...(bytes.count - piece.bytes.count)).filter { bytes[$0...].starts(with: piece.bytes) }
    }
    func contains(_ piece: Text) -> Bool { !places(of: piece).isEmpty }
    /// A to Z made small, every other byte as it is.
    var lowercased: Text { Text(bytes.map { UInt8(ascii: "A")...UInt8(ascii: "Z") ~= $0 ? $0 + 32 : $0 }) }

    /// Before and after the first `byte`; nil when it isn't in there.
    func cut(at byte: UInt8) -> (head: Text, tail: Text)? {
        guard let i = bytes.firstIndex(of: byte) else { return nil }
        return (Text(bytes[..<i]), Text(bytes[(i + 1)...]))
    }
    /// The words between spaces and tabs.
    var fields: Fields { Fields(words: bytes.split { $0 == .space || $0 == .tab }.map { Text($0) }) }

    /// Digits only, as many as there are.
    var isAllDigits: Bool { !isEmpty && bytes.allSatisfy(\.isDigit) }
    /// Only the digits 0 to 9, at least one. nil also when the number is too large to be a time or a count.
    var wholeNumber: Int? {
        guard isAllDigits else { return nil }
        return Int(String(decoding: bytes, as: UTF8.self))
    }
    /// A whole number of at most this many digits. Longer ones are damage, not a time or a size.
    func count(digits: Int) -> Int? { bytes.count <= digits ? wholeNumber : nil }
    /// The number the text starts with, 0 when there is none: "12.5 W" is 12.5, "-" is 0.
    var leadingNumber: Double {
        var i = 0
        func digits() -> Bool {
            let from = i
            while i < bytes.count, bytes[i].isDigit { i += 1 }
            return i > from
        }
        if i < bytes.count, bytes[i] == .plus || bytes[i] == .minus { i += 1 }
        var any = digits()
        if i < bytes.count, bytes[i] == .dot { i += 1; any = digits() || any }
        guard any else { return 0 }
        let end = i
        if i < bytes.count, bytes[i] == UInt8(ascii: "e") || bytes[i] == UInt8(ascii: "E") {
            i += 1
            if i < bytes.count, bytes[i] == .plus || bytes[i] == .minus { i += 1 }
            if !digits() { i = end }
        }
        return Double(String(decoding: bytes[..<i], as: UTF8.self)) ?? 0
    }
}

/// One line taken apart into words. A word that isn't there is empty, so a short line never stops anything.
struct Fields {
    let words: [Text]
    var count: Int { words.count }
    subscript(_ i: Int) -> Text { i < words.count ? words[i] : "" }
}

extension UInt8 {
    static let space = UInt8(ascii: " "), tab = UInt8(ascii: "\t"), newline = UInt8(ascii: "\n")
    static let equals = UInt8(ascii: "="), slash = UInt8(ascii: "/"), dot = UInt8(ascii: ".")
    static let plus = UInt8(ascii: "+"), minus = UInt8(ascii: "-")
    /// Between the facts silverctl hands over, and between a message and its arguments.
    static let unit: UInt8 = 0x1F
    static let colon = UInt8(ascii: ":"), underscore = UInt8(ascii: "_"), bar = UInt8(ascii: "|")
    var isLetter: Bool { UInt8(ascii: "a")...UInt8(ascii: "z") ~= self || UInt8(ascii: "A")...UInt8(ascii: "Z") ~= self }
    var isDigit: Bool { UInt8(ascii: "0")...UInt8(ascii: "9") ~= self }
}
