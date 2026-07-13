//
//  ActivityDetailViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/11.
//

import SnapKit
import UIKit

/// 活动详情页：全屏地图展示轨迹，上层为可拖拽的三档数据面板（文本 + 海拔/速度图表）
final class ActivityDetailViewController: BUDViewController {

	// MARK: - Properties

	private let viewModel: ActivityDetailViewModel

	private lazy var mapView = TrackingMapView()
	private lazy var sheetView = ActivityDetailSheetView()
	private lazy var headerView = ActivityDetailHeaderView()
	private lazy var elevationCard = ActivityChartCardView()
	private lazy var speedCard = ActivityChartCardView()
	/// 滚动内容容器（承载 header 与两张图表卡片）
	private let contentView = UIView()

	/// 轨迹占可视区域的比例（与保存图片的 exportTrackFraction 一致）
	private static let trackFraction: CGFloat = 0.6
	/// minimal 档面板内容高度（标题 + 数据行，来自设计稿）
	private static let minimalContentHeight: CGFloat = 124

	private var hasPerformedInitialFit = false

	// MARK: - Initialization

	init(activity: ActivityDetail) {
		viewModel = ActivityDetailViewModel(activity: activity)
		super.init(nibName: nil, bundle: nil)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		updateSheetMetrics()
		performInitialFitIfNeeded()
	}

	/// expand 档由返回键收起面板，其余档正常返回
	override func handleBack() {
		if sheetView.detent == .expand {
			sheetView.setDetent(.compact, animated: true)
		} else {
			super.handleBack()
		}
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	private func addSubviews() {
		// 地图垫底、面板居中，保证 navBarContainer 始终在最上层可点击
		view.insertSubview(mapView, at: 0)
		view.insertSubview(sheetView, aboveSubview: mapView)
		sheetView.scrollView.addSubview(contentView)
		contentView.addSubview(headerView)
		contentView.addSubview(elevationCard)
		contentView.addSubview(speedCard)
	}

	private func layoutSubviews() {
		mapView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		sheetView.snp.makeConstraints { make in
			make.leading.trailing.bottom.equalToSuperview()
			sheetView.heightConstraint = make.height.equalTo(0).constraint
		}
		contentView.snp.makeConstraints { make in
			make.edges.equalTo(sheetView.scrollView.contentLayoutGuide)
			make.width.equalTo(sheetView.scrollView.frameLayoutGuide)
		}
		headerView.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(25)
			make.leading.trailing.equalToSuperview()
		}
		elevationCard.snp.makeConstraints { make in
			make.top.equalTo(headerView.snp.bottom).offset(35)
			make.leading.trailing.equalToSuperview().inset(18)
		}
		speedCard.snp.makeConstraints { make in
			make.top.equalTo(elevationCard.snp.bottom).offset(15)
			make.leading.trailing.equalToSuperview().inset(18)
			make.bottom.equalToSuperview().inset(30)
		}
	}

	private func configure() {
		setupNavBarItems()

		mapView.showsUserLocation = false
		mapView.updateTrack(segments: viewModel.clSegments, animated: false)

		headerView.configure(viewModel: viewModel)
		elevationCard.configure(
			title: "Elevation",
			chart: ActivityChartCardView.ChartConfig(
				samples: viewModel.elevationSamples,
				maxX: viewModel.chartMaxX,
				xUnit: viewModel.distanceUnit,
				yUnit: viewModel.elevationUnit,
				yDecimals: 0,
				yLabelCount: 4,
				lineColor: UIColor(hexString: "#B9BCF3"),
				fillColor: UIColor(hexString: "#D8D9F8")
			),
			statRows: [
				[
					.init(value: viewModel.formattedElevationGain, label: "Elevation Gain"),
					.init(value: viewModel.formattedMaxElevation, label: "Max Elevation"),
				]
			]
		)
		speedCard.configure(
			title: "Speed",
			chart: ActivityChartCardView.ChartConfig(
				samples: viewModel.speedSamples,
				maxX: viewModel.chartMaxX,
				xUnit: viewModel.distanceUnit,
				yUnit: viewModel.speedUnit,
				yDecimals: 1,
				yLabelCount: 5,
				lineColor: UIColor(hexString: "#8B8EEC"),
				fillColor: UIColor(hexString: "#A5A6F6")
			),
			statRows: [
				[
					.init(value: viewModel.formattedAvgMovingSpeed, label: "Avg Moving Speed"),
					.init(value: viewModel.formattedMaxSpeed, label: "Max Speed"),
				],
				[
					.init(value: viewModel.formattedMovingTime, label: "Moving Time"),
					.init(value: viewModel.formattedElapsedTime, label: "Elapsed Time"),
				],
			]
		)

		sheetView.onDetentChanged = { [weak self] detent in
			self?.handleDetentChanged(detent)
		}
	}

	private func setupNavBarItems() {
		navBar.setBackImage("nav_back_bordered", style: .bordered)
		navBar.setRightItems([
			NavBarItem(image: "activity-share", style: .bordered) { [weak self] in
				self?.handleShareTapped()
			},
			NavBarItem(image: "activity-more", style: .bordered) { [weak self] in
				self?.handleMoreTapped()
			},
		])
	}

	// MARK: - Actions

	private func handleDetentChanged(_ detent: ActivityDetailSheetView.Detent) {
		// expand 下返回键逆时针转 90°（"<" → "v"），点击语义变为收起面板
		navBar.setBackButtonRotation(detent == .expand ? -.pi / 2 : 0, animated: true)
		fitTrack(for: detent, animated: true)
	}

	private func handleShareTapped() {
		// TODO: - 分享弹窗
	}

	private func handleMoreTapped() {
		presentHomeMenu(actions: [
			ActionSheetAction(title: "Delete", style: .destructive) { [weak self] in
				self?.deleteActivity()
			},
			ActionSheetAction(title: "Cancel", style: .cancel),
		])
	}

	/// 删除成功后返回首页（Home 已监听 .activityRecordsDidChange 增量更新缓存）
	private func deleteActivity() {
		Task { [weak self] in
			guard let self else { return }
			do {
				try await ActivityService.delete(activityId: viewModel.activity.activityId)
				navigationController?.popViewController(animated: true)
			} catch {
				BUDLog("Failed to delete activity: \(error)")
				HUD.showError("Failed to delete. Please try again.")
			}
		}
	}

	// MARK: - Private

	private func updateSheetMetrics() {
		sheetView.metrics = ActivityDetailSheetView.Metrics(
			minimal: Self.minimalContentHeight + view.safeAreaInsets.bottom,
			compact: view.bounds.height / 2,
			expand: view.bounds.height
		)
		// expand 档内容让出状态栏高度
		sheetView.expandContentTopInset = view.safeAreaInsets.top
	}

	/// compact 档相机边距：轨迹限定在「顶部安全区 → 屏高一半减 35」区域内、占比 0.6，
	/// 与导出图片相同的 fraction → 等边距换算
	private func compactPadding() -> UIEdgeInsets {
		let height = view.bounds.height
		let width = view.bounds.width
		let safeTop = view.safeAreaInsets.top
		let visibleBottom = height / 2 - 35
		let visibleHeight = max(0, visibleBottom - safeTop)
		let insetV = visibleHeight * (1 - Self.trackFraction) / 2
		let insetH = width * (1 - Self.trackFraction) / 2
		return UIEdgeInsets(
			top: safeTop + insetV,
			left: insetH,
			bottom: height - visibleBottom + insetV,
			right: insetH
		)
	}

	/// minimal 档相机边距：下边距以面板顶部为界（面板高度 + 100），非屏幕底部
	private func minimalPadding() -> UIEdgeInsets {
		UIEdgeInsets(
			top: view.window.flatMap({ $0.safeAreaInsets.top + 20 }) ?? 100,
			left: 50,
			bottom: sheetView.metrics.minimal + 100,
			right: 50
		)
	}

	private func fitTrack(for detent: ActivityDetailSheetView.Detent, animated: Bool) {
		let padding: UIEdgeInsets
		switch detent {
		case .compact:
			padding = compactPadding()
		case .minimal:
			padding = minimalPadding()
		case .expand:
			// 面板盖满地图，无需调整相机
			return
		}
		mapView.zoomToFitTrack(padding: padding, maxZoom: 16, animated: animated)
	}

	private func performInitialFitIfNeeded() {
		guard !hasPerformedInitialFit, view.bounds.height > 0 else { return }
		hasPerformedInitialFit = true
		if mapView.isMapLoaded {
			fitTrack(for: sheetView.detent, animated: false)
		} else {
			mapView.onMapLoaded = { [weak self] in
				guard let self else { return }
				fitTrack(for: sheetView.detent, animated: false)
			}
		}
	}
}
