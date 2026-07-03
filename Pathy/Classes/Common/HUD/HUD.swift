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
/// - `showMessage(_:)` 居中暗色文本 toast
/// - 挂载在独立透传 window(.alert 层级)上,不阻挡背景交互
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

    private static let fadeDuration: TimeInterval = 0.25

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

    /// 显示居中文本 toast,`duration` 后自动消失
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
        applyPosition(for: content)
        hud.prepareForShow()

        // 对齐 SVProgressHUD show:EaseIn + pop 缩放;.beginFromCurrentState 打断淡出续接淡入
        UIView.animate(
            withDuration: Self.fadeDuration,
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

        await withCheckedContinuation { continuation in
            // 对齐 SVProgressHUD dismiss:EaseOut + 缩小,动画结束后整窗移除
            UIView.animate(
                withDuration: Self.fadeDuration,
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

        let window: UIWindow
        if let scene = activeScene {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: UIScreen.main.bounds)
        }
        window.windowLevel = .alert
        window.backgroundColor = .clear
        // 整窗不接收触摸 → 系统将事件透传给下层主 window,不阻挡背景交互
        window.isUserInteractionEnabled = false
        window.rootViewController = root
        window.isHidden = false

        self.window = window
        self.hudView = hud
        return hud
    }

    /// 按内容切换气泡位置与宽度上限:均居中展示,loading/error ≤ 屏宽 80%,message ≤ 300pt
    private func applyPosition(for content: Content) {
        guard let hud = hudView else { return }
        switch content {
        case .loading, .error:
            hud.snp.remakeConstraints { make in
                make.center.equalToSuperview()
                make.width.lessThanOrEqualToSuperview().multipliedBy(0.8)
            }
        case .message:
            hud.snp.remakeConstraints { make in
                make.center.equalToSuperview()
                make.width.lessThanOrEqualTo(300)
            }
        }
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
