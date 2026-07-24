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
/// 叠加渲染用户全部已完成 trip 的「个人热力」轨迹，常驻用户位置点（含 heading）。
/// 不复用录制用的 `TrackingMapView`（需求要求）。
final class HeatmapMapView: UIView {

  // MARK: - Callbacks

  /// 地图样式加载完成
  var onMapLoaded: (() -> Void)?

  // MARK: - Properties

  private(set) var isMapLoaded = false

  /// 城市级默认缩放
  static let cityZoom: CGFloat = 11
  /// 街道级缩放（轨迹数据未就绪时的初始视野）
  static let streetZoom: CGFloat = 15
  /// 默认中心（洛杉矶）：设备地区地理编码失败时的最终兜底
  static let defaultCenter = CLLocationCoordinate2D(latitude: 34.0522, longitude: -118.2437)

  /// 国家级兜底视野的地理编码器（保引用防提前释放）
  private let geocoder = CLGeocoder()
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

  // MARK: - User Location

  /// 是否展示用户位置点（无权限时隐藏）
  private var showsUserLocation = false
  private var userLocationCoordinate: CLLocationCoordinate2D?
  private var userHeading: CLLocationDirection = 0
  private var locationAnnotation: ViewAnnotation?
  private lazy var userLocationView = UserLocationAnnotationView()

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
    // 关闭默认 puck，用自绘 UserLocationAnnotationView
    mapView.location.options = LocationOptions(
      puckType: nil,
      puckBearing: .heading,
      puckBearingEnabled: false
    )

    addSubview(mapView)
    mapView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }

    mapView.mapboxMap.onMapLoaded.observeNext { [weak self] _ in
      guard let self else { return }
      isMapLoaded = true
      applyHeatmapLayers()
      restoreUserLocationAnnotationIfNeeded()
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

  // MARK: - User Location

  /// 显示/隐藏用户位置点（无权限时隐藏）
  func setUserLocationVisible(_ visible: Bool) {
    showsUserLocation = visible
    if visible {
      restoreUserLocationAnnotationIfNeeded()
    }
    locationAnnotation?.visible = visible
  }

  /// 更新用户位置标注（首次创建，之后移动）
  func updateUserLocation(_ coordinate: CLLocationCoordinate2D) {
    userLocationCoordinate = coordinate
    guard isMapLoaded else { return }
    if let locationAnnotation {
      locationAnnotation.annotatedFeature = .geometry(Point(coordinate))
    } else {
      restoreUserLocationAnnotationIfNeeded()
    }
  }

  /// 更新用户朝向（浏览态：箭头本身旋转，相机不跟随）
  func updateUserHeading(_ heading: CLLocationDirection, animated: Bool = true) {
    guard heading.isFinite, heading >= 0 else { return }
    userHeading = heading.truncatingRemainder(dividingBy: 360)
    userLocationView.updateHeading(userHeading, animated: animated)
  }

  private func restoreUserLocationAnnotationIfNeeded() {
    guard isMapLoaded,
      showsUserLocation,
      locationAnnotation == nil,
      let userLocationCoordinate
    else { return }

    userLocationView.updateHeading(userHeading, animated: false)
    let annotation = ViewAnnotation(
      coordinate: userLocationCoordinate,
      view: userLocationView
    )
    annotation.allowOverlap = true
    annotation.allowOverlapWithPuck = true
    annotation.priority = Int.max
    annotation.variableAnchors = [
      ViewAnnotationAnchorConfig(anchor: .center, offsetY: 18)
    ]
    annotation.visible = showsUserLocation
    mapView.viewAnnotations.add(annotation)
    locationAnnotation = annotation
  }

  // MARK: - Camera

  /// 居中到指定坐标（默认城市级 zoom），同时回正俯仰角
  func center(
    on coordinate: CLLocationCoordinate2D,
    zoom: CGFloat = HeatmapMapView.cityZoom,
    animated: Bool = true,
    duration: TimeInterval = 0.5
  ) {
    let options = CameraOptions(center: coordinate, zoom: zoom, pitch: 0)
    if animated {
      mapView.camera.ease(to: options, duration: duration)
    } else {
      mapView.mapboxMap.setCamera(to: options)
    }
  }

  /// 以设备地区设置（设置>通用>语言与地区>地区，Locale.current.region）对应的国家为兜底视野：
  /// 无定位权限时唯一无需额外授权的"用户大概率所在国家"信号（非 GPS / 非 IP）。
  /// 首选内置离线目录（即时、无网络依赖）；未收录的地区降级 CLGeocoder 在线解析；
  /// 都拿不到退回洛杉矶城市级
  func centerOnDeviceRegion(animated: Bool = true, duration: TimeInterval = 0.5) {
    guard let regionCode = Locale.current.region?.identifier else {
      center(on: Self.defaultCenter, animated: animated, duration: duration)
      return
    }

    // 离线目录命中：直接取景，无需网络
    if let region = CountryRegionCatalog.circularRegion(for: regionCode) {
      fit(circularRegion: region, animated: animated, duration: duration)
      return
    }

    // 未收录：在线地理编码（Apple 服务）
    let query = Locale.current.localizedString(forRegionCode: regionCode) ?? regionCode
    geocoder.cancelGeocode()
    geocoder.geocodeAddressString(query) { [weak self] placemarks, _ in
      // CLGeocoder 回调在主线程
      Task { @MainActor [weak self] in
        guard let self else { return }
        guard let region = placemarks?.first?.region as? CLCircularRegion else {
          center(on: Self.defaultCenter, animated: animated, duration: duration)
          return
        }
        fit(circularRegion: region, animated: animated, duration: duration)
      }
    }
  }

  /// 取景一个圆形地理区域（国家范围），bearing/pitch 回正
  private func fit(
    circularRegion region: CLCircularRegion,
    animated: Bool,
    duration: TimeInterval = 0.5
  ) {
    let regionCenter = region.center
    let latitudeCosine = cos(regionCenter.latitude * .pi / 180)
    let deltaLatitude = region.radius / 111_320
    let deltaLongitude = latitudeCosine > 0.01
      ? region.radius / (111_320 * latitudeCosine)
      : 0
    let coordinates = [
      CLLocationCoordinate2D(
        latitude: regionCenter.latitude + deltaLatitude, longitude: regionCenter.longitude),
      CLLocationCoordinate2D(
        latitude: regionCenter.latitude - deltaLatitude, longitude: regionCenter.longitude),
      CLLocationCoordinate2D(
        latitude: regionCenter.latitude, longitude: regionCenter.longitude + deltaLongitude),
      CLLocationCoordinate2D(
        latitude: regionCenter.latitude, longitude: regionCenter.longitude - deltaLongitude),
    ]
    do {
      let camera = try mapView.mapboxMap.camera(
        for: coordinates,
        camera: CameraOptions(bearing: 0, pitch: 0),
        coordinatesPadding: .zero,
        maxZoom: Self.cityZoom,
        offset: nil
      )
      if animated {
        mapView.camera.ease(to: camera, duration: duration)
      } else {
        mapView.mapboxMap.setCamera(to: camera)
      }
    } catch {
      BUDLog("Heatmap fit region fail: \(error)")
      center(on: regionCenter, animated: animated, duration: duration)
    }
  }

  /// 相机取景全部轨迹：以用户位置为中心（无定位权限时以 fallbackCenter，如最近 trip 终点），
  /// 轨迹最大水平跨度 ≤ 屏宽 - 60、最大竖直跨度 ≤ 屏高 - 100；bearing/pitch 回正。
  /// 实现：把全部轨迹点关于中心点做镜像后一起取景，包围盒中心即为该点，
  /// zoom 由 SDK 算出同时满足两轴跨度约束（两者都没有时退化为包围盒居中）
  func fitAllTrips(
    fallbackCenter: CLLocationCoordinate2D? = nil,
    animated: Bool = true,
    duration: TimeInterval = 0.5
  ) {
    guard isMapLoaded else { return }
    let coordinates = trips.flatMap { $0 }.flatMap { $0 }.map(\.coordinate)
    guard !coordinates.isEmpty else { return }

    var fitCoordinates = coordinates
    if let anchor = userLocationCoordinate ?? fallbackCenter {
      fitCoordinates += coordinates.map { coordinate in
        CLLocationCoordinate2D(
          latitude: 2 * anchor.latitude - coordinate.latitude,
          longitude: 2 * anchor.longitude - coordinate.longitude
        )
      }
    }
    guard fitCoordinates.count > 1 else {
      center(on: fitCoordinates[0], zoom: Self.streetZoom, animated: animated, duration: duration)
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
        for: fitCoordinates,
        camera: CameraOptions(bearing: 0, pitch: 0),
        coordinatesPadding: padding,
        maxZoom: 17,
        offset: nil
      )
      if animated {
        mapView.camera.ease(to: camera, duration: duration)
      } else {
        mapView.mapboxMap.setCamera(to: camera)
      }
    } catch {
      BUDLog("Heatmap fitAllTrips fail: \(error)")
    }
  }
}
