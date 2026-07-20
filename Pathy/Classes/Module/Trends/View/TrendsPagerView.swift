//
//  TrendsPagerView.swift
//  Pathy
//
//  Created by liujie on 2026/7/14.
//

import Combine
import SnapKit
import UIKit

// MARK: - TrendsPagerView

/// 按时间范围横向分页的卡片容器（复用 `PagingCollectionView`，模式同 HomeActivitiesPagerView）
///
/// - 每页对应一个周/月/年，左右滑动切换选中范围；最后一页为当前周期，不可滑向未来。
/// - 通过 Combine 订阅 `TrendsViewModel` 的范围窗口与数据版本驱动 UI。
final class TrendsPagerView: UIView {

	// MARK: - Properties

	private let viewModel: TrendsViewModel
	private var cancellables = Set<AnyCancellable>()

	/// 本地范围副本，供 dataSource 使用
	private var ranges: [TrendsDateRange] = []

	/// 标记当前的滚动是否由代码触发，避免触发用户滑动回调形成回环
	private var isProgrammaticScroll = false

	/// 上一次已对齐的页下标，用于判断相邻切换（箭头/就近）走动画
	private var alignedIndex: Int?

	// MARK: - Subviews

	private lazy var pageCollectionView: PagingCollectionView = {
		let collectionView = PagingCollectionView()
		collectionView.dataSource = self
		collectionView.delegate = self
		collectionView.register(
			TrendsRangePageCell.self,
			forCellWithReuseIdentifier: TrendsRangePageCell.reuseID
		)
		collectionView.onBoundsReady = { [weak self] in
			self?.scrollToCurrentRange(animated: false)
		}
		collectionView.onBoundsChanged = { [weak self] in
			self?.scrollToCurrentRange(animated: false)
		}
		return collectionView
	}()

	// MARK: - Initialization

	init(viewModel: TrendsViewModel) {
		self.viewModel = viewModel
		super.init(frame: .zero)
		backgroundColor = .clear
		setupUI()
		setupBindings()
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Setup

	private func setupUI() {
		addSubview(pageCollectionView)
		pageCollectionView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
	}

	private func setupBindings() {
		viewModel.$ranges
			.receive(on: DispatchQueue.main)
			.sink { [weak self] ranges in
				guard let self else { return }
				self.ranges = ranges
				self.alignedIndex = nil
				self.pageCollectionView.reloadData()
				self.pageCollectionView.layoutIfNeeded()
				self.scrollToCurrentRange(animated: false)
			}
			.store(in: &cancellables)

		viewModel.$currentIndex
			.receive(on: DispatchQueue.main)
			.sink { [weak self] index in
				guard let self else { return }
				// 相邻切换（箭头/就近）滑动过渡，远跳（picker）直接落位
				let isAdjacent = self.alignedIndex.map { abs($0 - index) == 1 } ?? false
				self.scrollToCurrentRange(animated: isAdjacent)
			}
			.store(in: &cancellables)

		viewModel.$dataVersion
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.reloadVisiblePages()
			}
			.store(in: &cancellables)
	}

	// MARK: - Public Methods

	/// 刷新当前可见页的数据（数据到达/缓存失效后调用）
	func reloadVisiblePages() {
		for case let cell as TrendsRangePageCell in pageCollectionView.visibleCells {
			guard let indexPath = pageCollectionView.indexPath(for: cell),
				indexPath.item < ranges.count
			else { continue }
			configure(cell, at: indexPath.item)
		}
	}

	// MARK: - Scroll Sync

	/// 滚动到 ViewModel 当前选中的范围
	private func scrollToCurrentRange(animated: Bool) {
		let width = pageCollectionView.bounds.width
		let index = viewModel.currentIndex
		guard width > 0, index >= 0, index < ranges.count else { return }

		let target = CGPoint(x: CGFloat(index) * width, y: 0)
		alignedIndex = index
		// 已在目标页（如用户滑动后 VM 回推同一页）时跳过，
		// 避免 animated 情况下等不到结束回调、isProgrammaticScroll 卡死
		guard abs(target.x - pageCollectionView.contentOffset.x) > 0.5 else { return }

		isProgrammaticScroll = true
		pageCollectionView.setContentOffset(target, animated: animated)
		if !animated {
			isProgrammaticScroll = false
		}
	}

	/// 用户滑动结束后，把当前页同步给 ViewModel
	private func syncPageFromScroll() {
		let width = pageCollectionView.bounds.width
		guard !isProgrammaticScroll, width > 0 else { return }

		let page = Int((pageCollectionView.contentOffset.x / width).rounded())
		alignedIndex = page
		guard page != viewModel.currentIndex, page >= 0, page < ranges.count else { return }
		viewModel.scrollToRange(at: page)
	}

	// MARK: - Cell Configuration

	private func configure(_ cell: TrendsRangePageCell, at index: Int) {
		let range = ranges[index]
		cell.configure(pageData: viewModel.pageData(for: range), period: range.period)
		viewModel.loadPageIfNeeded(for: range)
	}
}

// MARK: - UICollectionViewDataSource

extension TrendsPagerView: UICollectionViewDataSource {

	func collectionView(
		_ collectionView: UICollectionView,
		numberOfItemsInSection section: Int
	) -> Int {
		ranges.count
	}

	func collectionView(
		_ collectionView: UICollectionView,
		cellForItemAt indexPath: IndexPath
	) -> UICollectionViewCell {
		guard let cell = collectionView.dequeueReusableCell(
			withReuseIdentifier: TrendsRangePageCell.reuseID,
			for: indexPath
		) as? TrendsRangePageCell, indexPath.item < ranges.count else {
			return UICollectionViewCell()
		}
		configure(cell, at: indexPath.item)
		return cell
	}
}

// MARK: - UICollectionViewDelegate

extension TrendsPagerView: UICollectionViewDelegate {

	func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
		syncPageFromScroll()
	}

	func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
		if !decelerate {
			syncPageFromScroll()
		}
	}

	func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
		isProgrammaticScroll = false
	}
}

// MARK: - TrendsRangePageCell

/// 单页（某个时间范围）的内容，三态：
/// 未加载 → 骨架屏（shimmer）；无记录 → 空状态；有数据 → 三张卡片（可垂直滚动）
final class TrendsRangePageCell: UICollectionViewCell {

	static let reuseID = "TrendsRangePageCell"

	// MARK: - Properties

	private var skeletonPeriod: TrendsPeriod?

	// MARK: - Subviews

	private lazy var scrollView = UIScrollView().then {
		$0.showsVerticalScrollIndicator = false
		$0.alwaysBounceVertical = true
	}

	private lazy var contentStackView = UIStackView().then {
		$0.axis = .vertical
		$0.alignment = .fill
	}

	private lazy var statusCardView = TrendsDrivingStatusCardView()
	private lazy var totalStatsCardView = TrendsTotalStatsCardView()
	private lazy var tripOverviewCardView = TrendsTripOverviewCardView()
	private lazy var emptyView = HomeEmptyView().then {
		$0.titleFont = .bud.heavy(size: 14)
		$0.titleColor = .black
		$0.subtitleFont = .bud.roman(size: 12)
		$0.subtitleColor = .black
	}

	/// 骨架屏（周期不同布局不同，按需重建）
	private var skeletonView: TrendsPageSkeletonView?

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		contentView.backgroundColor = .clear

		contentView.addSubview(emptyView)
		emptyView.snp.makeConstraints { make in
			make.edges.equalTo(contentView.safeAreaLayoutGuide)
		}

		contentView.addSubview(scrollView)
		scrollView.snp.makeConstraints { make in
			make.edges.equalTo(contentView.safeAreaLayoutGuide)
		}
		scrollView.addSubview(contentStackView)
		contentStackView.snp.makeConstraints { make in
			make.edges.equalTo(scrollView.contentLayoutGuide).inset(
				UIEdgeInsets(top: 8, left: 18, bottom: 30, right: 18)
			)
			make.width.equalTo(scrollView.frameLayoutGuide).offset(-36)
		}
		contentStackView.addArrangedSubview(statusCardView)
		contentStackView.setCustomSpacing(25, after: statusCardView)
		contentStackView.addArrangedSubview(totalStatsCardView)
		contentStackView.setCustomSpacing(20, after: totalStatsCardView)
		contentStackView.addArrangedSubview(tripOverviewCardView)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Reuse

	override func prepareForReuse() {
		super.prepareForReuse()
		scrollView.setContentOffset(.zero, animated: false)
	}

	// MARK: - Configure

	func configure(pageData: TrendsViewModel.PageData?, period: TrendsPeriod) {
		guard let pageData else {
			showSkeleton(for: period)
			scrollView.isHidden = true
			emptyView.isHidden = true
			return
		}

		hideSkeleton()
		emptyView.isHidden = !pageData.isEmpty
		scrollView.isHidden = pageData.isEmpty
		if pageData.isEmpty {
			emptyView.configure(
				imageName: "trends-empty-data",
				title: pageData.emptyTitle,
				subtitle: pageData.emptySubtitle
			)
			return
		}

		let statusMode: TrendsDrivingStatusCardView.Mode
		switch pageData.statusMode {
		case .week(let days):
			statusMode = .week(days)
		case .month(let leadingBlanks, let days):
			statusMode = .month(leadingBlanks: leadingBlanks, days: days)
		case .year(let activeDayCounts):
			statusMode = .year(activeDayCounts: activeDayCounts)
		}
		statusCardView.configure(title: pageData.statusTitle, mode: statusMode)
		totalStatsCardView.configure(stats: [
			.init(label: "Distance", value: pageData.totalDistance),
			.init(label: "Time", value: pageData.totalDuration),
			.init(label: "Average Speed", value: pageData.averageSpeed),
		])

		let chartMode: TrendsTripOverviewCardView.ChartMode
		switch period {
		case .week: chartMode = .week
		case .month: chartMode = .month(dayCount: pageData.overviewValues.count)
		case .year: chartMode = .year
		}
		tripOverviewCardView.configure(
			mode: chartMode,
			values: pageData.overviewValues,
			unit: pageData.distanceUnit,
			stats: [
				.init(value: pageData.overviewDistance, label: "Distance"),
				.init(value: pageData.totalDuration, label: "Time Spent"),
			]
		)
	}

	// MARK: - Private

	/// 显示对应周期的骨架屏（周期变化时重建）
	private func showSkeleton(for period: TrendsPeriod) {
		if skeletonPeriod != period {
			skeletonView?.removeFromSuperview()
			let skeleton = TrendsPageSkeletonView(period: period)
			contentView.addSubview(skeleton)
			skeleton.snp.makeConstraints { make in
				make.top.equalTo(contentView.safeAreaLayoutGuide).offset(8)
				make.leading.trailing.equalTo(contentView.safeAreaLayoutGuide).inset(18)
			}
			skeletonView = skeleton
			skeletonPeriod = period
		}
		skeletonView?.isHidden = false
	}

	private func hideSkeleton() {
		skeletonView?.isHidden = true
	}
}
