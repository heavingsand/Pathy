//
//  OnboardingViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import Combine
import StoreKit
import Defaults
import Pageboy
import SnapKit

/// 新手引导容器：Pageboy 7 步分页 + 固定覆盖层（Continue 按钮与分页圆点）。
/// 前进只能点 Continue（数据源只报到当前页，前方页面不存在，前滑无效）；
/// 允许回滑，回滑后前方页面重新锁定。location 页需授权定位后 Continue 才放行；
/// ready 页登录成功后置 hasCompletedOnboarding；达人包直接完成，普通包沿 ctx 链进入 TryForFree
class OnboardingViewController: BUDViewController {

	// MARK: - Properties

	var onContinue: (() -> Void)?

	private let selection = OnboardingSelection()
	private var cancellables = Set<AnyCancellable>()
	/// 数据源当前放开的页数（最后一页即当前页，保证无法前滑）
	private var unlockedPageCount = 1
	private var hasRequestedReview = false
	private var isLoggingIn = false
	private var lastOverlayHeight: CGFloat = 0

	private enum Metrics {
		static let buttonHeight: CGFloat = 46
		static let buttonHorizontalInset: CGFloat = 15
		static let buttonToIndicatorGap: CGFloat = 18
		static let indicatorBottomInset: CGFloat = 17
	}

	private var currentStep: OnboardingStep {
		OnboardingStep(rawValue: pageboy.currentIndex ?? 0) ?? .journey
	}

	private lazy var pageboy = PageboyViewController().then {
		$0.bounces = false
		$0.delegate = self
		$0.dataSource = self
	}

	private lazy var stepViewControllers: [OnboardingStepViewController] =
		OnboardingStep.allCases.map { step in
			switch step {
			case .vehicle: return OnboardingVehicleStepViewController(selection: selection)
			case .unit: return OnboardingUnitStepViewController(selection: selection)
			default: return OnboardingImageStepViewController(step: step)
			}
		}

	private lazy var continueButton = UIButton.bud.create(
		using: .prominentGlass().normal { style in
			style.title = OnboardingStep.journey.buttonTitle
			style.font = .bud.heavy(size: 18)
			style.cornerStyle = .capsule
		}
	).then {
		$0.bud.addAction(for: .touchDown) { $0.bud.makeImpactHapticEffect() }
		$0.bud.addAction { [weak self] _ in self?.handleContinueTap() }
	}

	private lazy var pageIndicator = OnboardingPageIndicatorView(
		numberOfPages: OnboardingStep.allCases.count
	)

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		// 覆盖层高度（屏幕底部到按钮顶部）下发给步骤页做内容布局，跨层级不做约束
		let overlayHeight = view.bounds.height - continueButton.frame.minY
		guard overlayHeight > 0, overlayHeight != lastOverlayHeight else { return }
		lastOverlayHeight = overlayHeight
		stepViewControllers.forEach { $0.bottomOverlayHeight = overlayHeight }
	}

	// MARK: - Setup

	private func addSubviews() {
		addChild(pageboy)
		view.addSubview(pageboy.view)
		pageboy.didMove(toParent: self)
		view.addSubview(continueButton)
		view.addSubview(pageIndicator)
	}

	private func layoutSubviews() {
		pageboy.view.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		pageIndicator.snp.makeConstraints { make in
			make.centerX.equalToSuperview()
			make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-Metrics.indicatorBottomInset)
		}
		continueButton.snp.makeConstraints { make in
			make.leading.trailing.equalToSuperview().inset(Metrics.buttonHorizontalInset)
			make.height.equalTo(Metrics.buttonHeight)
			make.bottom.equalTo(pageIndicator.snp.top).offset(-Metrics.buttonToIndicatorGap)
		}
	}

	private func configure() {
		navBar.setBackButtonHidden(true)
		observeLocationAuthorization()
	}

	// MARK: - Actions

	private func handleContinueTap() {
		switch currentStep {
		case .location:
			handleLocationContinue()
		case .ready:
			handleFinish()
		default:
			advanceToNextStep()
		}
	}

	/// 前进一页：先解锁（插入）下一页再滚动——前滑被数据源锁死，前进只能经此路径
	private func advanceToNextStep() {
		let nextIndex = (pageboy.currentIndex ?? 0) + 1
		guard nextIndex < stepViewControllers.count else { return }
		if nextIndex < unlockedPageCount {
			pageboy.scrollToPage(.at(index: nextIndex), animated: true)
		} else {
			unlockedPageCount = nextIndex + 1
			pageboy.insertPage(at: nextIndex, then: .scrollToUpdate)
		}
	}

	/// 收缩数据源到当前页为最后一页：回滑后前方页面重新锁定
	private func lockForwardSwipe(from index: Int) {
		while unlockedPageCount > index + 1 {
			unlockedPageCount -= 1
			pageboy.deletePage(at: unlockedPageCount, then: .doNothing)
		}
	}

	private func stepDidChange(to index: Int) {
		pageIndicator.currentPage = index
		guard let step = OnboardingStep(rawValue: index) else { return }
		continueButton.bud.update { cfg in
			cfg.updateNormal { $0.title = step.buttonTitle }
		}
		if step == .review {
			requestReviewIfNeeded()
		}
	}

	// MARK: - Review (step5)

	/// 首次进入评价页：弹系统评分弹窗，Continue 置灰 2 秒防误触
	private func requestReviewIfNeeded() {
		guard !hasRequestedReview else { return }
		hasRequestedReview = true
		continueButton.isEnabled = false
		continueButton.alpha = 0.5
		Task { [weak self] in
			try? await Task.sleep(for: .seconds(2))
			guard let self else { return }
			continueButton.isEnabled = true
			continueButton.alpha = 1
		}
		if let scene = view.window?.windowScene {
			AppStore.requestReview(in: scene)
		}
	}

	// MARK: - Location (step7)

	private func handleLocationContinue() {
		switch LocationManager.shared.authorizationStatus {
		case .authorized:
			advanceToNextStep()
		case .notDetermined:
			LocationManager.shared.requestAuthorization()
		case .denied, .restricted:
			presentLocationDeniedAlert()
		}
	}

	private func observeLocationAuthorization() {
		LocationManager.shared.$authorizationStatus
			.dropFirst()
			.removeDuplicates()
			.receive(on: DispatchQueue.main)
			.sink { [weak self] status in
				guard let self else { return }
				if status.isAuthorized {
					// 覆盖系统弹窗同意与从设置返回两种授权路径：正停在 step7 则自动前进
					if currentStep == .location {
						advanceToNextStep()
					}
				} else if status == .denied, currentStep == .location {
					presentLocationDeniedAlert()
				}
			}
			.store(in: &cancellables)
	}

	private func presentLocationDeniedAlert() {
		let alert = UIAlertController(
			title: "Location Permission Required",
			message: "Please enable location access in Settings to use Pathloop features",
			preferredStyle: .alert
		)
		alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
		alert.addAction(UIAlertAction(title: "Open Settings", style: .default) { _ in
			LocationManager.shared.openSettings()
		})
		present(alert, animated: true)
	}

	// MARK: - Finish (step8)

	/// 登录（携带引导所选配置），成功后标记引导完成并继续后续流程
	private func handleFinish() {
		guard !isLoggingIn else { return }
		isLoggingIn = true
		HUD.show()
		Task { [weak self] in
			guard let self else { return }
			defer { isLoggingIn = false }
			do {
				_ = try await UserService.login(
					vehicleType: selection.vehicleType,
					speedUnit: selection.speedUnit
				)
				Defaults[.hasCompletedOnboarding] = true
				await HUD.dismiss()
				if SubscriptionManager.isExpert {
					onContinue?()
					return
				}
				let router = view.window?.bud.router
				await router?.open(route: .tryForFree, ctx: onContinue)
			} catch {
				await HUD.dismiss()
				HUD.showError(error.localizedDescription)
			}
		}
	}
}

// MARK: - PageboyViewControllerDataSource

extension OnboardingViewController: PageboyViewControllerDataSource {

	func numberOfViewControllers(in pageboyViewController: PageboyViewController) -> Int {
		unlockedPageCount
	}

	func viewController(
		for pageboyViewController: PageboyViewController,
		at index: PageboyViewController.PageIndex
	) -> UIViewController? {
		guard index < stepViewControllers.count else { return nil }
		return stepViewControllers[index]
	}

	func defaultPage(for pageboyViewController: PageboyViewController) -> PageboyViewController.Page? {
		.first
	}
}

// MARK: - PageboyViewControllerDelegate

extension OnboardingViewController: PageboyViewControllerDelegate {

	func pageboyViewController(
		_ pageboyViewController: PageboyViewController,
		willScrollToPageAt index: PageboyViewController.PageIndex,
		direction: PageboyViewController.NavigationDirection,
		animated: Bool
	) { }

	func pageboyViewController(
		_ pageboyViewController: PageboyViewController,
		didScrollTo position: CGPoint,
		direction: PageboyViewController.NavigationDirection,
		animated: Bool
	) { }

	func pageboyViewController(
		_ pageboyViewController: PageboyViewController,
		didScrollToPageAt index: PageboyViewController.PageIndex,
		direction: PageboyViewController.NavigationDirection,
		animated: Bool
	) {
		stepDidChange(to: index)
		lockForwardSwipe(from: index)
	}

	func pageboyViewController(
		_ pageboyViewController: PageboyViewController,
		didReloadWith currentViewController: UIViewController,
		currentPageIndex: PageboyViewController.PageIndex
	) {
		stepDidChange(to: currentPageIndex)
	}
}
