import XCTest

final class MenuBarIconTests: XCTestCase {
    func testMenuBarIconPNGHashesMatchTheApprovedArtwork() throws {
        let root = repoRoot()
        try assertHash(
            root.appendingPathComponent("App/MenuBarIcon.png"),
            "2818c5642328ca443a09f0cdd55b8f5f7f250a03e2bdf935359febef4a8c2a5c"
        )
        try assertHash(
            root.appendingPathComponent("App/MenuBarIcon18.png"),
            "559d90268848294b6b26f675a92e63165086c9c5c053388b20454da9b3675999"
        )
    }

    func testSHA256KnownAnswers() {
        XCTAssertEqual(
            SHA256.hex(Data()),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
        XCTAssertEqual(
            SHA256.hex(Data("abc".utf8)),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    private func repoRoot() -> URL {
        var url = URL(fileURLWithPath: #filePath)
        url.deleteLastPathComponent()
        url.deleteLastPathComponent()
        url.deleteLastPathComponent()
        return url
    }

    private func assertHash(_ url: URL, _ expected: String) throws {
        let data = try Data(contentsOf: url)
        XCTAssertEqual(SHA256.hex(data), expected, url.lastPathComponent)
    }
}

private enum SHA256 {
    static func hex(_ data: Data) -> String {
        digest(data).map { String(format: "%02x", $0) }.joined()
    }

    private static func digest(_ data: Data) -> [UInt8] {
        var message = [UInt8](data)
        let bitLength = UInt64(message.count) * 8
        message.append(0x80)
        while message.count % 64 != 56 {
            message.append(0)
        }
        appendBitLength(bitLength, to: &message)
        return compress(message)
    }

    private static func appendBitLength(_ bitLength: UInt64, to message: inout [UInt8]) {
        for shift in stride(from: 56, through: 0, by: -8) {
            message.append(UInt8((bitLength >> UInt64(shift)) & 0xff))
        }
    }

    private static func compress(_ message: [UInt8]) -> [UInt8] {
        var hash = initialHash
        var offset = 0
        while offset < message.count {
            let block = schedule(message, offset: offset)
            hash = fold(block, into: hash)
            offset += 64
        }
        return bytes(from: hash)
    }

    private static func schedule(_ message: [UInt8], offset: Int) -> [UInt32] {
        var words = [UInt32](repeating: 0, count: 64)
        for index in 0..<16 {
            let start = offset + index * 4
            words[index] = UInt32(message[start]) << 24
                | UInt32(message[start + 1]) << 16
                | UInt32(message[start + 2]) << 8
                | UInt32(message[start + 3])
        }
        for index in 16..<64 {
            let first = smallSigma0(words[index - 15])
            let second = smallSigma1(words[index - 2])
            words[index] = words[index - 16] &+ first &+ words[index - 7] &+ second
        }
        return words
    }

    private static func fold(_ words: [UInt32], into hash: [UInt32]) -> [UInt32] {
        var a = hash[0], b = hash[1], c = hash[2], d = hash[3]
        var e = hash[4], f = hash[5], g = hash[6], h = hash[7]
        for index in 0..<64 {
            let temp1 = h &+ bigSigma1(e) &+ choose(e, f, g) &+ roundConstants[index] &+ words[index]
            let temp2 = bigSigma0(a) &+ majority(a, b, c)
            h = g
            g = f
            f = e
            e = d &+ temp1
            d = c
            c = b
            b = a
            a = temp1 &+ temp2
        }
        return [
            hash[0] &+ a, hash[1] &+ b, hash[2] &+ c, hash[3] &+ d,
            hash[4] &+ e, hash[5] &+ f, hash[6] &+ g, hash[7] &+ h
        ]
    }

    private static func bytes(from words: [UInt32]) -> [UInt8] {
        var output: [UInt8] = []
        output.reserveCapacity(32)
        for word in words {
            output.append(UInt8((word >> 24) & 0xff))
            output.append(UInt8((word >> 16) & 0xff))
            output.append(UInt8((word >> 8) & 0xff))
            output.append(UInt8(word & 0xff))
        }
        return output
    }

    private static func rotr(_ value: UInt32, _ count: UInt32) -> UInt32 {
        (value >> count) | (value << (32 - count))
    }

    private static func bigSigma0(_ value: UInt32) -> UInt32 {
        rotr(value, 2) ^ rotr(value, 13) ^ rotr(value, 22)
    }

    private static func bigSigma1(_ value: UInt32) -> UInt32 {
        rotr(value, 6) ^ rotr(value, 11) ^ rotr(value, 25)
    }

    private static func smallSigma0(_ value: UInt32) -> UInt32 {
        rotr(value, 7) ^ rotr(value, 18) ^ (value >> 3)
    }

    private static func smallSigma1(_ value: UInt32) -> UInt32 {
        rotr(value, 17) ^ rotr(value, 19) ^ (value >> 10)
    }

    private static func choose(_ e: UInt32, _ f: UInt32, _ g: UInt32) -> UInt32 {
        (e & f) ^ (~e & g)
    }

    private static func majority(_ a: UInt32, _ b: UInt32, _ c: UInt32) -> UInt32 {
        (a & b) ^ (a & c) ^ (b & c)
    }

    private static let initialHash: [UInt32] = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
    ]

    private static let roundConstants: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
    ]
}
