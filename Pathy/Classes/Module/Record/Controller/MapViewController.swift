//
//  MapViewController.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import SnapKit
import Combine
import CoreLocation

/// 地图追踪页面 - 显示地图、轨迹、统计数据和控制按钮
final class MapViewController: BUDViewController {

	// MARK: - Properties

	/// 视图模型
	private let viewModel = MapViewModel()

	/// 订阅存储
	private var cancellables = Set<AnyCancellable>()

	/// 是否已完成初始定位
	private var hasInitialLocationCentered = false

	/// 上一次的定位状态（用于检测权限变化）
	private var previousLocationState: LocationServiceState = .checking

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()

		setupUI()
		setupBindings()
		setupNotifications()
		viewModel.requestLocationPermission()
	}

	deinit {
		NotificationCenter.default.removeObserver(self)
	}

	// MARK: - Setup UI

	private func setupUI() {
		view.backgroundColor = .white

		// 添加地图视图
		view.addSubview(mapView)
		mapView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		// 添加底部数据视图与控制视图（数据视图在下层，控制视图在上层）
		view.addSubview(statsView)
		view.addSubview(controlView)

		controlView.snp.makeConstraints { make in
			make.leading.trailing.bottom.equalToSuperview()
		}
		statsView.snp.makeConstraints { make in
			make.leading.equalToSuperview().offset(14)
			make.trailing.equalToSuperview().offset(-14)
			make.bottom.equalTo(controlView.snp.top).offset(-15)
		}

		setupNavBarItems()

		#if DEBUG
		setupDebugButtons()
		#endif
	}

	private func setupNavBarItems() {
		#if DEBUG
		navBar.setBackImage("nav_back_bordered", style: .bordered)
		// 定位按钮（仅 DEBUG，着色表达权限状态，见 updateLocationButtonState）
		navBar.setRightItem(
			image: UIImage(systemName: "location.fill"),
			style: .bordered
		) { [weak self] in
			self?.handleLocationTapped()
		}
		#else
		navBar.setBackButtonHidden(true)
		#endif
	}

	/// 开始/结束记录时更新两视图布局（数据视图放大全屏、控制视图高度自适应）
	private func updateRecordingLayout(for state: TrackingState) {
		let isTracking = state.isActive
		#if DEBUG
		// 隐藏/显示导航按钮（追踪时隐藏返回与定位按钮）
		navBar.setBackButtonHidden(isTracking)
		navBar.setRightItemHidden(isTracking)
		#endif
		UIView.animate(withDuration: 0.3) {
			// 追踪时隐藏地图，显示全屏统计
			self.mapView.alpha = isTracking ? 0 : 1
			// 数据视图：紧凑卡片 ↔ 全屏；控制视图高度由 intrinsicContentSize 自适应
			self.statsView.mode = isTracking ? .expanded : .compact
			self.statsView.snp.remakeConstraints { make in
				if isTracking {
					make.top.leading.trailing.equalToSuperview()
					make.bottom.equalTo(self.controlView.snp.top)
				} else {
					make.leading.equalToSuperview().offset(14)
					make.trailing.equalToSuperview().offset(-14)
					make.bottom.equalTo(self.controlView.snp.top).offset(-15)
				}
			}
			self.view.layoutIfNeeded()
		}
		#if DEBUG
		// 调试按钮始终可见且在最顶层
		view.bringSubviewToFront(testButton)
		view.bringSubviewToFront(zoomModeButton)
		#endif
	}

	// MARK: - Bindings

	private func setupBindings() {
		// 监听定位状态变化
		viewModel.$locationState
			.receive(on: DispatchQueue.main)
			.sink { [weak self] state in
				guard let self = self else { return }
				self.statsView.locationState = state
				self.controlView.locationState = state
				self.updateLocationButtonState(state)

				// 检测是否从未授权变为已授权
				if state == .available && self.previousLocationState != .available {
					BUDLog("Location permission granted, refreshing map location")
					// 权限刚授予，刷新地图位置显示
					self.hasInitialLocationCentered = false
					self.mapView.refreshUserLocation()
				}
				self.previousLocationState = state
			}
			.store(in: &cancellables)

		// 监听追踪状态变化
		viewModel.$trackingState
			.receive(on: DispatchQueue.main)
			.sink { [weak self] state in
				guard let self = self else { return }
				self.controlView.state = state
				// 追踪/暂停中屏蔽侧滑返回，防止误退丢失记录
				self.isShieldGestureBack = state.isActive
				self.updateRecordingLayout(for: state)
			}
			.store(in: &cancellables)

		// 监听时长变化
		viewModel.$duration
			.receive(on: DispatchQueue.main)
			.sink { [weak self] duration in
				self?.statsView.duration = duration
			}
			.store(in: &cancellables)

		// 监听距离变化
		viewModel.$distance
			.receive(on: DispatchQueue.main)
			.sink { [weak self] distance in
				self?.statsView.distance = distance
			}
			.store(in: &cancellables)

		// 监听平均速度变化
		viewModel.$averageSpeed
			.receive(on: DispatchQueue.main)
			.sink { [weak self] speed in
				self?.statsView.averageSpeed = speed
			}
			.store(in: &cancellables)

		// 监听实时速度变化（预留给下一版 UI 使用）
		viewModel.$currentSpeed
			.receive(on: DispatchQueue.main)
			.sink { speed in
				// 下一版在 UI 上显示实时速度
				BUDLog("Current speed: \(speed) m/s")
			}
			.store(in: &cancellables)

		// 监听当前位置变化
		viewModel.$currentLocation
			.receive(on: DispatchQueue.main)
			.sink { [weak self] location in
				guard let location = location else { return }
				self?.handleLocationUpdate(location)
			}
			.store(in: &cancellables)

		// 监听轨迹段变化
		viewModel.$trackSegments
			.receive(on: DispatchQueue.main)
			.sink { [weak self] segments in
				self?.mapView.updateTrack(segments: segments, animated: false)
			}
			.store(in: &cancellables)
	}

	// MARK: - Notifications

	private func setupNotifications() {
		// 监听 App 从后台回到前台
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleAppWillEnterForeground),
			name: UIApplication.willEnterForegroundNotification,
			object: nil
		)
	}

	@objc private func handleAppWillEnterForeground() {
		BUDLog("App will enter foreground, checking location permission")

		// 已有权限时请求位置更新并刷新地图显示
		guard viewModel.locationState.isAvailable else { return }
		viewModel.startUpdatingCurrentLocation()
		mapView.refreshUserLocation()

		// 如果当前有位置，居中到用户位置
		if let location = viewModel.currentLocation {
			mapView.centerTo(location.coordinate, animated: true)
		} else {
			// 没有位置，重置标记以便下次位置更新时居中
			hasInitialLocationCentered = false
		}
	}

	// MARK: - Actions

	@objc private func handleLocationTapped() {
		if viewModel.locationState.isAvailable {
			mapView.centerToUserLocation()
		} else {
			// 定位不可用时，打开设置
			viewModel.openSettings()
		}
	}

	private func handleStart() {
		viewModel.startTracking()

		// 居中到用户位置
		mapView.centerToUserLocation()
	}

	private func handlePause() {
		viewModel.pauseTracking()

		// 开始新的轨迹段
		mapView.startNewSegment()
	}

	private func handleResume() {
		viewModel.resumeTracking()
	}

	private func handleStop() {
		viewModel.stopTracking()

		// 缩放到完整轨迹
		mapView.zoomToFitTrack()

		// 导出轨迹图片并跳转到保存页面
		navigateToSaveActivity()
	}

	// MARK: - Private Methods

	private func handleLocationUpdate(_ location: CLLocation) {
		// 如果正在追踪，添加点到地图
		if viewModel.trackingState == .tracking {
			mapView.appendPoint(location.coordinate)
		}

		// 首次获取位置时，居中地图（只执行一次）
		if !hasInitialLocationCentered && viewModel.trackingState == .idle {
			hasInitialLocationCentered = true
			mapView.centerTo(location.coordinate, zoom: 15, animated: true)
		}
	}

	/// 地图加载完成后的处理
	private func handleMapLoaded() {
		BUDLog("Map loaded")

		// 如果还没有居中过，且有当前位置，则居中到当前位置
		if !hasInitialLocationCentered, let location = viewModel.currentLocation {
			hasInitialLocationCentered = true
			mapView.centerTo(location.coordinate, zoom: 15, animated: true)
		}
	}

	private func updateLocationButtonState(_ state: LocationServiceState) {
		#if DEBUG
		// 用着色表达定位权限状态（蓝=可用、红=拒绝、灰=检查中）
		switch state {
		case .available:
			navBar.setRightItemTintColor(UIColor(hexString: "#6366F1"))
		case .denied, .disabled:
			navBar.setRightItemTintColor(UIColor(hexString: "#EF4444"))
		case .checking:
			navBar.setRightItemTintColor(.gray)
		}
		#endif
	}

	// MARK: - Navigation

	/// 跳转到保存活动页面
	private func navigateToSaveActivity() {
		// 创建活动数据
		let activityData = ActivityData(
			duration: viewModel.duration,
			distance: viewModel.distance,
			averageSpeed: viewModel.averageSpeed,
			trackSegments: viewModel.trackSegments,
			useMiles: viewModel.useMiles,
			tripName: viewModel.tripName
		)

		// 跳转到保存页面，传入图片导出闭包
		let saveVC = SaveActivityViewController(activityData: activityData) { [weak self] completion in
			self?.mapView
				.exportSquareImage(
					sideLength: UIScreen.main.bounds.width,
					completion: completion
				)
		}
		saveVC.onSaveSuccess = { [weak self] in
			self?.viewModel.resetTracking()
		}

		navigationController?.pushViewController(saveVC, animated: true)
	}

	// MARK: - Lazyload

	/// 地图视图
	private lazy var mapView: TrackingMapView = {
		let view = TrackingMapView()
		view.showsUserLocation = true
		view.onMapLoaded = { [weak self] in
			self?.handleMapLoaded()
		}
		return view
	}()

	/// 数据记录视图（顶部）
	private lazy var statsView: ActivityRecordingStatsView = {
		let view = ActivityRecordingStatsView()
		view.mode = .compact
		view.tripName = viewModel.tripName
		view.useMiles = viewModel.useMiles
		view.onOpenSettings = { [weak self] in self?.viewModel.openSettings() }
		return view
	}()

	/// 控制视图（底部）
	private lazy var controlView: ActivityRecordingControlView = {
		let view = ActivityRecordingControlView()
		view.onStart = { [weak self] in self?.handleStart() }
		view.onPause = { [weak self] in self?.handlePause() }
		view.onResume = { [weak self] in self?.handleResume() }
		view.onStop = { [weak self] in self?.handleStop() }
		return view
	}()

	#if DEBUG
	/// 测试按钮（仅DEBUG模式显示）
	private lazy var testButton: UIButton = {
		let button = UIButton(type: .system)
		button.setImage(UIImage(systemName: "waveform.path.ecg"), for: .normal)
		button.tintColor = UIColor(hexString: "#FF680A")
		button.backgroundColor = UIColor.white.withAlphaComponent(0.9)
		button.layer.cornerRadius = 20
		button.layer.shadowColor = UIColor.black.cgColor
		button.layer.shadowOffset = CGSize(width: 0, height: 2)
		button.layer.shadowRadius = 4
		button.layer.shadowOpacity = 0.1
		button.bud.addAction { [weak self] _ in
			self?.handleTestTapped()
		}
		return button
	}()

	/// 导出缩放策略切换按钮（仅 DEBUG，对比三种放大边界效果）
	private lazy var zoomModeButton: UIButton = {
		let button = UIButton(type: .system)
		button.setTitle(mapView.exportZoomMode.debugShortTitle, for: .normal)
		button.titleLabel?.font = .bud.medium(size: 10)
		button.tintColor = UIColor(hexString: "#FF680A")
		button.backgroundColor = UIColor.white.withAlphaComponent(0.9)
		button.layer.cornerRadius = 20
		button.layer.shadowColor = UIColor.black.cgColor
		button.layer.shadowOffset = CGSize(width: 0, height: 2)
		button.layer.shadowRadius = 4
		button.layer.shadowOpacity = 0.1
		button.bud.addAction { [weak self] _ in
			self?.handleZoomModeTapped()
		}
		return button
	}()
	#endif

}

#if DEBUG
// MARK: - Testing

extension MapViewController {

	/// 安装调试按钮（测试轨迹 + 导出缩放策略切换，悬浮在最顶层）
	private func setupDebugButtons() {
		view.addSubview(testButton)
		testButton.snp.makeConstraints { make in
			make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-300)
			make.trailing.equalToSuperview().offset(-16)
			make.width.height.equalTo(40)
		}
		view.addSubview(zoomModeButton)
		zoomModeButton.snp.makeConstraints { make in
			make.bottom.equalTo(testButton.snp.top).offset(-10)
			make.trailing.equalToSuperview().offset(-16)
			make.width.height.equalTo(40)
		}
		// 确保调试按钮始终在最顶层
		view.bringSubviewToFront(testButton)
		view.bringSubviewToFront(zoomModeButton)
	}

	/// 循环切换导出缩放策略
	private func handleZoomModeTapped() {
		let all = ExportZoomMode.allCases
		let currentIndex = all.firstIndex(of: mapView.exportZoomMode) ?? 0
		let next = all[(currentIndex + 1) % all.count]
		mapView.exportZoomMode = next
		zoomModeButton.setTitle(next.debugShortTitle, for: .normal)
		HUD.showMessage("导出缩放：\(next.debugDisplayName)")
	}

	private func handleTestTapped() {
		// 生成短距离测试路线（约 40 米跨度）：三种导出缩放策略只在短轨迹下才分化，
		// 长轨迹（适配 zoom 低于所有上限）三种策略结果相同
		let testSegments = mapView.generateTestTrack(radius: 0.0002)

		// 显示测试路线并 fit 到屏幕（模拟真实停止流程，screenScale 策略依赖实况相机缩放）
		mapView.updateTrack(segments: testSegments, animated: true)
		mapView.zoomToFitTrack(animated: false)

		// 延迟确保路线渲染完成后导出
		Task { @MainActor [weak self] in
			try? await Task.sleep(nanoseconds: 500_000_000)
			guard let self = self else { return }

			HUD.show()

			// 导出正方形图片
			self.mapView.exportSquareImage(sideLength: UIScreen.main.bounds.width) { [weak self] image in
				guard let self = self else { return }

				// 计算测试数据
				var totalDistance: Double = 0
				for segment in testSegments {
					for i in 1..<segment.count {
						let from = CLLocation(latitude: segment[i-1].latitude, longitude: segment[i-1].longitude)
						let to = CLLocation(latitude: segment[i].latitude, longitude: segment[i].longitude)
						totalDistance += from.distance(from: to)
					}
				}
				let duration = totalDistance / 10.0 // 假设平均10米/秒

				// 通过后端创建测试活动（与正式保存流程一致）
				Task { @MainActor in
					do {
						let activity = try await ActivityService.create(
							title: self.viewModel.tripName,
							notes: "Test track generated for debugging",
							duration: duration,
							distance: totalDistance,
							trackImage: image,
							trackSegments: testSegments
						)
						BUDLog("Test activity saved successfully: \(activity.activityId)")
						HUD.showMessage("Test track saved!")

						// 清除地图上的测试路线
						self.mapView.clearTrack()
					} catch {
						BUDLog("Failed to save test activity: \(error)")
						HUD.showMessage("Failed to save test track")
					}
				}
			}
		}
	}

}

private extension ExportZoomMode {

	/// 调试按钮缩写
	var debugShortTitle: String {
		switch self {
		case .screenScale: return "SCR"
		case .fitTrack:    return "FIT"
		case .streetLevel: return "S17"
		}
	}

	/// HUD 提示名称
	var debugDisplayName: String {
		switch self {
		case .screenScale: return "屏幕比例"
		case .fitTrack:    return "轨迹比例"
		case .streetLevel: return "街道级上限"
		}
	}
}
#endif
