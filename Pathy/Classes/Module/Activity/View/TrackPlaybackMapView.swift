//
//  TrackPlaybackMapView.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import Combine
import CoreLocation
@_spi(Experimental) import MapboxMaps
import SnapKit
import UIKit

/// 轨迹回放专用地图：自配置的 Mapbox `MapView`（卫星样式）。
/// 进场把相机抬到固定 3D 斜视视角，逐帧绘制"已走过"的轨迹、移动当前位置圆点，
/// 起点开场标记、终点绘制完标记；不显示用户实时定位。不复用录制用的 `TrackingMapView`。
final class TrackPlaybackMapView: UIView {
	struct PlaybackViewport: Equatable {
		let size: CGSize
		let focusPoint: CGPoint
		let contentFrame: CGRect
	}

	// MARK: - Callbacks

	/// 地图样式加载完成
	var onMapLoaded: (() -> Void)?
	/// 用户手动操作地图（拖拽/缩放/旋转/俯仰）导致脱离锁定视角
	var onFollowingInterrupted: (() -> Void)?

	// MARK: - Properties

	private(set) var isMapLoaded = false

	/// 播放跟随镜头的缩放级别（DEBUG 步进控件可调），改动后立即作用于当前跟随镜头
	var playbackZoom: CGFloat = TrackPlaybackMapView.defaultPlaybackZoom {
		didSet {
			guard playbackZoom != oldValue else { return }
			applyFollowCameraChange()
		}
	}

	/// 播放跟随镜头的俯仰角（DEBUG 步进控件可调），改动后立即作用于当前跟随镜头
	var playbackPitch: CGFloat = TrackPlaybackMapView.defaultPlaybackPitch {
		didSet {
			guard playbackPitch != oldValue else { return }
			applyFollowCameraChange()
		}
	}

	/// 跟随方位的平滑时间常数（秒，DEBUG 步进控件可调）：越大转向越柔和、过弯滞后越明显
	var followBearingTimeConstant: Double = TrackPlaybackMapView.defaultFollowBearingTimeConstant

	/// 轨迹专用色（与 `TrackingMapConfig.default.routeColor` 一致）
	private static let routeColor = UIColor(red: 0.4, green: 0.4, blue: 0.95, alpha: 1)
	private static let routeWidth: CGFloat = 8
	private static let markerSize: CGFloat = 24
	private static let cursorRadius: Double = 8
	private static let cursorStrokeWidth: Double = 4
	private static let playbackMapStyle = MapStyle.standardSatellite(
		showPointOfInterestLabels: true,
		showTransitLabels: false,
		showPlaceLabels: true,
		showRoadLabels: true
	)
	private static let storePointOfInterestClasses = [
		"commercial_services",
		"food_and_drink",
		"food_and_drink_stores",
		"lodging",
		"motorist",
		"store_like",
	]
	private static let storePointOfInterestFilter = Exp(.inExpression) {
		Exp(.get) { "class" }
		Exp(.literal) { storePointOfInterestClasses }
	}
	private static let storePointOfInterestExpressionID: UInt = 1
	private static let snapshotMapStyle = MapStyle.standard(
		showPointOfInterestLabels: false,
		showTransitLabels: false,
		showPlaceLabels: true,
		showRoadLabels: true,
		showIndoorLabels: false,
		showLandmarkIconLabels: false,
		showLandmarkIcons: false
	)
	private static let introDuration: TimeInterval = 1.0
	private static let endFocusDuration: TimeInterval = 1.2
	private static let replayCameraDuration: TimeInterval = 0.6
	/// 进场先在平视播放镜头停顿的时长
	private static let holdDuration: TimeInterval = 1.0
	/// 播放过程的默认俯仰角，进场从 0° 抬升到该角度（DEBUG 步进控件可调）
	static let defaultPlaybackPitch: CGFloat = 75
	/// 结束镜头计算失败时的最大缩放级别
	private static let maximumPlaybackZoom: CGFloat = 16.5
	private static let bearingScoreTolerance = 0.001
	/// 播放跟随镜头的缩放级别（DEBUG 步进控件可在此基础上微调）
	static let defaultPlaybackZoom: CGFloat = 16.5
	/// 计算前进方向时沿折线向后 / 向前取样的弧长（米）
	private static let bearingLookbehind: Double = 15
	private static let bearingLookahead: Double = 35
	/// 跟随镜头中心的平滑时间常数（秒），越大越平滑但拖尾越明显
	private static let followCenterTimeConstant: Double = 0.35
	/// 跟随方位的默认平滑时间常数（秒，DEBUG 步进控件可调）
	static let defaultFollowBearingTimeConstant: Double = 4.0
	/// 平滑用的单帧时长上限，掉帧后避免一步跳到位
	private static let maximumFollowFrameInterval: CFTimeInterval = 1.0 / 30
	/// 平滑中心允许落后当前位置的最大屏幕距离（pt），防止高倍速下拖尾甩出锚点
	private static let maximumFollowLagPoints: CGFloat = 40
	/// 结束镜头的取景内缩（四边）
	private static let endFitInset: CGFloat = 20
	/// 占位瓦片的降级层级：目标 zoom 16.5 - 6 ≈ z10，与进场全轨迹俯视加载过的层级重合
	private static let playbackPrefetchZoomDelta: UInt8 = 6
	/// 进场落位后等「数据齐全」渲染的上限，超时也照常开画
	private static let fullRenderTimeout: TimeInterval = 1.5

	private enum SourceID {
		static let start = "playback-start-source"
		static let end = "playback-end-source"
	}
	private enum LayerID {
		static let start = "playback-start-symbol"
		static let end = "playback-end-symbol"
	}
	private enum ImageID {
		static let start = "playback-start-marker"
		static let end = "playback-end-marker"
	}

	private var trackSegments: [[CLLocation]] = []
	/// 逐段折线（Turf），用于方位取样与整轨迹取景
	private var segmentLines: [LineString] = []
	/// 各段 Turf 长度（米），用于把段内距离钳制在范围内
	private var segmentLengths: [Double] = []
	/// 各段 CLLocation 逐点累加长度（米），与 segmentLines 下标对齐。
	/// engine 的时间轴按此口径累计，Turf 裁线按球面弧长（R=6373km），两者相差约 0.2%，
	/// 换算比例由此得出，否则播放到 100% 时线头与光标停在终点标记之前
	private var segmentLocationLengths: [Double] = []
	/// 逐段几何缓存：光标位置与已走线的揭示进度共用同一套参数化
	private var segmentGeometries: [SegmentGeometry] = []
	/// 各段已写入的 trim 起点（-1 = 尚未写入，保证首帧必写）
	private var appliedTrimStarts: [Double] = []

	private enum CameraPhase {
		case idle
		case introHolding
		case introAnimating
		case playback
		case finished
	}

	private struct ProjectedOffset {
		let easting: Double
		let northing: Double
	}

	/// 单段轨迹的几何缓存。
	/// 关键：光标坐标与 `line-trim-offset` 的进度分数由同一次查找（顶点区间 + 插值比例）导出，
	/// 两者不可能互相脱开。分数必须用 Web Mercator 平面长度——`line-progress` 的定义就是
	/// 「按 webmercator 投影平面度量的长度百分比」，用大地距离算会在南北向长轨迹上偏出上百米。
	private struct SegmentGeometry {
		let coordinates: [CLLocationCoordinate2D]
		/// 逐顶点累计大地距离（米），与 engine 推进所用的 `CLLocation.distance` 同度量
		let cumulativeMeters: [Double]
		/// 逐顶点累计 Web Mercator 平面长度
		let cumulativeMercator: [Double]

		var length: Double { cumulativeMeters.last ?? 0 }
		var isDrawable: Bool { coordinates.count >= 2 && length > 0 }

		init(coordinates: [CLLocationCoordinate2D]) {
			self.coordinates = coordinates
			var meters: [Double] = coordinates.isEmpty ? [] : [0]
			var mercator: [Double] = coordinates.isEmpty ? [] : [0]
			meters.reserveCapacity(coordinates.count)
			mercator.reserveCapacity(coordinates.count)
			for index in stride(from: 1, to: coordinates.count, by: 1) {
				let previous = coordinates[index - 1]
				let current = coordinates[index]
				let step = CLLocation(latitude: previous.latitude, longitude: previous.longitude)
					.distance(from: CLLocation(latitude: current.latitude, longitude: current.longitude))
				meters.append((meters.last ?? 0) + step)
				let from = Projection.projectedMeters(for: previous)
				let to = Projection.projectedMeters(for: current)
				mercator.append(
					(mercator.last ?? 0) + hypot(to.easting - from.easting, to.northing - from.northing))
			}
			cumulativeMeters = meters
			cumulativeMercator = mercator
		}

		/// 段内弧长 → 坐标 + Mercator 进度分数（0...1）
		func position(atDistance distance: Double) -> (coordinate: CLLocationCoordinate2D, fraction: Double)? {
			guard let first = coordinates.first, let last = coordinates.last else { return nil }
			guard isDrawable else { return (first, 1) }
			let clamped = min(max(0, distance), length)

			// 取最后一个累计距离 <= clamped 的顶点
			var low = 0
			var high = cumulativeMeters.count - 1
			var index = 0
			while low <= high {
				let mid = (low + high) / 2
				if cumulativeMeters[mid] <= clamped {
					index = mid
					low = mid + 1
				} else {
					high = mid - 1
				}
			}
			guard index + 1 < coordinates.count else { return (last, 1) }

			let span = cumulativeMeters[index + 1] - cumulativeMeters[index]
			let ratio = span > 0 ? (clamped - cumulativeMeters[index]) / span : 0
			let from = coordinates[index]
			let to = coordinates[index + 1]
			let coordinate = CLLocationCoordinate2D(
				latitude: from.latitude + (to.latitude - from.latitude) * ratio,
				longitude: from.longitude + (to.longitude - from.longitude) * ratio
			)

			let mercatorTotal = cumulativeMercator.last ?? 0
			guard mercatorTotal > 0 else { return (coordinate, 1) }
			let mercator = cumulativeMercator[index]
				+ (cumulativeMercator[index + 1] - cumulativeMercator[index]) * ratio
			return (coordinate, min(max(0, mercator / mercatorTotal), 1))
		}
	}

	private struct BearingScore {
		let bearing: CLLocationDirection
		let maximumBelowDistance: Double
		let averageUpDistance: Double
	}

	private var cameraPhase: CameraPhase = .idle {
		didSet {
			guard oldValue != cameraPhase else { return }
			setCameraAnimationBracket(active: cameraPhase == .playback)
		}
	}
	/// 是否已告知渲染引擎「正在自定义动画中」（逐帧 setCamera 期间必须置位）
	private var isCameraAnimationBracketed = false
	private var playbackBearing: CLLocationDirection = 0
	private var raisedCamera: CameraOptions?
	/// 进场平视镜头：直接使用结束镜头（pitch = 0）
	private var introStartCamera: CameraOptions?
	/// 播放结束视角：俯视聚焦整条轨迹，取景框为可视区域四边各内缩 `endFitInset`
	private var endCamera: CameraOptions?
	/// 进场平视镜头停顿计时器
	private var introHoldTimer: Timer?
	private var introCompletion: (() -> Void)?
	private var introAnimationGeneration = 0
	/// Recenter / 结束聚焦动画代次，防止旧动画完成回调解锁新动画的手势
	private var lockedCameraAnimationGeneration = 0

	/// 最近一次视口，跟随镜头每帧都要用它的 focusPoint 换算 padding
	private var playbackViewport: PlaybackViewport?
	/// 是否仍处于跟随状态：手势打断置 false，Recenter / 重播 / 准备回放时置 true
	private var isCameraFollowing = true
	/// 跟随镜头的固定方位：进场动画落地时的方向，整个播放过程不变
	private var followBearing: CLLocationDirection = 0
	/// 最近一帧的段索引与段内距离，Recenter / 视口变化 / 改 zoom 时据此重建跟随镜头
	private var lastFollowFrame: (segmentIndex: Int, distance: Double)?
	/// 平滑后的跟随镜头中心（Web Mercator 投影米）；nil 表示下一帧直接吸附到当前位置
	private var smoothedFollowCenter: ProjectedMeters?
	/// 上一帧时间戳，按真实 dt 推平滑系数，与屏幕刷新率无关
	private var lastFollowTimestamp: CFTimeInterval?

	private var cancellables = Set<AnyCancellable>()
	/// 进行中的 Snapshotter（保引用防提前释放，支持并发出图）
	private var activeSnapshotters: [ObjectIdentifier: Snapshotter] = [:]
	/// 等「数据齐全」渲染的订阅与超时兜底
	private var fullRenderCancelable: AnyCancelable?
	private var fullRenderTimeoutTimer: Timer?

	private lazy var mapView: MapView = {
		let options = MapInitOptions(
			mapStyle: Self.playbackMapStyle,
			cameraOptions: CameraOptions(
				center: CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839),
				zoom: 14
			)
		)
		return MapView(frame: .zero, mapInitOptions: options)
	}()

	// MARK: - Lifecycle

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	deinit {
		introHoldTimer?.invalidate()
		fullRenderTimeoutTimer?.invalidate()
	}

	private func commonInit() {
		mapView.ornaments.options.scaleBar.visibility = .hidden
		mapView.ornaments.options.compass.visibility = .hidden
		// 去掉地图水印：logo/attribution 的 visibility 受 @_spi 保护不可直接访问，
		// 用超大 margin 把它们顶出可视区域
		mapView.ornaments.options.logo.margins = CGPoint(x: 10000, y: 10000)
		mapView.ornaments.options.attributionButton.margins = CGPoint(x: 10000, y: 10000)
		mapView.location.options = LocationOptions(
			puckType: nil,
			puckBearing: .heading,
			puckBearingEnabled: false
		)

		addSubview(mapView)
		mapView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		// 当前位置圆点是叠在地图上的 UIKit 视图（见 cursorDotView）：
		// 同步呈现让 Metal 地图帧与 CoreAnimation 事务一起提交，
		// 圆点与线头/相机逐帧原子合成（SDK 为"自定义视图钉在地图坐标"场景提供的模式）
		mapView.presentationTransactionMode = .sync
		addSubview(cursorDotView)

		// 用户手势脱离锁定视角
		mapView.gestures.delegate = self

		// 播放镜头在 zoom 16.5，delta 6 让占位瓦片落在 ~z10，
		// 正是进场全轨迹俯视已经加载过的层级：抵达街景高度时先画粗糙瓦片而不是白屏。
		// 默认 4 请求的 z12/z13 这条路上从没加载过，等于没有占位可画
		mapView.mapboxMap.prefetchZoomDelta = Self.playbackPrefetchZoomDelta

		// 进场停顿阶段相机是静止的，而 DEM 流式到达：默认 .terrain 下相机高度跟随地形高程，
		// 高程数据一到画面就颠一下再稳住（SDK 手势期间也临时切 .sea，注释即「避免地形开启时的颠簸」）。
		// 静止的俯视阶段先用 .sea 扛住，抬升动画开始时（animateToPlaybackCamera）切回 .terrain，
		// 让重取景全部融进抬升动作里，同时保证跟随播放时当前位置在山地也精确居中
		mapView.mapboxMap.centerAltitudeMode = .sea

		// 瓦片/源加载失败此前完全不可见，白图时无法区分是网络还是别的原因
		mapView.mapboxMap.onMapLoadingError.observe { error in
			BUDLog("TrackPlayback map loading error: \(error.type) \(error.message)")
		}.store(in: &cancellables)

		mapView.mapboxMap.onStyleLoaded.observeNext { [weak self] _ in
			guard let self else { return }
			configureTerrain()
			configureClearSky()
			configurePointOfInterestVisibility()
		}.store(in: &cancellables)

		mapView.mapboxMap.onMapLoaded.observeNext { [weak self] _ in
			guard let self else { return }
			isMapLoaded = true
			onMapLoaded?()
		}.store(in: &cancellables)

		// 相机每次变化（跟随推进/手势/镜头动画）都把圆点重投影到地理锚点上
		mapView.mapboxMap.onCameraChanged.observe { [weak self] _ in
			self?.repositionCursorDot()
		}.store(in: &cancellables)
	}

	/// 3D 地形：挂 Terrain-DEM 让山体隆起，轨迹线与圆点自动贴合地表
	/// （与 `TerrainElevationProvider.setupTerrain()` 同一套配置）
	private func configureTerrain() {
		do {
			var demSource = RasterDemSource(id: "mapbox-dem")
			demSource.url = "mapbox://mapbox.mapbox-terrain-dem-v1"
			demSource.tileSize = 514
			demSource.maxzoom = 14
			if !mapView.mapboxMap.sourceExists(withId: demSource.id) {
				try mapView.mapboxMap.addSource(demSource)
			}
			var terrain = Terrain(sourceId: demSource.id)
			terrain.exaggeration = .constant(1.0)
			try mapView.mapboxMap.setTerrain(terrain)
		} catch {
			// 挂载失败不阻断回放，地面保持平面
			BUDLog("TrackPlayback terrain failed: \(error)")
		}
	}

	private func configureClearSky() {
		let atmosphere = Atmosphere()
			.color(UIColor(hexString: "#B9E2FF"))
			.highColor(UIColor(hexString: "#72BFFF"))
			.spaceColor(UIColor(hexString: "#4A9FE8"))
			.horizonBlend(0.2)
			.starIntensity(0)
		do {
			try mapView.mapboxMap.setAtmosphere(atmosphere)
		} catch {
			BUDLog("TrackPlayback clear sky atmosphere failed: \(error)")
		}
	}

	private func configurePointOfInterestVisibility() {
		Task { @MainActor [weak self] in
			guard let self else { return }
			do {
				try await mapView.mapboxMap.setFeatureStateExpression(
					expressionId: Self.storePointOfInterestExpressionID,
					featureset: FeaturesetDescriptor<StandardPoiFeature>.standardPoi,
					expression: Self.storePointOfInterestFilter,
					state: StandardPoiFeature.State(hide: true)
				)
			} catch {
				BUDLog("TrackPlayback POI visibility failed: \(error)")
			}
		}
	}

	// MARK: - Playback Setup

	/// 准备回放：建立轨迹图层，播放镜头直接复用结束镜头并只改变 pitch。
	func preparePlayback(
		segments: [[CLLocation]],
		viewport: PlaybackViewport
	) {
		trackSegments = segments
		// 四个数组在同一遍里构建，保证下标严格对齐（跳过的空段对四者都跳过）
		segmentLines = []
		segmentLengths = []
		segmentLocationLengths = []
		segmentGeometries = []
		for segment in segments {
			let coordinates = segment.map(\.coordinate)
			let line: LineString
			if coordinates.count >= 2 {
				line = LineString(coordinates)
			} else if let single = coordinates.first {
				line = LineString([single, single])
			} else {
				continue
			}
			segmentLines.append(line)
			segmentLengths.append(line.distance() ?? 0)
			segmentLocationLengths.append(Self.locationLength(of: segment))
			segmentGeometries.append(SegmentGeometry(coordinates: line.coordinates))
		}
		appliedTrimStarts = Array(repeating: -1, count: segmentGeometries.count)

		guard isMapLoaded else { return }
		registerMarkerImages()
		addRouteLayers()
		addStartMarker()
		if let first = segmentGeometries.first?.coordinates.first {
			moveCursor(to: first)
		}
		playbackBearing = calculatePlaybackBearing()
		resetFollowState()
		rebuildPlaybackCameras(for: viewport)
		if let introStartCamera {
			mapView.mapboxMap.setCamera(to: introStartCamera)
		}
	}

	/// 屏幕尺寸或底部控制条位置变化后重算相机，不改变播放进度。
	func updatePlaybackViewport(_ viewport: PlaybackViewport, shouldApplyCamera: Bool) {
		guard isMapLoaded, !segmentLines.isEmpty else { return }
		let wasAnimatingIntro = cameraPhase == .introAnimating
		if wasAnimatingIntro {
			introAnimationGeneration += 1
			mapView.camera.cancelAnimations()
		}
		let currentCamera = CameraOptions(cameraState: mapView.mapboxMap.cameraState)
		rebuildPlaybackCameras(for: viewport)
		mapView.mapboxMap.setCamera(to: currentCamera)

		switch cameraPhase {
		case .idle, .introHolding:
			if shouldApplyCamera, let introStartCamera {
				mapView.mapboxMap.setCamera(to: introStartCamera)
			}
		case .introAnimating:
			guard shouldApplyCamera else { return }
			animateToPlaybackCamera()
		case .playback:
			if shouldApplyCamera, let camera = currentFollowCamera() {
				mapView.mapboxMap.setCamera(to: camera)
			}
		case .finished:
			if shouldApplyCamera, let endCamera {
				mapView.mapboxMap.setCamera(to: endCamera)
			}
		}
	}

	/// 进场：平视播放镜头停顿 1s，再用约 1s 仅将 pitch 抬到 70°，结束回调开始绘制。
	/// 停顿与抬升期间锁死地图交互，抬升结束后恢复。
	func playIntro(completion: @escaping () -> Void) {
		guard raisedCamera != nil else {
			completion()
			return
		}
		introAnimationGeneration += 1
		mapView.camera.cancelAnimations()
		introHoldTimer?.invalidate()
		cancelFullRenderWait()
		introCompletion = completion
		cameraPhase = .introHolding
		if let introStartCamera {
			mapView.mapboxMap.setCamera(to: introStartCamera)
		}
		setGesturesEnabled(false)
		introHoldTimer = Timer.scheduledTimer(
			withTimeInterval: Self.holdDuration, repeats: false
		) { [weak self] _ in
			guard let self else { return }
			animateToPlaybackCamera()
		}
	}

	private func animateToPlaybackCamera() {
		guard let raisedCamera else { return }
		cameraPhase = .introAnimating
		introAnimationGeneration += 1
		let generation = introAnimationGeneration
		// 在抬升开始前切回 .terrain：此刻还在高空俯视（pitch 0），切换引起的重取景可忽略；
		// 抬升 ease 全程按 .terrain 插值，直接落在与播放第一帧完全一致的镜头上。
		// 若在抬升结束后再切，重取景是瞬时的，表现为开画前画面「啪」地跳一下
		mapView.mapboxMap.centerAltitudeMode = .terrain
		mapView.camera.ease(
			to: raisedCamera,
			duration: Self.introDuration,
			curve: .easeInOut
		) { [weak self] _ in
			guard let self, generation == introAnimationGeneration else { return }
			cameraPhase = .playback
			let completion = introCompletion
			introCompletion = nil
			// 抵达街景高度的瞬间瓦片还是冷的，此时开画就是「白图上画线」。
			// 等一帧数据齐全（含 DEM）的渲染再开始，超时兜底；期间保持锁死手势，
			// 观感上就是进场镜头多停了一下
			waitForFullRender(timeout: Self.fullRenderTimeout) { [weak self] in
				guard let self, generation == introAnimationGeneration else { return }
				setGesturesEnabled(true)
				completion?()
			}
		}
	}

	/// 锁死 / 恢复地图交互手势
	private func setGesturesEnabled(_ enabled: Bool) {
		mapView.gestures.options.panEnabled = enabled
		mapView.gestures.options.pinchEnabled = enabled
		mapView.gestures.options.rotateEnabled = enabled
		mapView.gestures.options.pitchEnabled = enabled
		mapView.gestures.options.pinchZoomEnabled = enabled
		mapView.gestures.options.pinchPanEnabled = enabled
		mapView.gestures.options.simultaneousRotateAndPinchZoomEnabled = enabled
		mapView.gestures.options.doubleTapToZoomInEnabled = enabled
		mapView.gestures.options.doubleTouchToZoomOutEnabled = enabled
		mapView.gestures.options.quickZoomEnabled = enabled
	}

	/// 逐帧绘制：已走线只改各段的 `line-trim-offset`（同步生效），
	/// 圆点是 UIKit 视图，待相机落位后按引擎投影钉到 head（defer 覆盖各相机分支）。
	/// 不再每帧重传几何——整源替换要走 GeoJSON 串行队列异步重切，
	/// 相机是同帧同步落位的，两者错帧就表现为线头/圆点相对地面抖动与闪烁。
	func renderPlayback(segmentIndex: Int, distanceIntoSegment: Double) {
		guard isMapLoaded, !segmentGeometries.isEmpty else { return }
		let segIdx = min(max(0, segmentIndex), segmentGeometries.count - 1)
		guard let position = segmentGeometries[segIdx].position(atDistance: distanceIntoSegment) else {
			return
		}
		let head = position.coordinate

		applyRouteTrims(currentSegment: segIdx, revealed: position.fraction)
		cursorCoordinate = head
		// 相机在下方分支落位后再投影圆点（含提前 return 的分支）
		defer { repositionCursorDot() }

		// 方位取样与 Recenter 兜底走 Turf 口径，这里换算一次
		let distance = turfDistance(engineDistance: distanceIntoSegment, segmentIndex: segIdx)
		lastFollowFrame = (segIdx, distance)
		guard cameraPhase == .playback else { return }
		// 平滑状态始终推进（脱离跟随时也一样），Recenter 才能回到最新位置与方位
		let interval = followInterval()
		let center = advanceFollowCenter(towards: head, interval: interval)
		// 方位跟随当前追踪点的前进方向；取不到弦向（原地不动/退化段）时保持上一帧方位
		if let targetBearing = travelBearing(segmentIndex: segIdx, distance: distance) {
			followBearing = advanceFollowBearing(towards: targetBearing, interval: interval)
		}
		guard isCameraFollowing else { return }
		// 逐帧硬设相机：engine 由 CADisplayLink 驱动，位置本身已插值，无需再叠加 ease
		if let camera = followCamera(center: center) {
			mapView.mapboxMap.setCamera(to: camera)
		}
	}

	/// 绘制结束：末点出现终点标记
	func showEndMarker() {
		guard isMapLoaded, let last = trackSegments.last?.last?.coordinate else { return }
		if mapView.mapboxMap.sourceExists(withId: SourceID.end) {
			mapView.mapboxMap.updateGeoJSONSource(
				withId: SourceID.end, geoJSON: .feature(Feature(geometry: .point(Point(last)))))
			return
		}
		var source = GeoJSONSource(id: SourceID.end)
		source.data = .feature(Feature(geometry: .point(Point(last))))
		try? mapView.mapboxMap.addSource(source)

		var layer = SymbolLayer(id: LayerID.end, source: SourceID.end)
		layer.iconImage = .constant(.name(ImageID.end))
		layer.iconAllowOverlap = .constant(true)
		layer.iconOcclusionOpacity = .constant(1)
		try? mapView.mapboxMap.addLayer(layer)
	}

	/// 播放结束后切到整条轨迹取景，并返回镜头是否完整到达目标位置。
	func focusEntireTrack(completion: @escaping (Bool) -> Void) {
		cameraPhase = .finished
		guard let endCamera else {
			completion(false)
			return
		}
		animateLockedCamera(
			to: endCamera,
			duration: Self.endFocusDuration,
			completion: completion
		)
	}

	/// 重新回到当前阶段的锁定视角（Recenter）
	func recenter(completion: @escaping (Bool) -> Void) {
		let targetCamera: CameraOptions?
		switch cameraPhase {
		case .finished:
			targetCamera = endCamera
		case .idle, .introHolding:
			targetCamera = introStartCamera
		case .introAnimating, .playback:
			targetCamera = currentFollowCamera()
		}
		guard let targetCamera else {
			completion(false)
			return
		}
		animateLockedCamera(to: targetCamera, duration: 0.5, completion: completion)
	}

	private func animateLockedCamera(
		to camera: CameraOptions,
		duration: TimeInterval,
		completion: @escaping (Bool) -> Void
	) {
		lockedCameraAnimationGeneration += 1
		let generation = lockedCameraAnimationGeneration
		mapView.camera.cancelAnimations()
		setGesturesEnabled(false)
		mapView.camera.ease(
			to: camera,
			duration: duration,
			curve: .easeInOut
		) { [weak self] position in
			guard let self, generation == lockedCameraAnimationGeneration else { return }
			setGesturesEnabled(true)
			if position == .end {
				// 回到锁定视角即恢复跟随
				isCameraFollowing = true
			}
			completion(position == .end)
		}
	}

	/// 重播前复位，并动画回到正式播放镜头。
	func resetForReplay(completion: @escaping () -> Void) {
		introAnimationGeneration += 1
		lockedCameraAnimationGeneration += 1
		introHoldTimer?.invalidate()
		introHoldTimer = nil
		introCompletion = nil
		cancelFullRenderWait()
		mapView.camera.cancelAnimations()
		cameraPhase = .playback
		setGesturesEnabled(false)
		resetFollowState()
		// 方位已复位到起点方向，重播目标要跟着重建
		rebuildRaisedCamera()
		resetRouteTrims()
		if let first = segmentGeometries.first?.coordinates.first {
			moveCursor(to: first)
		}
		try? mapView.mapboxMap.removeLayer(withId: LayerID.end)
		try? mapView.mapboxMap.removeSource(withId: SourceID.end)
		guard let raisedCamera else {
			setGesturesEnabled(true)
			completion()
			return
		}
		mapView.camera.ease(
			to: raisedCamera,
			duration: Self.replayCameraDuration,
			curve: .easeInOut
		) { [weak self] _ in
			self?.setGesturesEnabled(true)
			completion()
		}
	}

	// MARK: - Layers

	private func registerMarkerImages() {
		addMarkerImage(asset: "activity-track-replay-start", id: ImageID.start)
		addMarkerImage(asset: "activity-track-end", id: ImageID.end)
	}

	private func addMarkerImage(asset: String, id: String) {
		guard let image = UIImage(named: asset) else { return }
		let size = CGSize(width: Self.markerSize, height: Self.markerSize)
		let rendered = UIGraphicsImageRenderer(size: size).image { _ in
			image.draw(in: CGRect(origin: .zero, size: size))
		}
		try? mapView.mapboxMap.addImage(rendered, id: id)
	}

	private func routeSourceID(_ index: Int) -> String { "playback-route-source-\(index)" }
	private func routeLayerID(_ index: Int) -> String { "playback-route-line-\(index)" }

	/// 每段一个源 + 一个图层：整段几何只在准备阶段传一次，播放期只改 trim 属性。
	/// 分段之间是暂停造成的断点，必须各自独立揭示，所以不合并成一个 MultiLineString
	/// （`line-trim-offset` 是图层级属性，无法按 feature 分别给进度）。
	private func addRouteLayers() {
		for (index, geometry) in segmentGeometries.enumerated() {
			guard geometry.isDrawable,
				!mapView.mapboxMap.sourceExists(withId: routeSourceID(index)) else { continue }
			var source = GeoJSONSource(id: routeSourceID(index))
			source.data = .feature(Feature(geometry: .lineString(LineString(geometry.coordinates))))
			// line-trim-offset 依赖 line-progress，后者只在开启线度量时可用
			source.lineMetrics = true
			try? mapView.mapboxMap.addSource(source)

			var layer = LineLayer(id: routeLayerID(index), source: routeSourceID(index))
			layer.lineColor = .constant(StyleColor(Self.routeColor))
			layer.lineWidth = .constant(Self.routeWidth)
			layer.lineCap = .constant(.round)
			layer.lineJoin = .constant(.round)
			// 开了 3D 地形，被地形遮挡的部分默认整段隐藏；DEM 流式加载时深度测试结果
			// 会逐帧翻转，表现为线段一闪一闪
			layer.lineOcclusionOpacity = .constant(1)
			// 初始全隐藏（[0,1] 表示整条线都在 trim 区间内 → 透明），逐帧由 trim 揭示
			layer.lineTrimOffset = .constant([0, 1])
			try? mapView.mapboxMap.addLayer(layer)
		}
	}

	/// 揭示已走线：`[已走比例, 1]` 之间被画成透明，于是只有 0...已走比例 可见。
	/// 每帧只写发生变化的图层，稳态下就是当前段一次属性写入（同步进入渲染引擎，不排队）。
	private func applyRouteTrims(currentSegment: Int, revealed: Double) {
		for index in segmentGeometries.indices where index < appliedTrimStarts.count {
			let start: Double
			if index < currentSegment {
				start = 1
			} else if index > currentSegment {
				start = 0
			} else {
				start = revealed
			}
			guard appliedTrimStarts[index] != start else { continue }
			appliedTrimStarts[index] = start
			try? mapView.mapboxMap.setLayerProperty(
				for: routeLayerID(index), property: "line-trim-offset", value: [start, 1.0])
		}
	}

	/// 重播前把所有段收回全隐藏
	private func resetRouteTrims() {
		for index in segmentGeometries.indices where index < appliedTrimStarts.count {
			appliedTrimStarts[index] = 0
			try? mapView.mapboxMap.setLayerProperty(
				for: routeLayerID(index), property: "line-trim-offset", value: [0, 1.0])
		}
	}

	// MARK: - Cursor（UIKit 圆点 + 同步呈现）

	/// 当前位置圆点：UIKit 视图叠在地图上，逐帧用引擎投影 `point(for:)` 钉到 head，
	/// 配合 `presentationTransactionMode = .sync` 与地图帧同一事务合成。
	/// 引擎图层方案不可行：CircleLayer + GeoJSON 源的更新要经 SDK 后台队列异步落库，
	/// 与同步生效的 trim/相机永远差 1-2 帧（表现为圆点脱线头抖动、忽快忽慢），
	/// 且 sourceDataLoaded 回执对齐不到瓦片可渲染时机；LocationIndicatorLayer
	/// 属性通道虽同步，但图像贴地渲染，pitch 下压扁
	private lazy var cursorDotView = UIView().then {
		let diameter = (Self.cursorRadius + Self.cursorStrokeWidth) * 2
		$0.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
		$0.backgroundColor = .white
		$0.layer.cornerRadius = diameter / 2
		$0.layer.borderWidth = Self.cursorStrokeWidth
		$0.layer.borderColor = Self.routeColor.cgColor
		$0.isUserInteractionEnabled = false
		$0.isHidden = true
	}

	/// 圆点锚定的地理坐标；相机每次变化（跟随推进/手势/镜头动画）都重投影
	private var cursorCoordinate: CLLocationCoordinate2D?

	private func moveCursor(to coordinate: CLLocationCoordinate2D) {
		cursorCoordinate = coordinate
		repositionCursorDot()
	}

	/// 把圆点钉到锚定坐标的当前屏幕投影上；投影无效或远离可视区则隐藏
	private func repositionCursorDot() {
		guard let coordinate = cursorCoordinate, isMapLoaded else { return }
		let point = mapView.mapboxMap.point(for: coordinate)
		guard point.x.isFinite, point.y.isFinite,
			bounds.insetBy(dx: -200, dy: -200).contains(point) else {
			cursorDotView.isHidden = true
			return
		}
		cursorDotView.isHidden = false
		// 关闭隐式动画：圆点必须与本帧地图内容硬同步，任何缓动都会重新引入错位
		CATransaction.begin()
		CATransaction.setDisableActions(true)
		cursorDotView.center = point
		CATransaction.commit()
	}

	private func addStartMarker() {
		guard let first = trackSegments.first?.first?.coordinate,
			!mapView.mapboxMap.sourceExists(withId: SourceID.start) else { return }
		var source = GeoJSONSource(id: SourceID.start)
		source.data = .feature(Feature(geometry: .point(Point(first))))
		try? mapView.mapboxMap.addSource(source)

		var layer = SymbolLayer(id: LayerID.start, source: SourceID.start)
		layer.iconImage = .constant(.name(ImageID.start))
		layer.iconAllowOverlap = .constant(true)
		// 默认被地形遮挡时整个图标隐藏（anchor 模式是全有全无），DEM 加载中会闪
		layer.iconOcclusionOpacity = .constant(1)
		try? mapView.mapboxMap.addLayer(layer)
	}

	// MARK: - Camera

	private func rebuildPlaybackCameras(for viewport: PlaybackViewport) {
		playbackViewport = viewport
		let coordinates = trackSegments.flatMap { $0 }.map(\.coordinate)
		guard !coordinates.isEmpty else {
			endCamera = nil
			introStartCamera = nil
			raisedCamera = nil
			return
		}
		endCamera = calculateEndCamera(coordinates: coordinates, viewport: viewport)
		guard let endCamera else {
			introStartCamera = nil
			raisedCamera = nil
			return
		}

		introStartCamera = endCamera
		// 播放镜头 = 起点处的跟随镜头，进场即从全轨迹平视推进到起点斜视
		if let start = coordinateOnTrack(segmentIndex: 0, distance: 0),
			let startCamera = followCamera(center: start) {
			raisedCamera = startCamera
		} else {
			var playbackCamera = endCamera
			playbackCamera.pitch = playbackPitch
			raisedCamera = playbackCamera
		}
	}

	/// 复位跟随状态：方位回到起点的前进方向（重播时也重新面朝起点），平滑状态清空
	private func resetFollowState() {
		isCameraFollowing = true
		lastFollowFrame = nil
		smoothedFollowCenter = nil
		lastFollowTimestamp = nil
		followBearing = travelBearing(segmentIndex: 0, distance: 0) ?? playbackBearing
	}

	/// 最近一帧位置处的跟随镜头；优先用平滑后的中心，与逐帧跟随保持一致
	private func currentFollowCamera() -> CameraOptions? {
		guard let frame = lastFollowFrame else { return raisedCamera }
		let center = smoothedFollowCenter.map(Projection.coordinate(for:))
			?? coordinateOnTrack(segmentIndex: frame.segmentIndex, distance: frame.distance)
		guard let center else { return raisedCamera }
		return followCamera(center: center)
	}

	/// 跟随镜头：中心锚在视口 focusPoint（HUD 底与播放条之间的中心），
	/// 缩放与俯仰取 `playbackZoom` / `playbackPitch`，方位为平滑后的前进方向
	private func followCamera(center: CLLocationCoordinate2D) -> CameraOptions? {
		guard let viewport = playbackViewport else { return nil }
		return CameraOptions(
			center: center,
			padding: cameraPadding(for: viewport.focusPoint, in: viewport.size),
			zoom: playbackZoom,
			bearing: followBearing,
			pitch: playbackPitch
		)
	}

	/// 逐帧 `setCamera` 期间告知渲染引擎「正在自定义动画中」。
	/// 不这么做，符号/标注的碰撞与放置会按「离散跳变」每帧重算，表现为图标和标签一闪一闪
	/// （SDK 自带的 FollowPuckViewportState 也是这样按会话成对括起来的）。
	/// 必须成对：`endAnimation()` 内部对计数有断言，绝不能逐帧调用
	private func setCameraAnimationBracket(active: Bool) {
		guard active != isCameraAnimationBracketed else { return }
		isCameraAnimationBracketed = active
		if active {
			mapView.mapboxMap.beginAnimation()
		} else {
			mapView.mapboxMap.endAnimation()
		}
	}

	/// 等一帧「所需数据齐全」的渲染（renderMode == .full），超时则照常继续。
	/// 只用于进场落位之后、开画之前
	private func waitForFullRender(timeout: TimeInterval, completion: @escaping () -> Void) {
		cancelFullRenderWait()
		var isFinished = false
		let finish = { [weak self] in
			guard !isFinished else { return }
			isFinished = true
			completion()
			// 订阅要在回调返回后再释放，避免在通知过程中销毁自己
			Task { @MainActor [weak self] in
				self?.cancelFullRenderWait()
			}
		}
		fullRenderCancelable = mapView.mapboxMap.onRenderFrameFinished.observe { event in
			guard event.renderMode == .full else { return }
			finish()
		}
		fullRenderTimeoutTimer = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { _ in
			finish()
		}
	}

	private func cancelFullRenderWait() {
		fullRenderCancelable = nil
		fullRenderTimeoutTimer?.invalidate()
		fullRenderTimeoutTimer = nil
	}

	/// 本帧用于平滑的时长（秒）；首帧返回 nil，表示中心与方位都直接吸附到目标。
	/// 中心与方位共用同一个时间戳，必须每帧只调一次
	private func followInterval() -> Double? {
		let now = CACurrentMediaTime()
		defer { lastFollowTimestamp = now }
		guard let last = lastFollowTimestamp else { return nil }
		return min(max(0, now - last), Self.maximumFollowFrameInterval)
	}

	/// 平滑推进跟随镜头中心：按真实 dt 指数趋近当前位置，磨平轨迹噪点带来的左右抖动；
	/// 落后距离超过屏幕上限时贴着上限跟进，保证高倍速下当前位置不脱离锚点太远
	private func advanceFollowCenter(
		towards target: CLLocationCoordinate2D,
		interval: Double?
	) -> CLLocationCoordinate2D {
		let targetMeters = Projection.projectedMeters(for: target)
		guard let current = smoothedFollowCenter, let interval else {
			smoothedFollowCenter = targetMeters
			return target
		}
		let alpha = 1 - exp(-interval / Self.followCenterTimeConstant)
		var easting = current.easting + (targetMeters.easting - current.easting) * alpha
		var northing = current.northing + (targetMeters.northing - current.northing) * alpha

		// 拖尾上限：把屏幕 pt 折算成投影米。metersPerPoint 是真实米，
		// 除以 cos(lat) 换回 Web Mercator 投影米（该值与纬度无关）
		let metersPerPoint = Projection.metersPerPoint(for: target.latitude, zoom: playbackZoom)
			/ max(0.01, cos(target.latitude * .pi / 180))
		let maximumLag = metersPerPoint * Self.maximumFollowLagPoints
		let lagEasting = targetMeters.easting - easting
		let lagNorthing = targetMeters.northing - northing
		let lag = hypot(lagEasting, lagNorthing)
		if lag > maximumLag {
			let scale = maximumLag / lag
			easting = targetMeters.easting - lagEasting * scale
			northing = targetMeters.northing - lagNorthing * scale
		}

		let smoothed = ProjectedMeters(northing: northing, easting: easting)
		smoothedFollowCenter = smoothed
		return Projection.coordinate(for: smoothed)
	}

	/// 平滑推进跟随方位：按最短弧向当前前进方向指数趋近，避免 359°→1° 绕一整圈；
	/// 首帧（interval 为 nil）直接吸附，保证进场落点与播放首帧方位一致
	private func advanceFollowBearing(
		towards target: CLLocationDirection,
		interval: Double?
	) -> CLLocationDirection {
		guard let interval else { return normalizedBearing(target) }
		var delta = (target - followBearing).truncatingRemainder(dividingBy: 360)
		if delta > 180 {
			delta -= 360
		} else if delta < -180 {
			delta += 360
		}
		let alpha = 1 - exp(-interval / followBearingTimeConstant)
		return normalizedBearing(followBearing + delta * alpha)
	}

	/// 起点处的跟随镜头（进场落点 / 重播目标 / 无帧时的兜底）：按当前 `followBearing` 构造，
	/// 所以复位方位后必须重建，否则重播会先 ease 到上一次播放中途的方位再跳回起点方位
	private func rebuildRaisedCamera() {
		guard let start = coordinateOnTrack(segmentIndex: 0, distance: 0),
			let startCamera = followCamera(center: start) else {
			return
		}
		raisedCamera = startCamera
	}

	/// DEBUG 改 zoom / pitch：重建起点播放镜头，并让当前跟随镜头立即生效（无动画，方便对比）
	private func applyFollowCameraChange() {
		guard isMapLoaded, !segmentLines.isEmpty, playbackViewport != nil else { return }
		rebuildRaisedCamera()
		guard cameraPhase == .playback,
			isCameraFollowing,
			let camera = currentFollowCamera() else {
			return
		}
		mapView.mapboxMap.setCamera(to: camera)
	}

	/// 段内 CLLocation 逐点累加长度（米），与 engine 时间轴同口径
	private static func locationLength(of segment: [CLLocation]) -> Double {
		guard segment.count > 1 else { return 0 }
		return zip(segment, segment.dropFirst()).reduce(0) { total, pair in
			total + pair.1.distance(from: pair.0)
		}
	}

	/// engine 段内距离（CLLocation 椭球弧长）换算为 Turf 段内弧长（球面，R = 6373km）并钳制在段内。
	/// 两种度量沿南北 / 东西相差约 ±0.2%，直接混用会让播放到 100% 时线头与光标
	/// 停在终点标记之前（20km 行程约 40m）；按本段长度比例换算后，
	/// 进度 0 精确落在段首、100% 精确落在段末点
	private func turfDistance(engineDistance: Double, segmentIndex: Int) -> Double {
		guard segmentIndex >= 0, segmentIndex < segmentLines.count else { return 0 }
		let turfLength = segmentLengths[segmentIndex]
		let locationLength = segmentIndex < segmentLocationLengths.count
			? segmentLocationLengths[segmentIndex]
			: 0
		guard locationLength > 0 else { return 0 }
		return min(max(0, engineDistance * turfLength / locationLength), turfLength)
	}

	/// 段内某个弧长处的坐标；越界时钳制到段首 / 段尾
	private func coordinateOnTrack(segmentIndex: Int, distance: Double) -> CLLocationCoordinate2D? {
		guard segmentIndex >= 0, segmentIndex < segmentLines.count else { return nil }
		let line = segmentLines[segmentIndex]
		let clamped = min(max(0, distance), segmentLengths[segmentIndex])
		return line.coordinateFromStart(distance: clamped) ?? line.coordinates.first
	}

	/// 沿指定段取该位置前后各一段弧长的弦向作为前进方向，比相邻两点更抗噪
	private func travelBearing(segmentIndex: Int, distance: Double) -> CLLocationDirection? {
		guard segmentIndex >= 0, segmentIndex < segmentLines.count else { return nil }
		let length = segmentLengths[segmentIndex]
		let clamped = min(max(0, distance), length)
		var behind = max(0, clamped - Self.bearingLookbehind)
		var ahead = min(length, clamped + Self.bearingLookahead)
		// 段太短取不出弦，退回该段首尾
		if ahead - behind < 1 {
			behind = 0
			ahead = length
		}
		guard let from = coordinateOnTrack(segmentIndex: segmentIndex, distance: behind),
			let to = coordinateOnTrack(segmentIndex: segmentIndex, distance: ahead) else {
			return nil
		}
		return bearing(from: from, to: to)
	}

	/// Web Mercator 保角，投影后 atan2 即为局部方位角
	private func bearing(
		from: CLLocationCoordinate2D,
		to: CLLocationCoordinate2D
	) -> CLLocationDirection? {
		let start = Projection.projectedMeters(for: from)
		let end = Projection.projectedMeters(for: to)
		let easting = end.easting - start.easting
		let northing = end.northing - start.northing
		guard hypot(easting, northing) >= 0.5 else { return nil }
		return normalizedBearing(atan2(easting, northing) * 180 / .pi)
	}

	private func calculateEndCamera(
		coordinates: [CLLocationCoordinate2D],
		viewport: PlaybackViewport
	) -> CameraOptions? {
		let endBearing = (playbackBearing + 270).truncatingRemainder(dividingBy: 360)
		// 取景框 = (屏宽 - 40) × (HUD 底 → 播放条顶 - 40)，其中心恰为 viewport.focusPoint，
		// 与跟随镜头共用同一屏幕锚点，结束拉远时不会横向漂移
		let padding = UIEdgeInsets(
			top: viewport.contentFrame.minY + Self.endFitInset,
			left: Self.endFitInset,
			bottom: viewport.size.height - viewport.contentFrame.maxY + Self.endFitInset,
			right: Self.endFitInset
		)
		do {
			return try mapView.mapboxMap.camera(
				for: coordinates,
				camera: CameraOptions(
					padding: .zero,
					bearing: endBearing,
					pitch: 0
				),
				coordinatesPadding: padding,
				maxZoom: nil,
				offset: nil
			)
		} catch {
			BUDLog("TrackPlayback end camera failed: \(error)")
			guard let firstCoordinate = coordinates.first else { return nil }
			return CameraOptions(
				center: firstCoordinate,
				padding: cameraPadding(for: viewport.focusPoint, in: viewport.size),
				zoom: Self.maximumPlaybackZoom,
				bearing: endBearing,
				pitch: 0
			)
		}
	}

	private func cameraPadding(for point: CGPoint, in size: CGSize) -> UIEdgeInsets {
		let horizontalDifference = point.x * 2 - size.width
		let verticalDifference = point.y * 2 - size.height
		return UIEdgeInsets(
			top: max(0, verticalDifference),
			left: max(0, horizontalDifference),
			bottom: max(0, -verticalDifference),
			right: max(0, -horizontalDifference)
		)
	}

	private func calculatePlaybackBearing() -> CLLocationDirection {
		let coordinates = trackSegments.flatMap { $0 }.map(\.coordinate)
		guard let startCoordinate = coordinates.first, coordinates.count > 1 else { return 0 }
		let start = Projection.projectedMeters(for: startCoordinate)
		let offsets = coordinates.dropFirst().compactMap { coordinate -> ProjectedOffset? in
			let point = Projection.projectedMeters(for: coordinate)
			let offset = ProjectedOffset(
				easting: point.easting - start.easting,
				northing: point.northing - start.northing
			)
			let distance = hypot(offset.easting, offset.northing)
			return distance >= 1 ? offset : nil
		}
		guard !offsets.isEmpty else { return 0 }

		var bestScore: BearingScore?
		for degrees in 0..<360 {
			let score = bearingScore(for: CLLocationDirection(degrees), offsets: offsets)
			if isBetterBearingScore(score, than: bestScore) {
				bestScore = score
			}
		}
		guard let coarseScore = bestScore else { return 0 }

		for step in -100...100 {
			let candidate = normalizedBearing(coarseScore.bearing + CLLocationDirection(step) / 100)
			let score = bearingScore(for: candidate, offsets: offsets)
			if isBetterBearingScore(score, than: bestScore) {
				bestScore = score
			}
		}
		return bestScore?.bearing ?? 0
	}

	private func bearingScore(
		for bearing: CLLocationDirection,
		offsets: [ProjectedOffset]
	) -> BearingScore {
		let radians = bearing * .pi / 180
		let eastComponent = sin(radians)
		let northComponent = cos(radians)
		var minimumUpDistance = Double.greatestFiniteMagnitude
		var totalUpDistance = 0.0
		for offset in offsets {
			let upDistance = offset.easting * eastComponent + offset.northing * northComponent
			minimumUpDistance = min(minimumUpDistance, upDistance)
			totalUpDistance += upDistance
		}
		return BearingScore(
			bearing: normalizedBearing(bearing),
			maximumBelowDistance: max(0, -minimumUpDistance),
			averageUpDistance: totalUpDistance / Double(offsets.count)
		)
	}

	private func isBetterBearingScore(_ score: BearingScore, than current: BearingScore?) -> Bool {
		guard let current else { return true }
		let belowDifference = score.maximumBelowDistance - current.maximumBelowDistance
		if belowDifference < -Self.bearingScoreTolerance {
			return true
		}
		guard abs(belowDifference) <= Self.bearingScoreTolerance else { return false }
		return score.averageUpDistance > current.averageUpDistance
	}

	private func normalizedBearing(_ bearing: CLLocationDirection) -> CLLocationDirection {
		(bearing + 360).truncatingRemainder(dividingBy: 360)
	}

	// MARK: - Share Snapshot

	/// 分享出图：轨迹线绘制在全图渐变蒙层（透明→黑）之上，与详情页分享卡一致
	func exportShareImage(
		size: CGSize,
		edgePadding: UIEdgeInsets,
		completion: @escaping (UIImage?) -> Void
	) {
		var allPoints = trackSegments.flatMap { $0 }.map(\.coordinate)

		// 轨迹点不足时取中心点兜底，凑两点保证相机可取景
		let useDefaultLocation = allPoints.count < 2
		if useDefaultLocation {
			guard let center = allPoints.first ?? LocationManager.shared.currentLocation?.coordinate else {
				completion(nil)
				return
			}
			allPoints = [
				center,
				CLLocationCoordinate2D(
					latitude: center.latitude + 0.0001,
					longitude: center.longitude + 0.0001
				),
			]
		}

		let snapshotterOptions = MapSnapshotOptions(
			size: size,
			pixelRatio: UIScreen.main.scale,
			glyphsRasterizationOptions: GlyphsRasterizationOptions(
				rasterizationMode: .ideographsRasterizedLocally
			),
			showsLogo: false,
			showsAttribution: false
		)
		let snapshotter = Snapshotter(options: snapshotterOptions)
		snapshotter.mapStyle = Self.snapshotMapStyle

		var cameraOptions: CameraOptions
		if useDefaultLocation {
			cameraOptions = CameraOptions(center: allPoints[0], padding: edgePadding, zoom: 15)
		} else {
			cameraOptions = snapshotter.camera(for: allPoints, padding: edgePadding, bearing: nil, pitch: nil)
			if let zoom = cameraOptions.zoom {
				cameraOptions.zoom = max(0, min(zoom, 22))
			}
		}
		snapshotter.setCamera(to: cameraOptions)
		activeSnapshotters[ObjectIdentifier(snapshotter)] = snapshotter

		snapshotter.onStyleLoaded.observeNext { [weak self] _ in
			guard let self else {
				completion(nil)
				return
			}
			let segments = trackSegments.map { $0.map(\.coordinate) }
			let fallbackCoordinate = allPoints[0]
			let overlayHandler: (SnapshotOverlay) -> Void = { overlay in
				Self.drawGradientAndTrack(
					overlay: overlay,
					size: size,
					segments: segments,
					fallbackCoordinate: fallbackCoordinate,
					lineColor: Self.routeColor,
					lineWidth: Self.routeWidth
				)
			}
			snapshotter.start(overlayHandler: overlayHandler) { [weak self] result in
				Task { @MainActor [weak self] in
					self?.activeSnapshotters.removeValue(forKey: ObjectIdentifier(snapshotter))
				}
				switch result {
				case .success(let image):
					completion(image)
				case .failure(let error):
					BUDLog("TrackPlayback snapshot failed: \(error)")
					completion(nil)
				}
			}
		}.store(in: &cancellables)
	}

	/// 快照叠加绘制：全图渐变蒙层（透明→黑，自上而下）+ 轨迹线（点不足画单点）
	private static func drawGradientAndTrack(
		overlay: SnapshotOverlay,
		size: CGSize,
		segments: [[CLLocationCoordinate2D]],
		fallbackCoordinate: CLLocationCoordinate2D,
		lineColor: UIColor,
		lineWidth: CGFloat
	) {
		let context = overlay.context

		let colors = [
			UIColor.black.withAlphaComponent(0).cgColor,
			UIColor.black.cgColor,
		]
		if let gradient = CGGradient(
			colorsSpace: CGColorSpaceCreateDeviceRGB(),
			colors: colors as CFArray,
			locations: [0, 1]
		) {
			context.saveGState()
			context.drawLinearGradient(
				gradient,
				start: CGPoint(x: size.width / 2, y: 0),
				end: CGPoint(x: size.width / 2, y: size.height),
				options: []
			)
			context.restoreGState()
		}

		context.saveGState()
		let drawableSegments = segments.filter { $0.count >= 2 }
		if drawableSegments.isEmpty {
			let center = overlay.pointForCoordinate(
				segments.flatMap { $0 }.first ?? fallbackCoordinate
			)
			let radius = lineWidth
			context.setFillColor(lineColor.cgColor)
			context.fillEllipse(
				in: CGRect(
					x: center.x - radius, y: center.y - radius,
					width: radius * 2, height: radius * 2
				)
			)
		} else {
			context.setStrokeColor(lineColor.cgColor)
			context.setLineWidth(lineWidth)
			context.setLineCap(.round)
			context.setLineJoin(.round)
			for segment in drawableSegments {
				context.beginPath()
				context.move(to: overlay.pointForCoordinate(segment[0]))
				for coordinate in segment.dropFirst() {
					context.addLine(to: overlay.pointForCoordinate(coordinate))
				}
				context.strokePath()
			}
		}
		context.restoreGState()
	}
}

// MARK: - GestureManagerDelegate

extension TrackPlaybackMapView: GestureManagerDelegate {
	func gestureManager(_ gestureManager: GestureManager, didBegin gestureType: GestureType) {
		// 任意改变相机的手势脱离锁定视角；单击不改变相机不算
		guard gestureType != .singleTap else { return }
		isCameraFollowing = false
		onFollowingInterrupted?()
	}

	func gestureManager(_ gestureManager: GestureManager, didEnd gestureType: GestureType, willAnimate: Bool) {}

	func gestureManager(_ gestureManager: GestureManager, didEndAnimatingFor gestureType: GestureType) {}
}
