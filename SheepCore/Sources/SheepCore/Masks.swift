// Masks.swift
// 颜色掩码：亮牌白底 / 被压灰绿底 / 卡槽木头 / 道具蓝色按钮

import Foundation

@inline(__always)
public func isWhitePixel(_ r: Int, _ g: Int, _ b: Int) -> Bool {
    let mn = min(r, min(g, b))
    return mn >= 180 && g >= b && r >= b && (g - b) <= 95
}

@inline(__always)
public func isDimPixel(_ r: Int, _ g: Int, _ b: Int) -> Bool {
    if r < 118 || r > 190 || g < 122 || g > 196 || b < 88 || b > 158 { return false }
    if g < b || r < b - 6 { return false }
    let mx = max(r, max(g, b))
    let mn = min(r, min(g, b))
    if mx - mn > 62 { return false }
    if g - b > 48 { return false }
    return true
}

@inline(__always)
public func isWoodPixel(_ r: Int, _ g: Int, _ b: Int) -> Bool {
    if r < 118 || r > 205 || g < 70 || g > 150 || b < 25 || b > 105 { return false }
    return (r - b) >= 55 && (r - g) >= 20
}

@inline(__always)
public func isBluePixel(_ r: Int, _ g: Int, _ b: Int) -> Bool {
    return b >= 170 && (b - r) >= 55 && g >= 110 && g <= 215
}

/// 亮牌白底掩码（0/1）
public func whiteMask(_ frame: RawFrame) -> [UInt8] {
    let w = frame.width, h = frame.height
    var m = [UInt8](repeating: 0, count: w * h)
    frame.bgra.withUnsafeBufferPointer { px in
        m.withUnsafeMutableBufferPointer { out in
            let n = w * h
            for i in 0..<n {
                let p = i * 4
                let b = Int(px[p]), g = Int(px[p + 1]), r = Int(px[p + 2])
                if isWhitePixel(r, g, b) { out[i] = 1 }
            }
        }
    }
    return m
}

/// 被压住的灰绿牌底掩码（0/1）
public func dimMask(_ frame: RawFrame) -> [UInt8] {
    let w = frame.width, h = frame.height
    var m = [UInt8](repeating: 0, count: w * h)
    frame.bgra.withUnsafeBufferPointer { px in
        m.withUnsafeMutableBufferPointer { out in
            let n = w * h
            for i in 0..<n {
                let p = i * 4
                let b = Int(px[p]), g = Int(px[p + 1]), r = Int(px[p + 2])
                if isDimPixel(r, g, b) { out[i] = 1 }
            }
        }
    }
    return m
}

/// 卡槽木框掩码（0/1）
public func woodMask(_ frame: RawFrame) -> [UInt8] {
    let w = frame.width, h = frame.height
    var m = [UInt8](repeating: 0, count: w * h)
    frame.bgra.withUnsafeBufferPointer { px in
        m.withUnsafeMutableBufferPointer { out in
            let n = w * h
            for i in 0..<n {
                let p = i * 4
                let b = Int(px[p]), g = Int(px[p + 1]), r = Int(px[p + 2])
                if isWoodPixel(r, g, b) { out[i] = 1 }
            }
        }
    }
    return m
}

/// 蓝色道具按钮掩码（0/1），只保留 y ∈ [ry0, ry1) 的行
public func blueMask(_ frame: RawFrame, rowStart ry0: Int, rowEnd ry1: Int) -> [UInt8] {
    let w = frame.width, h = frame.height
    var m = [UInt8](repeating: 0, count: w * h)
    let y0 = max(0, min(h, ry0))
    let y1 = max(0, min(h, ry1))
    if y0 >= y1 { return m }
    frame.bgra.withUnsafeBufferPointer { px in
        m.withUnsafeMutableBufferPointer { out in
            for y in y0..<y1 {
                let row = y * w
                for x in 0..<w {
                    let i = row + x
                    let p = i * 4
                    let b = Int(px[p]), g = Int(px[p + 1]), r = Int(px[p + 2])
                    if isBluePixel(r, g, b) { out[i] = 1 }
                }
            }
        }
    }
    return m
}
