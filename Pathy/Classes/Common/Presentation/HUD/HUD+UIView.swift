//
//  HUD+UIView.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import SnapKit

// MARK: - BUDWrapper

extension BUDWrapper where Base: UIView {

    /// 局部 HUD:loading 挂载到该视图内部(UIWindow 同样适用),显示期间该视图不可点击
    @MainActor
    var hud: ViewHUD { ViewHUD(base: base) }
}

// MARK: - ViewHUD

/// 视图局部 loading HUD 操作句柄,经 `view.bud.hud` 获取:
/// - `show()` 在视图内居中显示 loading 菊花,`dismiss()` 淡出拆除
/// - 显示期间覆盖层拦截视图 bounds 内全部触摸,并临时禁用视图自身手势 → 该视图不可点击
/// - 与全局 `HUD`(独立透传 window,不阻挡交互)互补,气泡样式与动画一致
@MainActor
struct ViewHUD {

    let base: UIView

    /// 是否正在显示
    var isShowing: Bool {
        container?.isShowing ?? false
    }

    /// 显示 loading 菊花;已在显示中则 no-op
    func show() {
        let container = container ?? HUDContainerView.mount(on: base)
        container.show()
    }

    /// 淡出并拆除覆盖层,恢复视图交互;未显示时 no-op
    func dismiss() {
        container?.dismiss()
    }

    private var container: HUDContainerView? {
        base.subviews.lazy.compactMap { $0 as? HUDContainerView }.first
    }
}

// MARK: - HUDContainerView

/// 局部 HUD 覆盖层:铺满宿主视图,承载居中的 HUDView 气泡,承担"宿主不可点击":
/// - 自身可交互 → 命中测试拦截 bounds 内触摸,宿主子视图收不到事件
/// - 触摸方法空实现 → 阻断响应链把触摸转发回宿主(宿主是 UIControl 时仍会响应的场景)
/// - 挂载时禁用宿主已启用的手势并记录,拆除时恢复(触摸命中子视图仍会派发给祖先的手势识别器)
final class HUDContainerView: UIView {

    // MARK: - Properties

    private let hudView = HUDView()

    /// 挂载时被临时禁用的宿主手势,拆除时恢复
    private var suspendedGestureRecognizers: [UIGestureRecognizer] = []

    /// 代次令牌:show/dismiss 各自递增;淡出完成后代次不符说明期间来过新 show,跳过拆除
    private var generation = 0

    /// 是否处于显示态(含动画进行中)
    var isShowing: Bool { hudView.isVisibleState }

    // MARK: - Initialization

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        backgroundColor = .clear
        addSubview(hudView)
        hudView.configure(.loading)
        // 对齐全局 HUD 的 loading 布局:居中,宽 ≤ 宿主 80%
        hudView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.lessThanOrEqualToSuperview().multipliedBy(0.8)
        }
    }

    // MARK: - Mount / Show / Dismiss

    /// 挂载到宿主:铺满宿主 + 暂停宿主自身手势
    static func mount(on host: UIView) -> HUDContainerView {
        let container = HUDContainerView()
        host.addSubview(container)
        container.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        container.suspendHostGestures()
        return container
    }

    /// loading 淡入(动画参数对齐全局 HUD show)
    func show() {
        generation &+= 1
        guard !hudView.isVisibleState else { return }
        hudView.prepareForShow()
        UIView.animate(
            withDuration: HUDView.fadeDuration,
            delay: 0,
            options: [.curveEaseIn, .beginFromCurrentState]
        ) {
            self.hudView.applyShown()
        }
    }

    /// 淡出后拆除(动画参数对齐全局 HUD dismiss)
    func dismiss() {
        guard hudView.isVisibleState else { return }
        generation &+= 1
        let current = generation
        UIView.animate(
            withDuration: HUDView.fadeDuration,
            delay: 0,
            options: [.curveEaseOut, .beginFromCurrentState]
        ) {
            self.hudView.applyDismissed()
        } completion: { _ in
            // 淡出期间来了新 show(动画被打断)→ 保留覆盖层,不拆除
            guard self.generation == current else { return }
            self.teardown()
        }
    }

    // MARK: - Touches

    // 空实现吞掉触摸,阻断 UIResponder 默认沿响应链向宿主转发
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { }

    // MARK: - Private

    /// 只禁用宿主当前已启用的手势,拆除时按记录恢复,不影响本来就 disabled 的
    private func suspendHostGestures() {
        guard let host = superview else { return }
        suspendedGestureRecognizers = (host.gestureRecognizers ?? []).filter(\.isEnabled)
        suspendedGestureRecognizers.forEach { $0.isEnabled = false }
    }

    private func teardown() {
        suspendedGestureRecognizers.forEach { $0.isEnabled = true }
        suspendedGestureRecognizers = []
        removeFromSuperview()
    }
}
