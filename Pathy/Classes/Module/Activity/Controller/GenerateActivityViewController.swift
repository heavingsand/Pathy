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
		}
	}

	private var endLocation: SearchPlace? {
		didSet {
			routeCard.setEndLocation(endLocation?.name)
			Defaults[.generateTripEndPlace] = endLocation
			updateGenerateButtonState()
		}
	}

	private var departureTime: DepartureTime = .now {
		didSet { departureCard.setValue(departureTime.displayText) }
	}

	/// 生成中防重入，期间按钮禁用
	private var isGenerating = false {
		didSet { updateGenerateButtonState() }
	}

	/// 海拔查询（隐藏 MapView 垫底，首次生成时挂到 view 上）
	private lazy var elevationProvider = TerrainElevationProvider(hostView: view)

	/// 缩略图导出：exportSquareImage 走独立 Snapshotter，无需上屏
	private lazy var exportMapView = TrackingMapView()

	private lazy var routeCard = GenerateTripRouteCardView().then {
		$0.onStartTapped = { [weak self] in self?.handleSelectStartLocation() }
		$0.onEndTapped = { [weak self] in self?.handleSelectEndLocation() }
	}

	private lazy var departureCard = GenerateTripDepartureCardView().then {
		$0.setValue(departureTime.displayText)
		$0.onTap = { [weak self] in self?.presentDepartureTimeSheet() }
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

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutViews()
	}

	private func addSubviews() {
		view.addSubview(routeCard)
		view.addSubview(departureCard)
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
		generateButton.snp.makeConstraints { make in
			make.leading.trailing.equalTo(safeAreaLayoutGuide).inset(16)
			make.height.equalTo(46)
			make.bottom.equalTo(safeAreaLayoutGuide)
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

		isGenerating = true
		HUD.show()
		Task { [weak self] in
			guard let self else { return }
			do {
				let route = try await MapboxService.fetchDirections(
					origin: origin,
					destination: destination
				)
				let trip = GenerateTripService.makeTrip(route: route, departure: departureTime)
				let elevations = await elevationProvider.elevations(
					for: trip.locations.map(\.coordinate)
				)
				let locations = Self.applying(elevations: elevations, to: trip.locations)

				exportMapView.updateTrack(segments: [locations], animated: false)
				guard let image = await exportSquareImage() else {
					await finishGenerating(errorMessage: "Unable to export map image. Please try again.")
					return
				}

				let activity = try await ActivityService.create(
					title: RecordActivityViewModel.generateTripName(for: trip.startDate),
					notes: "",
					startDate: trip.startDate,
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
			exportMapView.exportSquareImage(sideLength: UIScreen.main.bounds.width) { image in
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
