//
//  TrackPlaybackMapView.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import Combine
import CoreLocation
import MapboxMaps
import SnapKit
import UIKit

/// 轨迹回放专用地图：自配置的 Mapbox `MapView`（卫星样式），静态展示整条轨迹，
/// 支持手势解除跟随回调与分享出图。不复用录制用的 `TrackingMapView`。
final class TrackPlaybackMapView: UIView {

	// MARK: - Callbacks

	/// 地图样式加载完成
	var onMapLoaded: (() -> Void)?
	/// 用户手动操作地图（拖拽/缩放/旋转/俯仰）导致脱离自动跟随
	var onFollowingInterrupted: (() -> Void)?

	// MARK: - Properties

	private(set) var isMapLoaded = false

	/// 轨迹专用色（与 `TrackingMapConfig.default.routeColor` 一致）
	private static let routeColor = UIColor(red: 0.45, green: 0.51, blue: 0.98, alpha: 1)
	private static let routeWidth: CGFloat = 5
	/// 取景边距：顶部让出 App 名 + HUD，底部让出进度条
	private static let fitPadding = UIEdgeInsets(top: 160, left: 40, bottom: 160, right: 40)

	private enum SourceID { static let route = "playback-route-source" }
	private enum LayerID { static let route = "playback-route-line" }

	private var trackSegments: [[CLLocation]] = []
	private var cancellables = Set<AnyCancellable>()
	/// 进行中的 Snapshotter（保引用防提前释放，支持并发出图）
	private var activeSnapshotters: [ObjectIdentifier: Snapshotter] = [:]

	private lazy var mapView: MapView = {
		let options = MapInitOptions(
			cameraOptions: CameraOptions(
				center: CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839),
				zoom: 14
			),
			styleURI: .satelliteStreets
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
		mapView.ornaments.options.logo.margins = CGPoint(x: 8, y: 8)
		mapView.ornaments.options.attributionButton.margins = CGPoint(x: 8, y: 8)
		mapView.location.options = LocationOptions(
			puckType: nil,
			puckBearing: .heading,
			puckBearingEnabled: false
		)

		addSubview(mapView)
		mapView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}

		// 用户手势脱离跟随
		mapView.gestures.delegate = self

		mapView.mapboxMap.onMapLoaded.observeNext { [weak self] _ in
			guard let self else { return }
			isMapLoaded = true
			applyRouteLayer()
			onMapLoaded?()
		}.store(in: &cancellables)
	}

	// MARK: - Track

	/// 灌入轨迹分段（地图加载完成前缓存，加载后自动绘制）
	func updateTrack(_ segments: [[CLLocation]]) {
		trackSegments = segments
		guard isMapLoaded else { return }
		applyRouteLayer()
	}

	private func applyRouteLayer() {
		let coordinates = trackSegments.flatMap { $0 }.map(\.coordinate)
		guard coordinates.count >= 2 else { return }

		let feature = Feature(geometry: .lineString(LineString(coordinates)))
		if mapView.mapboxMap.sourceExists(withId: SourceID.route) {
			mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.route, geoJSON: .feature(feature))
		} else {
			var source = GeoJSONSource(id: SourceID.route)
			source.data = .feature(feature)
			try? mapView.mapboxMap.addSource(source)

			var layer = LineLayer(id: LayerID.route, source: SourceID.route)
			layer.lineColor = .constant(StyleColor(Self.routeColor))
			layer.lineWidth = .constant(Self.routeWidth)
			layer.lineCap = .constant(.round)
			layer.lineJoin = .constant(.round)
			try? mapView.mapboxMap.addLayer(layer)
		}
	}

	// MARK: - Camera

	/// 相机取景整条轨迹（允许 3D 前先回正）
	func fitTrack(animated: Bool = true) {
		let coordinates = trackSegments.flatMap { $0 }.map(\.coordinate)
		guard !coordinates.isEmpty else { return }
		do {
			let camera = try mapView.mapboxMap.camera(
				for: coordinates,
				camera: CameraOptions(bearing: 0, pitch: 0),
				coordinatesPadding: Self.fitPadding,
				maxZoom: 17,
				offset: nil
			)
			mapView.camera.ease(to: camera, duration: animated ? 0.5 : 0)
		} catch {
			BUDLog("TrackPlayback fitTrack fail: \(error)")
		}
	}

	/// 重新居中（占位：真正的「跟随游标」随播放实现，暂等价于重新取景）
	func recenter() {
		fitTrack(animated: true)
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
		snapshotter.styleURI = .streets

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
		// 任意改变相机的手势脱离跟随；单击不改变相机不算
		guard gestureType != .singleTap else { return }
		onFollowingInterrupted?()
	}

	func gestureManager(_ gestureManager: GestureManager, didEnd gestureType: GestureType, willAnimate: Bool) {}

	func gestureManager(_ gestureManager: GestureManager, didEndAnimatingFor gestureType: GestureType) {}
}
