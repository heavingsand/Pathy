//
//  SVProgressHUD+Pathy.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import UIKit
import SVProgressHUD

extension SVProgressHUD {

    /// 配置全局 HUD 默认样式（App 启动时调用一次）：
    /// - 加载指示器替换为 8-bar 菊花 `LoadingIndicatorView`
    /// - 容器背景 iOS 26+ 用玻璃效果，低版本用 blur
    /// - 指示器距容器四边 16pt
    static func applyPathyStyle() {
        setDefaultStyle(.custom)
        setBackgroundColor(.clear)
        setForegroundColor(.black)

        if #available(iOS 26.0, *) {
            // setHudViewCustomBlurEffect 形参声明为 UIBlurEffect，但实现只是把它赋给
            // UIVisualEffectView.effect，任意 UIVisualEffect 都可用；此处绕过编译期类型检查
            setHudViewCustomBlurEffect(unsafeDowncast(UIGlassEffect(), to: UIBlurEffect.self))
        } else {
            setHudViewCustomBlurEffect(UIBlurEffect(style: .systemMaterial))
        }

        // 指示器 37pt + 四周 16pt 边距 = 69pt；无文字时 SVProgressHUD 会把指示器居中
        setMinimumSize(CGSize(width: 69, height: 69))

        // 通过 KVC 注入私有属性替换默认 ring 指示器；
        // getter 只在类型不匹配时重建，SVIndefiniteAnimatedView 子类可长期驻留
        if let shared = perform(NSSelectorFromString("sharedView"))?.takeUnretainedValue() as? SVProgressHUD {
            shared.setValue(HUDIndefiniteAnimatedView(frame: .zero), forKey: "indefiniteAnimatedView")
        }
    }
}

// MARK: - HUDIndefiniteAnimatedView

/// SVProgressHUD 加载指示器替身：屏蔽父类的 ring 绘制，内嵌 8-bar 菊花
private final class HUDIndefiniteAnimatedView: SVIndefiniteAnimatedView {

    private let indicator = LoadingIndicatorView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(indicator)
        indicator.startAnimating()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // 不调 super：父类会在进入视图层级/布局时创建并布局 ring layer
    override func willMove(toSuperview newSuperview: UIView?) { }

    override func layoutSubviews() {
        indicator.frame = bounds
    }

    /// 覆盖父类同名私有方法（setRadius/setFrame 内部会调用），彻底禁止 ring layer 创建
    @objc private func layoutAnimatedLayer() { }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: 37, height: 37)
    }
}
