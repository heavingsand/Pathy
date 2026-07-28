//
//  TerrainElevationProvider.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import UIKit
import CoreLocation
import MapboxMaps

/// 地形海拔查询：持一个隐藏 MapView 挂 Terrain-DEM，
/// 相机 fit 到目标区域、等高程瓦片就绪后逐点取 `elevation(at:)`
@MainActor
final class TerrainElevationProvider {

	private let mapView: MapView
	private var cancelables = Set<AnyCancelable>()

	/// 高程瓦片加载的最长等待，超时后有啥用啥（取不到的点填 0）
	private static let tileTimeout: TimeInterval = 8
	private static let probeInterval: TimeInterval = 0.2

	// MARK: - Initialization

	/// - Parameter hostView: 宿主视图。MapView 需在视图层级内才会渲染/加载瓦片，
	///   以近乎全透明垫底（alpha 0 可能被渲染跳过）
	init(hostView: UIView) {
		mapView = MapView(
			frame: CGRect(x: 0, y: 0, width: 320, height: 320),
			mapInitOptions: MapInitOptions(styleURI: .streets)
		)
		mapView.alpha = 0.02
		mapView.isUserInteractionEnabled = false
		hostView.insertSubview(mapView, at: 0)

		mapView.mapboxMap.onStyleLoaded.observeNext { [weak self] _ in
			self?.setupTerrain()
		}
		.store(in: &cancelables)
	}

	deinit {
		Task { @MainActor [mapView] in mapView.removeFromSuperview() }
	}

	// MARK: - Public

	/// 按输入顺序返回各坐标的地面海拔（米）；瓦片超时未就绪的点填 0
	func elevations(for coordinates: [CLLocationCoordinate2D]) async -> [Double] {
		guard !coordinates.isEmpty else { return [] }

		// 相机 fit 全部坐标，触发对应区域高程瓦片加载
		if let camera = try? mapView.mapboxMap.camera(
			for: coordinates,
			camera: CameraOptions(),
			coordinatesPadding: UIEdgeInsets(top: 20, left: 20, bottom: 20, right: 20),
			maxZoom: 14,
			offset: nil
		) {
			mapView.mapboxMap.setCamera(to: camera)
		}

		// 以中点为探针轮询，等 terrain 挂载 + 瓦片就绪（elevation 返回非 nil）
		let probe = coordinates[coordinates.count / 2]
		let deadline = Date().addingTimeInterval(Self.tileTimeout)
		while Date() < deadline, mapView.mapboxMap.elevation(at: probe) == nil {
			try? await Task.sleep(nanoseconds: UInt64(Self.probeInterval * 1_000_000_000))
		}

		return coordinates.map { mapView.mapboxMap.elevation(at: $0) ?? 0 }
	}

	// MARK: - Private

	private func setupTerrain() {
		do {
			var demSource = RasterDemSource(id: "mapbox-dem")
			demSource.url = "mapbox://mapbox.mapbox-terrain-dem-v1"
			demSource.tileSize = 514
			demSource.maxzoom = 14
			try mapView.mapboxMap.addSource(demSource)

			var terrain = Terrain(sourceId: demSource.id)
			terrain.exaggeration = .constant(1.0)
			try mapView.mapboxMap.setTerrain(terrain)
		} catch {
			// 挂载失败不阻断生成流程，海拔将全部为 0
			BUDLog("TerrainElevationProvider setTerrain failed: \(error)")
		}
	}
}
