// SolverTests.swift
// 决策规则测试（对应 Python 版 tests/test_pipeline.py 的 TestSolverRules）

import XCTest
@testable import SheepCore

final class SolverTests: XCTestCase {
    func testComboScores() {
        XCTAssertEqual(trayComboPlan(cntT: 2, k: 1, traySize: 6)?.0, 1200.0)   // 卡槽 2 张 + 1 张可点 = 立即消除（可占满第 7 格）
        XCTAssertEqual(trayComboPlan(cntT: 1, k: 2, traySize: 5)?.0, 700.0)    // 连点两张消除
        XCTAssertNil(trayComboPlan(cntT: 1, k: 2, traySize: 6))                 // 第一张落下就到 7 张 → 不安全
        XCTAssertEqual(trayComboPlan(cntT: 0, k: 3, traySize: 4)?.0, 300.0)    // 三张都在顶层
        XCTAssertNil(trayComboPlan(cntT: 0, k: 1, traySize: 6))                 // 卡槽 6 张时不能乱开新图案
        let a = trayComboPlan(cntT: 1, k: 1, traySize: 4)?.0 ?? 0
        let b = trayComboPlan(cntT: 0, k: 3, traySize: 0)?.0 ?? 0
        XCTAssertGreaterThan(a, b)                                              // 先还清卡槽
        let fallback = trayComboPlan(cntT: 0, k: 6, traySize: 5)?.0 ?? 0
        XCTAssertEqual(fallback, 10.0 + 3.0 * 6.0, accuracy: 0.0001)            // 保底走法
    }

    func testChoosePrefersCompletingTriple() {
        let dec = choose(scene: Fixtures.shot1)
        XCTAssertEqual(dec.action, "click")
        XCTAssertEqual(dec.kind, "yarn")
        XCTAssertNotNil(dec.card)
        // shot1：卡槽 yarn×1 + 顶层 yarn×2 → 连续点两张凑成三张消除
        XCTAssertEqual(dec.reason.hasPrefix("连点两张凑成三张消除"), true, dec.reason)
    }

    func testPropFallbackWhenNoSafeClick() {
        // 手工构造：卡槽 6 张互不相同，顶层可点只有新图案（点一张就爆槽 → 只能用道具）
        let scene = Scene(width: 100, height: 200)
        scene.faceSize = 20
        let trayKinds = ["carrot", "fire", "grass", "cabbage", "milk", "hay"]
        for (i, k) in trayKinds.enumerated() {
            scene.cards.append(Card(x: i * 20, y: 150, w: 20, h: 20, bright: true, inTray: true, kind: k, score: 0.9, ring: 1.0))
        }
        scene.cards.append(Card(x: 10, y: 10, w: 20, h: 20, bright: true, inTray: false, kind: "bucket", score: 0.9, ring: 0.8))
        scene.trayBox = IntBox(x1: 0, y1: 150, x2: 130, y2: 170)
        scene.propBoxes = ["remove": IntBox(x1: 5, y1: 180, x2: 30, y2: 195),
                           "shuffle": IntBox(x1: 40, y1: 180, x2: 65, y2: 195),
                           "undo": IntBox(x1: 75, y1: 180, x2: 100, y2: 195)]
        let dec = choose(scene: scene)
        XCTAssertEqual(dec.action, "prop")
        XCTAssertEqual(dec.prop, "remove")
    }

    func testPlanRespectsTripleElimination() {
        // shot1：卡槽有毛线球×1、顶层有毛线球×2 → 规划前两步应都是 yarn
        let plan = planSequence(scene: Fixtures.shot1)
        XCTAssertGreaterThanOrEqual(plan.count, 2)
        XCTAssertEqual(plan[0].kind, "yarn")
        XCTAssertEqual(plan[1].kind, "yarn")
    }
}

final class GeometryTests: XCTestCase {
    func testRotationsAndInverseMapping() {
        // 2×3 的原始帧（宽 2，高 3），每个像素用 (r=像素序号) 区分
        let W = 2, H = 3
        var px = [UInt8](repeating: 0, count: W * H * 4)
        for i in 0..<(W * H) {
            px[i * 4 + 2] = UInt8(i + 1)   // R 通道存编号
            px[i * 4 + 3] = 255
        }
        let raw = RawFrame(width: W, height: H, bgra: px, timestampMs: 1)

        let cw = FrameGeometry.orient(raw, mode: .cw90)
        XCTAssertEqual(cw.rotation, 2)
        XCTAssertEqual(cw.frame.width, 3)
        XCTAssertEqual(cw.frame.height, 2)
        // 原始左上角 (0,0) 编号 1 → 顺时针 90° 后应在右上角 (2,0)
        let tr = (0 * cw.frame.width + 2) * 4 + 2
        XCTAssertEqual(cw.frame.bgra[tr], 1)

        let ccw = FrameGeometry.orient(raw, mode: .ccw90)
        XCTAssertEqual(ccw.rotation, 4)
        XCTAssertEqual(ccw.frame.width, 3)
        XCTAssertEqual(ccw.frame.height, 2)
        // 原始左上角 → 逆时针 90° 后在左下角 (0,1)
        let bl = (1 * ccw.frame.width + 0) * 4 + 2
        XCTAssertEqual(ccw.frame.bgra[bl], 1)

        let r180 = FrameGeometry.orient(raw, mode: .rot180)
        XCTAssertEqual(r180.frame.width, 2)
        XCTAssertEqual(r180.frame.height, 3)
        let br = (2 * r180.frame.width + 1) * 4 + 2
        XCTAssertEqual(r180.frame.bgra[br], 1)

        // 自动模式：宽>高 → cw90
        let auto = FrameGeometry.orient(RawFrame(width: 4, height: 2, bgra: [UInt8](repeating: 0, count: 32)), mode: .auto)
        XCTAssertEqual(auto.rotation, 2)

        // 逆映射
        let p = FrameGeometry.inverseMap(rotation: 2, nx: 1.0, ny: 0.0)
        XCTAssertEqual(p.0, 0.0, accuracy: 1e-9)
        XCTAssertEqual(p.1, 0.0, accuracy: 1e-9)
        let q = FrameGeometry.inverseMap(rotation: 4, nx: 0.0, ny: 1.0)
        XCTAssertEqual(q.0, 0.0, accuracy: 1e-9)
        XCTAssertEqual(q.1, 0.0, accuracy: 1e-9)
    }
}
