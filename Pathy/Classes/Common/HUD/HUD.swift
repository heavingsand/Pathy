//
//  HUD.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import UIKit
import SnapKit

/// 全局 HUD(自研,替代 SVProgressHUD 与 ToastView):
/// - `show()` loading 菊花、`showError(_:)` 错误提示,居中玻璃(iOS 26+)/ blur 气泡
/// - `showMessage(_:)` 文本气泡(同 error 样式,不带图标)
/// - 挂载在独立 window(.alert 层级)上;loading 阻断整屏交互,error/message 透传不阻挡背景交互
/// - 静态方法任意线程可调,内部切到主线程;单一显示槽,新内容顶替旧内容
/// - 无引用计数:并发请求时先完成者会提前隐藏(与 SVProgressHUD 行为一致)
@MainActor
final class HUD {

    static let shared = HUD()
    private init() { }

    /// HUD 内容
    enum Content {
        case loading
        case error(String)
        case message(String)
    }

    // MARK: - Properties

    private var window: UIWindow?
    private var hudView: HUDView?
    /// 代次令牌:show/dismiss 各自递增;淡出完成后代次不符说明期间来过新 show,跳过拆除
    private var generation = 0
    private var autoDismissTask: Task<Void, Never>?

    // MARK: - Static API

    /// 显示 loading 菊花
    nonisolated static func show() {
        Task { @MainActor in
            shared.show(.loading)
        }
    }

    /// 显示错误提示(图标 + 文字),按文字长度自动消失
    nonisolated static func showError(_ status: String) {
        Task { @MainActor in
            shared.show(.error(status), dismissAfter: displayDuration(for: status))
        }
    }

    /// 显示居中文本气泡,`duration` 后自动消失
    nonisolated static func showMessage(_ message: String, duration: TimeInterval = 1.5) {
        Task { @MainActor in
            shared.show(.message(message), dismissAfter: duration)
        }
    }

    /// 隐藏 HUD(fire-and-forget)
    nonisolated static func dismiss() {
        Task { @MainActor in
            await shared.dismiss()
        }
    }

    /// 隐藏 HUD,等待淡出动画完成(async 上下文按 SE-0296 选中此重载)
    static func dismiss() async {
        await shared.dismiss()
    }

    // MARK: - Show / Dismiss

    private func show(_ content: Content, dismissAfter duration: TimeInterval? = nil) {
        autoDismissTask?.cancel()
        autoDismissTask = nil
        generation &+= 1

        if case .message = content {
            // 对齐原 ToastView:弹文本 toast 时收起键盘
            activeScene?.keyWindow?.endEditing(true)
        }

        let hud = ensureHUD()
        hud.configure(content)
        // loading 时整窗接收并吞掉触摸 → 阻断整屏交互;error/message 整窗不接收触摸 → 透传给主 window
        if case .loading = content {
            window?.isUserInteractionEnabled = true
        } else {
            window?.isUserInteractionEnabled = false
        }
        hud.prepareForShow()

        // 对齐 SVProgressHUD show:EaseIn + pop 缩放;.beginFromCurrentState 打断淡出续接淡入
        UIView.animate(
            withDuration: HUDView.fadeDuration,
            delay: 0,
            options: [.allowUserInteraction, .curveEaseIn, .beginFromCurrentState]
        ) {
            hud.applyShown()
        }

        if let duration {
            autoDismissTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                await self?.dismiss()
            }
        }
    }

    private func dismiss() async {
        // 未显示时 no-op(Router 每次导航都会无条件调 hideLoading)
        guard let hud = hudView else { return }
        autoDismissTask?.cancel()
        autoDismissTask = nil
        generation &+= 1
        let current = generation
        // dismiss 发起即恢复透传,淡出期间不再阻挡交互
        window?.isUserInteractionEnabled = false

        await withCheckedContinuation { continuation in
            // 对齐 SVProgressHUD dismiss:EaseOut + 缩小,动画结束后整窗移除
            UIView.animate(
                withDuration: HUDView.fadeDuration,
                delay: 0,
                options: [.allowUserInteraction, .curveEaseOut, .beginFromCurrentState]
            ) {
                hud.applyDismissed()
            } completion: { _ in
                continuation.resume()
            }
        }

        // 淡出期间来了新 show(动画被打断)→ 保留 window,不拆除
        guard generation == current else { return }
        teardown()
    }

    // MARK: - Window

    private var activeScene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    private func ensureHUD() -> HUDView {
        if let hudView { return hudView }

        let hud = HUDView()

        let root = UIViewController()
        root.view.backgroundColor = .clear
        root.view.addSubview(hud)
        // 气泡居中,宽 ≤ 屏宽 80%
        hud.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.lessThanOrEqualToSuperview().multipliedBy(0.8)
        }

        let window: UIWindow
        if let scene = activeScene {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: UIScreen.main.bounds)
        }
        window.windowLevel = .alert
        window.backgroundColor = .clear
        // 默认整窗不接收触摸(透传给下层主 window);show 时按 content 切换:loading 置 true 阻断整屏交互
        window.isUserInteractionEnabled = false
        window.rootViewController = root
        window.isHidden = false

        self.window = window
        self.hudView = hud
        return hud
    }

    private func teardown() {
        window?.isHidden = true
        window = nil
        hudView = nil
    }

    /// 对齐 SVProgressHUD 的时长算法(0.06s/字 + 0.5s),钳制 2~5s
    private static func displayDuration(for status: String) -> TimeInterval {
        min(max(Double(status.count) * 0.06 + 0.5, 2.0), 5.0)
    }
}
