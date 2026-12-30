/// SHA-256, the checksum shasum -a 256 gives. Written out here because silvercore uses no library of Apple's that Linux, where
/// the tests run too, doesn't have.
struct SHA256 {
    private var state: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
    private static let round: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2]

    /// In hexadecimal, small letters.
    static func of(_ text: Text) -> Text {
        var sum = SHA256(), bytes = text.bytes
        let bits = UInt64(bytes.count) * 8
        bytes.append(0x80)
        while bytes.count % 64 != 56 { bytes.append(0) }
        for shift in stride(from: 56, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: bits >> UInt64(shift))) }
        for start in stride(from: 0, to: bytes.count, by: 64) { sum.add(bytes[start..<(start + 64)]) }
        let digits = Array("0123456789abcdef".utf8)
        return Text(sum.state.flatMap { word in
            stride(from: 28, through: 0, by: -4).map { digits[Int(word >> UInt32($0)) & 15] }
        })
    }
    private mutating func add(_ block: ArraySlice<UInt8>) {
        func turn(_ x: UInt32, _ n: UInt32) -> UInt32 { x >> n | x << (32 - n) }
        var w = [UInt32](repeating: 0, count: 64)
        for i in 0..<16 {
            for j in 0..<4 { w[i] = w[i] << 8 | UInt32(block[block.startIndex + i * 4 + j]) }
        }
        for i in 16..<64 {
            let a = w[i - 15], b = w[i - 2]
            let first = turn(a, 7) ^ turn(a, 18) ^ a >> 3
            let second = turn(b, 17) ^ turn(b, 19) ^ b >> 10
            w[i] = w[i - 16] &+ first &+ w[i - 7] &+ second
        }
        var v = state
        for i in 0..<64 {
            let e = v[4], a = v[0]
            let mixE = turn(e, 6) ^ turn(e, 11) ^ turn(e, 25), choice = (e & v[5]) ^ (~e & v[6])
            let one = v[7] &+ mixE &+ choice &+ Self.round[i] &+ w[i]
            let mixA = turn(a, 2) ^ turn(a, 13) ^ turn(a, 22), majority = (a & v[1]) ^ (a & v[2]) ^ (v[1] & v[2])
            v = [one &+ mixA &+ majority, v[0], v[1], v[2], v[3] &+ one, v[4], v[5], v[6]]
        }
        for i in 0..<8 { state[i] = state[i] &+ v[i] }
    }
}
