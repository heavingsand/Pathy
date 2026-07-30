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
  /// 街道级缩放（以用户位置为中心的加载期视野）
  static let streetZoom: CGFloat = 15
  /// 默认中心（洛杉矶）：设备地区地理编码失败时的最终兜底
  static let defaultCenter = CLLocationCoordinate2D(latitude: 34.0522, longitude: -118.2437)

  /// 取景全部轨迹时的水平边距（两侧各 30 → 轨迹最大水平跨度 = 屏宽 - 60）
  private static let fitHorizontalPadding: CGFloat = 30
  /// 取景全部轨迹时的竖直边距（上下各 50 → 轨迹最大竖直跨度 = 屏高 - 100）
  private static let fitVerticalPadding: CGFloat = 50

  /// 初始色：走过 1 次即为一条清晰完整的浅色线（不透明）
  private static let baseColor = UIColor(red: 0.4, green: 0.4, blue: 0.95, alpha: 1)
  /// 重复路段的加深蒙层色：每多一条 trip 走过按 30% 混入一层，越常走越深
  private static let overlayColor = UIColor(red: 0.14, green: 0.14, blue: 0.29, alpha: 1)
  /// 单层蒙层的混合比例
  private static let overlayOpacity: Double = 0.3
  private static let lineWidth: Double = 4
  /// 重叠计数网格边长（米）：吸收不同 trip 间的 GPS 抖动，判定「同一路段」
  private static let cellSizeMeters: Double = 20
  /// 每度纬度对应米数（等距圆柱近似，经度配合纬度余弦修正）
  private static let metersPerDegree: Double = 111_320
  /// 加深层级上限：0.7^5 后基色只剩 ~17%，颜色已视觉饱和，不再加层
  private static let maxOverlayLevel = 6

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
  /// 已添加的加深图层数量（重建时用于清理旧图层/源）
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

    // 加深层：几何重叠计数，被 count 条 trip 走过的路段进入第 2...count 层；
    // 第 1 次经过不加深（纯 baseColor）。每层用预合成的不透明色，
    // 避免半透明层在同层/跨 trip 几何重叠处产生计划外的额外加深
    let counts = Self.pairTripCounts(for: drawableTrips)
    let maxLevel = min(counts.flatMap { $0 }.flatMap { $0 }.max() ?? 1, Self.maxOverlayLevel)
    var levelLayerCount = 0
    if maxLevel >= 2 {
      for level in 2...maxLevel {
        let features = Self.runFeatures(in: drawableTrips, counts: counts, atLeast: level)
        guard !features.isEmpty else { continue }

        let index = levelLayerCount
        var source = GeoJSONSource(id: SourceID.overlay(index))
        source.data = .featureCollection(FeatureCollection(features: features))
        try? mapView.mapboxMap.addSource(source)

        var layer = LineLayer(id: LayerID.overlay(index), source: SourceID.overlay(index))
        layer.lineColor = .constant(StyleColor(Self.rampColor(for: level)))
        layer.lineOpacity = .constant(animate ? 0 : 1)
        layer.lineWidth = .constant(Self.lineWidth)
        layer.lineCap = .constant(.round)
        layer.lineJoin = .constant(.round)
        if animate { layer.lineOpacityTransition = transition }
        try? mapView.mapboxMap.addLayer(layer)
        levelLayerCount += 1
      }
    }
    overlayLayerCount = levelLayerCount

    guard animate else { return }
    hasRenderedOnce = true
    // 下一拍把不透明度置到目标值，触发 Mapbox 过渡完成淡入
    let overlayCount = levelLayerCount
    Task { @MainActor [weak self] in
      guard let self else { return }
      try? mapView.mapboxMap.setLayerProperty(
        for: LayerID.base, property: "line-opacity", value: 1
      )
      for index in 0..<overlayCount {
        try? mapView.mapboxMap.setLayerProperty(
          for: LayerID.overlay(index), property: "line-opacity", value: 1
        )
      }
    }
  }

  // MARK: - Overlap Counting

  /// 网格无向边：跨 trip 识别「同一路段」的键。a/b 为排序后的格键（方向无关），a == b 表示格内自环
  private struct GridEdge: Hashable {
    let a: Int64
    let b: Int64

    init(_ x: Int64, _ y: Int64) {
      a = min(x, y)
      b = max(x, y)
    }
  }

  /// 坐标所在网格键：等距圆柱近似投影到米、按格长取整，x 占高 32 位 / y 占低 32 位
  private static func cellKey(_ coordinate: CLLocationCoordinate2D) -> Int64 {
    let x = Int64(floor(
      coordinate.longitude * metersPerDegree
        * cos(coordinate.latitude * .pi / 180) / cellSizeMeters
    ))
    let y = Int64(floor(coordinate.latitude * metersPerDegree / cellSizeMeters))
    return (x << 32) | (y & 0xFFFF_FFFF)
  }

  /// 相邻两点连线按半格步长插值出的网格键序列（连续去重；点距再近也至少含起点格）
  private static func pathCells(
    from start: CLLocationCoordinate2D,
    to end: CLLocationCoordinate2D
  ) -> [Int64] {
    let midLatRadians = (start.latitude + end.latitude) / 2 * .pi / 180
    let dx = (end.longitude - start.longitude) * metersPerDegree * cos(midLatRadians)
    let dy = (end.latitude - start.latitude) * metersPerDegree
    let distance = (dx * dx + dy * dy).squareRoot()
    let steps = max(1, Int(ceil(distance / (cellSizeMeters / 2))))
    var cells: [Int64] = []
    cells.reserveCapacity(steps + 1)
    for step in 0...steps {
      let t = Double(step) / Double(steps)
      let key = cellKey(CLLocationCoordinate2D(
        latitude: start.latitude + (end.latitude - start.latitude) * t,
        longitude: start.longitude + (end.longitude - start.longitude) * t
      ))
      if cells.last != key { cells.append(key) }
    }
    return cells
  }

  /// 计算每条 trip 各分段中，每对相邻点被多少条 trip 走过（含自身，最小 1）。
  /// 轨迹先栅格化成网格边并在 trip 内去重（同一 trip 往返不重复计数），
  /// 再跨 trip 对相同网格边计数；未跨格的点对退化为格自环参与匹配
  private static func pairTripCounts(
    for trips: [[[CLLocationCoordinate2D]]]
  ) -> [[[Int]]] {
    // 每对相邻点的网格键序列（栅格化结果，建集与查数两阶段共用）
    let pairCells: [[[[Int64]]]] = trips.map { trip in
      trip.map { segment in
        zip(segment, segment.dropFirst()).map { pathCells(from: $0, to: $1) }
      }
    }

    // 每条 trip 的网格边集合：真实边 + 所有途经格的自环（供其他 trip 的格内点对匹配）
    var edgeTripCount: [GridEdge: Int] = [:]
    for trip in pairCells {
      var edges = Set<GridEdge>()
      for segment in trip {
        for cells in segment {
          for cell in cells { edges.insert(GridEdge(cell, cell)) }
          for (c1, c2) in zip(cells, cells.dropFirst()) { edges.insert(GridEdge(c1, c2)) }
        }
      }
      for edge in edges { edgeTripCount[edge, default: 0] += 1 }
    }

    // 点对计数：取其真实边中最大的 trip 数；未跨格时退化为格自环
    // （自环即「格内有点」，十字路口垂直交叉只在格内点对上有轻微误判，可接受）
    return pairCells.map { trip in
      trip.map { segment in
        segment.map { cells in
          let keys: [GridEdge] = cells.count >= 2
            ? zip(cells, cells.dropFirst()).map { GridEdge($0, $1) }
            : cells.map { GridEdge($0, $0) }
          return keys.compactMap { edgeTripCount[$0] }.max() ?? 1
        }
      }
    }
  }

  /// 把各 trip 中计数 >= level 的连续点对串成折线要素（一层的全部几何）
  private static func runFeatures(
    in trips: [[[CLLocationCoordinate2D]]],
    counts: [[[Int]]],
    atLeast level: Int
  ) -> [Feature] {
    var features: [Feature] = []
    for (tripIndex, trip) in trips.enumerated() {
      for (segmentIndex, coordinates) in trip.enumerated() {
        let pairCounts = counts[tripIndex][segmentIndex]
        var runStart: Int?
        // 多走一格便于在末尾收口
        for pairIndex in 0...pairCounts.count {
          if pairIndex < pairCounts.count, pairCounts[pairIndex] >= level {
            if runStart == nil { runStart = pairIndex }
          } else if let start = runStart {
            features.append(Feature(geometry: .lineString(
              LineString(Array(coordinates[start...pairIndex]))
            )))
            runStart = nil
          }
        }
      }
    }
    return features
  }

  /// 被 count 条 trip 走过的最终显示色：baseColor 上按混合比例预合成 (count-1) 层蒙层
  private static func rampColor(for count: Int) -> UIColor {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
    baseColor.getRed(&red, green: &green, blue: &blue, alpha: nil)
    var overlayRed: CGFloat = 0, overlayGreen: CGFloat = 0, overlayBlue: CGFloat = 0
    overlayColor.getRed(&overlayRed, green: &overlayGreen, blue: &overlayBlue, alpha: nil)
    let alpha = CGFloat(overlayOpacity)
    for _ in 1..<max(count, 1) {
      red = red * (1 - alpha) + overlayRed * alpha
      green = green * (1 - alpha) + overlayGreen * alpha
      blue = blue * (1 - alpha) + overlayBlue * alpha
    }
    return UIColor(red: red, green: green, blue: blue, alpha: 1)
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

  /// 居中到指定坐标（默认城市级 zoom），同时回正俯仰角。
  /// `completion` 在镜头动画结束后回调；地图未加载而未执行时不回调。
  func center(
    on coordinate: CLLocationCoordinate2D,
    zoom: CGFloat = HeatmapMapView.cityZoom,
    animated: Bool = true,
    duration: TimeInterval = 0.5,
    completion: (() -> Void)? = nil
  ) {
    guard isMapLoaded else { return }
    let camera = CameraOptions(center: coordinate, zoom: zoom, bearing: 0, pitch: 0)
    apply(camera: camera, animated: animated, duration: duration, completion: completion)
  }

  /// 相机取景最新一次轨迹，保证轨迹落在水平 30、竖直 50 的可视边距内；
  /// bearing/pitch 回正，zoom 由 SDK 根据两轴跨度计算。
  /// 热力图仍渲染全部 trip，这里只收窄镜头。
  /// `completion` 在镜头动画结束后回调；无可取景轨迹而未执行时不回调。
  func fitLatestTrip(
    animated: Bool = true,
    duration: TimeInterval = 0.5,
    completion: (() -> Void)? = nil
  ) {
    guard isMapLoaded else { return }
    // trips 按创建倒序（[0] 最近）；最新一条可能解码失败/点数不足，顺延到下一条可绘制的
    let coordinates = trips
      .first { trip in trip.contains { $0.count >= 2 } }?
      .filter { $0.count >= 2 }
      .flatMap { $0 }
      .map(\.coordinate) ?? []
    guard !coordinates.isEmpty else { return }

    guard coordinates.count > 1 else {
      let camera = CameraOptions(center: coordinates[0], zoom: 17, bearing: 0, pitch: 0)
      apply(camera: camera, animated: animated, duration: duration, completion: completion)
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
      apply(camera: camera, animated: animated, duration: duration, completion: completion)
    } catch {
      BUDLog("Heatmap fitLatestTrip fail: \(error)")
    }
  }

  private func apply(
    camera: CameraOptions,
    animated: Bool,
    duration: TimeInterval,
    completion: (() -> Void)? = nil
  ) {
    guard animated else {
      mapView.mapboxMap.setCamera(to: camera)
      completion?()
      return
    }
    // 被新动画打断时 position 为 .current，此时同样视为镜头已就位
    mapView.camera.ease(to: camera, duration: duration) { _ in completion?() }
  }
}
