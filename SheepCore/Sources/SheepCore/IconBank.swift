// IconBank.swift
// 图标模板库：加载 templates.bin / templates_index.json，做 40×40 面积重采样 + 去均值归一化相关分类

import Foundation

public struct IconTemplate {
    public let key: String
    public let centered: [Double]   // 4800 维（40×40×RGB），已去均值
    public let norm: Double         // 去均值向量的 L2 范数
}

public final class IconBank {
    public private(set) var size: Int = 40
    public private(set) var dim: Int = 4800
    public private(set) var templates: [IconTemplate] = []
    public private(set) var classKeys: Set<String> = []

    /// 从指定 bundle 加载（默认 SwiftPM 资源 bundle；App 内通过 Bundle.module 生成）
    public init(bundle: Bundle? = nil) throws {
        let bundle = bundle ?? Bundle.module
        let indexURL = bundle.url(forResource: "templates_index", withExtension: "json")
        let binURL = bundle.url(forResource: "templates", withExtension: "bin")
        guard let iu = indexURL, let bu = binURL else {
            throw NSError(domain: "SheepCore.IconBank", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "找不到 templates_index.json / templates.bin 资源"])
        }
        let indexData = try Data(contentsOf: iu)
        let indexJSON = try JSONSerialization.jsonObject(with: indexData) as? [String: Any] ?? [:]
        let sz = (indexJSON["size"] as? Int) ?? 40
        let dm = (indexJSON["dim"] as? Int) ?? (sz * sz * 3)
        self.size = sz
        self.dim = dm

        let binData = try Data(contentsOf: bu)
        let totalFloats = binData.count / 4
        var floats = [Double](repeating: 0, count: totalFloats)
        binData.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for i in 0..<totalFloats {
                let o = i * 4
                let bits = UInt32(raw[o]) | (UInt32(raw[o + 1]) << 8) | (UInt32(raw[o + 2]) << 16) | (UInt32(raw[o + 3]) << 24)
                floats[i] = Double(Float(bitPattern: bits))
            }
        }
        let list = (indexJSON["templates"] as? [[String: Any]]) ?? []
        var out: [IconTemplate] = []
        var keys = Set<String>()
        for item in list {
            guard let key = item["key"] as? String,
                  let offset = item["offset"] as? Int,
                  let norm = item["norm"] as? Double else { continue }
            let end = offset + dm
            guard offset >= 0, end <= floats.count else { continue }
            let centered = Array(floats[offset..<end])
            out.append(IconTemplate(key: key, centered: centered, norm: norm))
            keys.insert(key)
        }
        self.templates = out
        self.classKeys = keys
    }

    /// 面积平均重采样：把 frame 中 (cropX, cropY, cropW, cropH) 的 BGRA 区域缩放到 size×size，返回 RGB float
    public func areaResampleRGB(frame: RawFrame, cropX: Int, cropY: Int, cropW: Int, cropH: Int) -> [Double] {
        let dstW = size
        let dstH = size
        var out = [Double](repeating: 0, count: dstW * dstH * 3)
        guard cropW > 0, cropH > 0 else { return out }
        let scaleX = Double(cropW) / Double(dstW)
        let scaleY = Double(cropH) / Double(dstH)
        let W = frame.width
        let H = frame.height
        frame.bgra.withUnsafeBufferPointer { px in
            for dy in 0..<dstH {
                let y0 = Double(dy) * scaleY
                let y1 = Double(dy + 1) * scaleY
                let iy0 = max(0, Int(floor(y0)))
                let iy1 = min(cropH, Int(ceil(y1)))
                if iy0 >= iy1 { continue }
                for dx in 0..<dstW {
                    let x0 = Double(dx) * scaleX
                    let x1 = Double(dx + 1) * scaleX
                    let ix0 = max(0, Int(floor(x0)))
                    let ix1 = min(cropW, Int(ceil(x1)))
                    if ix0 >= ix1 { continue }
                    var ar = 0.0, ag = 0.0, ab = 0.0, wsum = 0.0
                    for iy in iy0..<iy1 {
                        let cy = min(y1, Double(iy + 1)) - max(y0, Double(iy))
                        if cy <= 0 { continue }
                        let sy = cropY + iy
                        if sy < 0 || sy >= H { continue }
                        let rowBase = sy * W
                        for ix in ix0..<ix1 {
                            let cx = min(x1, Double(ix + 1)) - max(x0, Double(ix))
                            if cx <= 0 { continue }
                            let sx = cropX + ix
                            if sx < 0 || sx >= W { continue }
                            let w = cx * cy
                            let p = (rowBase + sx) * 4
                            ab += w * Double(px[p])
                            ag += w * Double(px[p + 1])
                            ar += w * Double(px[p + 2])
                            wsum += w
                        }
                    }
                    if wsum > 1e-12 {
                        let o = (dy * dstW + dx) * 3
                        out[o] = ar / wsum
                        out[o + 1] = ag / wsum
                        out[o + 2] = ab / wsum
                    }
                }
            }
        }
        return out
    }

    /// 对 frame 内一块图标区域分类，返回 (类别 key, 置信度, 每类最佳分)
    public func classify(frame: RawFrame, cropX: Int, cropY: Int, cropW: Int, cropH: Int) -> (key: String?, score: Double, bestByKey: [String: Double]) {
        guard !templates.isEmpty, cropW > 0, cropH > 0 else { return (nil, 0, [:]) }
        let q = areaResampleRGB(frame: frame, cropX: cropX, cropY: cropY, cropW: cropW, cropH: cropH)
        var mean = 0.0
        for v in q { mean += v }
        mean /= Double(q.count)
        var qa = [Double](repeating: 0, count: q.count)
        var qn2 = 0.0
        for i in 0..<q.count {
            let v = q[i] - mean
            qa[i] = v
            qn2 += v * v
        }
        let qn = qn2.squareRoot()
        var best: [String: Double] = [:]
        for t in templates {
            let c = t.centered
            var dot = 0.0
            for i in 0..<qa.count {
                dot += qa[i] * c[i]
            }
            let s = dot / (qn * t.norm + 1e-6)
            if s > (best[t.key] ?? -1.0) { best[t.key] = s }
        }
        var bestKey: String? = nil
        var bestScore = -Double.infinity
        for k in kindClassKeys {
            if let s = best[k], s > bestScore {
                bestScore = s
                bestKey = k
            }
        }
        if bestKey == nil {
            for (k, s) in best where s > bestScore {
                bestScore = s
                bestKey = k
            }
        }
        return (bestKey, bestKey == nil ? 0 : bestScore, best)
    }
}
