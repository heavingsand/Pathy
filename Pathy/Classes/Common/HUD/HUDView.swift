//
//  HUDView.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import UIKit
import QuickLayout
import SnapKit

/// HUD 气泡视图:
/// - loading / error:玻璃(iOS 26+)/ blur(低版本)容器
/// - message:暗色纯文本 toast(对齐原 ToastView 样式)
final class HUDView: UIView {

    // MARK: - Properties

    /// 气泡背景:loading/error 显示玻璃/blur 效果,message 时清空 effect 改用纯色深底
    private lazy var backgroundView: UIVisualEffectView = {
        let view = UIVisualEffectView()
        view.layer.masksToBounds = true
        return view
    }()

    private lazy var contentView = HUDContentView()

    /// loading/error 模式下气泡的最小尺寸(37 指示器 + 四周 16pt = 69)
    private var minSizeConstraint: Constraint?

    /// 可见状态下的目标背景效果/颜色(由 configure 记录,applyShown 应用)
    private var visibleEffect: UIVisualEffect?
    private var visibleBackgroundColor: UIColor = .clear

    /// 气泡模式(loading/error)带缩放 pop 动画,message 纯淡入淡出
    private var isBubble = true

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
            minSizeConstraint = make.width.height.greaterThanOrEqualTo(69).constraint
        }
    }

    // MARK: - Configure

    /// 按内容切换气泡外观与内边距(背景效果只记录目标值,由 applyShown 应用)
    func configure(_ content: HUD.Content) {
        contentView.content = content

        switch content {
        case .loading, .error:
            isBubble = true
            visibleEffect = Self.bubbleEffect
            visibleBackgroundColor = .clear
            backgroundView.layer.cornerRadius = 14
            minSizeConstraint?.activate()
            remakeContentConstraints(horizontalInset: 16, verticalInset: 16)
        case .message:
            isBubble = false
            visibleEffect = nil
            visibleBackgroundColor = UIColor(hexString: "#000000", alpha: 0.4)
            backgroundView.layer.cornerRadius = 16
            minSizeConstraint?.deactivate()
            remakeContentConstraints(horizontalInset: 40, verticalInset: 6)
        }
    }

    // MARK: - Show / Dismiss(动画三态,对齐 SVProgressHUD 的 fadeIn/fadeOutEffects)

    /// show 动画前的准备:气泡模式从 1.3 倍缩放起步(pop 入场)。
    /// 相对缩放:若正处于淡出中(0.77 倍),×1.3 后回到 ~1,自然续接不再二次放大
    func prepareForShow() {
        guard !isVisibleState else { return }
        if isBubble {
            transform = transform.scaledBy(x: 1.3, y: 1.3)
        }
    }

    /// 显示态(在 UIView.animate 块中调用):缩放还原 + 应用背景效果 + 内容淡入
    func applyShown() {
        transform = .identity
        backgroundView.effect = visibleEffect
        backgroundView.backgroundColor = visibleBackgroundColor
        alpha = 1
    }

    /// 隐藏态(在 UIView.animate 块中调用):气泡缩小 1/1.3 + 背景色清空 + 内容淡出。
    ///
    /// 与 SVProgressHUD(custom style)一致,淡出**不动 effect**:
    /// - 整体动画 alpha 会让 UIVisualEffectView 的 effect 立即失效(背景先消失);
    /// - effect 置 nil 又会触发 iOS 26 玻璃自带的 dematerialize 系统动画,时长不受本动画控制。
    /// 保持 effect 原样,靠缩小 + 内容淡出呈现消失感,动画结束后整窗移除。
    func applyDismissed() {
        if isBubble {
            transform = transform.scaledBy(x: 1 / 1.3, y: 1 / 1.3)
        }
        alpha = 0
    }

    // MARK: - Private

    /// 内容居中 + 四周边距:等值约束负责收拢气泡(优先级低于最小尺寸),≥ 约束兜底防溢出
    private func remakeContentConstraints(horizontalInset: CGFloat, verticalInset: CGFloat) {
        contentView.snp.remakeConstraints { make in
            make.center.equalToSuperview()
            make.top.greaterThanOrEqualToSuperview().offset(verticalInset)
            make.leading.greaterThanOrEqualToSuperview().offset(horizontalInset)
            make.top.equalToSuperview().offset(verticalInset).priority(.high)
            make.leading.equalToSuperview().offset(horizontalInset).priority(.high)
        }
    }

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
        label.font = .bud.mediumAvenir(size: 15)
        label.textColor = .black
        label.textAlignment = .center
        label.numberOfLines = 0
        // 多行文本需要有界宽度才能量出正确的换行高度
        label.preferredMaxLayoutWidth = 220
        return label
    }()

    private lazy var messageLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.regularAvenir(size: 14)
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 0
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
                statusLabel.fixedSize()
            }
        case .message:
            messageLabel.fixedSize()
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
            messageLabel.text = message
        }
        setNeedsLayout()
        invalidateIntrinsicContentSize()
    }
}
