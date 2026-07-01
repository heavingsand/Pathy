//
//  WelcomeStartView.swift
//  Pathy
//
//  Created by Pan on 2025/12/10.
//

import UIKit
import QuickLayout

// MARK: - WelcomeStartView

/// 欢迎页底部白色卡片（UIKit + QuickLayout）—— Welcome 文案 + Continue 按钮 + 协议文案
@QuickLayout
final class WelcomeStartView: UIView {

    // MARK: - Public

    /// 继续按钮点击回调
    var onContinue: (() -> Void)?

    /// 隐私政策点击回调
    var onPrivacyPolicyTapped: (() -> Void)?

    /// 用户协议点击回调
    var onTermsOfServiceTapped: (() -> Void)?

    // MARK: - Subviews

    private lazy var welcomeLabel: UILabel = {
        let label = UILabel()
        label.text = "Welcome to Pathy"
        label.font = .bud.dmSansBold(size: 32)
        label.textColor = .black
        label.textAlignment = .center
        return label
    }()

    private lazy var continueButton: GradientButton = {
        let button = GradientButton()
        button.setTitle("Continue", for: .normal)
        button.setTitleColor(.white, for: .normal)
			button.titleLabel?.font = .bud
				.heavyAvenir(size: 18)
        button.addTarget(self, action: #selector(handleContinue), for: .touchUpInside)
        return button
    }()

    /// 链接高亮色（accentColor 资源）
	private let linkColor = UIColor.tintColor

    private lazy var agreementLabel: UILabel = {
        let label = UILabel()
        label.numberOfLines = 0
        label.textAlignment = .center
        label.isUserInteractionEnabled = true
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleAgreementTap(_:)))
        label.addGestureRecognizer(tap)
        return label
    }()

    // MARK: - Layout

    var body: Layout {
        VStack(spacing: 0) {
            welcomeLabel
						.fixedSize(axis: .vertical)
                .padding(.bottom, 50)
            continueButton
							.resizable()
                .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
                .padding(.horizontal, 15)
                .padding(.bottom, 8)
						agreementLabel
							.resizable()
							.fixedSize(axis: .vertical)
							.frame(maxWidth: .infinity)
							.padding(.horizontal, 50)
							.padding(.bottom, 2)
        }
    }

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
        backgroundColor = .white
        agreementLabel.attributedText = makeAgreementText()
    }

    // MARK: - Sizing

    override var intrinsicContentSize: CGSize {
			let fitted = sizeThatFits(UIView.layoutFittingExpandedSize)
			return CGSize(width: UIView.noIntrinsicMetric, height: fitted.height)
    }

    // MARK: - Private

    /// 构造协议富文本：整体黑色居中，"Privacy Policy" / "Terms of Service" 高亮且可点
    private func makeAgreementText() -> NSAttributedString {
        let fullText = "By continuing, you agree to our Privacy Policy and Terms of Service."
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center

        let attributed = NSMutableAttributedString(
            string: fullText,
            attributes: [
                .font: UIFont.bud.romanAvenir(size: 12),
                .foregroundColor: UIColor.black,
                .paragraphStyle: paragraph
            ]
        )

				let links: [(text: String, url: URL)] = [
					("Privacy Policy", Route.privacyPolicy.url),
					("Terms of Service", Route.termOfService.url)
        ]
        for link in links {
            let range = (fullText as NSString).range(of: link.text)
            guard range.location != NSNotFound else { continue }
            attributed.addAttributes([
                .foregroundColor: linkColor,
								.link: link.url
            ], range: range)
        }
        return attributed
    }

    // MARK: - Actions

    @objc private func handleContinue() {
        onContinue?()
    }

    @objc private func handleAgreementTap(_ gesture: UITapGestureRecognizer) {
        guard let url = link(at: gesture.location(in: agreementLabel)) else { return }
        // 交由 SceneDelegate 的 openURLContexts → Router 统一处理
        UIApplication.shared.open(url)
    }

    /// 命中测试：返回点击处字符所带的 link URL
    private func link(at point: CGPoint) -> URL? {
        guard let attributedText = agreementLabel.attributedText, attributedText.length > 0 else { return nil }

        let textStorage = NSTextStorage(attributedString: attributedText)
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(size: agreementLabel.bounds.size)
        textContainer.lineFragmentPadding = 0
        textContainer.maximumNumberOfLines = agreementLabel.numberOfLines
        textContainer.lineBreakMode = agreementLabel.lineBreakMode
        layoutManager.addTextContainer(textContainer)
        textStorage.addLayoutManager(layoutManager)

        // 文本在 label 内垂直居中，修正 y 偏移
        let usedRect = layoutManager.usedRect(for: textContainer)
        let yOffset = max(0, (agreementLabel.bounds.height - usedRect.height) / 2)
        let locationInText = CGPoint(x: point.x, y: point.y - yOffset)

        let index = layoutManager.characterIndex(
            for: locationInText,
            in: textContainer,
            fractionOfDistanceBetweenInsertionPoints: nil
        )
        guard index < attributedText.length else { return nil }
        return attributedText.attribute(.link, at: index, effectiveRange: nil) as? URL
    }

}

// MARK: - GradientButton

/// 水平渐变胶囊按钮（圆角随高度自适应为胶囊）
final class GradientButton: UIButton {

    private let gradientLayer = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        gradientLayer.colors = [
            UIColor(hexString: "#778EFE").cgColor,
            UIColor(hexString: "#6665F1").cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        layer.insertSublayer(gradientLayer, at: 0)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
        gradientLayer.cornerRadius = bounds.height / 2
        layer.cornerRadius = bounds.height / 2
        layer.masksToBounds = true
    }
}
