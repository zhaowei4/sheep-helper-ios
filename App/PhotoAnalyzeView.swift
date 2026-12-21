// PhotoAnalyzeView.swift
// 相册截图识别：选一张游戏截图 → 识别 + 圈牌标注 → 显示决策（离线验证识别效果，不依赖录屏）

import SwiftUI
import PhotosUI
import UIKit
import SheepCore

final class PhotoAnalyzeModel: ObservableObject {
    @Published var annotated: UIImage?
    @Published var resultText: String = "选择一张「羊了个羊」竖屏整屏截图开始识别"
    @Published var busy = false

    private let bank: IconBank?

    init() {
        bank = try? IconBank()
    }

    func analyze(_ uiImage: UIImage) {
        guard let bank = bank else {
            resultText = "模板库加载失败"
            return
        }
        guard let cg = uiImage.cgImage else {
            resultText = "图片无法解析"
            return
        }
        let w = cg.width
        let h = cg.height
        guard w > 0, h > 0 else {
            resultText = "图片尺寸异常"
            return
        }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var buf = [UInt8](repeating: 0, count: w * h * 4)
            let cs = CGColorSpaceCreateDeviceRGB()
            let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            let ok: Bool = buf.withUnsafeMutableBytes { raw -> Bool in
                guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: cs, bitmapInfo: info.rawValue) else { return false }
                ctx.interpolationQuality = .none
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            guard ok else {
                DispatchQueue.main.async {
                    self?.busy = false
                    self?.resultText = "像素转换失败"
                }
                return
            }
            let frame = RawFrame(width: w, height: h, bgra: buf, timestampMs: 0)
            let scene = SheepCore.analyze(frame: frame, bank: bank)
            let decision = choose(scene: scene)
            let plan = planSequence(scene: scene)
            let preview = PreviewRenderer.render(frame: frame, scene: scene, decision: decision, plan: plan, maxWidth: 700)

            var text: String
            if scene.faceSize == 0 {
                text = "没有识别到牌局（请使用竖屏、全屏的「羊了个羊」截图）"
            } else {
                var parts: [String] = []
                if decision.action == "click", let k = decision.kind {
                    parts.append("下一步点「\(zhLabel(k))」：\(decision.reason)")
                } else if decision.action == "prop" {
                    parts.append("下一步用道具「\(propZh(decision.prop ?? ""))」：\(decision.reason)")
                } else {
                    parts.append("没有安全点击：\(decision.reason)")
                }
                let tray = scene.tray.map { zhLabel($0.kind) }.joined(separator: "、")
                parts.append("卡槽 \(scene.tray.count)/7：" + (tray.isEmpty ? "空" : tray))
                parts.append("顶层可点 \(scene.clickable.count) 张 · 被压牌 \(scene.covered.count) 张 · 牌面 \(scene.faceSize)px")
                if plan.count > 1 {
                    let seq = plan.enumerated().map { "\($0.offset + 1).\(zhLabel($0.element.kind))" }.joined(separator: " → ")
                    parts.append("建议连点顺序：" + seq)
                }
                text = parts.joined(separator: "\n")
            }
            DispatchQueue.main.async {
                self?.busy = false
                self?.annotated = preview
                self?.resultText = text
            }
        }
    }
}

struct LegacyPhotoPicker: UIViewControllerRepresentable {
    var onPick: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let vc = PHPickerViewController(configuration: config)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPick: (UIImage?) -> Void

        init(onPick: @escaping (UIImage?) -> Void) {
            self.onPick = onPick
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else {
                onPick(nil)
                return
            }
            provider.loadObject(ofClass: UIImage.self) { obj, _ in
                let img = obj as? UIImage
                DispatchQueue.main.async {
                    self.onPick(img)
                }
            }
        }
    }
}

struct PhotoAnalyzeView: View {
    @ObservedObject var model: PhotoAnalyzeModel
    @Environment(\.presentationMode) var presentationMode
    @State private var showPicker = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Button {
                        showPicker = true
                    } label: {
                        Label("从相册选择游戏截图", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.accentColor.opacity(0.15))
                            .cornerRadius(12)
                    }
                    if model.busy {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("识别中…")
                        }
                    }
                    if let img = model.annotated {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .cornerRadius(10)
                    }
                    Text(model.resultText)
                        .font(.subheadline)
                }
                .padding()
            }
            .navigationTitle("相册截图识别")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("关闭") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $showPicker) {
            LegacyPhotoPicker { img in
                showPicker = false
                if let img = img {
                    model.analyze(img)
                }
            }
        }
    }
}
