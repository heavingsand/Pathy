//
//  LandingViewController.swift
//  PicSlide
//
//  Created by Pan on 2025/8/29.
//

import Combine
import SnapKit
import UIKit

class LandingViewController: BUDViewController {

	// MARK: - Property
	var onContinue: (() -> Void)?
	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()
		setupUI()
	}

	// MARK: - Setup UI

	private func setupUI() {
		navBar.setBackButtonHidden(true)

		// 全屏背景图（含安全区外）
		view.addSubview(backgroundImageView)
		backgroundImageView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}

		// 底部白色卡片，贴安全区底部，高度由内容自适应
		view.addSubview(cardView)
		cardView.snp.makeConstraints { make in
			make.leading.trailing.equalToSuperview()
			make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
		}
	}

	// MARK: - Lazyload

	/// 背景图片
	private lazy var backgroundImageView: UIImageView = {
		let imageView = UIImageView()
		imageView.image = UIImage(named: "landing-hero")
		imageView.contentMode = .scaleAspectFill
		imageView.clipsToBounds = true
		return imageView
	}()

	/// 底部内容卡片
	private lazy var cardView: OnboardingView = {
		let view = OnboardingView()
		view.onContinue = { [weak self] in
			self?.handleContinue()
		}
		return view
	}()

	// MARK: - Actions

	/// Continue 按钮点击：先登录，登录成功后再进入首页
	private func handleContinue() {
		let router = view.window?.bud.router
		Task { [weak router, weak self] in
			await router?.open(route: .onboarding, ctx: self?.onContinue)
		}
	}
}
