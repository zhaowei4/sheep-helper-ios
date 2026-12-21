// TestSupport.swift
// 测试夹具：从 Fixtures 目录解码真实游戏截图 → RawFrame（BGRA8888）

import XCTest
import CoreGraphics
import ImageIO
@testable import SheepCore

enum TestSupport {
    static func fixtureURL(_ name: String) -> URL {
        if let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures") {
            return url
        }
        fatalError("找不到测试夹具 \(name)")
    }

    static func loadFrame(_ name: String) -> RawFrame {
        let url = fixtureURL(name)
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            fatalError("图片解码失败 \(name)")
        }
        let w = cg.width
        let h = cg.height
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        let ok: Bool = buf.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: cs, bitmapInfo: info.rawValue) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        XCTAssertTrue(ok, "CGContext 绘制失败")
        return RawFrame(width: w, height: h, bgra: buf, timestampMs: 0)
    }
}

enum Fixtures {
    static let bank: IconBank = {
        do { return try IconBank() } catch { fatalError("模板库加载失败: \(error)") }
    }()

    static let shot1: Scene = {
        analyze(frame: TestSupport.loadFrame("shot1.jpg"), bank: bank)
    }()

    static let shot4: Scene = {
        analyze(frame: TestSupport.loadFrame("shot4.png"), bank: bank)
    }()

    static let shot5: Scene = {
        analyze(frame: TestSupport.loadFrame("shot5.png"), bank: bank)
    }()
}

func kindCounts(_ cards: [Card]) -> [String: Int] {
    var out: [String: Int] = [:]
    for c in cards {
        if let k = c.kind { out[k, default: 0] += 1 }
    }
    return out
}
