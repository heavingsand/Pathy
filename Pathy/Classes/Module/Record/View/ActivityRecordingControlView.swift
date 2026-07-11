//
//  ActivityRecordingControlView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import QuickLayout

// MARK: - ActivityRecordingControlView

/// 活动记录控制视图（UIKit + QuickLayout）—— 底部按钮卡
///
/// 按 `state` 切换：idle/stopped → 渐变圆形 Start；tracking → 全宽渐变 Pause；
/// paused → Resume(渐变) + Finish(深色)。active 时顶部显示拖动条,高度自适应。
@QuickLayout
final class ActivityRecordingControlView: UIView {

    // MARK: - Public Properties

    /// 追踪状态
    var state: TrackingState = .idle {
        didSet { refresh() }
    }

    /// 定位服务状态
    var locationState: LocationServiceState = .checking {
        didSet { startButton.locationAvailable = locationState.isAvailable }
    }

    /// 回调
    var onStart: (() -> Void)?
    var onPause: (() -> Void)?
    var onResume: (() -> Void)?
    var onStop: (() -> Void)?

    // MARK: - Subviews

    private lazy var grabber: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor(hexString: "#C2C1BB")
        view.layer.cornerRadius = 2.5
        return view
    }()

    private lazy var startButton: StartButtonView = {
        let view = StartButtonView()
        view.onStart = { [weak self] in self?.onStart?() }
        return view
    }()

    private lazy var pauseButton: UIButton = {
        makeControlButton(
            icon: UIImage(systemName: "pause.fill",
                          withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)),
            title: "Pause",
            colors: [
                UIColor(hexString: "#778EFE"),
                UIColor(hexString: "#6665F1")
            ]
        ) { [weak self] in
            self?.onPause?()
        }
    }()

    private lazy var resumeButton: UIButton = {
        makeControlButton(
            icon: UIImage(systemName: "play.fill",
                          withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)),
            title: "Resume",
            colors: [
                UIColor(hexString: "#778EFE"),
                UIColor(hexString: "#6665F1")
            ]
        ) { [weak self] in
            self?.onResume?()
        }
    }()

    private lazy var finishButton: UIButton = {
        let backgroundColor = UIColor(hexString: "#3E3E3E")
        return makeControlButton(
            icon: UIImage(named: "activity-record-finish"),
            title: "Finish",
            colors: [backgroundColor, backgroundColor],
            iconSize: 18
        ) { [weak self] in
            self?.onStop?()
        }
    }()

    // MARK: - Layout

    var body: Layout {
        VStack(spacing: 0) {
            if state.isActive {
                grabber.frame(width: 31, height: 5)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
            controlContent()
                .padding(.horizontal, 24)
                .padding(.top, state.isActive ? 0 : 15)
                .padding(.bottom, safeAreaInsets.bottom)
        }
        .frame(maxWidth: .infinity)
    }

    private func controlContent() -> Element & Layout {
        switch state {
        case .idle, .stopped:
            return startButton.frame(maxWidth: .infinity)
        case .tracking:
            return pauseButton.resizable().frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
                .padding(.bottom, 12)
        case .paused:
            return HStack(spacing: 12) {
                resumeButton.resizable().frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
                finishButton.resizable().frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Initialization

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupAppearance()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupAppearance()
    }

    // MARK: - Sizing

    override var intrinsicContentSize: CGSize {
        return sizeThatFits(CGSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        ))
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
        invalidateIntrinsicContentSize()
    }

    // MARK: - Private

    private func setupAppearance() {
        backgroundColor = .white
        layer.cornerRadius = 20
        layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.1
        layer.shadowRadius = 9.6
        layer.shadowOffset = CGSize(width: 0, height: -3)
        layer.masksToBounds = false
    }

    private func refresh() {
        setNeedsLayout()
        invalidateIntrinsicContentSize()
    }

    private func makeControlButton(
        icon: UIImage?,
        title: String,
        colors: [UIColor],
        iconSize: CGFloat? = nil,
        action: @escaping () -> Void
    ) -> UIButton {
        let backgroundView = DiagonalGradientView()
        backgroundView.setColors(colors)

            let button = UIButton.bud.create(using: .glass().normal { style in
                style.image = resizedControlImage(icon, size: iconSize)?
                    .withTintColor(.white, renderingMode: .alwaysOriginal)
            style.title = title
            style.font = .bud.dmSansSemiBold(size: 14)
            style.textColor = .white
            style.spacing = 8
            style.cornerStyle = .capsule
            style.contentInsets = .zero
            style.customBackgroundView = backgroundView
        })
        button.accessibilityLabel = title
        button.bud.addAction { _ in action() }
				button.bud.addAction(for: .touchDown) { $0.bud.makeImpactHapticEffect() }
        return button
    }

    private func resizedControlImage(_ image: UIImage?, size: CGFloat?) -> UIImage? {
        guard let image, let size, image.size.width > 0, image.size.height > 0 else {
            return image
        }

        let targetSize = CGSize(width: size, height: size)
        return UIGraphicsImageRenderer(size: targetSize).image { _ in
            let scale = min(size / image.size.width, size / image.size.height)
            let drawingSize = CGSize(
                width: image.size.width * scale,
                height: image.size.height * scale
            )
            image.draw(
                in: CGRect(
                    x: (size - drawingSize.width) / 2,
                    y: (size - drawingSize.height) / 2,
                    width: drawingSize.width,
                    height: drawingSize.height
                )
            )
        }
    }

    private func animateControlForeground(_ button: UIButton, alpha: CGFloat) {
        UIView.animate(withDuration: 0.15) {
            button.imageView?.alpha = alpha
            button.titleLabel?.alpha = alpha
        }
    }
}

// MARK: - DiagonalGradientView

/// 对角渐变背景视图（左上 → 右下）
final class DiagonalGradientView: UIView {

    private let gradientLayer = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        gradientLayer.startPoint = CGPoint(x: 0, y: 0)
        gradientLayer.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(gradientLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
        gradientLayer.cornerRadius = bounds.height / 2
    }

    func setColors(_ colors: [UIColor]) {
        gradientLayer.colors = colors.map(\.cgColor)
    }
}

// MARK: - StartButtonView

/// 开始按钮（渐变圆形 + play 图标 + "Start" 文字）
@QuickLayout
final class StartButtonView: UIView {

    var onStart: (() -> Void)?

    /// 定位是否可用（不可用时置灰且不响应点击）
    var locationAvailable: Bool = true {
        didSet { alpha = locationAvailable ? 1.0 : 0.5 }
    }

    private lazy var startButton: UIButton = {
        let button = UIButton.bud.create(using: .prominentGlass().normal({ style in
            style.image = UIImage(systemName: "play.fill",
                                  withConfiguration: UIImage.SymbolConfiguration(pointSize: 28, weight: .semibold))?
                .withTintColor(.white, renderingMode: .alwaysOriginal)
            style.cornerStyle = .capsule
            // 复刻原 iconView.offset(x: 2) 的光学居中：leading 4 使内容中心右移 2pt
            style.contentInsets = .init(top: 0, leading: 4, bottom: 0, trailing: 0)
        }))
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.15
        button.layer.shadowRadius = 7.1
        button.layer.shadowOffset = CGSize(width: 0, height: 3)
        button.layer.shadowPath = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 72, height: 72)).cgPath
        button.bud.addAction { [weak self] _ in
            guard let self, self.locationAvailable else { return }
            self.onStart?()
        }
        return button
    }()

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Start"
        label.font = .bud.dmSansSemiBold(size: 14)
        label.textColor = UIColor(hexString: "#6366F1")
        label.textAlignment = .center
        return label
    }()

    var body: Layout {
        VStack(spacing: 8) {
            startButton.resizable().frame(width: 72, height: 72)
            titleLabel
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handleTap() {
        guard locationAvailable else { return }
        onStart?()
    }
}
