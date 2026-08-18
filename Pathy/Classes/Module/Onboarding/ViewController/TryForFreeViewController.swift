//
//  TryForFreeViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import SnapKit

/// 免费试用引导页：引导完成后展示，点击按钮进入试用提醒页
class TryForFreeViewController: BUDViewController {

	// MARK: - Properties

	var onContinue: (() -> Void)?

	private let imageGuide = UILayoutGuide()

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 28)
		$0.textColor = .textPrimary
		$0.numberOfLines = 0
		$0.textAlignment = .center
		$0.text = "We want you to \ntry Pathloop for free."
	}

	private lazy var imageView = UIImageView().then {
		$0.image = UIImage(resource: .onboardingTryFree)
		$0.contentMode = .scaleAspectFit
	}

	private lazy var actionButton = UIButton.bud.create(
		using: .prominentGlass().normal { style in
			style.title = "Try for free"
			style.font = .bud.heavy(size: 18)
			style.cornerStyle = .capsule
		}
	).then {
		$0.bud.addAction(for: .touchDown) { $0.bud.makeImpactHapticEffect() }
		$0.bud.addAction { [weak self] _ in self?.handleContinue() }
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	private func commonInit() {
		navBar.setBackButtonHidden(true)
		addSubviews()
		layoutSubviews()
	}

	// MARK: - Setup

	private func addSubviews() {
		view.addLayoutGuide(imageGuide)
		view.addSubview(titleLabel)
		view.addSubview(imageView)
		view.addSubview(actionButton)
	}

	private func layoutSubviews() {
		titleLabel.snp.makeConstraints { make in
			make.top.equalTo(view.safeAreaLayoutGuide).offset(20)
			make.left.right.equalTo(view.safeAreaLayoutGuide).inset(15)
		}
		actionButton.snp.makeConstraints { make in
			make.leading.trailing.equalToSuperview().inset(15)
			make.height.equalTo(46)
			make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-42)
		}
		imageGuide.snp.makeConstraints { make in
			make.top.equalTo(titleLabel.snp.bottom)
			make.bottom.equalTo(actionButton.snp.top)
			make.leading.trailing.equalTo(view.safeAreaLayoutGuide)
		}
		imageView.snp.makeConstraints { make in
			make.centerX.equalTo(imageGuide)
			make.centerY.equalTo(imageGuide).offset(-40)
			make.width.equalToSuperview()
		}
	}

	// MARK: - Actions

	private func handleContinue() {
		let router = view.window?.bud.router
		Task { [weak router, weak self] in
			await router?.open(route: .trialReminder, ctx: self?.onContinue)
		}
	}
}
