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
		let startPoint: CGPoint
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

	/// 轨迹专用色（与 `TrackingMapConfig.default.routeColor` 一致）
	private static let routeColor = UIColor(red: 0.45, green: 0.51, blue: 0.98, alpha: 1)
	private static let routeWidth: CGFloat = 8
	private static let markerSize: CGFloat = 24
	private static let cursorRadius: Double = 8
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
	/// 进场先在起点特写停顿的时长
	private static let holdDuration: TimeInterval = 1.0
	/// 播放过程使用固定俯仰角，首次及结束镜头仍保持俯视视角
	private static let playbackPitch: CGFloat = 70
	/// 进场起点特写缩放（街道级），可调
	private static let introZoom: CGFloat = 17.5
	/// 播放镜头必须比起点特写至少远一级
	private static let maximumPlaybackZoom = introZoom - 1
	private static let minimumPlaybackZoom: CGFloat = 0
	private static let cameraFitIterations = 14
	private static let bearingScoreTolerance = 0.001

	private enum SourceID {
		static let route = "playback-route-source"
		static let cursor = "playback-cursor-source"
		static let start = "playback-start-source"
		static let end = "playback-end-source"
	}
	private enum LayerID {
		static let route = "playback-route-line"
		static let cursor = "playback-cursor-circle"
		static let start = "playback-start-symbol"
		static let end = "playback-end-symbol"
	}
	private enum ImageID {
		static let start = "playback-start-marker"
		static let end = "playback-end-marker"
	}

	private var trackSegments: [[CLLocation]] = []
	/// 逐段折线（Turf），用于逐帧截取已走部分与插值 head
	private var segmentLines: [LineString] = []
	/// 各段 Turf 长度（米），用于把段内距离钳制在范围内
	private var segmentLengths: [Double] = []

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

	private struct BearingScore {
		let bearing: CLLocationDirection
		let maximumBelowDistance: Double
		let averageUpDistance: Double
	}

	private var cameraPhase: CameraPhase = .idle
	private var playbackBearing: CLLocationDirection = 0
	private var raisedCamera: CameraOptions?
	/// 进场起点特写：聚焦起点、街道级缩放、俯视展示周边道路与城市信息
	private var introStartCamera: CameraOptions?
	/// 播放结束视角：俯视聚焦整条轨迹，水平取景宽度为屏幕的 2/3
	private var endCamera: CameraOptions?
	/// 进场特写停顿计时器
	private var introHoldTimer: Timer?
	private var introCompletion: (() -> Void)?
	private var introAnimationGeneration = 0
	/// Recenter / 结束聚焦动画代次，防止旧动画完成回调解锁新动画的手势
	private var lockedCameraAnimationGeneration = 0

	private var cancellables = Set<AnyCancellable>()
	/// 进行中的 Snapshotter（保引用防提前释放，支持并发出图）
	private var activeSnapshotters: [ObjectIdentifier: Snapshotter] = [:]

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

		// 用户手势脱离锁定视角
		mapView.gestures.delegate = self

		mapView.mapboxMap.onStyleLoaded.observeNext { [weak self] _ in
			guard let self else { return }
			configureClearSky()
			configurePointOfInterestVisibility()
		}.store(in: &cancellables)

		mapView.mapboxMap.onMapLoaded.observeNext { [weak self] _ in
			guard let self else { return }
			isMapLoaded = true
			onMapLoaded?()
		}.store(in: &cancellables)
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

	/// 准备回放：建立轨迹图层，并根据当前屏幕布局计算固定起点的播放相机。
	func preparePlayback(
		segments: [[CLLocation]],
		viewport: PlaybackViewport
	) {
		trackSegments = segments
		segmentLines = segments.compactMap { segment in
			let coordinates = segment.map(\.coordinate)
			if coordinates.count >= 2 { return LineString(coordinates) }
			if let single = coordinates.first { return LineString([single, single]) }
			return nil
		}
		segmentLengths = segmentLines.map { $0.distance() ?? 0 }

		guard isMapLoaded else { return }
		registerMarkerImages()
		addRouteLayer()
		addCursorLayer()
		addStartMarker()
		playbackBearing = calculatePlaybackBearing()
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
			if shouldApplyCamera, let raisedCamera {
				mapView.mapboxMap.setCamera(to: raisedCamera)
			}
		case .finished:
			if shouldApplyCamera, let endCamera {
				mapView.mapboxMap.setCamera(to: endCamera)
			}
		}
	}

	/// 进场：聚焦起点街道级特写先停顿 1s，再约 1s 缩小拉远到播放锁定取景（斜视 70°/1/2 屏宽），结束回调开始绘制。
	/// 停顿与拉远期间锁死地图交互，拉远结束后恢复。
	func playIntro(completion: @escaping () -> Void) {
		guard raisedCamera != nil else {
			completion()
			return
		}
		introAnimationGeneration += 1
		mapView.camera.cancelAnimations()
		introHoldTimer?.invalidate()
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
		mapView.camera.ease(
			to: raisedCamera,
			duration: Self.introDuration,
			curve: .easeInOut
		) { [weak self] _ in
			guard let self, generation == introAnimationGeneration else { return }
			cameraPhase = .playback
			setGesturesEnabled(true)
			let completion = introCompletion
			introCompletion = nil
			completion?()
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

	/// 逐帧绘制：已走线 = 前面整段 + 当前段截取；圆点移到 head
	func renderPlayback(segmentIndex: Int, distanceIntoSegment: Double) {
		guard isMapLoaded, !segmentLines.isEmpty else { return }
		let segIdx = min(max(0, segmentIndex), segmentLines.count - 1)

		var lines: [[CLLocationCoordinate2D]] = []
		for i in 0..<segIdx {
			lines.append(segmentLines[i].coordinates)
		}
		let distance = min(max(0, distanceIntoSegment), segmentLengths[segIdx])
		if let trimmed = segmentLines[segIdx].trimmed(from: 0, to: distance),
			trimmed.coordinates.count >= 2 {
			lines.append(trimmed.coordinates)
		}
		updateRoute(lines)

		if let head = segmentLines[segIdx].coordinateFromStart(distance: distance)
			?? segmentLines[segIdx].coordinates.first {
			updateCursor(head)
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
			targetCamera = raisedCamera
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
		mapView.camera.cancelAnimations()
		cameraPhase = .playback
		setGesturesEnabled(false)
		updateRoute([])
		if let first = segmentLines.first?.coordinates.first {
			updateCursor(first)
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

	private func addRouteLayer() {
		guard !mapView.mapboxMap.sourceExists(withId: SourceID.route) else { return }
		var source = GeoJSONSource(id: SourceID.route)
		source.data = .feature(Feature(geometry: .multiLineString(MultiLineString([[CLLocationCoordinate2D]]()))))
		try? mapView.mapboxMap.addSource(source)

		var layer = LineLayer(id: LayerID.route, source: SourceID.route)
		layer.lineColor = .constant(StyleColor(Self.routeColor))
		layer.lineWidth = .constant(Self.routeWidth)
		layer.lineCap = .constant(.round)
		layer.lineJoin = .constant(.round)
		try? mapView.mapboxMap.addLayer(layer)
	}

	private func addCursorLayer() {
		guard let first = trackSegments.first?.first?.coordinate,
			!mapView.mapboxMap.sourceExists(withId: SourceID.cursor) else { return }
		var source = GeoJSONSource(id: SourceID.cursor)
		source.data = .feature(Feature(geometry: .point(Point(first))))
		try? mapView.mapboxMap.addSource(source)

		var layer = CircleLayer(id: LayerID.cursor, source: SourceID.cursor)
		layer.circleRadius = .constant(Self.cursorRadius)
		layer.circleColor = .constant(StyleColor(Self.routeColor))
		try? mapView.mapboxMap.addLayer(layer)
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
		try? mapView.mapboxMap.addLayer(layer)
	}

	private func updateRoute(_ lines: [[CLLocationCoordinate2D]]) {
		let feature = Feature(geometry: .multiLineString(MultiLineString(lines)))
		mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.route, geoJSON: .feature(feature))
	}

	private func updateCursor(_ coordinate: CLLocationCoordinate2D) {
		mapView.mapboxMap.updateGeoJSONSource(
			withId: SourceID.cursor, geoJSON: .feature(Feature(geometry: .point(Point(coordinate)))))
	}

	// MARK: - Camera

	private func rebuildPlaybackCameras(for viewport: PlaybackViewport) {
		let coordinates = trackSegments.flatMap { $0 }.map(\.coordinate)
		guard let startCoordinate = trackSegments.first?.first?.coordinate, !coordinates.isEmpty else { return }
		let playbackPadding = cameraPadding(for: viewport.startPoint, in: viewport.size)
		let playbackZoom = calculatePlaybackZoom(
			coordinates: coordinates,
			startCoordinate: startCoordinate,
			padding: playbackPadding,
			viewport: viewport
		)
		raisedCamera = CameraOptions(
			center: startCoordinate,
			padding: playbackPadding,
			zoom: playbackZoom,
			bearing: playbackBearing,
			pitch: Self.playbackPitch
		)
		endCamera = calculateEndCamera(coordinates: coordinates, viewport: viewport)
		let introFocusPoint = projectedPoint(
			for: startCoordinate,
			camera: endCamera
		) ?? viewport.focusPoint
		introStartCamera = CameraOptions(
			center: startCoordinate,
			padding: cameraPadding(for: introFocusPoint, in: viewport.size),
			zoom: Self.introZoom,
			bearing: 0,
			pitch: 0
		)
	}

	private func calculateEndCamera(
		coordinates: [CLLocationCoordinate2D],
		viewport: PlaybackViewport
	) -> CameraOptions? {
		let horizontalPadding = viewport.size.width / 6
		let endBearing = (playbackBearing + 270).truncatingRemainder(dividingBy: 360)
		let padding = UIEdgeInsets(
			top: viewport.contentFrame.minY,
			left: horizontalPadding,
			bottom: viewport.size.height - viewport.contentFrame.maxY,
			right: horizontalPadding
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

	private func projectedPoint(
		for coordinate: CLLocationCoordinate2D,
		camera: CameraOptions?
	) -> CGPoint? {
		guard let camera else { return nil }
		let currentCamera = CameraOptions(cameraState: mapView.mapboxMap.cameraState)
		mapView.mapboxMap.setCamera(to: camera)
		let point = mapView.mapboxMap.point(for: coordinate)
		mapView.mapboxMap.setCamera(to: currentCamera)
		guard point.x.isFinite, point.y.isFinite else { return nil }
		return point
	}

	private func calculatePlaybackZoom(
		coordinates: [CLLocationCoordinate2D],
		startCoordinate: CLLocationCoordinate2D,
		padding: UIEdgeInsets,
		viewport: PlaybackViewport
	) -> CGFloat {
		var minimumZoom = Self.minimumPlaybackZoom
		var maximumZoom = Self.maximumPlaybackZoom
		let markerInset = Self.markerSize / 2
		let visibleFrame = viewport.contentFrame.insetBy(dx: markerInset, dy: markerInset)

		for _ in 0..<Self.cameraFitIterations {
			let candidateZoom = (minimumZoom + maximumZoom) / 2
			let candidate = CameraOptions(
				center: startCoordinate,
				padding: padding,
				zoom: candidateZoom,
				bearing: playbackBearing,
				pitch: Self.playbackPitch
			)
			mapView.mapboxMap.setCamera(to: candidate)
			let fitsViewport = coordinates.allSatisfy { coordinate in
				let point = mapView.mapboxMap.point(for: coordinate)
				return point.x >= 0 && point.y >= 0 && visibleFrame.contains(point)
			}
			if fitsViewport {
				minimumZoom = candidateZoom
			} else {
				maximumZoom = candidateZoom
			}
		}
		return minimumZoom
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
		onFollowingInterrupted?()
	}

	func gestureManager(_ gestureManager: GestureManager, didEnd gestureType: GestureType, willAnimate: Bool) {}

	func gestureManager(_ gestureManager: GestureManager, didEndAnimatingFor gestureType: GestureType) {}
}
