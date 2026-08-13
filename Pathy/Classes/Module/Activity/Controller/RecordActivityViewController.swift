//
//  RecordActivityViewController.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import SnapKit
import Combine
import CoreLocation
import Defaults

/// 记录活动页面 - 显示地图、轨迹、统计数据和控制按钮
final class RecordActivityViewController: BUDViewController {

	// MARK: - Properties

	/// 视图模型
	private let viewModel = RecordActivityViewModel()

	/// 订阅存储
	private var cancellables = Set<AnyCancellable>()

	/// 是否已完成初始定位
	private var hasInitialLocationCentered = false

	/// 上一次的定位状态（用于检测权限变化）
	private var previousLocationState: LocationServiceState = .checking

	/// 统计视图是否处于全屏模式（用户点击驱动，结束录制时强制复位）
	private var isStatsExpanded = false

	/// 是否正在导图并保存活动
	private var isSavingActivity = false

	/// 追踪态（页面级）：相机跟随用户、行驶方向朝上；自由态相机不跟随、箭头按朝向旋转
	private var isFocusModeEnabled = true

	/// 后台 App 刷新引导弹窗（防重复弹出）
	///
	/// 用 weak：点遮罩关闭时不会走按钮回调，靠弱引用自动置空，保证下次激活还能再提醒。
	private weak var backgroundRefreshPopupController: UIViewController?

	/// 后台 App 刷新是否可用（关闭时 App 在后台会被挂起，无法持续记录轨迹）
	private var isBackgroundRefreshAvailable: Bool {
		UIApplication.shared.backgroundRefreshStatus == .available
	}

	#if DEBUG
	/// DEBUG：mock 轨迹（「Mock 保存轨迹」开启时 handleStop 生成，保存时替代真实轨迹）
	private var mockTrackSegments: [[CLLocation]]?

	/// DEBUG：生成一条接近真实驾驶的 mock 轨迹（沿街区直行 + 偶尔转弯，
	/// 带时间戳与速度，约 5 分钟 / 3 公里），无法实测真实轨迹时验证保存链路用
	private func makeMockTrackSegments() -> [[CLLocation]] {
		let center = LocationManager.shared.currentLocation?.coordinate
			?? CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839)
		var latitude = center.latitude
		var longitude = center.longitude
		var heading = Double.random(in: 0..<360)
		// 直行一段再转弯，模拟街区驾驶
		var straightRemaining = Int.random(in: 15...40)
		let startTime = Date().addingTimeInterval(-300)
		var points: [CLLocation] = []
		for second in 0..<300 {
			let speed = Double.random(in: 9...14)  // 约 32~50 km/h
			straightRemaining -= 1
			if straightRemaining <= 0 {
				heading += ([90.0, -90.0, 45.0, -45.0].randomElement() ?? 90)
					+ .random(in: -6...6)
				straightRemaining = Int.random(in: 15...40)
			} else {
				// 直行时的微小方向抖动
				heading += .random(in: -1.5...1.5)
			}
			let radians = heading * .pi / 180
			latitude += speed * cos(radians) / 111_320
			longitude += speed * sin(radians) / (111_320 * cos(latitude * .pi / 180))
			points.append(
				CLLocation(
					coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
					altitude: 30 + sin(Double(second) / 40) * 15,
					horizontalAccuracy: 5,
					verticalAccuracy: 5,
					course: heading.truncatingRemainder(dividingBy: 360),
					speed: speed,
					timestamp: startTime.addingTimeInterval(Double(second))
				)
			)
		}
		return [points]
	}
	#endif

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()

		setupUI()
		setupBindings()
		setupNotifications()
		viewModel.requestLocationPermission()
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		// 录制页可见期间开启定位（未授权时内部忽略，授权后由 locationState 回调补启动）
		viewModel.startUpdatingCurrentLocation()
		// super 会把 navBarContainer 提到最前，缩小按钮需在其上才能收到点击
		view.bringSubviewToFront(collapseButton)
	}

	override func viewDidDisappear(_ animated: Bool) {
		super.viewDidDisappear(animated)
		// 离开录制页（进保存页/其他页面）停止定位；追踪中由 LocationManager 内部忽略
		viewModel.stopUpdatingCurrentLocation()
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		// 底部被 statsView/controlView 遮挡，居中目标应落在可视区域（屏幕顶 → statsView 顶边）中心；
		// 仅 compact 模式下更新（expanded 时 statsView 全屏、地图已隐藏，保留上次值）
		guard !isStatsExpanded else { return }
		let occludedHeight = view.bounds.height - statsView.frame.minY
		mapView.cameraPadding = UIEdgeInsets(top: 0, left: 0, bottom: max(0, occludedHeight), right: 0)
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
		// 追踪/自由模式切换按钮：z 序在 statsView 之下（计时页全屏时被盖住）
		view.insertSubview(focusModeButton, belowSubview: statsView)

		controlView.snp.makeConstraints { make in
			make.leading.trailing.bottom.equalToSuperview()
		}
		statsView.snp.makeConstraints { make in
			make.leading.equalToSuperview().offset(14)
			make.trailing.equalToSuperview().offset(-14)
			make.bottom.equalTo(controlView.snp.top).offset(-15)
		}
		focusModeButton.snp.makeConstraints { make in
			make.trailing.equalToSuperview().offset(-14)
			make.bottom.equalTo(statsView.snp.top).offset(-15)
			make.width.height.equalTo(50)
		}

		// 全屏模式右上角的缩小按钮（最后添加，z 序最高，盖住全屏 statsView）
		view.addSubview(collapseButton)
		collapseButton.snp.makeConstraints { make in
			// 44 触点 + 30pt 图标居中 → 视觉距安全区顶 7 / 距右 15
			make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
			make.trailing.equalToSuperview().offset(-8)
			make.width.height.equalTo(44)
		}

		setupNavBarItems()
	}

	private func setupNavBarItems() {
		navBar.setBackImage("nav_back_bordered", style: .bordered)
	}

	/// 按 isStatsExpanded 切换统计视图 compact/expanded 布局（0.3s 动画）
	private func updateStatsLayout() {
		let expanded = isStatsExpanded
		UIView.animate(withDuration: 0.3) {
			// 仅全屏模式隐藏地图，compact 录制中地图保持可见
			self.mapView.alpha = expanded ? 0 : 1
			self.focusModeButton.alpha = expanded ? 0 : 1
			// alpha 归零后按钮不响应触摸，无需切 isHidden
			self.collapseButton.alpha = expanded ? 1 : 0
			// 数据视图：紧凑卡片 ↔ 全屏；控制视图高度由 intrinsicContentSize 自适应
			self.statsView.mode = expanded ? .expanded : .compact
			self.statsView.snp.remakeConstraints { make in
				if expanded {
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

				// 检测是否从未授权变为已授权
				if state == .available && self.previousLocationState != .available {
					BUDLog("Location permission granted, refreshing map location")
					// 权限刚授予，开启定位并刷新地图位置显示
					self.viewModel.startUpdatingCurrentLocation()
					self.hasInitialLocationCentered = false
					self.mapView.refreshUserLocation()
				}
				// 用户在设置把「永不」改回「下次询问」会把权限重置为未决定，
				// 回调到达时补发一次请求（首次进页仍由 viewDidLoad 请求）
				if state == .checking && self.previousLocationState != .checking {
					self.viewModel.requestLocationPermission()
				}
				self.previousLocationState = state
			}
			.store(in: &cancellables)

		// 监听追踪状态变化
		viewModel.$trackingState
			.receive(on: DispatchQueue.main)
			.sink { [weak self] state in
				guard let self = self else { return }
				// 追踪/暂停中屏蔽侧滑返回，防止误退丢失记录
				self.isShieldGestureBack = state.isActive
				// 追踪中路线末端实时延伸到用户位置（暂停时移动不入轨，线尾收回）
				self.mapView.extendsTrackToUserLocation = state == .tracking
				// 录制中隐藏返回按钮（与展开与否无关）
				self.navBar.setBackButtonHidden(state.isActive)
				// 结束/重置录制时强制回 compact
				if !state.isActive {
					self.isStatsExpanded = false
				}
				// 布局刷新放进动画块，QuickLayout 会对增删的子视图（底部按钮、暂停灰条、放大按钮）自动淡入淡出
				UIView.animate(withDuration: 0.3) {
					self.controlView.state = state
					self.statsView.trackingState = state
					self.view.layoutIfNeeded()
				}
				self.updateStatsLayout()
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

		// 监听用户朝向变化
		viewModel.$currentHeading
			.compactMap { $0 }
			.receive(on: DispatchQueue.main)
			.sink { [weak self] heading in
				self?.mapView.updateUserHeading(heading)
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
		// 监听 App 退到后台
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleAppDidEnterBackground),
			name: UIApplication.didEnterBackgroundNotification,
			object: nil
		)
		// 监听 App 前台激活（复查后台刷新权限、对齐计时）
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleAppDidBecomeActive),
			name: UIApplication.didBecomeActiveNotification,
			object: nil
		)
	}

	@objc private func handleAppDidEnterBackground() {
		// 非记录状态退后台立即停止定位（记录中由 LocationManager 内部忽略）
		viewModel.stopUpdatingCurrentLocation()
	}

	@objc private func handleAppDidBecomeActive() {
		// 挂起期间计时器可能漏拍，激活后先按锚点对齐一次时长显示
		viewModel.refreshDurationIfNeeded()

		// 记录进行中后台刷新仍关闭 → 再次提醒；仅提醒，不拦截、不中断当前记录。
		// 不做「只提醒一次」的标记，只要权限没开每次激活都提醒。
		if viewModel.trackingState.isActive, !isBackgroundRefreshAvailable {
			presentBackgroundRefreshPopup()
		}
	}

	@objc private func handleAppWillEnterForeground() {
		BUDLog("App will enter foreground, checking location permission")

		// 已有权限时恢复定位并刷新地图显示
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

	@objc private func handleCollapseTapped() {
		setStatsExpanded(false)
	}

	/// 切换统计视图全屏/紧凑模式
	private func setStatsExpanded(_ expanded: Bool) {
		guard isStatsExpanded != expanded else { return }
		isStatsExpanded = expanded
		updateStatsLayout()
		// 从计时页切回地图默认追踪态
		if !expanded {
			setFocusMode(true)
		}
	}

	private func handleStart() {
		// 后台刷新关闭时后台无法持续记录，先引导用户开启，不进入记录
		guard isBackgroundRefreshAvailable else {
			presentBackgroundRefreshPopup()
			return
		}
		viewModel.startTracking()
		// 开始记录直接进入追踪态
		setFocusMode(true)
	}

	/// 展示后台 App 刷新引导弹窗（Start 时拦截 / 记录中回前台仅提醒）
	private func presentBackgroundRefreshPopup() {
		guard backgroundRefreshPopupController == nil else { return }
		let popupView = BackgroundRefreshPopupView()
		let popupController = presentation.presentPopup(popupView)
		popupView.onNotNow = { [weak self, weak popupController] in
			popupController?.dismiss(animated: true)
			self?.backgroundRefreshPopupController = nil
		}
		popupView.onOpenSettings = { [weak self, weak popupController] in
			popupController?.dismiss(animated: true)
			self?.backgroundRefreshPopupController = nil
			self?.viewModel.openSettings()
		}
		backgroundRefreshPopupController = popupController
	}

	/// 切换追踪/自由态
	private func setFocusMode(_ enabled: Bool) {
		guard isFocusModeEnabled != enabled else { return }
		isFocusModeEnabled = enabled
		// 页面级跟随，与录制状态无关；开启时 didSet 内已动画回用户位置+行驶方向朝上
		mapView.isFollowingUser = enabled
		if !enabled {
			// 按钮脱离追踪：回正北、center 不变
			mapView.resetBearingToNorth()
		}
		updateFocusButton()
	}

	/// 同步模式按钮外观（normal=追踪态指南针，selected=自由态定位准星）
	private func updateFocusButton() {
		focusModeButton.isSelected = !isFocusModeEnabled
		if !isFocusModeEnabled {
			// 自由态图标不随地图旋转
			focusModeButton.transform = .identity
		}
	}

	private func handlePause() {
		// 分段由 LocationManager 在暂停时追加新段，经 $trackSegments 绑定驱动地图刷新
		viewModel.pauseTracking()
	}

	private func handleResume() {
		viewModel.resumeTracking()
		// 恢复记录强制回追踪态
		setFocusMode(true)
	}

	private func handleStop() {
		guard !isSavingActivity else { return }
		isSavingActivity = true

		// 结束时刻取点 Finish 这一刻，导图的一两秒不算进去
		let endDate = Date()

		// 导图 + 保存要一两秒，灵动岛按需求在点击 Finish 时就收掉，不等 stopTracking
		viewModel.endLiveActivity()

		#if DEBUG
		// DEBUG：设置页「Mock 保存轨迹」开启时，用 mock 轨迹生成图片与保存数据
		mockTrackSegments = Defaults[.debugMockActivitySave] ? makeMockTrackSegments() : nil
		if let mockTrackSegments {
			mapView.updateTrack(segments: mockTrackSegments, animated: false)
		}
		#endif

		// 不动实时地图相机：导出走独立 Snapshotter 自行取景，与当前视角无关
		HUD.show()
		mapView.exportSquareImage(sideLength: UIScreen.main.bounds.width) { [weak self] image in
			Task { @MainActor [weak self] in
				guard let self else { return }
				guard let image else {
					isSavingActivity = false
					await HUD.dismiss()
					HUD.showError("Unable to export map image. Please try again.")
					return
				}
				await saveActivity(trackImage: image, endDate: endDate)
			}
		}
	}

	// MARK: - Private Methods

	private func handleLocationUpdate(_ location: CLLocation) {
		// 每次位置更新驱动定位标注（首次创建，之后移动）；
		// 轨迹绘制统一由 $trackSegments 绑定驱动（LocationManager 过滤后的权威数据，
		// 每个新点触发一次 updateTrack），此处不再重复 appendPoint 二次刷新路线图层
		mapView.updateUserLocation(location.coordinate)

		// 首次获取位置时，居中地图（只执行一次）
		if !hasInitialLocationCentered && viewModel.trackingState == .idle {
			hasInitialLocationCentered = true
			mapView.centerTo(location.coordinate, zoom: 15, animated: true)
		}
	}

	/// 地图加载完成后的处理
	private func handleMapLoaded() {
		BUDLog("Map loaded")

		// 已有缓存位置时立即创建定位标注（不等下一次定位更新）
		if let location = viewModel.currentLocation {
			mapView.updateUserLocation(location.coordinate)
		}

		// 如果还没有居中过，且有当前位置，则居中到当前位置
		if !hasInitialLocationCentered, let location = viewModel.currentLocation {
			hasInitialLocationCentered = true
			mapView.centerTo(location.coordinate, zoom: 15, animated: true)
		}
	}

	@MainActor
	private func saveActivity(trackImage: UIImage, endDate: Date) async {
		var trackSegments = viewModel.trackSegments
		var startDate = viewModel.startDate
		var endDate = endDate
		var duration = viewModel.duration
		var distance = viewModel.distance
		#if DEBUG
		// DEBUG：「Mock 保存轨迹」开启时保存数据同样使用 mock 轨迹，时长/距离按 mock 轨迹重算；
		// startDate/endDate 同步取 mock 首末点时间，否则真实时刻 + mock 时长会超过服务端当前时间被校验拒绝
		if let mockTrackSegments {
			trackSegments = mockTrackSegments
			let points = mockTrackSegments.flatMap { $0 }
			startDate = points.first?.timestamp
			endDate = points.last?.timestamp ?? endDate
			if let first = points.first, let last = points.last {
				duration = last.timestamp.timeIntervalSince(first.timestamp)
			}
			distance = zip(points, points.dropFirst()).reduce(0) { total, pair in
				total + pair.1.distance(from: pair.0)
			}
		}
		#endif
		do {
			let activity = try await ActivityService.create(
				title: viewModel.tripName,
				notes: "",
				startDate: startDate,
				endDate: endDate,
				duration: duration,
				distance: distance,
				trackImage: trackImage,
				trackSegments: trackSegments
			)
			BUDLog("Activity saved successfully: \(activity.activityId)")

			await HUD.dismiss()
			viewModel.stopTracking()
			viewModel.resetTracking()

			// 地图路由已包在 NavigationController 里，详情直接 push 到当前栈
			await view.window?.bud.router?.open(
				route: .activityDetail(
					id: activity.activityId,
					automaticallyPresentsShare: true
				)
			)
		} catch {
			isSavingActivity = false
			await HUD.dismiss()
			BUDLog("Failed to save activity: \(error)")
			HUD.showError("Unable to save your activity. Please try again.")
		}
	}

	// MARK: - Lazyload

	/// 地图视图
	private lazy var mapView: TrackingMapView = {
		let view = TrackingMapView()
		view.showsUserLocation = true
		// 录制中终点与用户定位标注重叠，终点旗帜只在导出图与详情页显示
		view.showsEndMarker = false
		// 进页默认追踪态（页面级，与录制状态无关）
		view.isFollowingUser = true
		view.onMapLoaded = { [weak self] in
			self?.handleMapLoaded()
		}
		// 拖拽/缩放/旋转手势脱离追踪，相机停在手势结束处
		view.onFollowingInterrupted = { [weak self] in
			guard let self else { return }
			isFocusModeEnabled = false
			updateFocusButton()
		}
		// 追踪态下指南针图标反向旋转指北。旋转整个按钮（圆形底不变形）：
		// configuration 会重设 imageView.frame，对带 transform 的视图赋 frame 会导致图片形变
		view.onBearingChanged = { [weak self] bearing in
			guard let self, isFocusModeEnabled else { return }
			focusModeButton.transform = CGAffineTransform(
				rotationAngle: CGFloat(-bearing * .pi / 180)
			)
		}
		return view
	}()

	/// 追踪/自由模式切换按钮（normal=追踪态 home-map-auto 指北旋转，selected=自由态 home-map-focus）
	private lazy var focusModeButton: UIButton = {
		let button = UIButton.bud.create(
			using: .plain()
				.normal {
					$0.image = UIImage(named: "home-map-auto")
					$0.backgroundColor = .white
					$0.cornerRadius = 25
					$0.cornerStyle = .fixed
				}
				.selected {
					$0.image = UIImage(named: "home-map-focus")
				}
		)
		// ShadowStyle 走 cfg 需 iOS 18+，直接用 layer 投影
		button.layer.shadowColor = UIColor.black.cgColor
		button.layer.shadowOpacity = 0.15
		button.layer.shadowRadius = 8
		button.layer.shadowOffset = CGSize(width: 0, height: 2)
		button.bud.addAction { [weak self] _ in
			guard let self else { return }
			setFocusMode(!isFocusModeEnabled)
		}
		return button
	}()

	/// 数据记录视图（顶部）
	private lazy var statsView: ActivityRecordingStatsView = {
		let view = ActivityRecordingStatsView()
		view.mode = .compact
		view.tripName = viewModel.tripName
		view.useMiles = viewModel.useMiles
		view.onOpenSettings = { [weak self] in self?.viewModel.openSettings() }
		view.onExpand = { [weak self] in self?.setStatsExpanded(true) }
		return view
	}()

	/// 全屏模式右上角的缩小按钮（compact 下隐藏）
	private lazy var collapseButton: UIButton = {
		let button = UIButton(type: .custom)
		button.setImage(UIImage(named: "activity-record-compact"), for: .normal)
		button.alpha = 0
		button.addTarget(self, action: #selector(handleCollapseTapped), for: .touchUpInside)
		return button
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

}
