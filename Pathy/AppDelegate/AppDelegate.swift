//
//  AppDelegate.swift
//  Pathy
//
//  Created by Pan on 2025/12/10.
//

import UIKit
@_exported import SnapKit
@_exported import BUDRouterKit
@_exported import Then

@main
class AppDelegate: UIResponder, UIApplicationDelegate {



    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // 早于 SceneDelegate 的订阅管理器与初始路由，保证首个事件也能带上完整公共参数
        AnalyticService.shared.configure()
        // 记录状态是纯内存态，进程重启后残留的行程卡片只会展示冻结的假数据，启动统一清掉。
        // 这也是 App 被系统杀死 / 崩溃（applicationWillTerminate 不会触发）时最可靠的兜底。
        RecordTripLiveActivityService.endAll()
        // 建表 + 旧 videos.json 一次性导入，必须先于 restoreIfNeeded
        VideoTaskDatabase.shared.setup()
        // 恢复被杀进程遗留的足迹视频生成任务（置为待续渲，入口触发实际续渲）
        VideoGenerationManager.shared.restoreIfNeeded()
        return true
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // 上滑杀 App / 系统在前台终止：收掉行程卡片
        RecordTripLiveActivityService.endAll()
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
				UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait
    }

    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // 用户关掉了窗口（session 不会再回来）：收掉行程卡片。
        // 注意不能挂在 SceneDelegate.sceneDidDisconnect —— 场景退到后台被系统回收资源时也会触发，
        // 而「记录中退到后台」恰恰是行程卡片最该存在的时刻。
        RecordTripLiveActivityService.endAll()
    }


}
