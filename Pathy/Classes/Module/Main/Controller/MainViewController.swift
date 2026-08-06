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
		case add = 2
		case trends = 3
		case profile = 4
	}

	// MARK: - Properties

	/// 进程级标记：Tab 根控制器每次冷启动只上报一次进入首页
	private static var hasTrackedEnterLobby = false

	private let homeViewController = HomeViewController()

	/// 添加 tab 的占位控制器（永不显示，选中被 delegate 拦截）
	private let addPlaceholderViewController = UIViewController()

	/// 中间加号按钮：tab item 只能显示裸图标，圆形背景 + 阴影用
	/// 原首页悬浮按钮的 prominentGlass 样式（iOS 26 为 Liquid Glass，
	/// 以下降级渐变）覆盖在占位 tab 位置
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
			self?.handleAddTapped()
		}
	}

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()

		delegate = self
		setupTabs()
		setupAddButton()
		setupLegacyAppearanceIfNeeded()
		trackEnterLobbyIfNeeded()
	}

	/// 覆盖「直接冷启进首页」与「走完引导 → 付费墙 → 进首页」两条路径
	private func trackEnterLobbyIfNeeded() {
		guard !Self.hasTrackedEnterLobby else { return }
		Self.hasTrackedEnterLobby = true
		AnalyticService.shared.track(event: .enterLobby)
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

		// 占位 tab 只留空位，加号图标由悬浮按钮呈现
		addPlaceholderViewController.tabBarItem = UITabBarItem(
			title: nil,
			image: nil,
			selectedImage: nil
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

		viewControllers = [homeNav, mapNav, addPlaceholderViewController, trendsNav, profileNav]
		if #available(iOS 18.0, *) {
			self.mode = .tabSidebar
		}
	}

	/// 中间加号悬浮按钮：盖在占位 tab 上方，所有版本统一
	private func setupAddButton() {
		tabBar.addSubview(addButton)
		addButton.snp.makeConstraints { make in
			make.centerX.equalToSuperview()
			make.top.equalToSuperview().offset(4)
			make.width.height.equalTo(50)
		}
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

	/// 达人包弹二选一菜单，商店包直接走原记录流程
	private func handleAddTapped() {
		if SubscriptionManager.isExpert {
			presentExpertAddMenu()
		} else {
			startAddRecordFlow()
		}
	}

	/// 达人包专属：真实记录 / 模拟行程生成 二选一
	private func presentExpertAddMenu() {
		let actionColor = UIColor(red: 0, green: 0.48, blue: 1, alpha: 1)
		presentHomeMenu(actions: [
			ActionSheetAction(title: "Record a Drive", textColor: actionColor) { [weak self] in
				self?.startAddRecordFlow()
			},
			ActionSheetAction(title: "Generate Trip", textColor: actionColor) { [weak self] in
				guard let self else { return }
				Task { await self.view.window?.bud.router?.open(route: .generateActivity) }
			},
			ActionSheetAction(title: "Cancel", style: .cancel, textColor: UIColor(hexString: "#8F8F8F")),
		])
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

// MARK: - UITabBarControllerDelegate

extension MainViewController: UITabBarControllerDelegate {

	func tabBarController(
		_ tabBarController: UITabBarController,
		shouldSelect viewController: UIViewController
	) -> Bool {
		guard viewController === addPlaceholderViewController else {
			return true
		}
		// 添加 tab 无对应页面：不切换选中态，直接走添加流程
		handleAddTapped()
		return false
	}

}
