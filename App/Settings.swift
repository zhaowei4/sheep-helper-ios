// Settings.swift
// 用户设置（UserDefaults 持久化）

import Foundation
import Combine
import SheepCore

final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var autoTapEnabled: Bool {
        didSet { d.set(autoTapEnabled, forKey: "autoTapEnabled") }
    }
    @Published var autoPropsEnabled: Bool {
        didSet { d.set(autoPropsEnabled, forKey: "autoPropsEnabled") }
    }
    @Published var overlayEnabled: Bool {
        didSet {
            d.set(overlayEnabled, forKey: "overlayEnabled")
            OverlayManager.shared.setEnabled(overlayEnabled)
        }
    }
    @Published var keepAliveEnabled: Bool {
        didSet {
            d.set(keepAliveEnabled, forKey: "keepAliveEnabled")
            KeepAliveAudio.shared.setActive(keepAliveEnabled)
        }
    }
    @Published var detectDim: Bool {
        didSet { d.set(detectDim, forKey: "detectDim") }
    }
    @Published var showAllClickable: Bool {
        didSet { d.set(showAllClickable, forKey: "showAllClickable") }
    }
    @Published var tapIntervalMs: Double {
        didSet { d.set(tapIntervalMs, forKey: "tapIntervalMs") }
    }
    @Published var minConfidence: Double {
        didSet { d.set(minConfidence, forKey: "minConfidence") }
    }
    @Published var rotationRaw: Int {
        didSet { d.set(rotationRaw, forKey: "rotationRaw") }
    }

    var rotation: FrameRotation {
        FrameRotation(rawValue: rotationRaw) ?? .auto
    }

    private init() {
        let ud = UserDefaults.standard
        ud.register(defaults: [
            "autoTapEnabled": false,
            "autoPropsEnabled": true,
            "overlayEnabled": true,
            "keepAliveEnabled": true,
            "detectDim": true,
            "showAllClickable": true,
            "tapIntervalMs": 750.0,
            "minConfidence": 0.30,
            "rotationRaw": 0,
        ])
        autoTapEnabled = ud.bool(forKey: "autoTapEnabled")
        autoPropsEnabled = ud.bool(forKey: "autoPropsEnabled")
        overlayEnabled = ud.bool(forKey: "overlayEnabled")
        keepAliveEnabled = ud.bool(forKey: "keepAliveEnabled")
        detectDim = ud.bool(forKey: "detectDim")
        showAllClickable = ud.bool(forKey: "showAllClickable")
        tapIntervalMs = ud.double(forKey: "tapIntervalMs")
        minConfidence = ud.double(forKey: "minConfidence")
        rotationRaw = ud.integer(forKey: "rotationRaw")
    }
}
