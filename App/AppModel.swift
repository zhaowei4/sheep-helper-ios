// AppModel.swift
// 界面状态（由 LivePipeline 在后台线程分析后派发到主线程更新）

import Foundation
import Combine
import UIKit
import SheepCore

final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var statusText: String = "正在初始化…"
    @Published var broadcastLive: Bool = false
    @Published var decisionText: String = "等待画面…"
    @Published var statsText: String = ""
    @Published var previewImage: UIImage? = nil
    @Published var taps: Int = 0
    @Published var hidAvailable: Bool = false

    private init() {
        hidAvailable = hid_injector_available()
    }

    func refreshHID() {
        hidAvailable = hid_injector_available()
    }
}

func propZh(_ prop: String) -> String {
    switch prop {
    case "remove": return "移出"
    case "undo": return "撤销"
    case "shuffle": return "洗牌"
    default: return prop
    }
}
