//
//  BUDWelcomeStartViewController.swift
//  PicSlide
//
//  Created by Pan on 2025/8/29.
//

import UIKit
import Combine
import SnapKit

class WelcomeStartViewController: BaseViewController {

    // MARK: - Property

    /// 继续事件发布者
    let continuePublisher = PassthroughSubject<Void, Never>()
	private let viewModel = WelcomeViewModel()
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
				
//			if #available(iOS 17.0, *) {
//				let router = traitCollection.router
//				Task { [weak router] in
//					await router?.open(url: Route.home.url)
//				}
//				return
//			}
			let router = view.window?.bud.router
			Task { [weak router] in
				await router?.open(url: Route.home.url)
			}
			
		}
    /// 底部内容卡片
    private lazy var cardView: WelcomeStartView = {
        let view = WelcomeStartView()
        view.onContinue = { [weak self] in
					self?.gotoHomePage()
        }
        view.onPrivacyPolicyTapped = {
            WebAide.showPrivacyPolicy()
        }
        view.onTermsOfServiceTapped = {
            WebAide.showTermOfService()
        }
        return view
    }()

}
