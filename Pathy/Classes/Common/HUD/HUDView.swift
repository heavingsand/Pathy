//
//  HUDView.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import UIKit
import QuickLayout
import SnapKit

/// HUD 气泡视图:玻璃(iOS 26+)/ blur(低版本)容器
/// - loading:菊花 / error:图标 + 文字 / message:纯文字
final class HUDView: UIView {

    // MARK: - Properties

    /// show/dismiss 淡入淡出时长(全局 HUD 与局部 bud.hud 共用)
    static let fadeDuration: TimeInterval = 0.25

    /// 气泡背景:玻璃/blur 效果
    private lazy var backgroundView: UIVisualEffectView = {
        let view = UIVisualEffectView()
        view.layer.masksToBounds = true
        view.layer.cornerRadius = 14
        return view
    }()

    private lazy var contentView = HUDContentView()

    /// 可见状态下的目标背景效果(applyShown 应用,配合淡入动画触发玻璃 materialize)
    private let visibleEffect: UIVisualEffect = HUDView.bubbleEffect

    /// 是否处于可见状态(以 alpha 的模型值判断,动画进行中同样成立)
    var isVisibleState: Bool { alpha == 1 }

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
        isUserInteractionEnabled = false
        // 初始处于隐藏态,由 show 动画淡入
        alpha = 0
        addSubview(backgroundView)
        // UIVisualEffectView 的内容必须加进 contentView,直接 addSubview 非法
        backgroundView.contentView.addSubview(contentView)

        backgroundView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            // 气泡最小尺寸(37 指示器 + 四周 16pt = 69)
            make.width.height.greaterThanOrEqualTo(69)
        }
        // 内容居中 + 四周 16pt:等值约束负责收拢气泡(优先级低于最小尺寸),≥ 约束兜底防溢出
        contentView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.top.greaterThanOrEqualToSuperview().offset(16)
            make.leading.greaterThanOrEqualToSuperview().offset(16)
            make.top.equalToSuperview().offset(16).priority(.high)
            make.leading.equalToSuperview().offset(16).priority(.high)
        }
    }

    // MARK: - Configure

    /// 切换气泡内容
    func configure(_ content: HUD.Content) {
        contentView.content = content
    }

    // MARK: - Show / Dismiss(动画三态,对齐 SVProgressHUD 的 fadeIn/fadeOutEffects)

    /// show 动画前的准备:从 1.3 倍缩放起步(pop 入场)。
    /// 相对缩放:若正处于淡出中(0.77 倍),×1.3 后回到 ~1,自然续接不再二次放大
    func prepareForShow() {
        guard !isVisibleState else { return }
        transform = transform.scaledBy(x: 1.3, y: 1.3)
    }

    /// 显示态(在 UIView.animate 块中调用):缩放还原 + 应用背景效果 + 内容淡入
    func applyShown() {
        transform = .identity
        backgroundView.effect = visibleEffect
        alpha = 1
    }

    /// 隐藏态(在 UIView.animate 块中调用):气泡缩小 1/1.3 + 内容淡出。
    ///
    /// 与 SVProgressHUD(custom style)一致,淡出**不动 effect**:
    /// - 整体动画 alpha 会让 UIVisualEffectView 的 effect 立即失效(背景先消失);
    /// - effect 置 nil 又会触发 iOS 26 玻璃自带的 dematerialize 系统动画,时长不受本动画控制。
    /// 保持 effect 原样,靠缩小 + 内容淡出呈现消失感,动画结束后整窗移除。
    func applyDismissed() {
        transform = transform.scaledBy(x: 1 / 1.3, y: 1 / 1.3)
        alpha = 0
    }

    // MARK: - Private

    private static var bubbleEffect: UIVisualEffect {
        if #available(iOS 26.0, *) {
            return UIGlassEffect()
        } else {
            return UIBlurEffect(style: .systemMaterial)
        }
    }
}

// MARK: - HUDContentView

/// 气泡内容:loading 菊花 / 错误图标+文字 / 纯文本,借 @QuickLayout 的条件分支自动增删子视图
@QuickLayout
private final class HUDContentView: UIView {

    var content: HUD.Content = .loading {
        didSet { applyContent() }
    }

    private lazy var loadingView = LoadingIndicatorView()

    private lazy var iconView: UIImageView = {
        let view = UIImageView()
        let configuration = UIImage.SymbolConfiguration(pointSize: 22, weight: .medium)
        view.image = UIImage(systemName: "xmark", withConfiguration: configuration)
        view.tintColor = .black
        return view
    }()

    private lazy var statusLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.medium(size: 15)
        label.textColor = .black
        label.textAlignment = .center
        label.numberOfLines = 0
        // 多行文本需要有界宽度才能量出正确的换行高度
        label.preferredMaxLayoutWidth = 220
        return label
    }()

    var body: Layout {
        switch content {
        case .loading:
            loadingView.fixedSize()
        case .error:
            VStack(spacing: 8) {
                iconView.fixedSize()
                statusLabel
								.fixedSize(axis: .vertical)
            }
        case .message:
            statusLabel.fixedSize(axis: .vertical)
        }
    }

    // 外层 SnapKit 依赖 intrinsic 尺寸收拢气泡
    override var intrinsicContentSize: CGSize {
        sizeThatFits(UIView.layoutFittingExpandedSize)
    }

    private func applyContent() {
        switch content {
        case .loading:
            loadingView.startAnimating()
        case .error(let status):
            loadingView.stopAnimating()
            statusLabel.text = status
        case .message(let message):
            loadingView.stopAnimating()
            statusLabel.text = message
        }
        setNeedsLayout()
        invalidateIntrinsicContentSize()
    }
}
