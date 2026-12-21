// Models.swift
// 羊了个羊助手 · 核心数据模型（与 sheep-helper Python 版 vision.py 的 dataclass 对应）

import Foundation

/// 16 种图案（与模板库 <key> 目录一一对应）
public let kindClassKeys: [String] = [
    "carrot", "fire", "grass", "cabbage", "milk", "hay", "yarn", "scissors",
    "fork", "brush", "glove", "stump", "corn", "cotton", "bell", "bucket",
]

public let kindZh: [String: String] = [
    "carrot": "胡萝卜",
    "fire": "火堆",
    "grass": "青草",
    "cabbage": "白菜",
    "milk": "牛奶瓶",
    "hay": "草埛",
    "yarn": "毛线球",
    "scissors": "剪刀",
    "fork": "叉子",
    "brush": "刷子",
    "glove": "手套",
    "stump": "树桩",
    "corn": "玉米",
    "cotton": "羊毛团",
    "bell": "铃铛",
    "bucket": "水桶",
]

public func zhLabel(_ kind: String?) -> String {
    guard let kind = kind else { return "?" }
    return kindZh[kind] ?? kind
}

/// 检测到的一张牌。x,y,w,h 为牌面（白色/灰色画框）在分析帧中的像素框。
public struct Card {
    public var x: Int
    public var y: Int
    public var w: Int
    public var h: Int
    public var bright: Bool        // true = 顶层可点击；false = 被压住（变灰）
    public var inTray: Bool        // true = 卡槽里的牌
    public var kind: String?       // 图标类别 key，识别失败为 nil
    public var score: Float        // 分类置信度
    public var ring: Float         // 牌框匹配分

    public init(x: Int, y: Int, w: Int, h: Int,
                bright: Bool = true, inTray: Bool = false,
                kind: String? = nil, score: Float = 0, ring: Float = 0) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
        self.bright = bright
        self.inTray = inTray
        self.kind = kind
        self.score = score
        self.ring = ring
    }

    public var cx: Int { x + w / 2 }
    public var cy: Int { y + h / 2 }
}

/// 矩形框（卡槽木框 / 道具按钮），坐标为分析帧像素
public struct IntBox {
    public var x1: Int
    public var y1: Int
    public var x2: Int
    public var y2: Int

    public init(x1: Int, y1: Int, x2: Int, y2: Int) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
    }

    public var width: Int { x2 - x1 }
    public var height: Int { y2 - y1 }

    public var centerX: Double { (Double(x1) + Double(x2)) / 2.0 }
    public var centerY: Double { (Double(y1) + Double(y2)) / 2.0 }
}

/// 一帧识别结果
public final class Scene {
    public let width: Int
    public let height: Int
    public var cards: [Card] = []                 // 全部检测到的牌（含被压牌、卡槽牌）
    public var trayBox: IntBox?                   // 卡槽木框
    public var propBoxes: [String: IntBox] = [:]  // "remove" / "undo" / "shuffle"
    public var faceSize: Int = 0                  // 本帧牌面边长(px)

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    public var boardCards: [Card] { cards.filter { !$0.inTray } }

    /// 可点击的牌 = 顶层亮牌（不含卡槽里的牌）
    public var clickable: [Card] { cards.filter { $0.bright && !$0.inTray } }

    /// 被压住的牌（灰牌）
    public var covered: [Card] { cards.filter { !$0.bright && !$0.inTray } }

    /// 卡槽内的牌，按从左到右排序（稳定排序，与 Python sorted(key=cx) 一致）
    public var tray: [Card] {
        let items = cards.enumerated().filter { $0.element.inTray }
        let sorted = items.sorted { a, b in
            if a.element.cx != b.element.cx { return a.element.cx < b.element.cx }
            return a.offset < b.offset
        }
        return sorted.map { $0.element }
    }
}

/// 一帧原始画面（BGRA8888，行优先，无行填充，左上角为原点）
public struct RawFrame {
    public var width: Int
    public var height: Int
    public var bgra: [UInt8]
    public var timestampMs: UInt64

    public init(width: Int, height: Int, bgra: [UInt8], timestampMs: UInt64 = 0) {
        self.width = width
        self.height = height
        self.bgra = bgra
        self.timestampMs = timestampMs
    }
}
