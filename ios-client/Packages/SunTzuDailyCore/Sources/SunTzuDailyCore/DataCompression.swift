import Foundation

public extension Data {
    /// Decompresses raw-zlib (RFC 1950/1951) payloads produced by Python `zlib.compress` or `NSData.compressed(using: .zlib)`.
    func sunTzuDecompressedZlib() throws -> Data {
        // Foundation's `.zlib` expects raw DEFLATE stream (without the 2-byte zlib header & 4-byte adler32 trailer
        // added by Python's `zlib.compress`), while also handling raw DEFLATE directly if already stripped.
        if count >= 6, (self[startIndex] & 0x0F) == 0x08,
           ((UInt16(self[startIndex]) << 8) | UInt16(self[startIndex + 1])) % 31 == 0 {
            let rawDeflate = subdata(in: (startIndex + 2)..<(endIndex - 4))
            if let unpacked = try? (rawDeflate as NSData).decompressed(using: .zlib) as Data {
                return unpacked
            }
        }
        return try (self as NSData).decompressed(using: .zlib) as Data
    }

    func sunTzuCompressedZlib() throws -> Data {
        try (self as NSData).compressed(using: .zlib) as Data
    }
}
