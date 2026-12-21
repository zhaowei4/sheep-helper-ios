// BroadcastPickerView.swift
// 封装系统 RPSystemBroadcastPickerView：用户点击后选择「羊了个羊助手录屏」开始系统录屏广播

import SwiftUI
import ReplayKit

struct BroadcastPickerView: UIViewRepresentable {
    var preferredExtension: String = "com.zhaowei4.sheephelper.broadcast"

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let v = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 56, height: 56))
        v.preferredExtension = preferredExtension
        v.showsMicrophoneButton = false
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = preferredExtension
    }
}
