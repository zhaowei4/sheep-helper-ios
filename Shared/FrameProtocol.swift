// FrameProtocol.swift
// App（FrameServer）与 Broadcast 扩展（FrameSender）之间的本机 TCP 帧协议（两 target 共用）
//
// 帧格式（小端）：
//   Header 24 字节：magic u32("SHF1") | width u32 | height u32 | bytesPerRow u32 | timestampMs u64
//   Payload：BGRA8888 像素数据，无行填充，长度 = bytesPerRow * height

import Foundation

public enum FrameProtocol {
    public static let magic: UInt32 = 0x31464853   // 小端字节 'S' 'H' 'F' '1'
    public static let defaultPort: UInt16 = 45671
    public static let headerSize = 24
    public static let maxWidth = 4096
    public static let maxHeight = 8192
    public static let maxPayload = 64 * 1024 * 1024

    public struct Header {
        public let width: Int
        public let height: Int
        public let bytesPerRow: Int
        public let timestampMs: UInt64
    }

    public static func encodeHeader(width: Int, height: Int, bytesPerRow: Int, timestampMs: UInt64) -> [UInt8] {
        var h = [UInt8](repeating: 0, count: headerSize)
        putU32(&h, 0, magic)
        putU32(&h, 4, UInt32(truncatingIfNeeded: width))
        putU32(&h, 8, UInt32(truncatingIfNeeded: height))
        putU32(&h, 12, UInt32(truncatingIfNeeded: bytesPerRow))
        for i in 0..<8 {
            h[16 + i] = UInt8((timestampMs >> (8 * UInt64(i))) & 0xff)
        }
        return h
    }

    public static func decodeHeader(_ bytes: [UInt8]) -> Header? {
        guard bytes.count >= headerSize else { return nil }
        guard getU32(bytes, 0) == magic else { return nil }
        let w = Int(getU32(bytes, 4))
        let h = Int(getU32(bytes, 8))
        let bpr = Int(getU32(bytes, 12))
        var ts: UInt64 = 0
        for i in 0..<8 {
            ts |= UInt64(bytes[16 + i]) << (8 * UInt64(i))
        }
        return Header(width: w, height: h, bytesPerRow: bpr, timestampMs: ts)
    }

    private static func putU32(_ arr: inout [UInt8], _ off: Int, _ v: UInt32) {
        arr[off] = UInt8(v & 0xff)
        arr[off + 1] = UInt8((v >> 8) & 0xff)
        arr[off + 2] = UInt8((v >> 16) & 0xff)
        arr[off + 3] = UInt8((v >> 24) & 0xff)
    }

    private static func getU32(_ arr: [UInt8], _ off: Int) -> UInt32 {
        return UInt32(arr[off])
            | (UInt32(arr[off + 1]) << 8)
            | (UInt32(arr[off + 2]) << 16)
            | (UInt32(arr[off + 3]) << 24)
    }
}
