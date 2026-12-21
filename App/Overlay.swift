// Overlay.swift
// 全屏圈牌悬浮浮层：红圈 + 序号标出建议点击的牌，细蓝框标出其它可点牌，顶部横幅显示决策。
// 浮层默认“点击穿透”：除底部小胶囊控制条外，所有触摸都不拦截（交给下层游戏/其它 App）。
// 说明：跨应用显示 + 穿透依赖后台保活与 TrollStore 平台权限；若系统中无法跨应用显示，
//       仍可在 App 内实时预览看到同样的圈牌结果，自动点击模式不依赖浮层显示。

import UIKit
import SheepCore

struct OverlayCircle {
    let nx: Double
    let ny: Double
    let radiusNorm: Double
    let number: Int
    let isTop: Bool
}

struct OverlayRect {
    let nx1: Double
    let ny1: Double
    let nx2: Double
    let ny2: Double
}

struct OverlayState {
    let circles: [OverlayCircle]
    let clickableRects: [OverlayRect]
    let bannerLine1: String
    let bannerLine2: String
    let trayCount: Int
    let autoOn: Bool
}

// MARK: - 穿透窗口

final class OverlayWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let root = rootViewController?.view else { return nil }
        let p = convert(point, to: root)
        return root.hitTest(p, with: event)
    }
}

// MARK: - 绘制画布

final class OverlayCanvasView: UIView {
    var state: OverlayState? {
        didSet { setNeedsDisplay() }
    }
    weak var pill: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = true
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // 只有控制胶囊接收触摸，其余区域一律穿透
        guard let pill = pill else { return nil }
        let p = pill.convert(point, from: self)
        if pill.bounds.contains(p) {
            return pill.hitTest(p, with: event) ?? pill
        }
        return nil
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let st = state else { return }
        let W = bounds.width
        let H = bounds.height
        guard W > 0, H > 0 else { return }

        // 其它可点牌：细蓝框
        let blue = UIColor(red: 30.0 / 255.0, green: 120.0 / 255.0, blue: 1.0, alpha: 0.9)
        for r in st.clickableRects {
            let rc = CGRect(x: CGFloat(r.nx1) * W, y: CGFloat(r.ny1) * H,
                            width: CGFloat(r.nx2 - r.nx1) * W, height: CGFloat(r.ny2 - r.ny1) * H)
            let path = UIBezierPath(roundedRect: rc, cornerRadius: 5)
            blue.setStroke()
            path.lineWidth = 1.8
            path.stroke()
        }

        // 建议点击的牌：第 1 张红圈，其余绿圈，右上角序号
        for c in st.circles {
            let cx = CGFloat(c.nx) * W
            let cy = CGFloat(c.ny) * H
            let rad = max(8.0, CGFloat(c.radiusNorm) * W)
            let color = c.isTop
                ? UIColor(red: 1.0, green: 60.0 / 255.0, blue: 40.0 / 255.0, alpha: 1.0)
                : UIColor(red: 0.0, green: 190.0 / 255.0, blue: 70.0 / 255.0, alpha: 1.0)
            let circle = UIBezierPath(ovalIn: CGRect(x: cx - rad, y: cy - rad, width: rad * 2, height: rad * 2))
            color.setStroke()
            circle.lineWidth = c.isTop ? 4.0 : 2.6
            circle.stroke()

            let nr: CGFloat = max(11.0, rad * 0.3)
            let bx = cx + rad * 0.72
            let by = cy - rad * 0.72
            let badge = UIBezierPath(ovalIn: CGRect(x: bx - nr, y: by - nr, width: nr * 2, height: nr * 2))
            color.setFill()
            badge.fill()
            UIColor.white.setStroke()
            badge.lineWidth = 1.5
            badge.stroke()
            let txt = "\(c.number)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: nr * 1.1),
                .foregroundColor: UIColor.white,
            ]
            let sz = txt.size(withAttributes: attrs)
            txt.draw(at: CGPoint(x: bx - sz.width / 2, y: by - sz.height / 2), withAttributes: attrs)
        }

        // 顶部横幅
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        let a1: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 15),
            .foregroundColor: UIColor.white,
            .paragraphStyle: para,
        ]
        let a2: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 12),
            .foregroundColor: UIColor(white: 1.0, alpha: 0.85),
            .paragraphStyle: para,
        ]
        let bannerH: CGFloat = 58
        let bannerRect = CGRect(x: 12, y: 50, width: W - 24, height: bannerH)
        let bp = UIBezierPath(roundedRect: bannerRect, cornerRadius: 12)
        UIColor(white: 0.0, alpha: 0.62).setFill()
        bp.fill()
        (st.bannerLine1 as NSString).draw(in: CGRect(x: 22, y: 56, width: W - 44, height: 21), withAttributes: a1)
        (st.bannerLine2 as NSString).draw(in: CGRect(x: 22, y: 80, width: W - 44, height: 18), withAttributes: a2)
        _ = ctx
    }
}

// MARK: - 底部控制胶囊

final class OverlayPill: UIView {
    let titleLabel = UILabel()
    let autoButton = UIButton(type: .system)
    let closeButton = UIButton(type: .system)
    var onAutoToggle: (() -> Void)?
    var onClose: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(white: 0.08, alpha: 0.84)
        layer.cornerRadius = 22
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 1.0, alpha: 0.25).cgColor

        titleLabel.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.text = "羊助手"
        titleLabel.adjustsFontSizeToFitWidth = true
        addSubview(titleLabel)

        autoButton.setTitle("自动:关", for: .normal)
        autoButton.setTitleColor(.white, for: .normal)
        autoButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .bold)
        autoButton.layer.cornerRadius = 14
        autoButton.addTarget(self, action: #selector(tapAuto), for: .touchUpInside)
        addSubview(autoButton)

        closeButton.setTitle("隐藏", for: .normal)
        closeButton.setTitleColor(UIColor(white: 1.0, alpha: 0.9), for: .normal)
        closeButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        closeButton.addTarget(self, action: #selector(tapClose), for: .touchUpInside)
        addSubview(closeButton)
        setAuto(false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        let w = bounds.width
        titleLabel.frame = CGRect(x: 14, y: 0, width: max(10, w - 14 - 64 - 44 - 10), height: h)
        autoButton.frame = CGRect(x: w - 44 - 64 - 6, y: (h - 28) / 2, width: 64, height: 28)
        closeButton.frame = CGRect(x: w - 44, y: 0, width: 40, height: h)
    }

    @objc private func tapAuto() {
        onAutoToggle?()
    }

    @objc private func tapClose() {
        onClose?()
    }

    func setAuto(_ on: Bool) {
        autoButton.setTitle(on ? "自动:开" : "自动:关", for: .normal)
        autoButton.backgroundColor = on
            ? UIColor(red: 0.0, green: 0.70, blue: 0.35, alpha: 1.0)
            : UIColor(red: 1.0, green: 0.35, blue: 0.25, alpha: 1.0)
    }
}

// MARK: - 浮层控制器

final class OverlayViewController: UIViewController {
    let canvas = OverlayCanvasView()
    let pill = OverlayPill(frame: CGRect(x: 0, y: 0, width: 240, height: 44))
    private var pillCenterNorm = CGPoint(x: 0.5, y: 0.86)
    private var dragging = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        canvas.frame = view.bounds
        canvas.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(canvas)
        view.addSubview(pill)
        canvas.pill = pill

        if let arr = UserDefaults.standard.array(forKey: "pillCenterNorm") as? [Double],
           arr.count == 2, arr[0] >= 0.0, arr[0] <= 1.0, arr[1] >= 0.05, arr[1] <= 0.98 {
            pillCenterNorm = CGPoint(x: arr[0], y: arr[1])
        }
        pill.onAutoToggle = { [weak self] in
            Settings.shared.autoTapEnabled.toggle()
            self?.pill.setAuto(Settings.shared.autoTapEnabled)
        }
        pill.onClose = {
            Settings.shared.overlayEnabled = false
        }
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.cancelsTouchesInView = false
        pill.addGestureRecognizer(pan)
        pill.setAuto(Settings.shared.autoTapEnabled)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        canvas.frame = view.bounds
        if !dragging && view.bounds.width > 0 && view.bounds.height > 0 {
            pill.center = CGPoint(x: pillCenterNorm.x * view.bounds.width,
                                  y: pillCenterNorm.y * view.bounds.height)
        }
    }

    func apply(_ state: OverlayState?) {
        canvas.state = state
        pill.setAuto(state?.autoOn ?? Settings.shared.autoTapEnabled)
    }

    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view)
        switch g.state {
        case .began:
            dragging = true
        case .changed:
            var c = pill.center
            c.x += t.x
            c.y += t.y
            let halfW = pill.bounds.width / 2
            c.x = min(max(c.x, halfW + 4), view.bounds.width - halfW - 4)
            c.y = min(max(c.y, 90), view.bounds.height - 50)
            pill.center = c
            g.setTranslation(.zero, in: view)
        case .ended, .cancelled, .failed:
            dragging = false
            let bx = max(view.bounds.width, 1)
            let by = max(view.bounds.height, 1)
            pillCenterNorm = CGPoint(x: pill.center.x / bx, y: pill.center.y / by)
            UserDefaults.standard.set([Double(pillCenterNorm.x), Double(pillCenterNorm.y)], forKey: "pillCenterNorm")
        default:
            break
        }
    }
}

// MARK: - 浮层管理

final class OverlayManager {
    static let shared = OverlayManager()
    private var window: OverlayWindow?
    private var vc: OverlayViewController?
    private var enabled = false
    private let lock = NSLock()

    func setEnabled(_ on: Bool) {
        lock.lock()
        enabled = on
        lock.unlock()
        DispatchQueue.main.async {
            self.applyEnabledOnMain()
        }
    }

    private func applyEnabledOnMain() {
        lock.lock()
        let on = enabled
        lock.unlock()
        if on { ensureWindowOnMain() }
        window?.isHidden = !on
    }

    private func ensureWindowOnMain() {
        if window != nil { return }
        let w = OverlayWindow(frame: UIScreen.main.bounds)
        w.windowLevel = UIWindow.Level(rawValue: 10_000_000)
        w.backgroundColor = .clear
        w.isOpaque = false
        let c = OverlayViewController()
        w.rootViewController = c
        window = w
        vc = c
        w.isHidden = false
    }

    /// 由识别管线在后台线程调用；传 nil 清空标注
    func update(_ state: OverlayState?) {
        lock.lock()
        let on = enabled
        lock.unlock()
        DispatchQueue.main.async {
            if !on {
                self.window?.isHidden = true
                return
            }
            if self.window == nil { self.ensureWindowOnMain() }
            self.window?.isHidden = false
            self.vc?.apply(state)
        }
    }
}
