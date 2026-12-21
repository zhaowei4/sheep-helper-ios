// AppDelegate.swift
// 不使用 Storyboard / Scene：传统 AppDelegate 生命周期，方便同时管理主窗口与悬浮圈牌窗口

import UIKit
import SwiftUI
import SheepCore

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.backgroundColor = .systemGroupedBackground
        w.rootViewController = UIHostingController(rootView: ContentView())
        w.makeKeyAndVisible()
        window = w
        return true
    }
}
