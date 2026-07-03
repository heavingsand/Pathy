//
//  OnboardingViewController.swift
//  PicSlide
//
//  Created by Pan on 2025/8/29.
//

import Combine
import SnapKit
import UIKit
import SVProgressHUD

class OnboardingViewController: BaseViewController {

	// MARK: - Property

	/// 继续事件发布者
	private let viewModel = WelcomeViewModel()
	/// 是否正在登录中，防止重复点击 Continue 触发并发请求
	private var isLoggingIn = false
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
		imageView.image = UIImage(named: "welcome_start_back")
		imageView.contentMode = .scaleAspectFill
		imageView.clipsToBounds = true
		return imageView
	}()
	/// 前往首页
	func gotoHomePage() {
		// 标记已经完成引导
		viewModel.setHasGuideBefore()
		let router = view.window?.bud.router
		Task { [weak router] in
			await router?.open(url: Route.home.url)
		}
	}
	/// 底部内容卡片
	private lazy var cardView: WelcomeStartView = {
		let view = WelcomeStartView()
		view.onContinue = { [weak self] in
			self?.handleContinue()
		}
		return view
	}()

	// MARK: - Actions

	/// Continue 按钮点击：先登录，登录成功后再进入首页
	private func handleContinue() {
		guard !isLoggingIn else { return }
		isLoggingIn = true
		Task { [weak self] in
			await self?.performLogin()
		}
	}

	@MainActor
	private func performLogin() async {
		defer { isLoggingIn = false }
		do {
			try await viewModel.login()
			gotoHomePage()
		} catch {
			SVProgressHUD.showError(withStatus: error.localizedDescription)
		}
	}
}
