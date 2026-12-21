// RingFilter.swift
// 双带环形滤波 + 多尺度峰值搜索（vision.py `_ring_score` / `_peaks` / `_estimate_face_scale` 的 Swift 移植）

import Foundation

/// 二值掩码的积分图（行优先，尺寸 (height+1) × (width+1)）
public struct IntegralImage {
    public let width: Int
    public let height: Int
    private let sat: [Int32]
    private let stride: Int

    public init(mask: [UInt8], width: Int, height: Int) {
        let st = width + 1
        self.width = width
        self.height = height
        self.stride = st
        var table = [Int32](repeating: 0, count: st * (height + 1))
        mask.withUnsafeBufferPointer { m in
            table.withUnsafeMutableBufferPointer { t in
                for y in 0..<height {
                    var rowSum: Int32 = 0
                    let srcRow = y * width
                    let dstRow = (y + 1) * st
                    let prevRow = y * st
                    for x in 0..<width {
                        rowSum += Int32(m[srcRow + x] != 0 ? 1 : 0)
                        t[dstRow + x + 1] = t[prevRow + x + 1] + rowSum
                    }
                }
            }
        }
        self.sat = table
    }

    /// 以 (x, y) 为左上角、边长 s 的方块求和（要求 x+s <= width, y+s <= height）
    @inline(__always)
    public func box(_ x: Int, _ y: Int, _ s: Int) -> Int32 {
        let a = y * stride + x
        let b = y * stride + (x + s)
        let c = (y + s) * stride + x
        let d = (y + s) * stride + (x + s)
        return sat[d] - sat[b] - sat[c] + sat[a]
    }
}

public struct Peak {
    public let x: Int
    public let y: Int
    public let score: Double
}

/// 双带环形滤波：score = 牌框内环平均响应 − 外圈(牌外)平均响应。
/// 返回 (scores, w, h)，scores[y*w + x] 为边长 f 的框左上角 (x,y) 的得分。
public func ringScore(mask: [UInt8], width W: Int, height H: Int,
                      f: Int, innerRatio: Double = 0.76, outerRatio: Double = 1.24) -> (scores: [Double], w: Int, h: Int) {
    let rw = W - f + 1
    let rh = H - f + 1
    guard rw > 0, rh > 0 else { return ([], 0, 0) }
    let integ = IntegralImage(mask: mask, width: W, height: H)
    let g = max(4, Int((Double(f) * innerRatio).rounded(.toNearestOrEven)))
    let f2 = Int((Double(f) * outerRatio).rounded(.toNearestOrEven))
    let d1 = (f - g) / 2
    let ringDen = Double(f * f - g * g)
    var scores = [Double](repeating: 0, count: rw * rh)
    for y in 0..<rh {
        let row = y * rw
        for x in 0..<rw {
            let sf = Double(integ.box(x, y, f))
            let sg = Double(integ.box(x + d1, y + d1, g))
            scores[row + x] = (sf - sg) / ringDen
        }
    }
    let w2 = W - f2 + 1
    let h2 = H - f2 + 1
    if w2 > 0 && h2 > 0 && f2 > f {
        let d2 = (f2 - f) / 2
        let outerDen = Double(f2 * f2 - f * f)
        for y in 0..<h2 {
            let dstRow = (y + d2) * rw + d2
            for x in 0..<w2 {
                let sbig = Double(integ.box(x, y, f2))
                let sf2 = Double(integ.box(x + d2, y + d2, f))
                scores[dstRow + x] -= (sbig - sf2) / outerDen
            }
        }
    }
    return (scores, rw, rh)
}

/// 在得分图上找局部极大值（NMS 半径 nms 像素）。返回顺序 = 得分从高到低。
public func findPeaks(scores: [Double], w: Int, h: Int, thresh: Double, nms: Int) -> [Peak] {
    var candidates: [(Int, Double)] = []
    candidates.reserveCapacity(256)
    for i in 0..<scores.count where scores[i] >= thresh {
        candidates.append((i, scores[i]))
    }
    if candidates.isEmpty { return [] }
    candidates.sort { a, b in
        if a.1 != b.1 { return a.1 > b.1 }
        return a.0 < b.0
    }
    var taken = [Bool](repeating: false, count: scores.count)
    var out: [Peak] = []
    for (i, s) in candidates {
        if taken[i] { continue }
        let y = i / w
        let x = i % w
        out.append(Peak(x: x, y: y, score: s))
        let y0 = max(0, y - nms)
        let y1 = min(h, y + nms + 1)
        let x0 = max(0, x - nms)
        let x1 = min(w, x + nms + 1)
        for yy in y0..<y1 {
            let row = yy * w
            for xx in x0..<x1 {
                taken[row + xx] = true
            }
        }
    }
    return out
}

/// 多尺度环形滤波，返回 (face_size, bright_peaks, dim_peaks)。
/// 牌面边长搜索范围按图宽自适应：约为图宽的 5.8% ~ 16.5%。
public func estimateFaceScale(frame: RawFrame) -> (f: Int, bright: [Peak], dim: [Peak]) {
    let W = frame.width
    let H = frame.height
    guard W > 0, H > 0 else { return (0, [], []) }
    let wm = whiteMask(frame)
    let dm = dimMask(frame)
    let fLo = max(18, Int(Double(W) * 0.058))
    let fHi = Int(Double(W) * 0.165)
    var scales: [Int] = []
    var f = fLo
    while f <= fHi && f < min(W, H) {
        scales.append(f)
        f = Int((Double(f) * 1.07).rounded(.toNearestOrEven))
    }
    var bestQuality = 0.0
    var bestF = 0
    var bestPeaks: [Peak] = []
    for f in scales {
        let rs = ringScore(mask: wm, width: W, height: H, f: f)
        guard rs.w > 0 else { continue }
        let pb = findPeaks(scores: rs.scores, w: rs.w, h: rs.h, thresh: 0.58, nms: Int(Double(f) * 0.55))
        if pb.isEmpty { continue }
        // 用“前 12 个峰值”的得分之和评估尺度
        let top = pb.sorted { $0.score > $1.score }.prefix(12)
        let quality = top.reduce(0.0) { $0 + $1.score }
        if bestF == 0 || quality > bestQuality * 1.02 {
            bestQuality = quality
            bestF = f
            bestPeaks = pb
        }
    }
    if bestF == 0 { return (0, [], []) }
    let sd = ringScore(mask: dm, width: W, height: H, f: bestF)
    var pd: [Peak] = []
    if sd.w > 0 {
        pd = findPeaks(scores: sd.scores, w: sd.w, h: sd.h, thresh: 0.42, nms: Int(Double(bestF) * 0.55))
    }
    return (bestF, bestPeaks, pd)
}
