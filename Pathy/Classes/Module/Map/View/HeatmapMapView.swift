//
//  HeatmapMapView.swift
//  Pathy
//
//  Created by liujie on 2026/7/23.
//

import Combine
import CoreLocation
import MapboxMaps
import SnapKit
import UIKit

/// Map 一级 Tab 专用地图：自配置的 Mapbox `MapView`（浅色底图），全屏浏览，
/// 叠加渲染用户全部已完成 trip 的「个人热力」轨迹。
/// 不复用录制用的 `TrackingMapView`（需求要求）。
final class HeatmapMapView: UIView {

  // MARK: - Callbacks

  /// 地图样式加载完成
  var onMapLoaded: (() -> Void)?

  // MARK: - Properties

  private(set) var isMapLoaded = false

  /// 城市级默认缩放
  static let cityZoom: CGFloat = 11
  /// 默认中心（洛杉矶）：设备地区地理编码失败时的最终兜底
  static let defaultCenter = CLLocationCoordinate2D(latitude: 34.0522, longitude: -118.2437)

  /// 取景全部轨迹时的水平边距（两侧各 30 → 轨迹最大水平跨度 = 屏宽 - 60）
  private static let fitHorizontalPadding: CGFloat = 30
  /// 取景全部轨迹时的竖直边距（上下各 50 → 轨迹最大竖直跨度 = 屏高 - 100）
  private static let fitVerticalPadding: CGFloat = 50

  /// 初始色：走过 1 次即为一条清晰完整的浅色线（不透明）
  private static let baseColor = UIColor(red: 0.81, green: 0.81, blue: 1, alpha: 1)
  /// 重复路段叠加的半透明深色蒙层（20% 透明度），越常走越深
  private static let overlayColor = UIColor(red: 0.4, green: 0.4, blue: 0.95, alpha: 1)
  private static let overlayOpacity: Double = 0.3
  private static let lineWidth: Double = 4

  private enum SourceID {
    static let base = "heatmap-base-source"
    static func overlay(_ index: Int) -> String { "heatmap-overlay-source-\(index)" }
  }
  private enum LayerID {
    static let base = "heatmap-base-line"
    static func overlay(_ index: Int) -> String { "heatmap-overlay-line-\(index)" }
  }

  /// trip → 分段 → 点；地图加载完成前缓存，加载后自动绘制
  private var trips: [[[CLLocation]]] = []
  /// 已添加的叠加图层数量（重建时用于清理旧图层/源）
  private var overlayLayerCount = 0
  /// 是否已完成过一次非空渲染（仅首次渲染做淡入，之后增量重绘瞬时刷新）
  private var hasRenderedOnce = false

  private var cancellables = Set<AnyCancellable>()

  private lazy var mapView: MapView = {
    // 初始帧即落在设备地区对应国家（离线目录同步可查），避免闪现洛杉矶兜底
    let regionCenter = Locale.current.region
      .flatMap { CountryRegionCatalog.circularRegion(for: $0.identifier)?.center }
    let options = MapInitOptions(
      cameraOptions: CameraOptions(
        center: regionCenter ?? Self.defaultCenter,
        zoom: Self.cityZoom
      ),
      // 与录制页 TrackingMapView 保持一致的地图样式
      styleURI: .streets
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
    // Map 页不展示用户位置。
    mapView.location.options = LocationOptions(puckType: nil)

    addSubview(mapView)
    mapView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }

    mapView.mapboxMap.onMapLoaded.observeNext { [weak self] _ in
      guard let self else { return }
      isMapLoaded = true
      applyHeatmapLayers()
      onMapLoaded?()
    }.store(in: &cancellables)
  }

  // MARK: - Heatmap

  /// 灌入全部 trip 轨迹（地图加载完成前缓存，加载后自动重绘）
  func setTrips(_ trips: [[[CLLocation]]]) {
    self.trips = trips
    guard isMapLoaded else { return }
    applyHeatmapLayers()
  }

  private func applyHeatmapLayers() {
    removeHeatmapLayers()

    // 每个 trip 的可绘制分段（至少 2 点才能连线）
    let drawableTrips: [[[CLLocationCoordinate2D]]] = trips.map { trip in
      trip.filter { $0.count >= 2 }.map { $0.map(\.coordinate) }
    }.filter { !$0.isEmpty }

    guard !drawableTrips.isEmpty else { return }

    // 仅首次非空渲染做淡入：先以 0 不透明度添加 + 设置过渡，随后置到目标值触发 fade-in
    let animate = !hasRenderedOnce
    let transition = StyleTransition(duration: 0.3, delay: 0)

    // 基础层：全部分段合并为一个源 + 一个图层，不透明初始色
    let baseFeatures = drawableTrips.flatMap { $0 }.map { coordinates in
      Feature(geometry: .lineString(LineString(coordinates)))
    }
    var baseSource = GeoJSONSource(id: SourceID.base)
    baseSource.data = .featureCollection(FeatureCollection(features: baseFeatures))
    try? mapView.mapboxMap.addSource(baseSource)

    var baseLayer = LineLayer(id: LayerID.base, source: SourceID.base)
    baseLayer.lineColor = .constant(StyleColor(Self.baseColor))
    baseLayer.lineWidth = .constant(Self.lineWidth)
    baseLayer.lineCap = .constant(.round)
    baseLayer.lineJoin = .constant(.round)
    baseLayer.lineOpacity = .constant(animate ? 0 : 1)
    if animate { baseLayer.lineOpacityTransition = transition }
    try? mapView.mapboxMap.addLayer(baseLayer)

    // 叠加层：每条 trip 各一个半透明深色图层，重叠路段经 alpha 合成逐级加深
    for (index, trip) in drawableTrips.enumerated() {
      let features = trip.map { Feature(geometry: .lineString(LineString($0))) }
      var source = GeoJSONSource(id: SourceID.overlay(index))
      source.data = .featureCollection(FeatureCollection(features: features))
      try? mapView.mapboxMap.addSource(source)

      var layer = LineLayer(id: LayerID.overlay(index), source: SourceID.overlay(index))
      layer.lineColor = .constant(StyleColor(Self.overlayColor))
      layer.lineOpacity = .constant(animate ? 0 : Self.overlayOpacity)
      layer.lineWidth = .constant(Self.lineWidth)
      layer.lineCap = .constant(.round)
      layer.lineJoin = .constant(.round)
      if animate { layer.lineOpacityTransition = transition }
      try? mapView.mapboxMap.addLayer(layer)
    }
    overlayLayerCount = drawableTrips.count

    guard animate else { return }
    hasRenderedOnce = true
    // 下一拍把不透明度置到目标值，触发 Mapbox 过渡完成淡入
    let overlayCount = drawableTrips.count
    Task { @MainActor [weak self] in
      guard let self else { return }
      try? mapView.mapboxMap.setLayerProperty(
        for: LayerID.base, property: "line-opacity", value: 1
      )
      for index in 0..<overlayCount {
        try? mapView.mapboxMap.setLayerProperty(
          for: LayerID.overlay(index), property: "line-opacity", value: Self.overlayOpacity
        )
      }
    }
  }

  private func removeHeatmapLayers() {
    for index in 0..<overlayLayerCount {
      try? mapView.mapboxMap.removeLayer(withId: LayerID.overlay(index))
      try? mapView.mapboxMap.removeSource(withId: SourceID.overlay(index))
    }
    overlayLayerCount = 0
    if mapView.mapboxMap.layerExists(withId: LayerID.base) {
      try? mapView.mapboxMap.removeLayer(withId: LayerID.base)
    }
    if mapView.mapboxMap.sourceExists(withId: SourceID.base) {
      try? mapView.mapboxMap.removeSource(withId: SourceID.base)
    }
  }

  // MARK: - Camera

  /// 相机取景全部可绘制轨迹，保证轨迹落在水平 30、竖直 50 的可视边距内；
  /// bearing/pitch 回正，zoom 由 SDK 根据两轴跨度计算。
  func fitAllTrips(
    animated: Bool = true,
    duration: TimeInterval = 0.5
  ) {
    guard isMapLoaded else { return }
    let coordinates = trips
      .flatMap { $0.filter { $0.count >= 2 } }
      .flatMap { $0 }
      .map(\.coordinate)
    guard !coordinates.isEmpty else { return }

    guard coordinates.count > 1 else {
      let camera = CameraOptions(center: coordinates[0], zoom: 17, bearing: 0, pitch: 0)
      apply(camera: camera, animated: animated, duration: duration)
      return
    }

    let padding = UIEdgeInsets(
      top: Self.fitVerticalPadding,
      left: Self.fitHorizontalPadding,
      bottom: Self.fitVerticalPadding,
      right: Self.fitHorizontalPadding
    )
    do {
      let camera = try mapView.mapboxMap.camera(
        for: coordinates,
        camera: CameraOptions(bearing: 0, pitch: 0),
        coordinatesPadding: padding,
        maxZoom: 17,
        offset: nil
      )
      apply(camera: camera, animated: animated, duration: duration)
    } catch {
      BUDLog("Heatmap fitAllTrips fail: \(error)")
    }
  }

  private func apply(camera: CameraOptions, animated: Bool, duration: TimeInterval) {
    if animated {
      mapView.camera.ease(to: camera, duration: duration)
    } else {
      mapView.mapboxMap.setCamera(to: camera)
    }
  }
}
