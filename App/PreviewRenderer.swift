// PreviewRenderer.swift
// 把识别结果画成标注图（App 内实时预览 + 相册截图识别共用）

import UIKit
import SheepCore

enum PreviewRenderer {
    static func cgImage(from frame: RawFrame) -> CGImage? {
        let w = frame.width
        let h = frame.height
        guard w > 0, h > 0, frame.bgra.count >= w * h * 4 else { return nil }
        let data = Data(frame.bgra)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo, provider: provider,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func render(frame: RawFrame, scene: Scene, decision: Decision?, plan: [(card: Card, kind: String)],
                       showAllClickable: Bool = true, maxWidth: CGFloat = 420) -> UIImage? {
        guard let cg = cgImage(from: frame) else { return nil }
        let scale = min(1.0, maxWidth / CGFloat(max(frame.width, 1)))
        let dstW = max(1, Int(CGFloat(frame.width) * scale))
        let dstH = max(1, Int(CGFloat(frame.height) * scale))
        let f = CGFloat(scene.faceSize > 0 ? scene.faceSize : max(24, Int(0.07 * Double(frame.width))))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: dstW, height: dstH), format: format)
        return renderer.image { ctx in
            UIImage(cgImage: cg).draw(in: CGRect(x: 0, y: 0, width: dstW, height: dstH))

            // 其它可点牌：细蓝框
            if showAllClickable {
                let planKeys = Set(plan.map { "\($0.card.x),\($0.card.y)" })
                let m = f * 0.06
                let blue = UIColor(red: 30.0 / 255.0, green: 120.0 / 255.0, blue: 1.0, alpha: 0.9)
                for card in scene.clickable {
                    if planKeys.contains("\(card.x),\(card.y)") { continue }
                    let rect = CGRect(x: (CGFloat(card.x) - m) * scale, y: (CGFloat(card.y) - m) * scale,
                                      width: (CGFloat(card.w) + 2 * m) * scale, height: (CGFloat(card.h) + 2 * m) * scale)
                    let path = UIBezierPath(roundedRect: rect, cornerRadius: f * 0.18 * scale)
                    blue.setStroke()
                    path.lineWidth = max(1.2, f * scale * 0.045)
                    path.stroke()
                }
            }

            // 计划连点：第 1 张红圈、其余绿圈 + 序号圆标
            for (i, step) in plan.enumerated() {
                let card = step.card
                let cx = (CGFloat(card.x) + CGFloat(card.w) / 2.0) * scale
                let cy = (CGFloat(card.y) + CGFloat(card.h) / 2.0) * scale
                let r = f * 0.72 * scale
                let color = i == 0
                    ? UIColor(red: 1.0, green: 60.0 / 255.0, blue: 40.0 / 255.0, alpha: 1.0)
                    : UIColor(red: 0.0, green: 190.0 / 255.0, blue: 70.0 / 255.0, alpha: 1.0)
                let circle = UIBezierPath(ovalIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                color.setStroke()
                circle.lineWidth = i == 0 ? max(2.5, f * scale * 0.11) : max(2.0, f * scale * 0.07)
                circle.stroke()

                let nr = max(9.0, f * 0.28 * scale)
                let bx = (CGFloat(card.x) + CGFloat(card.w)) * scale - nr * 0.4
                let by = CGFloat(card.y) * scale + nr * 0.6
                let badge = UIBezierPath(ovalIn: CGRect(x: bx - nr, y: by - nr, width: nr * 2, height: nr * 2))
                color.setFill()
                badge.fill()
                UIColor.white.setStroke()
                badge.lineWidth = 1.2
                badge.stroke()
                let txt = "\(i + 1)" as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.boldSystemFont(ofSize: nr * 1.15),
                    .foregroundColor: UIColor.white,
                ]
                let sz = txt.size(withAttributes: attrs)
                txt.draw(at: CGPoint(x: bx - sz.width / 2, y: by - sz.height / 2), withAttributes: attrs)
            }

            // 顶部横幅：决策 + 统计
            var lines: [String] = []
            if let d = decision {
                if d.action == "click" && d.card != nil {
                    let brief = d.reason.components(separatedBy: "（").first ?? d.reason
                    lines.append("下一步：点第 1 张「\(zhLabel(d.kind))」（\(brief)）")
                } else if d.action == "prop" {
                    lines.append("下一步：点击道具「\(propZh(d.prop ?? ""))」")
                } else {
                    lines.append("当前没有安全点击，已停止")
                }
            }
            let coveredN = scene.cards.filter { !$0.bright && !$0.inTray }.count
            lines.append("顶层可点 \(scene.clickable.count) 张 · 卡槽 \(scene.tray.count)/7 · 被压 \(coveredN) 张 · 牌面 \(scene.faceSize)px")

            let para = NSMutableParagraphStyle()
            para.lineBreakMode = .byTruncatingTail
            func attrs(_ fs: CGFloat) -> [NSAttributedString.Key: Any] {
                return [
                    .font: UIFont.boldSystemFont(ofSize: fs),
                    .foregroundColor: UIColor.white,
                    .paragraphStyle: para,
                ]
            }
            var fontSize = max(11.0, CGFloat(dstW) * 0.036)
            while fontSize > 8.0 {
                let maxW = lines.map { ($0 as NSString).size(withAttributes: attrs(fontSize)).width }.max() ?? 0
                if maxW <= CGFloat(dstW) - fontSize * 1.2 { break }
                fontSize -= 1.0
            }
            let lineH = fontSize * 1.45
            let bannerH = lineH * CGFloat(lines.count) + fontSize * 0.7
            let c = ctx.cgContext
            c.setFillColor(UIColor(white: 0.0, alpha: 0.65).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: CGFloat(dstW), height: bannerH))
            var y = fontSize * 0.35
            for ln in lines {
                (ln as NSString).draw(in: CGRect(x: fontSize * 0.6, y: y, width: CGFloat(dstW) - fontSize * 1.2, height: lineH + 2),
                                      withAttributes: attrs(fontSize))
                y += lineH
            }
        }
    }
}
