//
//  OnboardingStepViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit

/// 步骤页基类：Pageboy 内嵌子页（无需 BUDViewController 的导航栏/键盘机制），
/// 持有步骤模型与标题/副标题样式，接收父控制器下发的底部覆盖层高度
class OnboardingStepViewController: UIViewController {

	// MARK: - Properties

	let step: OnboardingStep

	/// 屏幕底部到 Continue 按钮顶部的距离，父控制器布局完成后下发
	var bottomOverlayHeight: CGFloat = 0 {
		didSet {
			guard bottomOverlayHeight != oldValue, isViewLoaded else { return }
			bottomOverlayHeightDidChange()
		}
	}

	private(set) lazy var titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 28)
		$0.textColor = .textPrimary
		$0.numberOfLines = 0
		$0.textAlignment = .center
		$0.text = step.title
	}

	private(set) lazy var subtitleLabel = UILabel().then {
		$0.font = .bud.roman(size: 15)
		$0.textColor = UIColor(hexString: "6E6E73")
		$0.numberOfLines = 0
		$0.textAlignment = .center
		$0.text = step.subtitle
	}

	// MARK: - Lifecycle

	init(step: OnboardingStep) {
		self.step = step
		super.init(nibName: nil, bundle: nil)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		view.backgroundColor = .white
	}

	/// bottomOverlayHeight 变化回调（仅视图已加载时触发），子类更新相关约束
	func bottomOverlayHeightDidChange() { }
}
