//
//  MainViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import SnapKit
import UIKit

/// Trends 专用导航容器。
/// Why: `BUDNavigator` 在 `.push` / `.auto` 转场前会按类名匹配根 TabBar 的
/// 子控制器做 tab 复用，home 与 trends 两个 tab 不能都是裸 `NavigationController`，
/// 否则命中会被首个 tab（home）吃掉（同 `_LandingNavigationController`）。
private final class TrendsNavigationController: NavigationController {}

/// Profile 专用导航容器，理由同 `TrendsNavigationController`。
private final class ProfileNavigationController: NavigationController {}

/// Map 专用导航容器，理由同 `TrendsNavigationController`。
private final class MapNavigationController: NavigationController {}

final class MainViewController: UITabBarController {

	// MARK: - Tab Index

	private enum TabIndex: Int {
		case home = 0
		case map = 1
		case trends = 2
		case profile = 3
	}

	// MARK: - Properties

	private let homeViewController = HomeViewController()

	/// 加号按钮到底边的约束（偏移量随 tabBar 高度在布局期更新）
	private var addButtonBottomConstraint: Constraint?

	/// 加号按钮：悬浮在 tabBar 右上方，圆形背景 + 阴影用
	/// 原首页悬浮按钮的 prominentGlass 样式（iOS 26 为 Liquid Glass，
	/// 以下降级渐变）
	private lazy var addButton = UIButton.bud.create(
		using: .prominentGlass().normal({ style in
			style.image = .homeAdd
			style.cornerStyle = .capsule
		})
	).then {
		$0.layer.shadowColor =
			UIColor(red: 0, green: 0, blue: 0, alpha: 0.25).cgColor
		$0.layer.shadowOpacity = 1
		$0.layer.shadowRadius = 6.5
		$0.layer.shadowOffset = .zero
		$0.layer.shadowPath = UIBezierPath(
			ovalIn: CGRect(x: 0, y: 0, width: 50, height: 50)
		).cgPath
		$0.bud.addAction { [weak self] _ in
			self?.startAddRecordFlow()
		}
	}

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()

		setupTabs()
		setupAddButton()
		setupLegacyAppearanceIfNeeded()
	}

	// MARK: - Setup

	private func setupTabs() {
		let homeNav = NavigationController(rootViewController: homeViewController)
		homeNav.tabBarItem = UITabBarItem(
			title: "Home",
			image: .mainTabHome,
			selectedImage: .mainTabHomeActive
		)

		let mapNav = MapNavigationController(
			rootViewController: MapViewController()
		)
		mapNav.tabBarItem = UITabBarItem(
			title: "Map",
			image: .mainTabMap,
			selectedImage: .mainTabMapActive
		)

		let trendsNav = TrendsNavigationController(
			rootViewController: TrendsViewController()
		)
		trendsNav.tabBarItem = UITabBarItem(
			title: "Trends",
			image: .mainTabTrends,
			selectedImage: .mainTabTrendsActive
		)

		let profileNav = ProfileNavigationController(
			rootViewController: ProfileViewController()
		)
		profileNav.tabBarItem = UITabBarItem(
			title: "Profile",
			image: .mainTabProfile,
			selectedImage: .mainTabProfileActive
		)

		viewControllers = [homeNav, mapNav, trendsNav, profileNav]
		if #available(iOS 18.0, *) {
			self.mode = .tabSidebar
		}
	}

	/// 加号悬浮按钮：悬浮在 tabBar 右上方，所有版本统一。
	/// 不直接约束到 tabBar：`hidesBottomBarWhenPushed` 转场中 tabBar 是 frame 布局，
	/// 布局解算若读到隐藏/转场中间态的 frame，按钮会被钉在错误位置
	/// （iOS 26 以下 pop 回一级页面时跑到屏幕顶部）。改为钉在 view 底部，
	/// 偏移量按 tabBar 高度（隐藏时 bounds 不变）在 `viewDidLayoutSubviews` 更新。
	private func setupAddButton() {
		view.addSubview(addButton)
		addButton.snp.makeConstraints { make in
			addButtonBottomConstraint = make.bottom.equalToSuperview().constraint
			make.right.equalToSuperview().offset(-15)
			make.width.height.equalTo(50)
		}
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		addButtonBottomConstraint?.update(offset: -(tabBar.bounds.height + 20))
	}

	/// iOS 26 以下无 Liquid Glass：tab bar 用白色不透明背景 + 外阴影
	private func setupLegacyAppearanceIfNeeded() {
		guard #unavailable(iOS 26.0) else { return }

		let appearance = UITabBarAppearance()
		appearance.configureWithOpaqueBackground()
		appearance.backgroundColor = .white
		// 去掉系统默认的顶部分割线，只保留自定义阴影
		appearance.shadowColor = .clear
		tabBar.standardAppearance = appearance
		tabBar.scrollEdgeAppearance = appearance

		tabBar.layer.shadowColor = UIColor.black.cgColor
		tabBar.layer.shadowOpacity = 0.1
		tabBar.layer.shadowRadius = 3.4
		tabBar.layer.shadowOffset = .zero
	}

	/// 加号按钮仅在各 tab 的一级页面显示：push 进下级页面随转场淡出，
	/// pop 回一级页面随转场淡入（由 `NavigationController` 的 willShow 委托触发）
	func updateAddButtonVisibility(animated: Bool) {
		let targetAlpha: CGFloat = isSelectedTabAtRoot ? 1 : 0
		guard addButton.alpha != targetAlpha else { return }

		let apply = { self.addButton.alpha = targetAlpha }
		guard animated else {
			apply()
			return
		}
		if let coordinator = selectedViewController?.transitionCoordinator {
			coordinator.animate(alongsideTransition: { _ in apply() }) { [weak self] _ in
				// 交互式返回可能中途取消，转场结束后按真实栈深度校正
				guard let self else { return }
				addButton.alpha = isSelectedTabAtRoot ? 1 : 0
			}
		} else {
			UIView.animate(withDuration: 0.25, animations: apply)
		}
	}

	/// 当前选中 tab 的导航栈是否处于一级页面
	private var isSelectedTabAtRoot: Bool {
		guard let nav = selectedViewController as? UINavigationController else {
			return true
		}
		return nav.viewControllers.count <= 1
	}

	/// 添加记录流程：付费墙 → 全屏 present 地图页（不切换选中 tab）
	private func startAddRecordFlow() {
		Task { [weak self] in
			guard let self else { return }
			// 非会员先过付费墙，订阅成功才继续记录
			guard await Paywall.tryPass(from: self) else { return }
			await view.window?.bud.router?.open(route: .map)
		}
	}

}
