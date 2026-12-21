// LivePipeline.swift
// 闭环主循环：录屏帧 → 方向归一 → 识别(analyze) → 决策(choose/planSequence) → 圈牌标注/自动点击 → 等新帧

import Foundation
import UIKit
import SheepCore

final class LivePipeline {
    static let shared = LivePipeline()
    private let server = FrameServer()
    private let bank: IconBank?
    private let workQueue = DispatchQueue(label: "com.zhaowei4.sheephelper.pipeline", qos: .userInitiated)
    private let tickQueue = DispatchQueue(label: "com.zhaowei4.sheephelper.tick", qos: .utility)
    private var timer: DispatchSourceTimer?
    private let busyLock = NSLock()
    private var busy = false
    private var started = false

    // 仅在其自身的串行队列 workQueue 上访问
    private var lastTapAtMs: UInt64 = 0
    private var propState: [String: (lastTapMs: UInt64, attempts: Int)] = [:]
    private var lastPreviewAt: CFTimeInterval = 0
    private var lastProcessedFrameTs: UInt64 = 0
    private var tapCount = 0

    private init() {
        bank = try? IconBank()
    }

    func start() {
        if started { return }
        started = true
        _ = server.start(port: FrameProtocol.defaultPort)
        let keepAlive = Settings.shared.keepAliveEnabled
        let overlayOn = Settings.shared.overlayEnabled
        DispatchQueue.main.async {
            KeepAliveAudio.shared.setActive(keepAlive)
            OverlayManager.shared.setEnabled(overlayOn)
            AppModel.shared.refreshHID()
        }
        let t = DispatchSource.makeTimerSource(queue: tickQueue)
        t.schedule(deadline: .now() + 0.15, repeating: 0.12)
        t.setEventHandler { [weak self] in
            self?.tick()
        }
        t.resume()
        timer = t
    }

    private func tick() {
        busyLock.lock()
        if busy {
            busyLock.unlock()
            return
        }
        busy = true
        busyLock.unlock()
        workQueue.async { [weak self] in
            guard let self = self else { return }
            self.step()
            self.busyLock.lock()
            self.busy = false
            self.busyLock.unlock()
        }
    }

    // MARK: - 状态发布

    private func publishNotLive(_ status: String) {
        DispatchQueue.main.async {
            let m = AppModel.shared
            m.broadcastLive = false
            m.statusText = status
            m.taps = self.tapCountSnapshot
        }
        OverlayManager.shared.update(nil)
    }

    private var tapCountSnapshot: Int {
        return tapCount
    }

    // MARK: - 单步

    private func step() {
        let settings = Settings.shared
        let nowMs = UInt64(Date().timeIntervalSince1970 * 1000.0)
        guard let raw = server.latest else {
            publishNotLive("等待录屏画面… 请在首页点左上圆形按钮开始录屏广播")
            return
        }
        if nowMs > raw.timestampMs + 1800 {
            publishNotLive("已开启广播，但超过 1.8 秒没收到新画面：请重新开启录屏广播")
            return
        }
        guard let bank = bank else {
            publishNotLive("模板库加载失败（templates.bin 缺失）")
            return
        }
        if raw.timestampMs == lastProcessedFrameTs {
            return
        }
        lastProcessedFrameTs = raw.timestampMs

        let oriented = FrameGeometry.orient(raw, mode: settings.rotation)
        let frame = oriented.frame
        let t0 = CFAbsoluteTimeGetCurrent()
        let scene = analyze(frame: frame, bank: bank, detectDim: settings.detectDim)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0

        if scene.faceSize == 0 {
            let msg = "画面已连接，但没识别到牌局：请停在羊了个羊牌桌界面；若画面是横的/倒的，请改「画面旋转」"
            DispatchQueue.main.async {
                let m = AppModel.shared
                m.broadcastLive = true
                m.statusText = "录屏广播已连接"
                m.decisionText = "未识别到牌局"
                m.statsText = msg
            }
            OverlayManager.shared.update(nil)
            return
        }

        let minConf = settings.minConfidence
        let decision = choose(scene: scene, minConf: minConf)
        let plan = planSequence(scene: scene, maxSteps: 9, minConf: minConf)

        // ---------- 自动点击 ----------
        var actionNote = ""
        if settings.autoTapEnabled {
            let interval = UInt64(max(300.0, settings.tapIntervalMs))
            let cooledForFrame = lastTapAtMs == 0
                || (raw.timestampMs >= lastTapAtMs + interval && nowMs >= lastTapAtMs + interval)
            if decision.action == "click", let card = decision.card {
                if cooledForFrame {
                    let nx = (Double(card.cx) + 0.5) / Double(frame.width)
                    let ny = (Double(card.cy) + 0.5) / Double(frame.height)
                    let p = FrameGeometry.inverseMap(rotation: oriented.rotation, nx: nx, ny: ny)
                    if hid_injector_tap(p.0, p.1) {
                        lastTapAtMs = nowMs
                        tapCount += 1
                        actionNote = " · 已自动点击「\(zhLabel(card.kind))」"
                    } else {
                        actionNote = " · 自动点击不可用（HID 注入失败，需 TrollStore 安装）"
                    }
                } else {
                    actionNote = " · 等待动画…"
                }
            } else if decision.action == "prop", settings.autoPropsEnabled,
                      let prop = decision.prop, let box = scene.propBoxes[prop] {
                if cooledForFrame {
                    let st = propState[prop]
                    var attempts = st?.attempts ?? 0
                    if let st = st, nowMs > st.lastTapMs + 20000 {
                        attempts = 0
                    }
                    let propCooldown = (st == nil) || (nowMs >= (st?.lastTapMs ?? 0) + 2500) || attempts == 0
                    if propCooldown && attempts < 2 {
                        let nx = box.centerX / Double(frame.width)
                        let ny = box.centerY / Double(frame.height)
                        let p = FrameGeometry.inverseMap(rotation: oriented.rotation, nx: nx, ny: ny)
                        if hid_injector_tap(p.0, p.1) {
                            propState[prop] = (nowMs, attempts + 1)
                            lastTapAtMs = nowMs
                            actionNote = " · 已自动点击道具「\(propZh(prop))」"
                        } else {
                            actionNote = " · 自动点击不可用（HID 注入失败）"
                        }
                    } else {
                        actionNote = " · 道具「\(propZh(prop))」暂不可用，请手动处理"
                    }
                }
            }
        }

        // ---------- 决策文案 ----------
        let trayN = scene.tray.count
        let decisionText: String
        switch decision.action {
        case "click":
            let brief = decision.reason.components(separatedBy: "（").first ?? decision.reason
            decisionText = "下一步：点第 1 张「\(zhLabel(decision.kind))」— \(brief)"
        case "prop":
            decisionText = "下一步：使用道具「\(propZh(decision.prop ?? ""))」— \(decision.reason)"
        default:
            decisionText = "没有安全点击：\(decision.reason)"
        }
        let statsText = "顶层可点 \(scene.clickable.count) · 卡槽 \(trayN)/7 · 被压 \(scene.covered.count) · 牌面 \(scene.faceSize)px · 识别 \(Int(elapsedMs))ms · 已点 \(tapCount) 次\(actionNote)"

        // ---------- 圈牌浮层数据 ----------
        let widthD = Double(frame.width)
        let heightD = Double(frame.height)
        let fD = Double(scene.faceSize)
        var circles: [OverlayCircle] = []
        for (i, step) in plan.enumerated() {
            let c = step.card
            let cx = (Double(c.x) + Double(c.w) / 2.0) / widthD
            let cy = (Double(c.y) + Double(c.h) / 2.0) / heightD
            let r = (fD * 0.72) / widthD
            circles.append(OverlayCircle(nx: cx, ny: cy, radiusNorm: r, number: i + 1, isTop: i == 0))
        }
        var rects: [OverlayRect] = []
        if settings.showAllClickable {
            let planKeys = Set(plan.map { "\($0.card.x),\($0.card.y)" })
            for c in scene.clickable {
                if planKeys.contains("\(c.x),\(c.y)") { continue }
                rects.append(OverlayRect(nx1: Double(c.x) / widthD, ny1: Double(c.y) / heightD,
                                         nx2: Double(c.x + c.w) / widthD, ny2: Double(c.y + c.h) / heightD))
            }
        }
        let overlayState = OverlayState(
            circles: circles,
            clickableRects: rects,
            bannerLine1: decisionText,
            bannerLine2: "卡槽 \(trayN)/7 · 可点 \(scene.clickable.count) · 已点 \(tapCount) 次",
            trayCount: trayN,
            autoOn: settings.autoTapEnabled)

        // ---------- 预览图（限频 ~4fps） ----------
        let now = CFAbsoluteTimeGetCurrent()
        var preview: UIImage? = nil
        if now - lastPreviewAt >= 0.25 {
            lastPreviewAt = now
            preview = PreviewRenderer.render(frame: frame, scene: scene, decision: decision, plan: plan,
                                             showAllClickable: settings.showAllClickable, maxWidth: 420)
        }

        let tapsNow = tapCount
        DispatchQueue.main.async {
            let m = AppModel.shared
            m.broadcastLive = true
            m.statusText = "录屏广播已连接 · 实时分析中"
            m.decisionText = decisionText
            m.statsText = statsText
            m.taps = tapsNow
            if let p = preview { m.previewImage = p }
        }
        OverlayManager.shared.update(overlayState)
    }
}
