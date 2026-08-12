//
//  GenerateActivityViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import CoreLocation
import Defaults
import SnapKit
import UIKit

/// 达人包模拟行程生成表单页：起终点 + 出发时间 + 生成按钮
final class GenerateActivityViewController: BUDViewController {

	// MARK: - Properties

	private var startLocation: SearchPlace? {
		didSet {
			routeCard.setStartLocation(startLocation?.name)
			Defaults[.generateTripStartPlace] = startLocation
			updateGenerateButtonState()
			refreshRoutePreview()
		}
	}

	private var endLocation: SearchPlace? {
		didSet {
			routeCard.setEndLocation(endLocation?.name)
			Defaults[.generateTripEndPlace] = endLocation
			updateGenerateButtonState()
			refreshRoutePreview()
		}
	}

	private var departureTime: DepartureTime = .now {
		didSet { departureCard.setValue(departureTime.displayText) }
	}

	/// 最高速度（用户单位 km/h 或 mph），nil 为不限速
	private var topSpeedValue: Double?

	/// 项目 idiom：未设置单位偏好视为英制
	private var useMiles: Bool { Defaults[.user]?.speedUnit != .kmh }

	/// 生成中防重入，期间按钮禁用
	private var isGenerating = false {
		didSet { updateGenerateButtonState() }
	}

	/// 海拔查询（隐藏 MapView 垫底，首次生成时挂到 view 上）
	private lazy var elevationProvider = TerrainElevationProvider(hostView: view)

	/// 路线预览与缩略图导出共用：exportSquareImage 走独立 Snapshotter，与上屏相机无关
	private lazy var previewMapView = TrackingMapView().then {
		$0.showsUserLocation = false
		$0.hidesMapboxOrnaments = true
		// 静态预览，禁用地图手势
		$0.isUserInteractionEnabled = false
	}

	/// 地图卡片外层：承阴影，样式与路线/出发时间卡片一致
	private lazy var mapCardView = UIView().then {
		$0.backgroundColor = .white
		$0.layer.cornerRadius = 14
		$0.layer.shadowColor = UIColor.black.cgColor
		$0.layer.shadowOpacity = 0.2
		$0.layer.shadowOffset = .zero
		$0.layer.shadowRadius = 1.2
		$0.layer.masksToBounds = false
	}

	/// 地图卡片内层：圆角裁剪地图（外层为出阴影不能 masksToBounds）
	private lazy var mapClipView = UIView().then {
		$0.layer.cornerRadius = 14
		$0.clipsToBounds = true
	}

	/// 预览请求防竞态：新选择会取消旧任务
	private var previewTask: Task<Void, Never>?

	/// 路线先于布局到达时挂起取景，等 viewDidLayoutSubviews 再执行
	/// （zoomToFitTrack 按地图当前尺寸算相机，首次进入恢复上次选择时地图尺寸还是 0）
	private var needsPreviewCameraFit = false

	/// 已取回的预览路线及其起终点，Generate 时命中则免重复请求
	private var previewedRoute: (
		origin: CLLocationCoordinate2D,
		destination: CLLocationCoordinate2D,
		route: MapboxDirectionsRes
	)?

	private lazy var routeCard = GenerateTripRouteCardView().then {
		$0.onStartTapped = { [weak self] in self?.handleSelectStartLocation() }
		$0.onEndTapped = { [weak self] in self?.handleSelectEndLocation() }
	}

	private lazy var departureCard = GenerateTripDepartureCardView().then {
		$0.setValue(departureTime.displayText)
		$0.onTap = { [weak self] in self?.presentDepartureTimeSheet() }
	}

	private lazy var topSpeedCard = GenerateTripTopSpeedCardView(
		unitText: useMiles ? "mph" : "km/h"
	).then {
		$0.onValueChanged = { [weak self] value in self?.topSpeedValue = value }
	}

	private lazy var generateButton = UIButton.bud.create(
		using: .prominentGlass().normal { style in
			style.title = "Generate"
			style.font = .bud.heavy(size: 16)
			style.cornerStyle = .fixed
			style.cornerRadius = 22
		}
	).then {
		$0.bud.addAction(for: .touchDown) { $0.bud.makeImpactHapticEffect() }
		$0.bud.addAction { [weak self] _ in self?.handleGenerate() }
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		navBar.setTitle("Generate Trip")
		commonInit()
		restoreLastSelection()
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		if needsPreviewCameraFit {
			fitPreviewCamera()
		}
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutViews()
		// 点卡片外收起速度输入键盘；不拦截触摸，各卡片自身的 tap 照常响应
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleBackgroundTap))
		tap.cancelsTouchesInView = false
		view.addGestureRecognizer(tap)
	}

	private func addSubviews() {
		view.addSubview(routeCard)
		view.addSubview(departureCard)
		view.addSubview(topSpeedCard)
		view.addSubview(mapCardView)
		mapCardView.addSubview(mapClipView)
		mapClipView.addSubview(previewMapView)
		view.addSubview(generateButton)
	}

	private func layoutViews() {
		routeCard.snp.makeConstraints { make in
			make.top.equalTo(safeAreaLayoutGuide).offset(18)
			make.leading.trailing.equalTo(safeAreaLayoutGuide).inset(16)
		}
		departureCard.snp.makeConstraints { make in
			make.top.equalTo(routeCard.snp.bottom).offset(12)
			make.leading.trailing.equalTo(routeCard)
		}
		topSpeedCard.snp.makeConstraints { make in
			make.top.equalTo(departureCard.snp.bottom).offset(12)
			make.leading.trailing.equalTo(routeCard)
		}
		mapCardView.snp.makeConstraints { make in
			make.top.equalTo(topSpeedCard.snp.bottom).offset(12)
			make.leading.trailing.equalTo(routeCard)
			// 1:1 正方形预览，小屏放不下时让位于底部按钮
			make.height.equalTo(mapCardView.snp.width).priority(.high)
			make.bottom.lessThanOrEqualTo(generateButton.snp.top).offset(-12)
		}
		mapClipView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		previewMapView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		generateButton.snp.makeConstraints { make in
			make.leading.trailing.equalTo(safeAreaLayoutGuide).inset(16)
			make.height.equalTo(46)
			make.bottom.equalTo(view.safeAreaLayoutGuide)
		}
	}

	// MARK: - Private

	/// 恢复上次选择的起点/终点（didSet 会刷新卡片与按钮态）
	private func restoreLastSelection() {
		startLocation = Defaults[.generateTripStartPlace]
		endLocation = Defaults[.generateTripEndPlace]
	}

	/// 起点、终点齐备且不在生成中才可点 Generate
	private func updateGenerateButtonState() {
		let isEnabled = startLocation != nil && endLocation != nil && !isGenerating
		generateButton.isEnabled = isEnabled
		generateButton.alpha = isEnabled ? 1 : 0.5
	}

	/// 起终点齐备后拉取路线绘制预览；只用路线几何，不做逐点速度模拟与海拔查询
	private func refreshRoutePreview() {
		previewTask?.cancel()
		guard
			let origin = startLocation?.locationCoordinate,
			let destination = endLocation?.locationCoordinate
		else {
			previewedRoute = nil
			previewMapView.clearTrack()
			return
		}
		previewTask = Task { [weak self] in
			do {
				let route = try await MapboxService.fetchDirections(
					origin: origin,
					destination: destination
				)
				guard let self, !Task.isCancelled else { return }
				previewedRoute = (origin, destination, route)
				previewMapView.updateTrack(
					segments: [
						Self.routeLocations(from: route, origin: origin, destination: destination)
					],
					animated: false
				)
				fitPreviewCamera()
			} catch {
				BUDLog("Fetch route preview failed: \(error)")
			}
		}
	}

	/// 相机适配到轨迹范围；布局未就绪时挂起等 viewDidLayoutSubviews，地图未加载完时挂到加载回调
	private func fitPreviewCamera() {
		guard previewMapView.bounds.height > 0 else {
			needsPreviewCameraFit = true
			return
		}
		needsPreviewCameraFit = false
		let fit: () -> Void = { [weak self] in
			self?.previewMapView.zoomToFitTrack(
				padding: UIEdgeInsets(top: 24, left: 24, bottom: 24, right: 24),
				maxZoom: 16,
				animated: false
			)
		}
		if previewMapView.isMapLoaded {
			fit()
		} else {
			previewMapView.onMapLoaded = fit
		}
	}

	/// 路线几何 + 首末连接段转坐标点（与生成轨迹同一口径，仅坐标，无速度/海拔/时间戳）
	private static func routeLocations(
		from route: MapboxDirectionsRes,
		origin: CLLocationCoordinate2D,
		destination: CLLocationCoordinate2D
	) -> [CLLocation] {
		GenerateTripService
			.trackCoordinates(route: route, origin: origin, destination: destination)
			.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
	}

	// MARK: - Actions

	private func handleSelectStartLocation() {
		// 显式标注闭包类型，保证注册处 `ctx as? (SearchPlace) -> Void` 强转成功
		let onSelect: (SearchPlace) -> Void = { [weak self] place in
			self?.startLocation = place
		}
		Task { [weak self] in
			await self?.view.window?.bud.router?.open(route: .searchPlace, ctx: onSelect)
		}
	}

	private func handleSelectEndLocation() {
		let onSelect: (SearchPlace) -> Void = { [weak self] place in
			self?.endLocation = place
		}
		Task { [weak self] in
			await self?.view.window?.bud.router?.open(route: .searchPlace, ctx: onSelect)
		}
	}

	@objc private func handleBackgroundTap() {
		view.endEditing(true)
	}

	private func presentDepartureTimeSheet() {
		let controller = DepartureTimeSheetController(current: departureTime)
		controller.onDone = { [weak self] result in
			self?.departureTime = result
		}
		present(controller, animated: false)
	}

	/// 生成模拟行程：路线（分段速度/信号灯停车）→ 海拔 → 缩略图 → 创建 → 跳详情
	private func handleGenerate() {
		guard !isGenerating else { return }
		guard
			let origin = startLocation?.locationCoordinate,
			let destination = endLocation?.locationCoordinate
		else { return }

		view.endEditing(true)
		// 用户单位换算为 m/s（因子与 TrackPlaybackEngine 一致）
		let maxSpeed = topSpeedValue.map { useMiles ? $0 / 2.237 : $0 / 3.6 }
		isGenerating = true
		HUD.show()
		Task { [weak self] in
			guard let self else { return }
			do {
				// 预览已取到同起终点的路线时直接复用，免一次 Directions 请求
				let route: MapboxDirectionsRes
				if let previewed = previewedRoute,
					previewed.origin.latitude == origin.latitude,
					previewed.origin.longitude == origin.longitude,
					previewed.destination.latitude == destination.latitude,
					previewed.destination.longitude == destination.longitude {
					route = previewed.route
				} else {
					route = try await MapboxService.fetchDirections(
						origin: origin,
						destination: destination
					)
				}
				let trip = GenerateTripService.makeTrip(
					route: route,
					origin: origin,
					destination: destination,
					departure: departureTime,
					maxSpeed: maxSpeed
				)
				let elevations = await elevationProvider.elevations(
					for: trip.locations.map(\.coordinate)
				)
				let locations = Self.applying(elevations: elevations, to: trip.locations)

				previewMapView.updateTrack(segments: [locations], animated: false)
				guard let image = await exportSquareImage() else {
					await finishGenerating(errorMessage: "Unable to export map image. Please try again.")
					return
				}

				let activity = try await ActivityService.create(
					title: RecordActivityViewModel.generateTripName(for: trip.startDate),
					notes: "",
					startDate: trip.startDate,
					// 模拟行程无「结束记录」动作，结束时刻即行程自然结束（duration 含模拟停车）
					endDate: trip.startDate.addingTimeInterval(trip.duration),
					duration: trip.duration,
					distance: trip.distance,
					trackImage: image,
					trackSegments: [locations]
				)
				await finishGenerating(errorMessage: nil)
				await view.window?.bud.router?.open(
					route: .activityDetail(id: activity.activityId, automaticallyPresentsShare: true)
				)
			} catch {
				BUDLog("Generate trip failed: \(error)")
				await finishGenerating(errorMessage: "Unable to generate trip. Please try again.")
			}
		}
	}

	// MARK: - Generate Helpers

	/// 收尾：复位状态、收 HUD，失败时报错
	private func finishGenerating(errorMessage: String?) async {
		isGenerating = false
		await HUD.dismiss()
		if let errorMessage {
			HUD.showError(errorMessage)
		}
	}

	private func exportSquareImage() async -> UIImage? {
		await withCheckedContinuation { continuation in
			previewMapView.exportSquareImage(sideLength: UIScreen.main.bounds.width) { image in
				continuation.resume(returning: image)
			}
		}
	}

	/// 把海拔逐点写回（CLLocation 属性只读，需重建）
	private static func applying(
		elevations: [Double],
		to locations: [CLLocation]
	) -> [CLLocation] {
		guard elevations.count == locations.count else { return locations }
		return zip(locations, elevations).map { location, altitude in
			CLLocation(
				coordinate: location.coordinate,
				altitude: altitude,
				horizontalAccuracy: location.horizontalAccuracy,
				verticalAccuracy: location.verticalAccuracy,
				course: location.course,
				speed: location.speed,
				timestamp: location.timestamp
			)
		}
	}
}
