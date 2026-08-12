//
//  TripVideoMapRenderer.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import CoreLocation
@_spi(Experimental) import MapboxMaps
import UIKit

/// 足迹视频离屏渲染器，双后端：
/// - `.snapshotter`（默认）：Mapbox `Snapshotter` 全程离屏渲染（自有线程），
///   主线程每帧只剩相机/trim/光标的属性设置，UI 不卡顿；光标/标签走引擎图层
///   （overlay 的 screenCoordinate 投影不含地形高程，pitch 下会错位），
///   caption/水印走 overlayHandler 手绘（屏幕锚定不受影响）
/// - `.hiddenMapView`：隐藏窗口真实 MapView + drawHierarchy 抓帧（每帧同步阻塞
///   主线程 50-150ms，会拖慢前台 UI），保留作观感兜底
/// 地图样式、图层方案与相机数学对齐 TrackPlaybackMapView，
/// 实时 dt 换成固定 1/fps 保证逐帧确定性
@MainActor
final class TripVideoMapRenderer {

	// MARK: - Backend

	enum Backend {
		case snapshotter
		case hiddenMapView
	}

	/// 渲染后端；若真机实测 Snapshotter 的地形/大气观感不达标，切回 .hiddenMapView
	static let backend: Backend = .snapshotter

	// MARK: - Constants（与回放页对齐）

	private static let routeColor = UIColor(red: 0.4, green: 0.4, blue: 0.95, alpha: 1)
	private static let routeWidth: CGFloat = 8
	private static let cursorRadius: Double = 8
	private static let cursorStrokeWidth: Double = 4
	static let playbackZoom: CGFloat = 16.5
	static let playbackPitch: CGFloat = 75
	private static let followCenterTimeConstant: Double = 0.35
	private static let followBearingTimeConstant: Double = 12.0
	private static let maximumFollowLagPoints: CGFloat = 40
	/// 跟随平滑的子步长（米）＝回放页采样密度（150 m/s ÷ 60 fps）。
	/// 24fps 下 12.5m 的整帧大步会让拖尾钳制的偏移方向逐帧跳变（光标肉眼可见地
	/// 抖动），拆成子步推进后方向变化平滑，且不增加渲染帧数
	private static let followSubStepMeters: Double = 2.5
	private static let bearingLookbehind: Double = 15
	private static let bearingLookahead: Double = 35
	/// overview 取景内边距：顶部让出 caption 气泡区域（captionTop 120 + 气泡高 41 + 间隙）
	private static let overviewPadding = UIEdgeInsets(top: 160, left: 36, bottom: 60, right: 36)
	/// hiddenMapView 后端：相机移动帧等「数据齐全」渲染的上限；静止帧无新渲染事件，短超时兜底
	private static let movingFrameRenderTimeout: TimeInterval = 2.0
	private static let staticFrameRenderTimeout: TimeInterval = 0.25
	/// chunk 首帧的瓦片冷加载等待上限
	static let chunkWarmupTimeout: TimeInterval = 5.0

	private static let mapStyle = MapStyle.standardSatellite(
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
	private static let storePointOfInterestExpressionID: UInt = 2

	// MARK: - Overlay Specs

	struct LabelSpec {
		let text: String
		let coordinate: CLLocationCoordinate2D
		let alpha: CGFloat
	}

	struct CaptionSpec {
		let text: String
	}

	// MARK: - Track Geometry

	/// 单段折线几何：逐顶点累计大地距离（米）与 Web Mercator 平面长度。
	/// 光标坐标与 line-trim 进度分数由同一次查找导出（口径同 TrackPlaybackMapView）
	struct SegmentGeometry {
		let coordinates: [CLLocationCoordinate2D]
		let cumulativeMeters: [Double]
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

		func position(atDistance distance: Double) -> (coordinate: CLLocationCoordinate2D, fraction: Double)? {
			guard let first = coordinates.first, let last = coordinates.last else { return nil }
			guard isDrawable else { return (first, 1) }
			let clamped = min(max(0, distance), length)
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

	/// 单条行程的几何：跨段累计（travelled 米 → 段索引 + 段内距离）
	struct TrackGeometry {
		let geometries: [SegmentGeometry]
		/// 各段起始处的累计里程
		let segmentStartMeters: [Double]
		let totalMeters: Double

		init(segments: [[CLLocationCoordinate2D]]) {
			var built: [SegmentGeometry] = []
			var starts: [Double] = []
			var total: Double = 0
			for coordinates in segments {
				let geometry = SegmentGeometry(coordinates: coordinates)
				starts.append(total)
				built.append(geometry)
				total += geometry.length
			}
			geometries = built
			segmentStartMeters = starts
			totalMeters = total
		}

		/// travelled（跨段累计米）→ (段索引, 段内距离)
		func location(atTravelled travelled: Double) -> (segmentIndex: Int, distance: Double) {
			guard !geometries.isEmpty else { return (0, 0) }
			let clamped = min(max(0, travelled), totalMeters)
			var index = 0
			for (i, start) in segmentStartMeters.enumerated() where start <= clamped {
				index = i
			}
			return (index, clamped - segmentStartMeters[index])
		}
	}

	// MARK: - Follow State

	/// 跟随镜头平滑状态（固定 dt 推进，确定性）
	struct FollowState {
		var bearing: CLLocationDirection = 0
		var smoothedCenter: ProjectedMeters?
		var hasFrame = false
		/// 已推进到的沿轨迹里程（米），子步插值的起点
		var travelledMeters: Double = 0
	}

	// MARK: - Properties

	let sizePoints: CGSize
	let outputScale: CGFloat
	private let frameInterval: Double

	private(set) var trackGeometries: [TrackGeometry] = []

	private var snapshotter: Snapshotter?
	private var window: UIWindow?
	private var mapView: MapView?
	private var isMapLoaded = false
	/// 样式实际写入计数：真正落到引擎的属性写才 +1（被差异守卫跳过的不计）。
	/// 会话侧据“本帧计数未变 + 相机未变 + caption 未变”判定静态帧，复用上帧图像零渲染
	private(set) var styleMutationCounter = 0
	private var appliedTrimStarts: [[Double]] = []
	private var isAnimationBracketed = false
	private var cancelables: [AnyCancelable] = []
	/// 当前光标位置（snapshotter 后端由 overlay 手绘）
	private var cursorCoordinate: CLLocationCoordinate2D?

	/// 图层/源操作的统一入口：MapboxMap 与 Snapshotter 同为 StyleManager
	private var styleTarget: StyleManager? {
		snapshotter ?? mapView?.mapboxMap
	}

	// MARK: - Lifecycle

	/// - Parameters:
	///   - sizePoints: 画布点尺寸（如 360×640）
	///   - outputScale: 抓帧倍率（×2 → 720×1280，×3 → 1080×1920）
	init(sizePoints: CGSize, outputScale: CGFloat, fps: Int) {
		self.sizePoints = sizePoints
		self.outputScale = outputScale
		frameInterval = 1 / Double(fps)
	}

	/// 建立渲染后端并等待样式/地图加载完成
	func prepare() async {
		switch Self.backend {
		case .snapshotter:
			await prepareSnapshotter()
		case .hiddenMapView:
			await prepareHiddenMapView()
		}
	}

	private func prepareSnapshotter() async {
		guard snapshotter == nil else { return }
		let options = MapSnapshotOptions(
			size: sizePoints,
			pixelRatio: outputScale,
			glyphsRasterizationOptions: GlyphsRasterizationOptions(
				rasterizationMode: .ideographsRasterizedLocally
			),
			showsLogo: false,
			showsAttribution: false
		)
		let snapshotter = Snapshotter(options: options)
		self.snapshotter = snapshotter
		// 渲染时报图缺失则按需补图（Snapshotter 运行时 addImage 的兜底通道）
		snapshotter.onStyleImageMissing.observe { [weak self] event in
			self?.handleMissingImage(id: event.imageId)
		}.store(in: &cancelables)
		// 光标就位回执（Snapshotter 未暴露现代 onSourceDataLoaded signal，
		// deprecated 的 onEvery 是唯一公开通道；订阅生命周期随 snapshotter 销毁）
		snapshotter.onEvery(event: .sourceDataLoaded) { [weak self] event in
			self?.handleSourceDataLoaded(event)
		}
		// 样式加载失败 onStyleLoaded 可能永不触发：带超时防挂死，
		// 超时后放行由首帧抓取的看门狗按失败收敛
		await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
			var isFinished = false
			// 用 Task 而非 Timer：Timer 只挂在 run loop 的 default 模式上，
			// 用户滚动列表时（tracking 模式）不会触发，看门狗形同虚设
			var timeoutTask: Task<Void, Never>?
			let finish = { [weak self] in
				guard !isFinished else { return }
				isFinished = true
				timeoutTask?.cancel()
				self?.isMapLoaded = true
				cont.resume()
			}
			snapshotter.onMapLoadingError.observe { error in
				BUDLog("TripVideo snapshotter loading error: \(error.type) \(error.message)")
			}.store(in: &cancelables)
			snapshotter.onStyleLoaded.observeNext { [weak self] _ in
				if let self, let snapshotter = self.snapshotter {
					Self.configureTerrain(snapshotter)
					Self.configureClearSky(snapshotter)
					// POI 精细过滤是 MapboxMap 专属 API，Snapshotter 不支持，略过
				}
				finish()
			}.store(in: &cancelables)
			timeoutTask = Task { @MainActor in
				try? await Task.sleep(for: .seconds(30))
				guard !Task.isCancelled else { return }
				BUDLog("TripVideo snapshotter style load timed out")
				finish()
			}
			snapshotter.mapStyle = Self.mapStyle
		}
	}

	private func prepareHiddenMapView() async {
		guard window == nil else { return }
		let options = MapInitOptions(
			mapStyle: Self.mapStyle,
			cameraOptions: CameraOptions(
				center: CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839),
				zoom: 14
			)
		)
		let mapView = MapView(
			frame: CGRect(origin: .zero, size: sizePoints),
			mapInitOptions: options
		)
		self.mapView = mapView

		mapView.ornaments.options.scaleBar.visibility = .hidden
		mapView.ornaments.options.compass.visibility = .hidden
		mapView.ornaments.options.logo.margins = CGPoint(x: 10000, y: 10000)
		mapView.ornaments.options.attributionButton.margins = CGPoint(x: 10000, y: 10000)
		mapView.location.options = LocationOptions(
			puckType: nil, puckBearing: .heading, puckBearingEnabled: false
		)
		mapView.isUserInteractionEnabled = false
		mapView.mapboxMap.centerAltitudeMode = .terrain

		// drawHierarchy 抓帧要求视图在窗口层级中：低 windowLevel 藏在主窗口之下
		let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
		let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
		let window: UIWindow
		if let scene {
			window = UIWindow(windowScene: scene)
		} else {
			window = UIWindow(frame: CGRect(origin: .zero, size: sizePoints))
		}
		window.frame = CGRect(origin: .zero, size: sizePoints)
		window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue - 1)
		window.isUserInteractionEnabled = false
		let host = UIViewController()
		host.view.addSubview(mapView)
		window.rootViewController = host
		window.isHidden = false
		self.window = window

		await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
			mapView.mapboxMap.onStyleLoaded.observeNext { [weak self] _ in
				guard let self, let mapboxMap = self.mapView?.mapboxMap else { return }
				Self.configureTerrain(mapboxMap)
				Self.configureClearSky(mapboxMap)
				configurePointOfInterestVisibility(mapboxMap)
			}.store(in: &cancelables)
			mapView.mapboxMap.onMapLoaded.observeNext { [weak self] _ in
				self?.isMapLoaded = true
				cont.resume()
			}.store(in: &cancelables)
			mapView.mapboxMap.onSourceDataLoaded.observe { [weak self] event in
				self?.handleSourceDataLoaded(event)
			}.store(in: &cancelables)
		}
	}

	/// 拆掉渲染后端（会话结束/取消时调用）
	func teardown() {
		setAnimationBracket(active: false)
		resumeCursorSync()
		cancelables.removeAll()
		mapView?.removeFromSuperview()
		mapView = nil
		window?.isHidden = true
		window = nil
		// Snapshotter 的销毁流程可能同步回调其他快照请求，延迟一拍释放（TrackingMapView 踩坑先例）
		if let snapshotter {
			self.snapshotter = nil
			Task { @MainActor in
				_ = snapshotter
			}
		}
		isMapLoaded = false
	}

	// MARK: - Track Loading

	/// 装载全部行程：每段一个 source + LineLayer（lineMetrics + trim 全隐藏），
	/// 光标为 CircleLayer（两后端一致），逐帧更新经 dataId 回执与抓帧对齐
	func loadTracks(_ tracks: [TripRenderTrack]) {
		guard let styleTarget, isMapLoaded else { return }
		trackGeometries = tracks.map { TrackGeometry(segments: $0.segments) }
		appliedTrimStarts = trackGeometries.map { Array(repeating: -1.0, count: $0.geometries.count) }
		cursorCoordinate = tracks.first?.startCoordinate

		for (trackIndex, trackGeometry) in trackGeometries.enumerated() {
			for (segmentIndex, geometry) in trackGeometry.geometries.enumerated() {
				guard geometry.isDrawable,
					!styleTarget.sourceExists(withId: routeSourceID(trackIndex, segmentIndex))
				else { continue }
				var source = GeoJSONSource(id: routeSourceID(trackIndex, segmentIndex))
				source.data = .feature(Feature(geometry: .lineString(LineString(geometry.coordinates))))
				source.lineMetrics = true
				try? styleTarget.addSource(source)

				var layer = LineLayer(
					id: routeLayerID(trackIndex, segmentIndex),
					source: routeSourceID(trackIndex, segmentIndex)
				)
				layer.lineColor = .constant(StyleColor(Self.routeColor))
				layer.lineWidth = .constant(Self.routeWidth)
				layer.lineCap = .constant(.round)
				layer.lineJoin = .constant(.round)
				layer.lineOcclusionOpacity = .constant(1)
				layer.lineTrimOffset = .constant([0, 1])
				try? styleTarget.addLayer(layer, layerPosition: nil)
			}
		}
		addCursorLayer(at: cursorCoordinate)
		moveCursorToStart(of: 0)
		if Self.backend == .snapshotter {
			// snapshotter 的 overlay 投影（MapSnapshot.screenCoordinate）不含地形高程，
			// pitch 75 + 山地会偏出上百米；有地理锚点的标签改由引擎渲染（与线同一变换，必然对齐）
			addLabelLayers(tracks)
		}
	}

	/// 断点恢复/段推进：把 index 之前的行程整线揭示（累积显示）
	func revealTracks(before index: Int) {
		for trackIndex in trackGeometries.indices where trackIndex < index {
			for segmentIndex in trackGeometries[trackIndex].geometries.indices {
				applyTrim(trackIndex: trackIndex, segmentIndex: segmentIndex, start: 1)
			}
		}
	}

	/// 行驶揭示：当前段按进度、此前段全显、之后段隐藏（仅当前行程内）
	func applyDriveTrims(trackIndex: Int, segmentIndex: Int, revealed: Double) {
		guard trackIndex < trackGeometries.count else { return }
		for index in trackGeometries[trackIndex].geometries.indices {
			let start: Double
			if index < segmentIndex {
				start = 1
			} else if index > segmentIndex {
				start = 0
			} else {
				start = revealed
			}
			applyTrim(trackIndex: trackIndex, segmentIndex: index, start: start)
		}
	}

	private func applyTrim(trackIndex: Int, segmentIndex: Int, start: Double) {
		guard trackIndex < appliedTrimStarts.count,
			segmentIndex < appliedTrimStarts[trackIndex].count,
			appliedTrimStarts[trackIndex][segmentIndex] != start
		else { return }
		appliedTrimStarts[trackIndex][segmentIndex] = start
		styleMutationCounter += 1
		try? styleTarget?.setLayerProperty(
			for: routeLayerID(trackIndex, segmentIndex),
			property: "line-trim-offset",
			value: [start, 1.0]
		)
	}

	// MARK: - Cursor

	private enum CursorID {
		static let source = "video-cursor-source"
		static let layer = "video-cursor-circle"
		static let feature = "video-cursor"
	}

	/// 当前聚焦位置：白底 + 轨迹色描边圆点（同回放页光标，
	/// circlePitchAlignment .viewport 保证 pitch 75 下仍是屏幕空间正圆；
	/// LocationIndicatorLayer 虽是同步属性通道但图像贴地渲染，pitch 下会压扁，不可用）
	private func addCursorLayer(at coordinate: CLLocationCoordinate2D?) {
		guard let styleTarget, let coordinate,
			!styleTarget.sourceExists(withId: CursorID.source) else { return }
		var source = GeoJSONSource(id: CursorID.source)
		source.data = .feature(cursorFeature(coordinate))
		try? styleTarget.addSource(source)

		var layer = CircleLayer(id: CursorID.layer, source: CursorID.source)
		layer.circleRadius = .constant(Self.cursorRadius)
		layer.circleColor = .constant(StyleColor(.white))
		layer.circleStrokeColor = .constant(StyleColor(Self.routeColor))
		layer.circleStrokeWidth = .constant(Self.cursorStrokeWidth)
		layer.circlePitchAlignment = .constant(.viewport)
		try? styleTarget.addLayer(layer, layerPosition: nil)
	}

	/// 光标逐帧移动：同坐标直接跳过（静态帧不发 FFI，也保证静态复用判定准确）。
	/// 按 feature ID 局部更新（全量 updateGeoJSONSource 会异步重切，出现双光标）；
	/// 更新经 SDK 后台解析队列异步落库（StyleSourceManager），携带自增 dataId，
	/// 配合 waitCursorApplied 保证抓帧时光标与 trim/相机同帧——
	/// 否则锁步快照下光标晚 1-2 帧，表现为跟不上线头、忽快忽慢
	func updateCursor(_ coordinate: CLLocationCoordinate2D) {
		if let current = cursorCoordinate,
			current.latitude == coordinate.latitude,
			current.longitude == coordinate.longitude {
			return
		}
		cursorCoordinate = coordinate
		styleMutationCounter += 1
		issuedCursorDataId += 1
		styleTarget?.updateGeoJSONSourceFeatures(
			forSourceId: CursorID.source,
			features: [cursorFeature(coordinate)],
			dataId: String(issuedCursorDataId)
		)
	}

	private func cursorFeature(_ coordinate: CLLocationCoordinate2D) -> Feature {
		var feature = Feature(geometry: .point(Point(coordinate)))
		feature.identifier = .string(CursorID.feature)
		return feature
	}

	// MARK: - Cursor Sync（锁步快照的光标就位握手）

	private var issuedCursorDataId: UInt64 = 0
	private var appliedCursorDataId: UInt64 = 0
	private var cursorSyncContinuation: CheckedContinuation<Void, Never>?
	/// 看门狗连续超时计数：3 次后视为回执通道不可用，停用等待，
	/// 不能让每帧空等 100ms 把渲染拖慢数倍（退化为旧行为的单帧错位）
	private var cursorSyncTimeoutStreak = 0

	/// 等待已下发的光标更新全部落到引擎（sourceDataLoaded 回执 dataId）。
	/// 会话在帧尾预下发下一帧光标，落库与本帧编码/属性设置重叠，此处几乎从不实际等待；
	/// 100ms 看门狗兜底：事件缺失时退化为旧行为（单帧错位），不能挂死帧循环
	func waitCursorApplied() async {
		guard cursorSyncTimeoutStreak < 3 else { return }
		guard appliedCursorDataId < issuedCursorDataId else { return }
		let targetDataId = issuedCursorDataId
		// Task 而非 Timer：Timer 只在 run loop 的 default 模式触发，滚动时会被饿死，
		// 回执一旦缺失就没人来解开这次等待
		let watchdog = Task { @MainActor [weak self] in
			try? await Task.sleep(for: .milliseconds(100))
			guard !Task.isCancelled else { return }
			BUDLog("TripVideo cursor sync wait timed out")
			self?.resumeCursorSync()
		}
		await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
			cursorSyncContinuation = cont
		}
		watchdog.cancel()
		if appliedCursorDataId >= targetDataId {
			cursorSyncTimeoutStreak = 0
		} else {
			cursorSyncTimeoutStreak += 1
			if cursorSyncTimeoutStreak == 3 {
				BUDLog("TripVideo cursor sync disabled after repeated timeouts")
			}
		}
	}

	private func resumeCursorSync() {
		cursorSyncContinuation?.resume()
		cursorSyncContinuation = nil
	}

	private func handleSourceDataLoaded(_ event: SourceDataLoaded) {
		guard event.sourceId == CursorID.source,
			let dataId = event.dataId, let value = UInt64(dataId) else { return }
		appliedCursorDataId = max(appliedCursorDataId, value)
		if appliedCursorDataId >= issuedCursorDataId {
			resumeCursorSync()
		}
	}

	/// 光标落到某条行程起点（overview 进场）
	func moveCursorToStart(of trackIndex: Int) {
		guard trackIndex < trackGeometries.count,
			let start = trackGeometries[trackIndex].geometries.first?.coordinates.first else { return }
		updateCursor(start)
	}

	/// 光标落到某条行程终点（断点恢复时避免闪现在首条起点）
	func moveCursorToEnd(of trackIndex: Int) {
		guard trackIndex < trackGeometries.count,
			let end = trackGeometries[trackIndex].geometries.last?.coordinates.last else { return }
		updateCursor(end)
	}

	// MARK: - Labels（snapshotter 后端：引擎渲染）

	/// 已应用的标签透明度（按行程），避免逐帧重复写属性
	private var appliedLabelAlphas: [CGFloat] = []
	/// 注册进样式的图（id → 图，含标签气泡与光标车辆图标），供 onStyleImageMissing 兜底补图
	private var labelImages: [String: UIImage] = [:]

	private func labelSourceID(_ track: Int, isStart: Bool) -> String {
		"video-label-source-\(track)-\(isStart ? "start" : "end")"
	}

	private func labelLayerID(_ track: Int, isStart: Bool) -> String {
		"video-label-symbol-\(track)-\(isStart ? "start" : "end")"
	}

	private func labelImageID(_ track: Int, isStart: Bool) -> String {
		"video-label-image-\(track)-\(isStart ? "start" : "end")"
	}

	/// 每条行程起/终点各一个 SymbolLayer：图标为预渲染的「白底气泡 + 引导线」
	/// （Figma 3406-1338），锚点在引导线末端（iconAnchor .bottom）。
	/// 位置由引擎投影保证与线对齐；初始透明，逐帧按淡入进度写 icon-opacity
	private func addLabelLayers(_ tracks: [TripRenderTrack]) {
		guard let styleTarget else { return }
		appliedLabelAlphas = Array(repeating: -1, count: tracks.count)
		for (index, track) in tracks.enumerated() {
			let anchors: [(coordinate: CLLocationCoordinate2D?, text: String, isStart: Bool)] = [
				(track.startCoordinate, track.startPlace, true),
				(track.endCoordinate, track.endPlace, false),
			]
			for anchor in anchors {
				guard let coordinate = anchor.coordinate,
					!styleTarget.sourceExists(withId: labelSourceID(index, isStart: anchor.isStart))
				else { continue }
				let imageID = labelImageID(index, isStart: anchor.isStart)
				let image = Self.makeLabelImage(text: anchor.text, scale: outputScale)
				labelImages[imageID] = image
				try? styleTarget.addImage(image, id: imageID)

				var source = GeoJSONSource(id: labelSourceID(index, isStart: anchor.isStart))
				source.data = .feature(Feature(geometry: .point(Point(coordinate))))
				try? styleTarget.addSource(source)

				var symbol = SymbolLayer(
					id: labelLayerID(index, isStart: anchor.isStart),
					source: labelSourceID(index, isStart: anchor.isStart)
				)
				symbol.iconImage = .constant(.name(imageID))
				symbol.iconAnchor = .constant(.bottom)
				// 图片底边是锚点圆圈的下缘，向下偏移一个半径让圆心正好落在坐标点上
				symbol.iconOffset = .constant([0, Self.labelAnchorRadius])
				symbol.iconAllowOverlap = .constant(true)
				symbol.iconIgnorePlacement = .constant(true)
				symbol.iconOcclusionOpacity = .constant(1)
				symbol.iconOpacity = .constant(0)
				try? styleTarget.addLayer(symbol, layerPosition: nil)
			}
		}
	}

	/// 渲染引擎若报图缺失（Snapshotter 曾有运行时 addImage 不生效的历史），按需补图。
	/// 补图计入样式变更计数：否则静态复用会把"标签空白"的首帧复用整个静止段
	fileprivate func handleMissingImage(id: String) {
		guard let image = labelImages[id] else { return }
		styleMutationCounter += 1
		try? styleTarget?.addImage(image, id: id)
	}

	/// 按当前行程刷新标签透明度：此前行程恒显、当前按淡入进度、之后隐藏
	func applyLabelAlphas(currentIndex: Int, currentAlpha: CGFloat) {
		guard Self.backend == .snapshotter, let styleTarget else { return }
		for index in appliedLabelAlphas.indices {
			let alpha: CGFloat
			if index < currentIndex {
				alpha = 1
			} else if index == currentIndex {
				alpha = currentAlpha
			} else {
				alpha = 0
			}
			guard appliedLabelAlphas[index] != alpha else { continue }
			appliedLabelAlphas[index] = alpha
			styleMutationCounter += 1
			for isStart in [true, false] {
				try? styleTarget.setLayerProperty(
					for: labelLayerID(index, isStart: isStart),
					property: "icon-opacity",
					value: Double(alpha)
				)
			}
		}
	}

	/// 标签锚点圆圈半径（引导线末端的白色圆圈，圆心即地理坐标）
	private static let labelAnchorRadius: Double = 5.5

	/// 预渲染标签图（Figma 3406-1338）：白底圆角气泡（r5 高 30、投影 4/4/4）
	/// + 底部中心向下 42.5pt 的白色引导线 + 末端白色圆圈（圆心为锚点）
	private static func makeLabelImage(text: String, scale: CGFloat) -> UIImage {
		let font = UIFont.bud.dmSansMedium(size: 13)
		let attributes: [NSAttributedString.Key: Any] = [
			.font: font,
			.foregroundColor: UIColor(hexString: "#232323"),
		]
		let textSize = (text as NSString).size(withAttributes: attributes)
		let bubbleSize = CGSize(width: ceil(textSize.width) + 16, height: 30)
		let leaderLength: CGFloat = 42.5
		let anchorRadius = CGFloat(labelAnchorRadius)
		// 水平/顶部留白容纳投影（保持水平对称）
		let margin: CGFloat = 8
		let canvasSize = CGSize(
			width: bubbleSize.width + margin * 2,
			height: margin + bubbleSize.height + leaderLength + anchorRadius
		)

		let format = UIGraphicsImageRendererFormat()
		format.scale = scale
		format.opaque = false
		return UIGraphicsImageRenderer(size: canvasSize, format: format).image { context in
			let cgContext = context.cgContext
			let bubbleRect = CGRect(
				x: margin, y: margin,
				width: bubbleSize.width, height: bubbleSize.height
			)
			// 锚点圆心：引导线末端（画布底部再往上一个半径）
			let anchorCenter = CGPoint(
				x: canvasSize.width / 2,
				y: bubbleRect.maxY + leaderLength
			)

			// 引导线：气泡底部中心 → 锚点圆心
			cgContext.setStrokeColor(UIColor.white.cgColor)
			cgContext.setLineWidth(1.5)
			cgContext.move(to: CGPoint(x: canvasSize.width / 2, y: bubbleRect.maxY))
			cgContext.addLine(to: anchorCenter)
			cgContext.strokePath()

			// 锚点白色圆圈
			cgContext.setFillColor(UIColor.white.cgColor)
			cgContext.fillEllipse(in: CGRect(
				x: anchorCenter.x - anchorRadius,
				y: anchorCenter.y - anchorRadius,
				width: anchorRadius * 2,
				height: anchorRadius * 2
			))

			// 气泡（带投影）
			let path = UIBezierPath(roundedRect: bubbleRect, cornerRadius: 5)
			cgContext.setShadow(
				offset: CGSize(width: 4, height: 4),
				blur: 4,
				color: UIColor(red: 144 / 255, green: 144 / 255, blue: 144 / 255, alpha: 0.25).cgColor
			)
			cgContext.setFillColor(UIColor.white.cgColor)
			cgContext.addPath(path.cgPath)
			cgContext.fillPath()
			cgContext.setShadow(offset: .zero, blur: 0, color: nil)

			(text as NSString).draw(
				at: CGPoint(
					x: bubbleRect.minX + 8,
					y: bubbleRect.midY - textSize.height / 2
				),
				withAttributes: attributes
			)
		}
	}

	// MARK: - Camera

	/// overview 镜头：框住整条行程，朝向 = 让全轨迹展开在起点前方的方向 + 270°（同回放结束镜头）
	func overviewCamera(for coordinates: [CLLocationCoordinate2D]) -> CameraOptions? {
		guard !coordinates.isEmpty else { return nil }
		let bearing = (Self.playbackBearing(for: coordinates) + 270)
			.truncatingRemainder(dividingBy: 360)
		if let snapshotter {
			var camera = snapshotter.camera(
				for: coordinates,
				padding: Self.overviewPadding,
				bearing: bearing,
				pitch: 0
			)
			camera.padding = .zero
			return camera
		}
		guard let mapView else { return nil }
		do {
			return try mapView.mapboxMap.camera(
				for: coordinates,
				camera: CameraOptions(padding: .zero, bearing: bearing, pitch: 0),
				coordinatesPadding: Self.overviewPadding,
				maxZoom: nil,
				offset: nil
			)
		} catch {
			BUDLog("TripVideo overview camera failed: \(error)")
			guard let first = coordinates.first else { return nil }
			return CameraOptions(center: first, padding: .zero, zoom: Self.playbackZoom, bearing: bearing, pitch: 0)
		}
	}

	/// 跟随镜头（焦点即画面中心，padding 为零）
	func followCamera(center: CLLocationCoordinate2D, bearing: CLLocationDirection) -> CameraOptions {
		CameraOptions(
			center: center,
			padding: .zero,
			zoom: Self.playbackZoom,
			bearing: bearing,
			pitch: Self.playbackPitch
		)
	}

	/// 起点跟随镜头（rise 目标 / transition 起点重算用）
	func startFollowCamera(trackIndex: Int) -> CameraOptions? {
		guard trackIndex < trackGeometries.count,
			let start = trackGeometries[trackIndex].geometries.first?.coordinates.first
		else { return nil }
		let bearing = travelBearing(trackIndex: trackIndex, segmentIndex: 0, distance: 0) ?? 0
		return followCamera(center: start, bearing: bearing)
	}

	/// 初始化行驶跟随状态：方位吸附到起点前进方向
	func makeFollowState(trackIndex: Int) -> FollowState {
		var state = FollowState()
		state.bearing = travelBearing(trackIndex: trackIndex, segmentIndex: 0, distance: 0) ?? 0
		// 位置也吸附到本段起点（即 startFollowCamera 的取景）并置 hasFrame：
		// 否则行驶首帧走 advanceFollowStep 的 interval == nil 分支，直接 snap 到
		// 「一帧行进距离」之后的中心与方位——与聚焦刚落位的镜头差出一整帧位移，
		// 观感就是聚焦完顿一下、再跳一下才开始走
		guard trackIndex < trackGeometries.count,
			let start = trackGeometries[trackIndex].geometries.first?.coordinates.first
		else { return state }
		state.smoothedCenter = Projection.projectedMeters(for: start)
		state.hasFrame = true
		return state
	}

	/// 行驶一帧：把相对上帧的里程增量拆成 ≤followSubStepMeters 的子步，
	/// 沿轨迹逐子步推进平滑状态后返回本帧跟随镜头（固定 dt，确定性；不触地图）。
	/// 断点快进与 finalFollowCamera 走同一入口，续渲动力学必然一致。
	/// 返回 nil 仅在几何不可解析且状态无历史时（实际数据不可达）
	func advanceFollow(
		state: inout FollowState,
		trackIndex: Int,
		travelled: Double
	) -> CameraOptions? {
		guard trackIndex < trackGeometries.count else { return cameraFromState(state) }
		let geometry = trackGeometries[trackIndex]
		let from = state.hasFrame ? state.travelledMeters : travelled
		let delta = max(0, travelled - from)
		let subCount = max(1, Int(ceil(delta / Self.followSubStepMeters)))
		var camera: CameraOptions?
		for step in 1...subCount {
			let subTravelled = from + delta * Double(step) / Double(subCount)
			let location = geometry.location(atTravelled: subTravelled)
			guard let position = geometry.geometries[location.segmentIndex]
				.position(atDistance: location.distance) else { continue }
			camera = advanceFollowStep(
				state: &state,
				trackIndex: trackIndex,
				segmentIndex: location.segmentIndex,
				distanceIntoSegment: location.distance,
				head: position.coordinate,
				interval: state.hasFrame ? frameInterval / Double(subCount) : nil
			)
		}
		state.travelledMeters = travelled
		return camera ?? cameraFromState(state)
	}

	/// 平滑状态已有历史时按其合成相机（子步全部不可解析的兜底），无历史返回 nil
	private func cameraFromState(_ state: FollowState) -> CameraOptions? {
		guard let center = state.smoothedCenter else { return nil }
		return followCamera(center: Projection.coordinate(for: center), bearing: state.bearing)
	}

	/// 单个子步：推进平滑状态并返回跟随镜头（interval 为 nil 表示首帧直接落位）
	private func advanceFollowStep(
		state: inout FollowState,
		trackIndex: Int,
		segmentIndex: Int,
		distanceIntoSegment: Double,
		head: CLLocationCoordinate2D,
		interval: Double?
	) -> CameraOptions {
		state.hasFrame = true

		// 中心：投影米上指数趋近 + 拖尾上限（同回放 advanceFollowCenter）
		let targetMeters = Projection.projectedMeters(for: head)
		let center: CLLocationCoordinate2D
		if let current = state.smoothedCenter, let interval {
			let alpha = 1 - exp(-interval / Self.followCenterTimeConstant)
			var easting = current.easting + (targetMeters.easting - current.easting) * alpha
			var northing = current.northing + (targetMeters.northing - current.northing) * alpha
			let metersPerPoint = Projection.metersPerPoint(for: head.latitude, zoom: Self.playbackZoom)
				/ max(0.01, cos(head.latitude * .pi / 180))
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
			state.smoothedCenter = smoothed
			center = Projection.coordinate(for: smoothed)
		} else {
			state.smoothedCenter = targetMeters
			center = head
		}

		// 方位：最短弧指数趋近（同回放 advanceFollowBearing）
		if let target = travelBearing(
			trackIndex: trackIndex, segmentIndex: segmentIndex, distance: distanceIntoSegment
		) {
			if let interval {
				var delta = (target - state.bearing).truncatingRemainder(dividingBy: 360)
				if delta > 180 { delta -= 360 }
				if delta < -180 { delta += 360 }
				let alpha = 1 - exp(-interval / Self.followBearingTimeConstant)
				state.bearing = Self.normalizedBearing(state.bearing + delta * alpha)
			} else {
				state.bearing = Self.normalizedBearing(target)
			}
		}

		return followCamera(center: center, bearing: state.bearing)
	}

	/// 确定性重算某条行程行驶结束时的跟随镜头（断点恢复 transition 的起点），纯数学不触地图
	func finalFollowCamera(trackIndex: Int, driveFrames: Int) -> CameraOptions? {
		guard trackIndex < trackGeometries.count else { return nil }
		let geometry = trackGeometries[trackIndex]
		var state = makeFollowState(trackIndex: trackIndex)
		var camera: CameraOptions?
		for frame in 0..<driveFrames {
			// 线性推进，与 ChunkPlan.phase 的 unitProgress 同口径——
			// drive 速度曲线若改（如加起步缓动），这里必须同步，否则段间衔接镜头会错开
			let travelled = Double(frame + 1) / Double(driveFrames) * geometry.totalMeters
			camera = advanceFollow(state: &state, trackIndex: trackIndex, travelled: travelled) ?? camera
		}
		return camera ?? startFollowCamera(trackIndex: trackIndex)
	}

	/// 应用相机。hiddenMapView 后端逐帧连续设相机需保持动画括号（防符号闪烁）
	func applyCamera(_ camera: CameraOptions) {
		if let snapshotter {
			snapshotter.setCamera(to: camera)
			return
		}
		setAnimationBracket(active: true)
		mapView?.mapboxMap.setCamera(to: camera)
	}

	private func setAnimationBracket(active: Bool) {
		guard active != isAnimationBracketed, let mapView else { return }
		isAnimationBracketed = active
		if active {
			mapView.mapboxMap.beginAnimation()
		} else {
			mapView.mapboxMap.endAnimation()
		}
	}

	// MARK: - Frame Capture

	/// 抓一帧并叠加标签/caption。
	/// snapshotter 后端：start() 内部等所需瓦片就绪后在自有线程渲染，不占主线程；
	/// hiddenMapView 后端：等 renderMode == .full 后 drawHierarchy（主线程同步）
	func captureFrame(
		labels: [LabelSpec],
		caption: CaptionSpec?,
		renderTimeout: TimeInterval? = nil
	) async -> UIImage? {
		if snapshotter != nil {
			return await captureSnapshotterFrame(labels: labels, caption: caption)
		}
		guard let mapView else { return nil }
		let timeout = renderTimeout ?? Self.movingFrameRenderTimeout
		await waitForFullRender(timeout: timeout)
		return snapshot(mapView: mapView, labels: labels, caption: caption)
	}

	/// 静止帧（overview 停留等）用短超时抓帧（仅 hiddenMapView 后端使用）
	var staticFrameTimeout: TimeInterval { Self.staticFrameRenderTimeout }

	/// 单帧抓取的看门狗上限：completion 永不回调（后台 Metal 停摆边缘等）时防挂死，
	/// 超时按抓帧失败走会话失败收敛（断点已落盘，可续渲）
	private static let captureWatchdogTimeout: TimeInterval = 20

	private func captureSnapshotterFrame(
		labels _: [LabelSpec],
		caption: CaptionSpec?
	) async -> UIImage? {
		guard let snapshotter else { return nil }
		let sizePoints = sizePoints
		// 光标/标签由引擎图层渲染（overlay 的 screenCoordinate 投影不含地形，pitch 下会错位），
		// overlay 只画屏幕锚定的 caption。
		// 同一 Snapshotter 的 start 会取消 pending 请求，帧循环天然串行 await，不会并发
		return await withCheckedContinuation { (cont: CheckedContinuation<UIImage?, Never>) in
			var isFinished = false
			// Task 而非 Timer：Timer 只在 run loop 的 default 模式触发，用户滚动时不会响，
			// completion 永不回调的场景（后台 Metal 停摆边缘）就没有兜底了
			var watchdog: Task<Void, Never>?
			let finish: (UIImage?) -> Void = { image in
				guard !isFinished else { return }
				isFinished = true
				watchdog?.cancel()
				cont.resume(returning: image)
			}
			watchdog = Task { @MainActor in
				try? await Task.sleep(for: .seconds(Self.captureWatchdogTimeout))
				guard !Task.isCancelled else { return }
				BUDLog("TripVideo snapshot frame watchdog fired")
				finish(nil)
			}
			snapshotter.start(overlayHandler: { overlay in
				let context = overlay.context
				UIGraphicsPushContext(context)
				defer { UIGraphicsPopContext() }
				if let caption {
					Self.drawCaption(caption, context: context, sizePoints: sizePoints)
				}
				Self.drawWatermark(sizePoints: sizePoints)
			}, completion: { result in
				switch result {
				case .success(let image):
					finish(image)
				case .failure(let error):
					BUDLog("TripVideo snapshot frame failed: \(error)")
					finish(nil)
				}
			})
		}
	}

	private func waitForFullRender(timeout: TimeInterval) async {
		guard let mapView else { return }
		await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
			var isFinished = false
			var cancelable: AnyCancelable?
			var timeoutTask: Task<Void, Never>?
			let finish = {
				guard !isFinished else { return }
				isFinished = true
				timeoutTask?.cancel()
				cont.resume()
				// 订阅在回调返回后再释放，避免在通知过程中销毁自己
				Task { @MainActor in
					cancelable = nil
					_ = cancelable
				}
			}
			cancelable = mapView.mapboxMap.onRenderFrameFinished.observe { event in
				guard event.renderMode == .full else { return }
				finish()
			}
			timeoutTask = Task { @MainActor in
				try? await Task.sleep(for: .seconds(timeout))
				guard !Task.isCancelled else { return }
				finish()
			}
		}
	}

	// MARK: - Snapshot & Overlay

	private func snapshot(
		mapView: MapView,
		labels: [LabelSpec],
		caption: CaptionSpec?
	) -> UIImage {
		let format = UIGraphicsImageRendererFormat()
		format.scale = outputScale
		format.opaque = true
		let renderer = UIGraphicsImageRenderer(bounds: mapView.bounds, format: format)
		let sizePoints = sizePoints
		let cursor = cursorCoordinate
		return renderer.image { context in
			mapView.drawHierarchy(in: mapView.bounds, afterScreenUpdates: true)
			// hiddenMapView 的光标由引擎图层渲染，这里只补标签与 caption
			_ = cursor
			for label in labels {
				Self.drawLabel(
					label,
					anchor: mapView.mapboxMap.point(for: label.coordinate),
					bounds: CGRect(origin: .zero, size: sizePoints),
					context: context.cgContext
				)
			}
			if let caption {
				Self.drawCaption(caption, context: context.cgContext, sizePoints: sizePoints)
			}
			Self.drawWatermark(sizePoints: sizePoints)
		}
	}

	/// 水印：水平居中，底边距视频底部 70pt（当前 UIGraphics 上下文中绘制）
	private static func drawWatermark(sizePoints: CGSize) {
		guard let image = UIImage(named: "map-video-watermark") else { return }
		let size = image.size
		image.draw(in: CGRect(
			x: (sizePoints.width - size.width) / 2,
			y: sizePoints.height - 70 - size.height,
			width: size.width,
			height: size.height
		))
	}

	/// 地名标签（Figma 3406-1348）：白底圆角气泡 + 竖直引导线（仅 hiddenMapView 后端使用）
	private static func drawLabel(
		_ label: LabelSpec,
		anchor: CGPoint,
		bounds: CGRect,
		context: CGContext
	) {
		guard label.alpha > 0.01,
			anchor.x.isFinite, anchor.y.isFinite,
			bounds.insetBy(dx: -120, dy: -120).contains(anchor) else { return }

		let font = UIFont.bud.dmSansMedium(size: 13)
		let attributes: [NSAttributedString.Key: Any] = [
			.font: font,
			.foregroundColor: UIColor(hexString: "#232323"),
		]
		let textSize = (label.text as NSString).size(withAttributes: attributes)
		let bubbleSize = CGSize(width: ceil(textSize.width) + 16, height: 30)
		let leaderLength: CGFloat = 42.5
		let bubbleOrigin = CGPoint(
			x: anchor.x - bubbleSize.width / 2,
			y: anchor.y - leaderLength - bubbleSize.height
		)

		context.saveGState()
		context.setAlpha(label.alpha)

		// 引导线：锚点 → 气泡底部中心
		context.setStrokeColor(UIColor.white.cgColor)
		context.setLineWidth(1.5)
		context.move(to: anchor)
		context.addLine(to: CGPoint(x: anchor.x, y: anchor.y - leaderLength))
		context.strokePath()

		// 气泡（带投影）
		let bubbleRect = CGRect(origin: bubbleOrigin, size: bubbleSize)
		let path = UIBezierPath(roundedRect: bubbleRect, cornerRadius: 5)
		context.setShadow(
			offset: CGSize(width: 4, height: 4),
			blur: 4,
			color: UIColor(red: 144 / 255, green: 144 / 255, blue: 144 / 255, alpha: 0.25).cgColor
		)
		context.setFillColor(UIColor.white.cgColor)
		context.addPath(path.cgPath)
		context.fillPath()
		context.setShadow(offset: .zero, blur: 0, color: nil)

		(label.text as NSString).draw(
			at: CGPoint(
				x: bubbleRect.minX + 8,
				y: bubbleRect.midY - textSize.height / 2
			),
			withAttributes: attributes
		)
		context.restoreGState()
	}

	/// caption 气泡距画面顶部的距离
	private static let captionTop: CGFloat = 100

	/// caption 气泡（Figma 3406-1356）：白 80% 圆角胶囊，画面顶部下方 captionTop 居中
	private static func drawCaption(
		_ caption: CaptionSpec,
		context: CGContext,
		sizePoints: CGSize
	) {
		let font = UIFont.bud.dmSansSemiBold(size: 13)
		let attributes: [NSAttributedString.Key: Any] = [
			.font: font,
			.foregroundColor: UIColor.black,
		]
		let textSize = (caption.text as NSString).size(withAttributes: attributes)
		let bubbleSize = CGSize(width: min(ceil(textSize.width) + 20, sizePoints.width - 32), height: 41)
		let bubbleRect = CGRect(
			x: (sizePoints.width - bubbleSize.width) / 2,
			y: captionTop,
			width: bubbleSize.width,
			height: bubbleSize.height
		)
		context.saveGState()
		let path = UIBezierPath(roundedRect: bubbleRect, cornerRadius: 10)
		context.setFillColor(UIColor.white.withAlphaComponent(0.8).cgColor)
		context.addPath(path.cgPath)
		context.fillPath()
		(caption.text as NSString).draw(
			in: CGRect(
				x: bubbleRect.minX + 10,
				y: bubbleRect.midY - textSize.height / 2,
				width: bubbleRect.width - 20,
				height: textSize.height
			),
			withAttributes: attributes
		)
		context.restoreGState()
	}

	// MARK: - Bearing Math（同回放）

	/// 沿折线向后 15m / 向前 35m 取弦向作为前进方向
	private func travelBearing(
		trackIndex: Int,
		segmentIndex: Int,
		distance: Double
	) -> CLLocationDirection? {
		guard trackIndex < trackGeometries.count,
			segmentIndex < trackGeometries[trackIndex].geometries.count else { return nil }
		let geometry = trackGeometries[trackIndex].geometries[segmentIndex]
		let length = geometry.length
		let clamped = min(max(0, distance), length)
		var behind = max(0, clamped - Self.bearingLookbehind)
		var ahead = min(length, clamped + Self.bearingLookahead)
		if ahead - behind < 1 {
			behind = 0
			ahead = length
		}
		guard let from = geometry.position(atDistance: behind)?.coordinate,
			let to = geometry.position(atDistance: ahead)?.coordinate else { return nil }
		return Self.bearing(from: from, to: to)
	}

	private static func bearing(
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

	/// 让整条轨迹展开在起点前方的朝向（暴力搜索，同回放 calculatePlaybackBearing）
	private static func playbackBearing(for coordinates: [CLLocationCoordinate2D]) -> CLLocationDirection {
		guard let startCoordinate = coordinates.first, coordinates.count > 1 else { return 0 }
		let start = Projection.projectedMeters(for: startCoordinate)
		let offsets: [(easting: Double, northing: Double)] = coordinates.dropFirst().compactMap {
			let point = Projection.projectedMeters(for: $0)
			let offset = (point.easting - start.easting, point.northing - start.northing)
			return hypot(offset.0, offset.1) >= 1 ? offset : nil
		}
		guard !offsets.isEmpty else { return 0 }

		func score(_ bearing: CLLocationDirection) -> (below: Double, averageUp: Double) {
			let radians = bearing * .pi / 180
			let east = sin(radians)
			let north = cos(radians)
			var minimumUp = Double.greatestFiniteMagnitude
			var totalUp = 0.0
			for offset in offsets {
				let up = offset.easting * east + offset.northing * north
				minimumUp = min(minimumUp, up)
				totalUp += up
			}
			return (max(0, -minimumUp), totalUp / Double(offsets.count))
		}

		var best: (bearing: CLLocationDirection, below: Double, averageUp: Double)?
		func consider(_ bearing: CLLocationDirection) {
			let s = score(bearing)
			guard let current = best else {
				best = (normalizedBearing(bearing), s.below, s.averageUp)
				return
			}
			let belowDifference = s.below - current.below
			if belowDifference < -0.001
				|| (abs(belowDifference) <= 0.001 && s.averageUp > current.averageUp) {
				best = (normalizedBearing(bearing), s.below, s.averageUp)
			}
		}
		for degrees in 0..<360 {
			consider(CLLocationDirection(degrees))
		}
		if let coarse = best?.bearing {
			for step in -100...100 {
				consider(normalizedBearing(coarse + CLLocationDirection(step) / 100))
			}
		}
		return best?.bearing ?? 0
	}

	private static func normalizedBearing(_ bearing: CLLocationDirection) -> CLLocationDirection {
		(bearing + 360).truncatingRemainder(dividingBy: 360)
	}

	// MARK: - Style Configuration（同回放）

	private static func configureTerrain(_ style: StyleManager) {
		do {
			var demSource = RasterDemSource(id: "mapbox-dem")
			demSource.url = "mapbox://mapbox.mapbox-terrain-dem-v1"
			demSource.tileSize = 514
			demSource.maxzoom = 14
			if !style.sourceExists(withId: demSource.id) {
				try style.addSource(demSource)
			}
			var terrain = Terrain(sourceId: demSource.id)
			terrain.exaggeration = .constant(1.0)
			try style.setTerrain(terrain)
		} catch {
			BUDLog("TripVideo terrain failed: \(error)")
		}
	}

	private static func configureClearSky(_ style: StyleManager) {
		let atmosphere = Atmosphere()
			.color(UIColor(hexString: "#B9E2FF"))
			.highColor(UIColor(hexString: "#72BFFF"))
			.spaceColor(UIColor(hexString: "#4A9FE8"))
			.horizonBlend(0.2)
			.starIntensity(0)
		do {
			try style.setAtmosphere(atmosphere)
		} catch {
			BUDLog("TripVideo clear sky failed: \(error)")
		}
	}

	private func configurePointOfInterestVisibility(_ mapboxMap: MapboxMap) {
		Task { @MainActor in
			do {
				try await mapboxMap.setFeatureStateExpression(
					expressionId: Self.storePointOfInterestExpressionID,
					featureset: FeaturesetDescriptor<StandardPoiFeature>.standardPoi,
					expression: Exp(.inExpression) {
						Exp(.get) { "class" }
						Exp(.literal) { Self.storePointOfInterestClasses }
					},
					state: StandardPoiFeature.State(hide: true)
				)
			} catch {
				BUDLog("TripVideo POI visibility failed: \(error)")
			}
		}
	}

	// MARK: - IDs

	private func routeSourceID(_ track: Int, _ segment: Int) -> String {
		"video-route-source-\(track)-\(segment)"
	}

	private func routeLayerID(_ track: Int, _ segment: Int) -> String {
		"video-route-line-\(track)-\(segment)"
	}
}
