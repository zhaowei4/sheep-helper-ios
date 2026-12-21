// Components.swift
// 二值形态学闭运算 + 8 邻域连通域（vision.py 中 cv2.morphologyEx(MORPH_CLOSE) / connectedComponentsWithStats 的等价实现）

import Foundation

public struct ComponentStat {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int
    public var area: Int
}

/// 二值膨胀（方形核 k×k，越界视为 0）
public func dilateBinary(_ mask: [UInt8], width W: Int, height H: Int, kernel k: Int) -> [UInt8] {
    guard W > 0, H > 0, k > 1 else { return mask }
    let r = k / 2
    // 横向最大值
    var tmp = [UInt8](repeating: 0, count: W * H)
    for y in 0..<H {
        let row = y * W
        for x in 0..<W {
            var v: UInt8 = 0
            let x0 = max(0, x - r), x1 = min(W - 1, x + r)
            var xx = x0
            while xx <= x1 {
                if mask[row + xx] != 0 { v = 1; break }
                xx += 1
            }
            tmp[row + x] = v
        }
    }
    // 纵向最大值
    var out = [UInt8](repeating: 0, count: W * H)
    for y in 0..<H {
        let y0 = max(0, y - r), y1 = min(H - 1, y + r)
        for x in 0..<W {
            var v: UInt8 = 0
            var yy = y0
            while yy <= y1 {
                if tmp[yy * W + x] != 0 { v = 1; break }
                yy += 1
            }
            out[y * W + x] = v
        }
    }
    return out
}

/// 二值腐蚀（方形核 k×k，越界视为 1 —— 与 OpenCV 默认边界一致，避免边缘被腐蚀掉）
public func erodeBinary(_ mask: [UInt8], width W: Int, height H: Int, kernel k: Int) -> [UInt8] {
    guard W > 0, H > 0, k > 1 else { return mask }
    let r = k / 2
    var tmp = [UInt8](repeating: 0, count: W * H)
    for y in 0..<H {
        let row = y * W
        for x in 0..<W {
            var v: UInt8 = 1
            let x0 = max(0, x - r), x1 = min(W - 1, x + r)
            var xx = x0
            while xx <= x1 {
                if mask[row + xx] == 0 { v = 0; break }
                xx += 1
            }
            tmp[row + x] = v
        }
    }
    var out = [UInt8](repeating: 0, count: W * H)
    for y in 0..<H {
        let y0 = max(0, y - r), y1 = min(H - 1, y + r)
        for x in 0..<W {
            var v: UInt8 = 1
            var yy = y0
            while yy <= y1 {
                if tmp[yy * W + x] == 0 { v = 0; break }
                yy += 1
            }
            out[y * W + x] = v
        }
    }
    return out
}

/// 形态学闭运算 = 先膨胀后腐蚀
public func morphClose(_ mask: [UInt8], width W: Int, height H: Int, kernel k: Int) -> [UInt8] {
    let d = dilateBinary(mask, width: W, height: H, kernel: k)
    return erodeBinary(d, width: W, height: H, kernel: k)
}

/// 8 邻域连通域，返回各连通域的外接框与面积（按扫描顺序）
public func connectedComponents8(mask: [UInt8], width W: Int, height H: Int) -> [ComponentStat] {
    let n = W * H
    var visited = [Bool](repeating: false, count: n)
    var stack: [Int] = []
    stack.reserveCapacity(1024)
    var out: [ComponentStat] = []
    for start in 0..<n {
        if visited[start] || mask[start] == 0 { continue }
        visited[start] = true
        stack.removeAll(keepingCapacity: true)
        stack.append(start)
        var minX = W, maxX = 0, minY = H, maxY = 0
        var area = 0
        while let idx = stack.popLast() {
            let x = idx % W
            let y = idx / W
            area += 1
            if x < minX { minX = x }
            if x > maxX { maxX = x }
            if y < minY { minY = y }
            if y > maxY { maxY = y }
            let y0 = max(0, y - 1), y1 = min(H - 1, y + 1)
            let x0 = max(0, x - 1), x1 = min(W - 1, x + 1)
            for yy in y0...y1 {
                let row = yy * W
                for xx in x0...x1 {
                    let ni = row + xx
                    if !visited[ni] && mask[ni] != 0 {
                        visited[ni] = true
                        stack.append(ni)
                    }
                }
            }
        }
        out.append(ComponentStat(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1, area: area))
    }
    return out
}
