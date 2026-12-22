// Vision.swift
// 牌局识别主入口（vision.py `analyze` 的 Swift 移植）：
//   多尺度环形滤波找牌面 → 区分亮牌/灰牌 → 卡槽木框 & 卡槽牌 → 道具按钮 → 图标分类

import Foundation

/// 识别一帧画面，返回 Scene
public func analyze(frame: RawFrame, bank: IconBank, detectDim: Bool = true) -> Scene {
    let W = frame.width
    let H = frame.height
    let est = estimateFaceScale(frame: frame)
    let scene = Scene(width: W, height: H)
    scene.faceSize = est.f
    if est.f == 0 || est.bright.isEmpty { return scene }
    let f = est.f

    let trayBox = findTrayBox(frame)
    scene.trayBox = trayBox
    scene.propBoxes = findPropButtons(frame, trayBox: trayBox)

    var raw: [Card] = []
    for p in est.bright {
        raw.append(Card(x: p.x, y: p.y, w: f, h: f, bright: true, kind: nil, score: 0, ring: Float(p.score)))
    }
    if detectDim {
        for p in est.dim {
            let cx = Double(p.x) + Double(f) / 2.0
            let cy = Double(p.y) + Double(f) / 2.0
            var dup = false
            for c in raw {
                if abs(Double(c.cx) - cx) < Double(f) * 0.45 && abs(Double(c.cy) - cy) < Double(f) * 0.45 {
                    dup = true
                    break
                }
            }
            if !dup {
                raw.append(Card(x: p.x, y: p.y, w: f, h: f, bright: false, kind: nil, score: 0, ring: Float(p.score)))
            }
        }
    }

    if let tb = trayBox {
        let trayCards = findTrayCards(frame, trayBox: tb, f: f)
        for tc in trayCards {
            let dups = raw.filter {
                abs(Double($0.cx - tc.cx)) < Double(f) * 0.45 && abs(Double($0.cy - tc.cy)) < Double(f) * 0.45
            }
            for d in dups {
                if let idx = raw.firstIndex(where: {
                    $0.x == d.x && $0.y == d.y && $0.w == d.w && $0.h == d.h && $0.bright == d.bright && $0.inTray == d.inTray
                }) {
                    raw.remove(at: idx)
                }
            }
            raw.append(tc)
        }
    }

    let trayBoxFinal = trayBox
    func inTray(_ cx: Double, _ cy: Double) -> Bool {
        guard let tb = trayBoxFinal else { return false }
        return Double(tb.x1 - 4) <= cx && cx <= Double(tb.x2 + 4) && Double(tb.y1 - 4) <= cy && cy <= Double(tb.y2 + 4)
    }
    for i in raw.indices where !raw[i].inTray {
        raw[i].inTray = inTray(Double(raw[i].cx), Double(raw[i].cy))
    }

    for i in raw.indices {
        let c = raw[i]
        // crop_icon: 去掉画框
        let m = max(2, Int((Double(c.w) * 0.11).rounded(.toNearestOrEven)))
        let x0 = max(0, c.x + m)
        let y0 = max(0, c.y + m)
        let x1 = min(W, c.x + c.w - m)
        let y1 = min(H, c.y + c.h - m)
        if x1 <= x0 || y1 <= y0 { continue }
        let res = bank.classify(frame: frame, cropX: x0, cropY: y0, cropW: x1 - x0, cropH: y1 - y0)
        raw[i].kind = res.key
        raw[i].score = Float(res.score)
    }
    scene.cards = raw
    return scene
}

/// 定位卡槽木框：棕色木条颜色连通域。返回 (x1,y1,x2,y2) 或 nil
public func findTrayBox(_ frame: RawFrame) -> IntBox? {
    let W = frame.width
    let H = frame.height
    let wood = woodMask(frame)
    let closed = morphClose(wood, width: W, height: H, kernel: 9)
    let stats = connectedComponents8(mask: closed, width: W, height: H)
    var best: IntBox? = nil
    var bestArea = -1
    for s in stats {
        let w = Double(s.width)
        let h = Double(s.height)
        if w > Double(W) * 0.5 && h > 0.04 * Double(H) && h < 0.35 * Double(H) && w / max(h, 1.0) > 2.2 {
            // 排除“木色装饰/栅栏”误检：真卡槽是实心木条（填充率≈0.33~0.51），稀疏木色连通域不算
            if Double(s.area) <= 0.28 * w * h { continue }
            if s.area > bestArea {
                bestArea = s.area
                best = IntBox(x1: s.x, y1: s.y, x2: s.x + s.width, y2: s.y + s.height)
            }
        }
    }
    return best
}

/// 定位卡槽下方三个蓝色道具按钮（左→右：移出 / 撤销 / 洗牌）
public func findPropButtons(_ frame: RawFrame, trayBox: IntBox?) -> [String: IntBox] {
    guard let t = trayBox else { return [:] }
    let W = frame.width
    let H = frame.height
    let ry0 = min(H, t.y2)
    let ry1 = min(H, Int(Double(t.y2) + Double(t.y2 - t.y1) * 1.1))
    let blue = blueMask(frame, rowStart: ry0, rowEnd: ry1)
    let closed = morphClose(blue, width: W, height: H, kernel: 5)
    let stats = connectedComponents8(mask: closed, width: W, height: H)
    var boxes: [IntBox] = []
    for s in stats {
        if Double(s.width) > Double(W) * 0.08 && Double(s.height) > Double(W) * 0.05 {
            boxes.append(IntBox(x1: s.x, y1: s.y, x2: s.x + s.width, y2: s.y + s.height))
        }
    }
    let sorted = boxes.enumerated().sorted { a, b in
        if a.element.x1 != b.element.x1 { return a.element.x1 < b.element.x1 }
        return a.offset < b.offset
    }.map { $0.element }
    let names = ["remove", "undo", "shuffle"]
    var out: [String: IntBox] = [:]
    for (i, bx) in sorted.prefix(3).enumerated() {
        out[names[i]] = bx
    }
    return out
}

/// 卡槽里的牌没有深色描边、图标更大，单独用“白色牌底连通域”定位
public func findTrayCards(_ frame: RawFrame, trayBox t: IntBox, f: Int) -> [Card] {
    let W = frame.width
    let H = frame.height
    let fD = Double(f)
    let mx = Int(Double(t.x2 - t.x1) * 0.03)
    let my = Int(Double(t.y2 - t.y1) * 0.16)
    let rx1 = max(0, t.x1 + mx)
    let ry1 = max(0, t.y1 + my)
    let rx2 = min(W, t.x2 - mx)
    let ry2 = min(H, t.y2 - my)
    if Double(rx2 - rx1) < fD || Double(ry2 - ry1) < fD * 0.6 { return [] }
    let rw = rx2 - rx1
    let rh = ry2 - ry1
    guard rw > 0, rh > 0 else { return [] }
    var wm = [UInt8](repeating: 0, count: rw * rh)
    frame.bgra.withUnsafeBufferPointer { px in
        for y in 0..<rh {
            let srcRow = (ry1 + y) * W + rx1
            let dstRow = y * rw
            for x in 0..<rw {
                let p = (srcRow + x) * 4
                let b = Int(px[p]), g = Int(px[p + 1]), r = Int(px[p + 2])
                if isWhitePixel(r, g, b) { wm[dstRow + x] = 1 }
            }
        }
    }
    let closed = morphClose(wm, width: rw, height: rh, kernel: 3)
    let stats = connectedComponents8(mask: closed, width: rw, height: rh)
    var found: [(idx: Int, card: Card)] = []
    for (idx, s) in stats.enumerated() {
        let sw = Double(s.width)
        let sh = Double(s.height)
        if sw >= fD * 0.6 && sh >= fD * 0.6 && sw <= fD * 1.5 && sh <= fD * 1.6 && Double(s.area) > 0.3 * sw * sh {
            let cx = Double(rx1) + Double(s.x) + sw / 2.0
            let cy = Double(ry1) + Double(s.y) + sh / 2.0
            let bx = Int((cx - fD / 2.0).rounded(.toNearestOrEven))
            let by = Int((cy - fD / 2.0).rounded(.toNearestOrEven))
            found.append((idx, Card(x: bx, y: by, w: f, h: f, bright: true, inTray: true, kind: nil, score: 0, ring: 1.0)))
        }
    }
    let sorted = found.sorted { a, b in
        if a.card.cx != b.card.cx { return a.card.cx < b.card.cx }
        return a.idx < b.idx
    }
    var out: [Card] = []
    for item in sorted {
        if let last = out.last,
           abs(Double(item.card.cx - last.cx)) < fD * 0.45,
           abs(Double(item.card.cy - last.cy)) < fD * 0.45 {
            continue
        }
        out.append(item.card)
    }
    return out
}
