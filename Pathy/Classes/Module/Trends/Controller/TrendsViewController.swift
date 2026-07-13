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
		$0.font = .bud.dmSansBold(size: 24)
		$0.textColor = .black
	}

	private lazy var settingButton = NavigationButton(image: .homeSettings).then {
		$0.style = .plain
		$0.bud.addAction { [weak self] _ in
			self?.gotoSettings()
		}
	}

	private lazy var paywallButton = NavigationButton.bud.create(
		using: .prominentGlass()
		.normal({ style in
			style.title = "Upgrade"
			style.font = .bud.medium(size: 14)
			style.cornerStyle = .capsule
			style.contentInsets = .init(top: 4, leading: 13, bottom: 4, trailing: 13)
		})
	).then {
		$0.style = .prominentGlass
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

	/// 卡片滚动容器
	private lazy var scrollView = UIScrollView().then {
		$0.showsVerticalScrollIndicator = false
		$0.alwaysBounceVertical = true
	}

	/// 卡片纵向容器
	private lazy var contentStackView = UIStackView().then {
		$0.axis = .vertical
		$0.alignment = .fill
	}

	/// Driving Status 卡片
	private lazy var statusCardView = TrendsDrivingStatusCardView()

	/// Total Miles 汇总卡片
	private lazy var totalStatsCardView = TrendsTotalStatsCardView()

	/// Trip Overview 卡片
	private lazy var tripOverviewCardView = TrendsTripOverviewCardView()

	/// 空状态
	private lazy var emptyView = HomeEmptyView().then {
		$0.isHidden = true
	}

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()

		setupUI()
		bindViewModel()
		viewModel.fetch()
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)

		// 回到页面时刷新当前范围（覆盖在其他 tab 新增/删除记录后的场景）
		viewModel.fetch()
	}

	// MARK: - Setup UI

	private func setupUI() {
		view.backgroundColor = .white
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
			make.top.equalTo(titleLabel.snp.bottom).offset(4)
			make.leading.trailing.equalToSuperview().inset(18)
			make.height.equalTo(34)
		}

		view.addSubview(dateRangeSelectorView)
		dateRangeSelectorView.snp.makeConstraints { make in
			make.top.equalTo(periodSegmentView.snp.bottom).offset(18)
			make.leading.trailing.equalToSuperview().inset(18)
			make.height.equalTo(28)
		}

		view.addSubview(scrollView)
		scrollView.snp.makeConstraints { make in
			make.top.equalTo(dateRangeSelectorView.snp.bottom)
			make.leading.trailing.equalToSuperview()
			make.bottom.equalTo(view.safeAreaLayoutGuide)
		}

		scrollView.addSubview(contentStackView)
		contentStackView.snp.makeConstraints { make in
			make.edges.equalTo(scrollView.contentLayoutGuide).inset(
				UIEdgeInsets(top: 18, left: 18, bottom: 30, right: 18)
			)
			make.width.equalTo(scrollView.frameLayoutGuide).offset(-36)
		}

		contentStackView.addArrangedSubview(statusCardView)
		contentStackView.setCustomSpacing(25, after: statusCardView)
		contentStackView.addArrangedSubview(totalStatsCardView)
		contentStackView.setCustomSpacing(20, after: totalStatsCardView)
		contentStackView.addArrangedSubview(tripOverviewCardView)

		view.addSubview(emptyView)
		emptyView.snp.makeConstraints { make in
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

		viewModel.$activities
			.combineLatest(viewModel.$fetchState)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _, _ in
				self?.applyData()
			}
			.store(in: &cancellables)
	}

	/// 范围变化：同步分段选中、日期标题与箭头状态，并回到列表顶部
	private func applyRange(_ range: TrendsDateRange) {
		periodSegmentView.selectedPeriod = range.period
		dateRangeSelectorView.configure(
			title: range.displayTitle,
			canGoPrev: !range.isAtMin,
			canGoNext: !range.containsToday
		)
		scrollView.setContentOffset(.zero, animated: false)
	}

	/// 数据变化：切换空状态并刷新卡片
	private func applyData() {
		let isEmpty = viewModel.isEmpty
		emptyView.isHidden = !isEmpty
		scrollView.isHidden = isEmpty
		if isEmpty {
			let text = viewModel.emptyStateText
			emptyView.configure(
				imageName: "trends-empty-data",
				title: text.title,
				subtitle: text.subtitle
			)
			return
		}

		totalStatsCardView.configure(stats: [
			.init(label: "Distance", value: viewModel.formattedTotalDistance),
			.init(label: "Time", value: viewModel.formattedTotalDuration),
			.init(label: "Average Speed", value: viewModel.formattedAverageSpeed),
		])

		let range = viewModel.range
		let chartMode: TrendsTripOverviewCardView.ChartMode
		switch range.period {
		case .week:
			statusCardView.configure(
				title: range.period.statusTitle,
				mode: .week(viewModel.weekDayStatuses)
			)
			chartMode = .week
		case .month:
			let month = viewModel.monthDayStatuses
			statusCardView.configure(
				title: range.period.statusTitle,
				mode: .month(leadingBlanks: month.leadingBlanks, days: month.days)
			)
			chartMode = .month(dayCount: month.days.count)
		case .year:
			statusCardView.configure(
				title: range.period.statusTitle,
				mode: .year(activeDayCounts: viewModel.yearActiveDayCounts)
			)
			chartMode = .year
		}

		tripOverviewCardView.configure(
			mode: chartMode,
			values: viewModel.overviewBarValues,
			unit: viewModel.distanceUnit,
			stats: [
				.init(value: viewModel.formattedOverviewDistance, label: "Distance"),
				.init(value: viewModel.formattedTotalDuration, label: "Time Spent"),
			]
		)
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
