//
//  TrialReminderViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import Defaults
import SnapKit

/// 试用提醒页：点击按钮进入付费墙（是否可关闭取决于用户是否购买过）
class TrialReminderViewController: BUDViewController {

	// MARK: - Properties

	var onContinue: (() -> Void)?

	private let imageGuide = UILayoutGuide()

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 28)
		$0.textColor = .textPrimary
		$0.numberOfLines = 0
		$0.textAlignment = .center
		$0.text = "We’ll send you a reminder \nbefore your free trial \nends."
	}

	private lazy var imageView = UIImageView().then {
		$0.image = UIImage(resource: .onboardingReminder)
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

	/// 进入付费墙：购买过的用户可关闭，未购买过强制走订阅
	private func handleContinue() {
		let router = view.window?.bud.router
		let closable = Defaults[.hasSubscribed]
		Task { [weak router, weak self] in
			await router?.open(route: .paywall(closable: closable, root: true), ctx: self?.onContinue)
		}
	}
}
