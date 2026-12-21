// FrameGeometry.swift
// 画面方向处理：广播扩展送来的帧可能是横屏（宽>高）或方向不对，这里统一转成竖屏“正向帧”，
// 并提供把（正向帧里的归一化坐标）映射回（设备屏幕触摸归一化坐标）的逆变换。

import Foundation

public enum FrameRotation: Int, CaseIterable {
    case auto = 0      // 宽>高则顺时针转 90°
    case none = 1      // 不旋转
    case cw90 = 2      // 顺时针 90°
    case rot180 = 3    // 旋转 180°
    case ccw90 = 4     // 逆时针 90°

    public var title: String {
        switch self {
        case .auto: return "自动"
        case .none: return "不旋转"
        case .cw90: return "顺时针 90°"
        case .rot180: return "180°"
        case .ccw90: return "逆时针 90°"
        }
    }

    /// 解析实际生效的旋转（1 无 / 2 顺时针 90° / 3 180° / 4 逆时针 90°）
    public func resolved(rawWidth: Int, rawHeight: Int) -> Int {
        switch self {
        case .auto: return rawWidth > rawHeight ? 2 : 1
        case .none: return 1
        case .cw90: return 2
        case .rot180: return 3
        case .ccw90: return 4
        }
    }
}

public struct OrientedFrame {
    public let frame: RawFrame
    public let rotation: Int   // 实际生效的旋转：1 无 / 2 顺时针90 / 3 180 / 4 逆时针90
}

public enum FrameGeometry {
    /// 按指定模式把原始帧转成正向帧
    public static func orient(_ raw: RawFrame, mode: FrameRotation) -> OrientedFrame {
        let rot = mode.resolved(rawWidth: raw.width, rawHeight: raw.height)
        if rot == 1 {
            return OrientedFrame(frame: raw, rotation: 1)
        }
        let W = raw.width
        let H = raw.height
        guard W > 0, H > 0, raw.bgra.count >= W * H * 4 else {
            return OrientedFrame(frame: raw, rotation: 1)
        }
        let dw = (rot == 3) ? W : H
        let dh = (rot == 3) ? H : W
        var out = [UInt8](repeating: 0, count: W * H * 4)
        let srcArr = raw.bgra
        srcArr.withUnsafeBufferPointer { (src: UnsafeBufferPointer<UInt8>) in
            out.withUnsafeMutableBufferPointer { (dst: UnsafeMutableBufferPointer<UInt8>) in
                for yp in 0..<dh {
                    let dstRow = yp * dw
                    for xp in 0..<dw {
                        var sx = 0
                        var sy = 0
                        switch rot {
                        case 2: // 顺时针 90°：dst(x', y') = src(x = y', y = H-1-x')
                            sx = yp
                            sy = H - 1 - xp
                        case 3: // 180°：dst(x', y') = src(W-1-x', H-1-y')
                            sx = W - 1 - xp
                            sy = H - 1 - yp
                        default: // 4 逆时针 90°：dst(x', y') = src(x = W-1-y', y = x')
                            sx = W - 1 - yp
                            sy = xp
                        }
                        let sp = (sy * W + sx) * 4
                        let dp = (dstRow + xp) * 4
                        dst[dp] = src[sp]
                        dst[dp + 1] = src[sp + 1]
                        dst[dp + 2] = src[sp + 2]
                        dst[dp + 3] = src[sp + 3]
                    }
                }
            }
        }
        let oriented = RawFrame(width: dw, height: dh, bgra: out, timestampMs: raw.timestampMs)
        return OrientedFrame(frame: oriented, rotation: rot)
    }

    /// 把“正向帧归一化坐标 (nx, ny)（0..1，左上角原点）”映射回“原始帧的归一化坐标”，即设备屏幕触摸坐标
    public static func inverseMap(rotation: Int, nx: Double, ny: Double) -> (Double, Double) {
        switch rotation {
        case 2: // 正向帧是原始帧顺时针转 90° 得来：raw = (ny, 1 - nx)
            return (ny, 1.0 - nx)
        case 3:
            return (1.0 - nx, 1.0 - ny)
        case 4: // 逆时针 90°：raw = (1 - ny, nx)
            return (1.0 - ny, nx)
        default:
            return (nx, ny)
        }
    }
}
