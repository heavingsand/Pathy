//
//  TrendsViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import Combine
import Defaults
import SnapKit
import UIKit

class TrendsViewController: BUDViewController {

	// MARK: - Properties

	private let viewModel = TrendsViewModel()
	private var cancellables = Set<AnyCancellable>()

	// MARK: - Lazyload

	/// 标题标签
	private lazy var titleLabel = UILabel().then {
		$0.text = "Driving Trends"
		$0.font = .bud.dmSansBold(size: 18)
		$0.textColor = .black
	}

	private lazy var settingButton = NavigationButton(image: .homeSettings).then {
		$0.style = .plain
		$0.bud.addAction { [weak self] _ in
			self?.gotoSettings()
		}
	}

	private lazy var paywallButton = NavigationButton.bud.create(
		using: .plain()
		.normal({ style in
			style.title = "Upgrade"
			style.font = .bud.medium(size: 14)
			style.textColor = .white
			style.cornerStyle = .capsule
			style.contentInsets = .init(top: 4, leading: 13, bottom: 4, trailing: 13)
			// 不用 Liquid Glass，各版本统一为原 iOS 26 以下的渐变胶囊背景
			style.customBackgroundView = ProminentGlassGradientView.makeDefault()
		})
	).then {
		$0.style = .plain
		$0.bud.addAction { [weak self] _ in
			self?.gotoPaywall()
		}
	}

	/// 周期选择器
	private lazy var periodSegmentView = TrendsPeriodSegmentView().then {
		$0.onSelect = { [weak self] period in
			self?.viewModel.selectPeriod(period)
		}
	}

	/// 日期范围选择器
	private lazy var dateRangeSelectorView = TrendsDateRangeSelectorView().then {
		$0.onPrev = { [weak self] in
			self?.viewModel.goToPreviousRange()
		}
		$0.onNext = { [weak self] in
			self?.viewModel.goToNextRange()
		}
		$0.onTitleTap = { [weak self] in
			self?.showRangePicker()
		}
	}

	/// 按时间范围横向分页的卡片容器
	private lazy var pagerView = TrendsPagerView(viewModel: viewModel)

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()

		setupUI()
		bindViewModel()
		observeSubscriptionStatus()
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)

		// 剩余天数随日期变化，回到页面时重算；退订发生在 App 外且无交易事件，主动刷新捕捉
		refreshPaywallButton()
		Task { await SubscriptionManager.shared.refreshSubscriptionInfo() }
	}

	// MARK: - Setup UI

	private func setupUI() {
		view.backgroundColor = UIColor(red: 0.98, green: 0.98, blue: 0.98, alpha: 1)
		navBar.setBackButtonHidden(true)

		view.addSubview(titleLabel)
		titleLabel.snp.makeConstraints { make in
			make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(8)
			make.leading.equalToSuperview().offset(18)
		}

		view.addSubview(paywallButton)
		paywallButton.snp.makeConstraints { make in
			make.right.equalTo(view.safeAreaLayoutGuide).inset(15)
			make.centerY.equalTo(titleLabel)
		}

		view.addSubview(settingButton)
		settingButton.snp.makeConstraints { make in
			make.right.equalTo(paywallButton.snp.left).offset(-10)
			make.centerY.equalTo(paywallButton)
		}

		view.addSubview(periodSegmentView)
		periodSegmentView.snp.makeConstraints { make in
			make.top.equalTo(view.safeAreaLayoutGuide).offset(48)
			make.leading.trailing.equalTo(safeAreaLayoutGuide).inset(18)
		}

		view.addSubview(dateRangeSelectorView)
		dateRangeSelectorView.snp.makeConstraints { make in
			make.top.equalTo(periodSegmentView.snp.bottom).offset(8)
			make.leading.trailing.equalTo(safeAreaLayoutGuide).inset(18)
		}

		view.addSubview(pagerView)
		pagerView.snp.makeConstraints { make in
			make.top.equalTo(dateRangeSelectorView.snp.bottom)
			make.leading.trailing.equalToSuperview()
			make.bottom.equalTo(view.safeAreaLayoutGuide)
		}
	}

	// MARK: - Bindings

	private func bindViewModel() {
		viewModel.$range
			.receive(on: DispatchQueue.main)
			.sink { [weak self] range in
				self?.applyRange(range)
			}
			.store(in: &cancellables)
	}

	/// 范围变化：同步分段选中、日期标题与箭头状态
	private func applyRange(_ range: TrendsDateRange) {
		periodSegmentView.selectedPeriod = range.period
		dateRangeSelectorView.configure(
			title: range.displayTitle,
			canGoPrev: !range.isAtMin,
			canGoNext: !range.containsToday
		)
	}

	// MARK: - Subscription

	private func observeSubscriptionStatus() {
		refreshPaywallButton()
		NotificationCenter.default.publisher(for: .subscriptionStatusDidChange)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.refreshPaywallButton()
			}
			.store(in: &cancellables)
	}

	/// 按订阅态刷新右上角按钮：
	/// 订阅中显示 PRO（不可点）；已取消续订显示剩余天数；未订阅显示 Upgrade（后两者点击拉起付费墙）
	private func refreshPaywallButton() {
		let title: String
		var isTappable = true
		switch SubscriptionManager.shared.subscriptionInfo {
		case .subscribed:
			title = "PRO"
			isTappable = false
		case .cancelled(let until):
			if let until {
				let days = max(1, Int(ceil(until.timeIntervalSinceNow / 86400)))
				title = days == 1 ? "1 Day Left" : "\(days) Days Left"
			} else {
				title = "Upgrade"
			}
		case .notSubscribed:
			title = "Upgrade"
		}
		paywallButton.bud.update { cfg in
			cfg.updateNormal { $0.title = title }
		}
		paywallButton.isUserInteractionEnabled = isTappable
	}

	// MARK: - Actions

	/// 弹出时间范围 picker（与 Home 日期选择器同款 pageSheet）
	private func showRangePicker() {
		let range = viewModel.range
		let ranges = TrendsDateRange.allRanges(period: range.period)
		let selectedIndex = ranges.firstIndex(of: range) ?? max(0, ranges.count - 1)
		let picker = TrendsRangePickerSheetController(
			ranges: ranges,
			selectedIndex: selectedIndex
		)
		picker.onRangeSelected = { [weak self] selected in
			self?.viewModel.selectRange(selected)
		}

		// 呈现前按控制器自适应高度设置好 sheet detent
		if let sheet = picker.sheetPresentationController {
			let height = picker.view.systemLayoutSizeFitting(
				CGSize(
					width: view.bounds.width,
					height: UIView.layoutFittingCompressedSize.height
				),
				withHorizontalFittingPriority: .required,
				verticalFittingPriority: .fittingSizeLevel
			).height
			sheet.detents = [.custom { _ in height }]
			sheet.preferredCornerRadius = 20
			sheet.prefersGrabberVisible = false
		}

		present(picker, animated: true)
	}

	private func gotoSettings() {
		Task { [weak self] in
			await self?.view.window?.bud.router?.open(route: .settings)
		}
	}

	private func gotoPaywall() {
		let closable = SubscriptionManager.shared.isSubscribed || Defaults[.hasSubscribed]
		Task { [weak self] in
			await self?.view.window?.bud.router?.open(route: .paywall(closable: closable))
		}
	}
}
