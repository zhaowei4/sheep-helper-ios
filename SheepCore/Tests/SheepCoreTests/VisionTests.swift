// VisionTests.swift
// 识别回归测试（对应 Python 版 tests/test_pipeline.py 的 TestVision）

import XCTest
@testable import SheepCore

final class VisionTests: XCTestCase {
    func testBankHas16Classes() {
        let bank = Fixtures.bank
        XCTAssertEqual(bank.classKeys, Set(kindClassKeys))
        XCTAssertEqual(bank.classKeys.count, 16)
        XCTAssertEqual(bank.templates.count, 87)
        XCTAssertFalse(bank.templates.isEmpty)
    }

    func testShot1FullUI() {
        let sc = Fixtures.shot1
        XCTAssertGreaterThanOrEqual(sc.faceSize, 44, "face_size=\(sc.faceSize)")
        XCTAssertLessThanOrEqual(sc.faceSize, 52, "face_size=\(sc.faceSize)")
        XCTAssertEqual(sc.clickable.count, 12, "clickable kinds=\(kindCounts(sc.clickable))")
        XCTAssertEqual(sc.tray.map { $0.kind ?? "nil" }, ["yarn", "cotton", "corn", "milk"])
        let expected: [String: Int] = ["fire": 3, "yarn": 2, "brush": 1, "milk": 1, "carrot": 1,
                                       "fork": 1, "corn": 1, "hay": 1, "bucket": 1]
        XCTAssertEqual(kindCounts(sc.clickable), expected)
        XCTAssertEqual(sc.propBoxes.count, 3)
        XCTAssertNotNil(sc.trayBox)
    }

    func testShot5TrayZoom() {
        let sc = Fixtures.shot5
        XCTAssertEqual(sc.tray.map { $0.kind ?? "nil" }, ["bell", "bell", "cabbage", "brush", "brush", "fork"])
        let expected: [String: Int] = ["glove": 1, "scissors": 1, "grass": 1]
        XCTAssertEqual(kindCounts(sc.clickable), expected)
    }

    func testShot4DensePile() {
        let sc = Fixtures.shot4
        print("SHOT4_DEBUG face=\(sc.faceSize) clickable=\(sc.clickable.count) covered=\(sc.covered.count) tray=\(sc.tray.count) trayBox=\(String(describing: sc.trayBox)) kinds=\(kindCounts(sc.clickable))")
        for c in sc.clickable.sorted(by: { $0.cy < $1.cy || ($0.cy == $1.cy && $0.cx < $1.cx) }) {
            print("SHOT4_CARD \(c.x),\(c.y) \(c.kind ?? "nil") score=\(c.score) ring=\(c.ring)")
        }
        for c in sc.covered.sorted(by: { $0.cy < $1.cy || ($0.cy == $1.cy && $0.cx < $1.cx) }) {
            print("SHOT4_DIM \(c.x),\(c.y) \(c.kind ?? "nil") ring=\(c.ring)")
        }
        let fr = TestSupport.loadFrame("shot4.png")
        if sc.faceSize > 0 {
            let wm = whiteMask(fr)
            let rs = ringScore(mask: wm, width: fr.width, height: fr.height, f: sc.faceSize)
            if rs.w > 0 {
                func at(_ x: Int, _ y: Int) -> String {
                    guard x >= 0, y >= 0, x < rs.w, y < rs.h else { return "oob" }
                    return String(format: "%.4f", rs.scores[y * rs.w + x])
                }
                print("SHOT4_RING (98,353)=\(at(98,353)) (212,353)=\(at(212,353)) (155,126)=\(at(155,126)) (148,438)=\(at(148,438))")
                let p45 = findPeaks(scores: rs.scores, w: rs.w, h: rs.h, thresh: 0.45, nms: Int(Double(sc.faceSize) * 0.55))
                print("SHOT4_PEAKS45 n=\(p45.count)")
                for p in p45 where p.y > 330 { print("SHOT4_P45 \(p.x),\(p.y) \(p.score)") }
            }
        }
        XCTAssertEqual(sc.clickable.count, 24, "clickable kinds=\(kindCounts(sc.clickable))")
        let plan = planSequence(scene: sc)
        let kinds = plan.prefix(9).map { $0.kind }
        XCTAssertEqual(kinds, ["cabbage", "cabbage", "cabbage", "glove", "glove", "glove", "bucket", "bucket", "bucket"])
    }
}
