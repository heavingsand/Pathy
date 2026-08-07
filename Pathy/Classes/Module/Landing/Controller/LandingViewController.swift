//
//  LandingViewController.swift
//  PicSlide
//
//  Created by Pan on 2025/8/29.
//

import SnapKit
import UIKit

/// 欢迎页（原引导第一页样式）：顶部满宽底图 + 标题副标题 + Continue + 协议文案
class LandingViewController: BUDViewController {

	// MARK: - Property

	var onContinue: (() -> Void)?

	/// 链接高亮色（accentColor 资源）
	private let linkColor = UIColor.tintColor

	/// 协议链接跳走再返回会重复触发 viewDidAppear，曝光只报一次
	private var hasTrackedExposure = false

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()
		setupUI()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		guard !hasTrackedExposure else { return }
		hasTrackedExposure = true
		AnalyticService.shared.track(event: .landingPageView)
	}

	// MARK: - Setup UI

	private func setupUI() {
		navBar.setBackButtonHidden(true)
		view.backgroundColor = .white

		view.addSubview(imageView)
		view.addSubview(titleLabel)
		view.addSubview(subtitleLabel)
		view.addSubview(continueButton)
		view.addSubview(agreementLabel)

		imageView.snp.makeConstraints { make in
			make.top.leading.trailing.equalToSuperview()
			if let image = imageView.image, image.size.width > 0 {
				make.height.equalTo(imageView.snp.width)
					.multipliedBy(image.size.height / image.size.width)
			}
		}
		agreementLabel.snp.makeConstraints { make in
			make.leading.trailing.equalToSuperview().inset(50)
			make.bottom.equalTo(view.safeAreaLayoutGuide)
		}
		continueButton.snp.makeConstraints { make in
			make.leading.trailing.equalToSuperview().inset(15)
			make.height.equalTo(46)
			make.bottom.equalTo(agreementLabel.snp.top).offset(-16)
		}
		subtitleLabel.snp.makeConstraints { make in
			make.centerX.equalTo(view.safeAreaLayoutGuide)
			make.bottom.equalTo(continueButton.snp.top).offset(-40)
		}
		titleLabel.snp.makeConstraints { make in
			make.centerX.equalToSuperview()
			make.bottom.equalTo(subtitleLabel.snp.top).offset(-10)
		}
	}

	// MARK: - Lazyload

	/// 顶部满宽底图，按图片比例自适应高度
	private lazy var imageView = UIImageView().then {
		$0.image = UIImage(resource: .onboardingStep1)
		$0.contentMode = .scaleAspectFill
		$0.clipsToBounds = true
	}

	private lazy var titleLabel = UILabel().then {
		$0.text = "Track every drive"
		$0.font = .bud.heavy(size: 28)
		$0.textColor = .textPrimary
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	private lazy var subtitleLabel = UILabel().then {
		$0.text = "Route, speed, and time — recorded \nautomatically."
		$0.font = .bud.roman(size: 15)
		$0.textColor = UIColor(hexString: "6E6E73")
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	private lazy var continueButton = UIButton.bud.create(
		using: .prominentGlass().normal { style in
			style.title = "Continue"
			style.font = .bud.heavy(size: 18)
			style.cornerStyle = .capsule
		}
	).then {
		$0.bud.addAction(for: .touchDown) { $0.bud.makeImpactHapticEffect() }
		$0.bud.addAction { [weak self] _ in self?.handleContinue() }
	}

	private lazy var agreementLabel = UILabel().then {
		$0.numberOfLines = 0
		$0.textAlignment = .center
		$0.isUserInteractionEnabled = true
		$0.attributedText = makeAgreementText()
		$0.addGestureRecognizer(
			UITapGestureRecognizer(target: self, action: #selector(handleAgreementTap(_:)))
		)
	}

	// MARK: - Actions

	/// Continue 按钮点击：先登录，登录成功后再进入首页
	private func handleContinue() {
		let router = view.window?.bud.router
		Task { [weak router, weak self] in
			await router?.open(route: .onboarding, ctx: self?.onContinue)
		}
	}

	@objc private func handleAgreementTap(_ gesture: UITapGestureRecognizer) {
		guard let url = link(at: gesture.location(in: agreementLabel)) else {
			return
		}
		// 交由 SceneDelegate 的 openURLContexts → Router 统一处理
		UIApplication.shared.open(url)
	}

	// MARK: - Private

	/// 构造协议富文本：整体黑色居中，"Privacy Policy" / "Terms of Service" 高亮且可点
	private func makeAgreementText() -> NSAttributedString {
		let fullText =
			"By continuing, you agree to our Privacy Policy and Terms of Service."
		let paragraph = NSMutableParagraphStyle()
		paragraph.alignment = .center

		let attributed = NSMutableAttributedString(
			string: fullText,
			attributes: [
				.font: UIFont.bud.roman(size: 12),
				.foregroundColor: UIColor.black,
				.paragraphStyle: paragraph,
			]
		)

		let links: [(text: String, url: URL)] = [
			("Privacy Policy", Route.privacyPolicy.url),
			("Terms of Service", Route.termOfService.url),
		]
		for link in links {
			let range = (fullText as NSString).range(of: link.text)
			guard range.location != NSNotFound else { continue }
			attributed.addAttributes(
				[
					.foregroundColor: linkColor,
					.link: link.url,
				],
				range: range
			)
		}
		return attributed
	}

	/// 命中测试：返回点击处字符所带的 link URL
	private func link(at point: CGPoint) -> URL? {
		guard let attributedText = agreementLabel.attributedText,
			attributedText.length > 0
		else { return nil }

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
		return attributedText.attribute(.link, at: index, effectiveRange: nil)
			as? URL
	}
}
