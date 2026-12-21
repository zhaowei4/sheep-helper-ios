// Solver.swift
// 决策引擎（solver.py 的 Swift 移植）：闭环贪心 + 前瞻
//   * 卡槽 7 格；同图案凑满 3 张立即消除；卡槽占满 7 格且未消除 → 失败
//   * 每次只看当前帧：卡槽内容、顶层可点牌、每张牌压住的灰牌数（翻牌收益）

import Foundation

public let trayCap = 7

public struct Candidate {
    public let kind: String
    public let k: Int          // 当前可点的该图案牌数
    public let cnt: Int        // 卡槽里已有该图案张数
    public let score: Double
    public let reason: String
    public let unlock: Int     // 点掉后预计翻开的被压牌数（估计）
}

public struct Decision {
    public let action: String      // "click" | "prop" | "stuck"
    public let card: Card?         // action == "click" 时要点的牌
    public let prop: String?       // "remove" / "shuffle" / "undo"
    public let kind: String?
    public let reason: String
    public let candidates: [Candidate]
}

/// 点一张 t 牌后，在“未消除”的情况下卡槽会不会爆
func safeAfterClick(_ cntT: Int, _ traySize: Int) -> Bool {
    if cntT == 2 { return true }
    return traySize + 1 <= trayCap - 1
}

/// 点该图案的牌能形成怎样的连击，返回 (价值分, 说明) 或 nil（连点一张都不安全）
public func trayComboPlan(cntT: Int, k: Int, traySize: Int) -> (Double, String)? {
    if cntT == 2 && k >= 1 {
        return (1200.0, "凑成三张直接消除")
    }
    if cntT == 1 && k >= 2 {
        // 连点两张：第一张后卡槽不能爆，第二张落下即消除（可以占满第 7 格）
        if traySize + 1 <= trayCap - 1 && traySize + 2 <= trayCap {
            return (700.0, "连点两张凑成三张消除")
        }
    } else if cntT == 1 && k == 1 && safeAfterClick(1, traySize) {
        return (460.0, "先凑成一对，等第三张")
    } else if cntT == 0 {
        if k >= 3 && traySize + 2 <= trayCap - 1 {
            return (300.0, "三张都在顶层，连点三张消除")
        }
        if k == 2 && traySize + 2 <= trayCap - 1 {
            return (150.0, "两张都在顶层，先凑一对")
        }
        if k == 1 && safeAfterClick(0, traySize) {
            return (40.0, "先拿一张占位")
        }
    }
    // 走不成连击：只要“再点一张”不会立刻爆槽，就当作保底走法（优先还清卡槽里已有的图案）
    if safeAfterClick(cntT, traySize) {
        return (10.0 + 12.0 * Double(cntT) + 3.0 * Double(k), "保底：不会爆槽的一步")
    }
    return nil
}

/// 返回按得分降序的 Candidate 列表（稳定排序：同分时保持传入顺序）
public func evaluate(trayKinds: [String?], clickable: [Card], unlockOf: ((Card) -> Int)? = nil) -> [Candidate] {
    var cntAll: [String: Int] = [:]
    for k in trayKinds {
        if let k = k { cntAll[k, default: 0] += 1 }
    }
    let traySize = trayKinds.count
    var order: [String] = []
    var byType: [String: [Card]] = [:]
    for c in clickable {
        guard let k = c.kind else { continue }
        if byType[k] == nil {
            order.append(k)
            byType[k] = []
        }
        byType[k]!.append(c)
    }
    var out: [Candidate] = []
    for t in order {
        guard let cards = byType[t] else { continue }
        let k = cards.count
        let cntT = cntAll[t] ?? 0
        guard let plan = trayComboPlan(cntT: cntT, k: k, traySize: traySize) else { continue }
        for c in cards {
            let u = unlockOf?(c) ?? 0
            let score = plan.0 + 14.0 * Double(u)
            out.append(Candidate(kind: t, k: k, cnt: cntT, score: score, reason: plan.1, unlock: u))
        }
    }
    let sorted = out.enumerated().sorted { a, b in
        if a.element.score != b.element.score { return a.element.score > b.element.score }
        if a.element.unlock != b.element.unlock { return a.element.unlock > b.element.unlock }
        return a.offset < b.offset
    }.map { $0.element }
    return sorted
}

/// 估计每张可点牌被点掉后能翻开多少张被压住的牌（仅作排序参考）
public func unlockEstimator(scene: Scene) -> (Card) -> Int {
    let covered = scene.covered
    let f = Double(scene.faceSize == 0 ? 1 : scene.faceSize)
    return { card in
        var n = 0
        for d in covered {
            let dx = abs(Double(d.cx - card.cx))
            let dy = abs(Double(d.cy - card.cy))
            if dx < f * 0.9 && dy < f * 0.9 {
                // 覆盖关系：被压牌中心应偏向可点牌的下方/右方或与它半格重叠
                if dx > f * 0.2 || dy > f * 0.2 {
                    n += 1
                }
            }
        }
        return min(n, 6)
    }
}

/// 同图案多张可点时：优先点“压住灰牌更多”的那张；再优先靠上的（cy 更小）
func pickBestCard(_ cards: [Card], unlockOf u: (Card) -> Int) -> Card? {
    guard var best = cards.first else { return nil }
    var bestU = u(best)
    var bestCy = best.cy
    for c in cards.dropFirst() {
        let cu = u(c)
        if cu > bestU || (cu == bestU && c.cy < bestCy) {
            best = c
            bestU = cu
            bestCy = c.cy
        }
    }
    return best
}

/// 根据一帧识别结果给出下一步动作
public func choose(scene: Scene, minConf: Double = 0.30) -> Decision {
    let trayKinds: [String?] = scene.tray.map { $0.kind }
    let traySize = trayKinds.count
    let clickable = scene.clickable.filter { $0.kind != nil && Double($0.score) >= minConf }
    let u = unlockEstimator(scene: scene)
    let cands = evaluate(trayKinds: trayKinds, clickable: clickable, unlockOf: u)
    for cand in cands {
        let cards = clickable.filter { $0.kind == cand.kind }
        guard let bestCard = pickBestCard(cards, unlockOf: u) else { continue }
        let reason = "\(cand.reason)（可点\(cand.k)张/槽内\(cand.cnt)张，翻开+\(cand.unlock)）"
        return Decision(action: "click", card: bestCard, prop: nil, kind: cand.kind, reason: reason, candidates: cands)
    }
    // 没有安全的点击：按危险程度选择道具
    if traySize >= trayCap - 1 {
        for p in ["remove", "shuffle", "undo"] where scene.propBoxes[p] != nil {
            return Decision(action: "prop", card: nil, prop: p, kind: nil,
                            reason: "卡槽快满了且没有安全点击 → 先用「移出」腾出 3 格", candidates: [])
        }
    } else {
        for p in ["shuffle", "undo", "remove"] where scene.propBoxes[p] != nil {
            return Decision(action: "prop", card: nil, prop: p, kind: nil,
                            reason: "没有可凑对的牌 → 先用「洗牌」重新打散", candidates: [])
        }
    }
    return Decision(action: "stuck", card: nil, prop: nil, kind: nil, reason: "无安全点击且未找到道具按钮", candidates: [])
}

/// 基于当前可见信息，推演接下来建议连点的牌（用于在图上标 1、2、3…）
public func planSequence(scene: Scene, maxSteps: Int = 9, minConf: Double = 0.30) -> [(card: Card, kind: String)] {
    var tray: [String?] = scene.tray.map { $0.kind }
    var pool: [Card] = scene.clickable.filter { $0.kind != nil && Double($0.score) >= minConf }
    let u = unlockEstimator(scene: scene)
    var steps: [(card: Card, kind: String)] = []
    while !pool.isEmpty && steps.count < maxSteps {
        let cands = evaluate(trayKinds: tray, clickable: pool, unlockOf: u)
        if cands.isEmpty { break }
        let top = cands[0]
        let cards = pool.filter { $0.kind == top.kind }
        guard let best = pickBestCard(cards, unlockOf: u) else { break }
        if let idx = pool.firstIndex(where: {
            $0.x == best.x && $0.y == best.y && $0.w == best.w && $0.h == best.h && $0.inTray == best.inTray
        }) {
            pool.remove(at: idx)
        }
        tray.append(best.kind)
        let cnt = tray.filter { $0 == best.kind }.count
        if cnt == 3 {
            tray.removeAll { $0 == best.kind }
        }
        steps.append((best, top.kind))
    }
    return steps
}
