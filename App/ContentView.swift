// ContentView.swift
// 主界面（SwiftUI）：状态卡、开启录屏广播、实时识别预览、控制开关、相册截图识别

import SwiftUI
import SheepCore

struct ContentView: View {
    @ObservedObject var model = AppModel.shared
    @ObservedObject var settings = Settings.shared
    @State private var showPhoto = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("羊了个羊助手")
                    .font(.largeTitle.bold())
                Text("iPhone 独立版 · 录屏识别牌局 · 悬浮圈牌 · 自动点击")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                StatusCardView(model: model, settings: settings)
                BroadcastCardView()
                LivePreviewCardView(model: model)
                ControlCardView(settings: settings)
                Button {
                    showPhoto = true
                } label: {
                    HStack {
                        Image(systemName: "photo.on.rectangle.angled")
                        Text("相册截图识别（离线验证识别效果）")
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground))
                    .cornerRadius(14)
                }
                Text("说明：本工具仅供个人学习与图像识别/自动化技术研究，请勿用于排行榜刷分或影响他人公平性的行为。自动点击与跨应用悬浮窗依赖 TrollStore（巨魔商店）安装所授予的平台权限；普通自签安装仅可使用「圈牌预览 / 相册识别」。")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .sheet(isPresented: $showPhoto) {
            PhotoAnalyzeView(model: PhotoAnalyzeModel())
        }
        .onAppear {
            LivePipeline.shared.start()
        }
    }
}

struct StatusCardView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(model.broadcastLive ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text(model.broadcastLive ? "录屏广播：已连接" : "录屏广播：未连接")
                    .font(.headline)
                Spacer()
            }
            Text(model.statusText)
                .font(.subheadline)
                .foregroundColor(.secondary)
            HStack(spacing: 14) {
                Label(model.hidAvailable ? "HID 注入：可用" : "HID 注入：不可用",
                      systemImage: model.hidAvailable ? "checkmark.seal.fill" : "xmark.seal")
                    .font(.caption)
                    .foregroundColor(model.hidAvailable ? .green : .red)
                Label(settings.autoTapEnabled ? "自动点击：开" : "自动点击：关", systemImage: "hand.tap")
                    .font(.caption)
                    .foregroundColor(settings.autoTapEnabled ? .primary : .secondary)
                Spacer()
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }
}

struct BroadcastCardView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("① 开启屏幕广播").font(.headline)
            HStack(spacing: 14) {
                BroadcastPickerView()
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text("点左侧圆形按钮 → 选择「羊了个羊助手录屏」→ 点「开始直播/录制」")
                        .font(.subheadline)
                    Text("然后切到微信小游戏或羊了个羊 App，停在牌桌界面。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }
}

struct LivePreviewCardView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("实时识别").font(.headline)
            if let img = model.previewImage {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .cornerRadius(10)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.06))
                    Text("开始录屏广播后这里显示实时圈牌预览")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(height: 160)
            }
            Text(model.decisionText)
                .font(.subheadline.bold())
            Text(model.statsText)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }
}

struct ControlCardView: View {
    @ObservedObject var settings: Settings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("② 控制").font(.headline)
            Toggle("自动点击卡片（切到游戏后自动点，需 TrollStore 安装）", isOn: $settings.autoTapEnabled)
            Toggle("没有安全点击时自动用道具（移出/洗牌/撤销）", isOn: $settings.autoPropsEnabled)
            Toggle("悬浮圈牌浮层（跨应用显示红圈序号，需后台保活）", isOn: $settings.overlayEnabled)
            Toggle("静音保活（让 App 在后台持续识别）", isOn: $settings.keepAliveEnabled)
            Toggle("同时检测被压住的灰牌（翻牌收益估计）", isOn: $settings.detectDim)
            Toggle("蓝框标出其它可点牌", isOn: $settings.showAllClickable)
            HStack {
                Text("点击间隔").font(.subheadline)
                Slider(value: $settings.tapIntervalMs, in: 400...1600, step: 50)
                Text("\(Int(settings.tapIntervalMs)) ms")
                    .font(.caption)
                    .monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
            }
            HStack {
                Text("识别置信度").font(.subheadline)
                Slider(value: $settings.minConfidence, in: 0.10...0.60, step: 0.05)
                Text(String(format: "%.2f", settings.minConfidence))
                    .font(.caption)
                    .monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("画面旋转（圈的位置偏移/画面不对时调整）")
                    .font(.subheadline)
                Picker("画面旋转", selection: $settings.rotationRaw) {
                    ForEach(FrameRotation.allCases, id: \.rawValue) { r in
                        Text(r.title).tag(r.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }
}
