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

	private let activityId: String
	private let automaticallyPresentsShare: Bool
	/// 详情数据页内异步加载，到达前为 nil（期间显示骨架屏）
	private var viewModel: ActivityDetailViewModel?

	private lazy var mapView = TrackingMapView()
	/// 加载期覆盖地图的纯色块：让用户看不到底层地图样式，地图仍在后台正常加载
	private lazy var mapCoverView = UIView().then {
		$0.backgroundColor = UIColor(red: 0.93, green: 0.93, blue: 0.93, alpha: 1)
	}
	private lazy var sheetView = ActivityDetailSheetView()
	/// 轨迹回放入口：地图右下角悬浮播放按钮（42×42 白底圆形）
	private lazy var playButton: UIButton = {
		let button = UIButton.bud.create(
			using: .plain()
				.normal {
					$0.image = UIImage(named: "activity-replay")
					$0.backgroundColor = .white
					$0.cornerRadius = 21
					$0.cornerStyle = .fixed
				}
		)
		// ShadowStyle 走 cfg 需 iOS 18+，直接用 layer 投影（与录制页悬浮按钮一致）
		button.layer.shadowColor = UIColor.black.cgColor
		button.layer.shadowOpacity = 0.15
		button.layer.shadowRadius = 8
		button.layer.shadowOffset = CGSize(width: 0, height: 2)
		button.bud.addAction { [weak self] _ in
			self?.handlePlayTapped()
		}
		return button
	}()
	private lazy var headerView = ActivityDetailHeaderView()
	private lazy var elevationCard = ActivityChartCardView()
	private lazy var speedCard = ActivityChartCardView()
	private lazy var skeletonView = ActivityDetailSkeletonView()
	/// 滚动内容容器（承载 header 与两张图表卡片）
	private let contentView = UIView()

	/// 轨迹占可视区域的比例（与保存图片的 exportTrackFraction 一致）
	private static let trackFraction: CGFloat = 0.6
	/// minimal 档面板内容高度下限（数据到达前 header 为空时的兜底）
	private static let minimalContentFloor: CGFloat = 124

	private var hasPerformedInitialFit = false
	/// 初次 fit 失败重试次数上限（防 fit 恒失败时 setNeedsLayout 造成布局死循环）
	private static let maxInitialFitRetries = 10
	private var initialFitRetryCount = 0
	private var hasAppeared = false
	private var hasAutomaticallyPresentedShare = false
	/// 骨架屏对滚动内容的钉底约束，数据到达后失效并交还给真实内容
	private var skeletonBottomConstraint: Constraint?

	// MARK: - Initialization

	init(activityId: String, automaticallyPresentsShare: Bool = false) {
		self.activityId = activityId
		self.automaticallyPresentsShare = automaticallyPresentsShare
		super.init(nibName: nil, bundle: nil)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
		fetchDetail()
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		updateSheetMetrics()
		performInitialFitIfNeeded()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		hasAppeared = true
		showShareSheetIfNeeded()
	}

	/// expand 档由返回键收起面板；处于被 present 的导航栈（录制完成 push 进来）时，
	/// 收起整个 presented 栈并把底下的导航栈退回根；其余档正常返回
	override func handleBack() {
		if sheetView.detent == .expand {
			sheetView.setDetent(.compact, animated: true)
		} else if presentingViewController != nil {
			let root = view.window?.rootViewController
			root?.dismiss(animated: true)
			((root as? UITabBarController)?.selectedViewController
				as? UINavigationController)?
				.popToRootViewController(animated: false)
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
		// 加载期色块盖在地图之上、面板之下，遮住地图但不遮挡面板与骨架屏
		view.insertSubview(mapCoverView, aboveSubview: mapView)
		view.insertSubview(sheetView, aboveSubview: mapCoverView)
		// 播放按钮浮在面板之上、navBarContainer 之下，保证可点击且不被面板遮挡
		view.insertSubview(playButton, aboveSubview: sheetView)
		sheetView.scrollView.addSubview(contentView)
		contentView.addSubview(headerView)
		contentView.addSubview(speedCard)
		contentView.addSubview(elevationCard)
		// 骨架屏与真实内容同在滚动容器内（可竖直滚动），透明底露出面板底色与 grabber
		sheetView.scrollView.addSubview(skeletonView)
	}

	private func layoutSubviews() {
		mapView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		mapCoverView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		sheetView.snp.makeConstraints { make in
			make.leading.trailing.bottom.equalToSuperview()
			sheetView.heightConstraint = make.height.equalTo(0).constraint
		}
		// 贴右边 18、离面板顶部 30，随面板高度变化上下移动
		playButton.snp.makeConstraints { make in
			make.trailing.equalToSuperview().offset(-18)
			make.bottom.equalTo(sheetView.snp.top).offset(-30)
			make.width.height.equalTo(42)
		}
		// loading 期间滚动内容高度由骨架屏决定，数据到达后（applyDetail）再把
		// 底边交还给真实内容，避免两者同时钉底冲突
		contentView.snp.makeConstraints { make in
			make.top.leading.trailing.equalTo(sheetView.scrollView.contentLayoutGuide)
			make.width.equalTo(sheetView.scrollView.frameLayoutGuide)
		}
		headerView.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(25)
			make.leading.trailing.equalToSuperview()
		}
		speedCard.snp.makeConstraints { make in
			make.top.equalTo(headerView.snp.bottom).offset(35)
			make.leading.trailing.equalToSuperview().inset(18)
		}
		elevationCard.snp.makeConstraints { make in
			make.top.equalTo(speedCard.snp.bottom).offset(15)
			make.leading.trailing.equalToSuperview().inset(18)
			make.bottom.equalToSuperview().inset(30)
		}
		skeletonView.snp.makeConstraints { make in
			make.top.leading.trailing.equalTo(sheetView.scrollView.contentLayoutGuide)
			make.width.equalTo(sheetView.scrollView.frameLayoutGuide)
			skeletonBottomConstraint =
				make.bottom.equalTo(sheetView.scrollView.contentLayoutGuide).constraint
		}
	}

	private func configure() {
		setupNavBarItems()

		mapView.showsUserLocation = false
		mapView.animatesStartPointMarker = true
		// 数据到达前隐藏真实内容，只显示骨架屏
		contentView.isHidden = true
		// 数据到达前隐藏播放按钮（可播放性未知）
		playButton.isHidden = true

		sheetView.onDetentChanged = { [weak self] detent in
			self?.handleDetentChanged(detent)
		}

		setupPopGesturePriority()
	}

	/// 让面板的滚动/拖拽手势给返回 pop 手势让路：
	/// 边缘右滑（及 iOS 26 内容区横滑返回）优先，否则会被 scrollView 的 pan 抢先吞掉
	private func setupPopGesturePriority() {
		var popGestures: [UIGestureRecognizer] = []
		if let pop = navigationController?.interactivePopGestureRecognizer {
			popGestures.append(pop)
		}
		if #available(iOS 26.0, *),
			let contentPop = navigationController?.interactiveContentPopGestureRecognizer {
			popGestures.append(contentPop)
		}
		for pop in popGestures {
			sheetView.scrollView.panGestureRecognizer.require(toFail: pop)
			sheetView.gestureRecognizers?.forEach { $0.require(toFail: pop) }
		}
	}

	// MARK: - Data

	/// 页内加载详情：期间显示骨架屏，成功后切换真实内容，失败提示并返回
	private func fetchDetail() {
		Task { [weak self] in
			guard let self else { return }
			do {
				let viewModel = try await ActivityDetailViewModel.fetch(activityId: activityId)
				self.viewModel = viewModel
				applyDetail(viewModel)
				showShareSheetIfNeeded()
			} catch {
				BUDLog("Failed to fetch activity detail: \(error)")
				HUD.showError("Failed to load. Please try again.")
				navigationController?.popViewController(animated: true)
			}
		}
	}

	/// 数据到达：配置真实内容并渐隐移除骨架屏，绘制轨迹并适配相机
	private func applyDetail(_ viewModel: ActivityDetailViewModel) {
		headerView.configure(viewModel: viewModel)
		// 速度分布数据不足时整卡走空态（分布模块隐藏、曲线走占位）
		speedCard.configure(
			title: "Speed",
			chart: ActivityChartCardView.ChartConfig(
				samples: viewModel.speedBuckets == nil ? [] : viewModel.speedSamples,
				maxX: viewModel.chartMaxX,
				xUnit: viewModel.distanceUnit,
				yUnit: viewModel.speedUnit,
				yDecimals: 1,
				yLabelCount: 5,
				fillColor: UIColor(red: 0.42, green: 0.44, blue: 0.96, alpha: 0.6)
			),
			statRows: [],
			distribution: viewModel.speedBuckets?.map {
				SpeedDistributionView.Item(label: $0.label, percent: $0.percent)
			}
		)
		elevationCard.configure(
			title: "Elevation",
			chart: ActivityChartCardView.ChartConfig(
				samples: viewModel.elevationSamples,
				maxX: viewModel.chartMaxX,
				xUnit: viewModel.distanceUnit,
				yUnit: viewModel.elevationUnit,
				yDecimals: 0,
				yLabelCount: 4,
				fillColor: UIColor(red: 0.46, green: 0.55, blue: 0.99, alpha: 0.3)
			),
			statRows: [
				[
					.init(value: viewModel.formattedElevationGain, label: "Elevation Gain"),
					.init(value: viewModel.formattedMaxElevation, label: "Max Elevation"),
				]
			]
		)

		mapView.updateTrack(segments: viewModel.clSegments, animated: false)
		performInitialFitIfNeeded()
		updatePlayButtonVisibility()

		// 滚动内容高度从骨架切换到真实内容
		skeletonBottomConstraint?.deactivate()
		contentView.snp.makeConstraints { make in
			make.bottom.equalTo(sheetView.scrollView.contentLayoutGuide)
		}

		contentView.isHidden = false
		UIView.animate(withDuration: 0.25) {
			self.skeletonView.alpha = 0
			self.mapCoverView.alpha = 0
		} completion: { _ in
			self.skeletonView.removeFromSuperview()
			self.mapCoverView.removeFromSuperview()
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
		updatePlayButtonVisibility()
	}

	/// 播放按钮可见性：采样点 < 2（无轨迹可播）或 expand 档（面板铺满）时隐藏
	private func updatePlayButtonVisibility() {
		playButton.isHidden = !(viewModel?.hasPlayableTrack == true) || sheetView.detent == .expand
	}

	/// 点击播放：非会员拉起付费墙，会员/订阅成功后进入回放页（透传 viewModel 免二次请求）
	private func handlePlayTapped() {
		guard let viewModel else { return }  // 按钮仅数据到达后可见，理论恒非 nil
		Task { [weak self] in
			guard let self else { return }
			guard await Paywall.tryPass(from: self) else { return }
			await view.window?.bud.router?.open(
				route: .activityPlayback(id: activityId),
				ctx: viewModel
			)
		}
	}

	/// 弹出分享弹窗：卡片数据来自当前 viewModel，样式五地图快照由 mapView 生成
	private func handleShareTapped() {
		showShareSheet()
	}

	private func showShareSheetIfNeeded() {
		guard automaticallyPresentsShare,
			hasAppeared,
			viewModel != nil,
			!hasAutomaticallyPresentedShare
		else { return }

		hasAutomaticallyPresentedShare = true
		showShareSheet()
	}

	private func showShareSheet() {
		guard let viewModel else { return }
		let shareViewModel = ActivityShareViewModel(
			cardData: ShareCardData(
				segments: viewModel.clSegments,
				distance: viewModel.formattedDistance,
				duration: viewModel.formattedDuration,
				averageSpeed: viewModel.formattedAverageSpeed,
				topSpeed: viewModel.formattedTopSpeed,
				topSpeedValue: viewModel.topSpeedValue,
				speedUnit: viewModel.speedUnit,
				speedCurve: viewModel.speedSamples.map { CGPoint(x: $0.x, y: $0.y) }
			),
			mapImageProvider: { [weak self] size, edgePadding, completion in
				guard let self else {
					completion(nil)
					return
				}
				mapView.exportImage(
					size: size,
					edgePadding: edgePadding,
					rendering: .lineOverGradient,
					completion: completion
				)
			}
		)
		present(ActivityShareViewController(viewModel: shareViewModel), animated: true)
	}

	private func handleMoreTapped() {
		presentHomeMenu(actions: [
			ActionSheetAction(title: "Delete", style: .destructive) { [weak self] in
				self?.presentDeleteConfirm()
			},
			ActionSheetAction(title: "Cancel", style: .cancel),
		])
	}

	/// 弹出删除二次确认弹窗，确认后等弹窗消失动画完成再执行删除
	private func presentDeleteConfirm() {
		let popupView = DeleteTripConfirmPopupView()
		let popupController = presentation.presentPopup(popupView)
		popupView.onCancel = { [weak popupController] in
			popupController?.dismiss(animated: true)
		}
		popupView.onDelete = { [weak self, weak popupController] in
			popupController?.dismiss(animated: true) {
				self?.deleteActivity()
			}
		}
	}

	/// 删除成功后返回首页（Home 已监听 .activityRecordsDidChange 增量更新缓存）
	private func deleteActivity() {
		Task { [weak self] in
			guard let self else { return }
			do {
				try await ActivityService.delete(
					activityId: activityId,
					activityDate: viewModel?.activityDayUnixSeconds
				)
				HUD.showMessage("Trip deleted")
				navigationController?.popViewController(animated: true)
			} catch {
				BUDLog("Failed to delete activity: \(error)")
				HUD.showError("Failed to delete. Please try again.")
			}
		}
	}

	// MARK: - Private

	private func updateSheetMetrics() {
		// minimal 档高度随 header 实际内容自适应（top 25 + 内容 + 底部余量 20），
		// 保证 2×2 数据区完整可见；数据到达前 header 为空，用下限兜底
		let minimalContent = max(
			Self.minimalContentFloor,
			25 + headerView.intrinsicContentSize.height + 20
		)
		sheetView.metrics = ActivityDetailSheetView.Metrics(
			minimal: minimalContent + view.safeAreaInsets.bottom,
			compact: view.bounds.height / 2,
			expand: view.bounds.height
		)
		// expand 档内容让出状态栏高度
		if #available(iOS 26.0, *) {
			sheetView.expandContentTopInset = (navigationController?.navigationBar.bounds.height ?? 44) + 10
		} else {
			sheetView.expandContentTopInset = 44
		}
		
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
			top: view.flatMap({ $0.safeAreaInsets.top + 20 }) ?? 100,
			left: 50,
			bottom: sheetView.metrics.minimal + 100,
			right: 50
		)
	}

	@discardableResult
	private func fitTrack(for detent: ActivityDetailSheetView.Detent, animated: Bool) -> Bool {
		let padding: UIEdgeInsets
		switch detent {
		case .compact:
			padding = compactPadding()
		case .minimal:
			padding = minimalPadding()
		case .expand:
			// 面板盖满地图，无需调整相机
			return true
		}
		return mapView.zoomToFitTrack(padding: padding, maxZoom: 16, animated: animated)
	}

	/// 首次相机适配：需布局就绪、数据到达、地图加载完成三条件齐备。
	/// fit 成功才落锁——onMapLoaded 时地图尺寸可能尚未同步、camera(for:) 可能抛错，
	/// 一锤子落锁会把错误取景留在屏上（轨迹被 sheet 盖住），失败必须重试：
	/// 地图未加载挂回本方法，其余失败强制下一轮布局回调重试（带上限防布局死循环）
	private func performInitialFitIfNeeded() {
		guard !hasPerformedInitialFit, view.bounds.height > 0, let viewModel else { return }
		// 无轨迹无从取景，视为完成
		guard viewModel.trackPointCount > 0 else {
			hasPerformedInitialFit = true
			return
		}
		guard mapView.isMapLoaded else {
			mapView.onMapLoaded = { [weak self] in self?.performInitialFitIfNeeded() }
			return
		}
		hasPerformedInitialFit = fitTrack(for: sheetView.detent, animated: false)
		if !hasPerformedInitialFit {
			initialFitRetryCount += 1
			if initialFitRetryCount >= Self.maxInitialFitRetries {
				BUDLog("Initial track fit gave up after \(initialFitRetryCount) retries")
				hasPerformedInitialFit = true
			} else {
				view.setNeedsLayout()
			}
		}
	}
}
