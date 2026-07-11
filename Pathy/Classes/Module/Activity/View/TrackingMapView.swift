//
//  TrackingMapView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import Combine
import CoreLocation
import MapboxMaps
import SnapKit

// MARK: - 地图配置

/// 地图样式配置
struct TrackingMapConfig {
  /// 路线渐变起始颜色
  let routeStartColor: UIColor
  /// 路线渐变结束颜色
  let routeEndColor: UIColor
  /// 路线宽度
  let routeWidth: CGFloat
  /// 阴影颜色
  let shadowColor: UIColor
  /// 阴影偏移
  let shadowOffset: CGFloat
  /// 地图内边距（用于缩放到轨迹时的边距）
  let mapPadding: UIEdgeInsets

  /// 默认配置
  static let `default` = TrackingMapConfig(
    routeStartColor: UIColor(hexString: "#FF680A"),  // 橙色
    routeEndColor: UIColor(hexString: "#FE9E19"),  // 金黄色
    routeWidth: 3.0,
    shadowColor: UIColor(hexString: "#FF680A", alpha: 0.3),
    shadowOffset: 1.0,
    mapPadding: UIEdgeInsets(top: 80, left: 40, bottom: 300, right: 40)
  )
}

// MARK: - 地图视图

/// 追踪地图视图 - 封装MapboxMaps，提供轨迹显示、渐变路线、起止点标记等功能
final class TrackingMapView: UIView {

  // MARK: - Constants

  private enum LayerID {
    static let routeShadow = "route-shadow-layer"
    static let routeLine = "route-line-layer"
    static let startPoint = "start-point-layer"
    static let endPoint = "end-point-layer"
    static let pausePoints = "pause-points-layer"
  }

  private enum SourceID {
    static let route = "route-source"
    static let startPoint = "start-point-source"
    static let endPoint = "end-point-source"
    static let pausePoints = "pause-points-source"
  }

  private enum ImageID {
    static let startMarker = "start-marker"
    static let endMarker = "end-marker"
    static let pauseMarker = "pause-marker"
  }

  // MARK: - Properties

  /// 地图视图
  private lazy var mapView: MapView = makeMapView()

  /// 地图配置
  private let config: TrackingMapConfig

  /// 当前轨迹段
  private var trackSegments: [[CLLocation]] = []

  /// 暂停点
  private var pausePoints: [CLLocation] = []

  /// 地图是否已加载完成
  private(set) var isMapLoaded: Bool = false

  /// 地图加载完成回调
  var onMapLoaded: (() -> Void)?

  /// 待执行的居中操作（地图未加载完成时缓存）
  private var pendingCenterOperation: (() -> Void)?

  /// 是否显示用户位置
  var showsUserLocation: Bool = true {
    didSet {
      updateUserLocationVisibility()
    }
  }

  /// 用户定位标注
  private var locationAnnotation: ViewAnnotation?

  /// 用户定位标注视图
  private let userLocationView = UserLocationAnnotationView()

  /// 地图加载前缓存的用户坐标
  private var userLocationCoordinate: CLLocationCoordinate2D?

  /// 用户朝向（正北为 0，顺时针增加）
  private var userHeading: CLLocationDirection = 0

  /// 相机居中时的视口内边距
  var cameraPadding: UIEdgeInsets = .zero

  /// 轨迹最大跨度（最边缘两点连线）占导出图边长的比例（0.1~1.0）
  var exportTrackFraction: CGFloat = 0.6

  // MARK: - Initialization

  init(frame: CGRect = .zero, config: TrackingMapConfig = .default) {
    self.config = config
    super.init(frame: frame)
    setupMapView()
  }

  required init?(coder: NSCoder) {
    self.config = .default
    super.init(coder: coder)
    setupMapView()
  }

  // MARK: - Setup

  private func makeMapView() -> MapView {
    let options = MapInitOptions(
      cameraOptions: CameraOptions(
        center: CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839),
        zoom: 14
      ),
      styleURI: .streets
    )
    return MapView(frame: .zero, mapInitOptions: options)
  }

  private func setupMapView() {
    mapView.ornaments.options.scaleBar.visibility = .hidden
    mapView.ornaments.options.compass.visibility = .hidden
    mapView.ornaments.options.logo.margins = CGPoint(x: 8, y: 8)
    mapView.ornaments.options.attributionButton.margins = CGPoint(x: 8, y: 8)
    disableDefaultLocationPuck()

    addSubview(mapView)
    mapView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }

    mapView.mapboxMap.onMapLoaded.observeNext { [weak self] _ in
      guard let self else { return }
      isMapLoaded = true
      disableDefaultLocationPuck()
      setupMapStyle()
      updateRouteLayers()
      updateMarkerLayers()
      restoreUserLocationAnnotationIfNeeded()

      if let pendingCenterOperation {
        self.pendingCenterOperation = nil
        pendingCenterOperation()
      }

      onMapLoaded?()
    }.store(in: &cancellables)
  }

  private func disableDefaultLocationPuck() {
    mapView.location.options = LocationOptions(
      puckType: nil,
      puckBearing: .heading,
      puckBearingEnabled: false
    )
  }

  private var cancellables = Set<AnyCancellable>()

  private func setupMapStyle() {
    // 添加标记图片
    addMarkerImages()
  }

  private func addMarkerImages() {
    // 创建起点标记图片（绿色圆点）
    if let startImage = createMarkerImage(color: UIColor(hexString: "#22C55E"), size: 24) {
      try? mapView.mapboxMap.addImage(startImage, id: ImageID.startMarker)
    }

    // 创建终点标记图片（红色圆点）
    if let endImage = createMarkerImage(color: UIColor(hexString: "#EF4444"), size: 24) {
      try? mapView.mapboxMap.addImage(endImage, id: ImageID.endMarker)
    }

    // 创建暂停点标记图片（橙色圆点）
    if let pauseImage = createMarkerImage(color: UIColor(hexString: "#F97316"), size: 16) {
      try? mapView.mapboxMap.addImage(pauseImage, id: ImageID.pauseMarker)
    }
  }

  /// 创建圆形标记图片
  private func createMarkerImage(color: UIColor, size: CGFloat) -> UIImage? {
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
    return renderer.image { context in
      // 外圈白边
      let borderWidth: CGFloat = 3
      UIColor.white.setFill()
      context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: size, height: size))

      // 内圈填充色
      color.setFill()
      context.cgContext.fillEllipse(
        in: CGRect(
          x: borderWidth,
          y: borderWidth,
          width: size - borderWidth * 2,
          height: size - borderWidth * 2
        ))
    }
  }

  // MARK: - Public Methods - 轨迹操作

  /// 更新轨迹
  /// - Parameters:
  ///   - segments: 轨迹段数组（每段是连续的点，段与段之间是暂停断点）
  ///   - animated: 是否动画
  func updateTrack(segments: [[CLLocation]], animated: Bool = true) {
    self.trackSegments = segments

    // 收集暂停点（每段的结束点，除了最后一段）
    pausePoints = []
    for (index, segment) in segments.enumerated() {
      if index < segments.count - 1, let lastPoint = segment.last {
        pausePoints.append(lastPoint)
      }
    }

    // 更新地图图层
    updateRouteLayers()
    updateMarkerLayers()
  }

  /// 添加单个点到当前轨迹段
  /// - Parameter location: 定位点
  func appendPoint(_ location: CLLocation) {
    if trackSegments.isEmpty {
      trackSegments = [[]]
    }

    let lastIndex = trackSegments.count - 1

    // 检查是否与当前段的最后一个点相同（或非常接近）
    if let lastPoint = trackSegments[lastIndex].last {
      if isCoordinateEqual(location.coordinate, lastPoint.coordinate) {
        return  // 跳过重复点
      }
    }

    // 如果当前段为空，检查是否与上一段的最后一个点相同
    if trackSegments[lastIndex].isEmpty, lastIndex > 0 {
      if let previousLastPoint = trackSegments[lastIndex - 1].last {
        if isCoordinateEqual(location.coordinate, previousLastPoint.coordinate) {
          return  // 跳过重复点
        }
      }
    }

    trackSegments[lastIndex].append(location)

    updateRouteLayers()
    updateEndPointLayer()
  }

  /// 检查两个坐标是否相同（或非常接近，距离小于1米）
  private func isCoordinateEqual(_ coord1: CLLocationCoordinate2D, _ coord2: CLLocationCoordinate2D)
    -> Bool
  {
    // 使用简单的距离阈值判断（约1米）
    let latDiff = abs(coord1.latitude - coord2.latitude)
    let lonDiff = abs(coord1.longitude - coord2.longitude)
    // 1米约等于 0.00001 度（在赤道附近）
    let threshold: Double = 0.00001
    return latDiff < threshold && lonDiff < threshold
  }

  /// 开始新的轨迹段（暂停恢复后）
  func startNewSegment() {
    // 如果最后一段为空，不创建新段
    if let lastSegment = trackSegments.last, lastSegment.isEmpty {
      return
    }

    // 记录暂停点
    if let lastSegment = trackSegments.last, let lastPoint = lastSegment.last {
      pausePoints.append(lastPoint)
    }

    trackSegments.append([])
    updatePausePointsLayer()
  }

  /// 清除轨迹
  func clearTrack() {
    trackSegments = []
    pausePoints = []
    removeAllLayers()
  }

  /// 缩放到轨迹范围
  /// - Parameters:
  ///   - padding: 视口内边距，nil 时使用 config.mapPadding
  ///   - maxZoom: 最大缩放级别，用于钳制单点/极小轨迹的极端缩放
  ///   - animated: 是否动画
  func zoomToFitTrack(
    padding: UIEdgeInsets? = nil,
    maxZoom: Double? = nil,
    animated: Bool = true
  ) {
    let allPoints = trackSegments.flatMap { $0 }.map(\.coordinate)
    guard !allPoints.isEmpty else { return }

    do {
      let camera = try mapView.mapboxMap.camera(
        for: allPoints,
        camera: CameraOptions(),
        coordinatesPadding: padding ?? config.mapPadding,
        maxZoom: maxZoom,
        offset: nil
      )

      mapView.camera.ease(to: camera, duration: animated ? 0.5 : 0)
    } catch {
      BUDLog("zoomToFitTrack fail: \(error)")
    }
  }

  /// 居中到指定位置
  /// - Parameters:
  ///   - coordinate: 坐标
  ///   - zoom: 缩放级别
  ///   - animated: 是否动画
  func centerTo(_ coordinate: CLLocationCoordinate2D, zoom: CGFloat? = nil, animated: Bool = true) {
    // 如果地图还未加载，缓存操作稍后执行
    guard isMapLoaded else {
      pendingCenterOperation = { [weak self] in
        self?.centerTo(coordinate, zoom: zoom, animated: animated)
      }
      return
    }

    var cameraOptions = CameraOptions(center: coordinate, padding: cameraPadding)
    if let zoom = zoom {
      cameraOptions.zoom = zoom
    }

    if animated {
      mapView.camera.ease(to: cameraOptions, duration: 0.3)
    } else {
      mapView.mapboxMap.setCamera(to: cameraOptions)
    }
  }

  /// 居中到用户位置
  func centerToUserLocation(animated: Bool = true) {
    guard let location = LocationManager.shared.currentLocation else { return }
    centerTo(location.coordinate, animated: animated)
  }

  /// 更新用户位置标注（首次调用创建，之后移动）
  func updateUserLocation(_ coordinate: CLLocationCoordinate2D) {
    userLocationCoordinate = coordinate
    guard isMapLoaded else { return }

    if let locationAnnotation {
      locationAnnotation.annotatedFeature = .geometry(Point(coordinate))
    } else {
      restoreUserLocationAnnotationIfNeeded()
    }
  }

  /// 更新用户朝向
  func updateUserHeading(_ heading: CLLocationDirection, animated: Bool = true) {
    guard heading.isFinite, heading >= 0 else { return }
    userHeading = heading.truncatingRemainder(dividingBy: 360)
    userLocationView.updateHeading(userHeading, animated: animated)
  }

  // MARK: - Public Methods - 测试

  /// 生成测试路线（基于指定位置生成一条模拟路线）
  /// - Parameters:
  ///   - center: 中心位置，默认使用当前用户位置
  ///   - pointCount: 路线点数量，默认50个点
  ///   - radius: 螺旋半径（度），默认 0.003（约300米）；传小值可生成短轨迹（如 0.0002 ≈ 40米跨度）
  /// - Returns: 生成的测试路线定位点数组
  func generateTestTrack(
    center: CLLocationCoordinate2D? = nil, pointCount: Int = 50, radius: Double = 0.003
  ) -> [[CLLocation]] {
    // 获取中心点
    let centerCoord: CLLocationCoordinate2D
    if let center = center {
      centerCoord = center
    } else if let location = LocationManager.shared.currentLocation {
      centerCoord = location.coordinate
    } else {
      // 默认位置（旧金山）
      centerCoord = CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839)
    }

    // 生成一条蜿蜒的测试路线
    var points: [CLLocation] = []

    // 基础参数
    let baseRadius: Double = radius
    let startAngle: Double = 0

    for i in 0..<pointCount {
      let progress = Double(i) / Double(pointCount - 1)

      // 螺旋形路线 + 随机扰动
      let angle = startAngle + progress * 3 * .pi  // 1.5圈
      let radius = baseRadius * (0.3 + progress * 0.7)  // 从小到大的螺旋

      // 添加一些随机扰动使路线更自然（幅度随半径缩放，默认半径时与原先 ±0.0002 一致）
      let randomOffset = Double.random(in: (-baseRadius / 15)...(baseRadius / 15))

      let lat = centerCoord.latitude + radius * sin(angle) + randomOffset
      let lon = centerCoord.longitude + radius * cos(angle) + randomOffset

      points.append(CLLocation(latitude: lat, longitude: lon))
    }

    return [points]
  }

  /// 显示测试路线并自动缩放
  /// - Parameter center: 中心位置，默认使用当前用户位置
  func showTestTrack(center: CLLocationCoordinate2D? = nil) {
    let testSegments = generateTestTrack(center: center)
    updateTrack(segments: testSegments, animated: true)

    Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: 300_000_000)
      self?.zoomToFitTrack(animated: true)
    }
  }

  // MARK: - Public Methods - 截图

  /// 导出地图为图片
  /// - Parameter completion: 完成回调，返回UIImage
  func exportAsImage(completion: @escaping (UIImage?) -> Void) {
    // 先缩放到适合的范围
    zoomToFitTrack(animated: false)

    Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: 500_000_000)
      guard let self else {
        completion(nil)
        return
      }

      let renderer = UIGraphicsImageRenderer(bounds: self.mapView.bounds)
      let image = renderer.image { _ in
        self.mapView.drawHierarchy(in: self.mapView.bounds, afterScreenUpdates: true)
      }
      completion(image)
    }
  }

  /// 导出指定尺寸的地图图片
  /// - Parameters:
  ///   - size: 目标尺寸
  ///   - completion: 完成回调
  func exportAsImage(size: CGSize, completion: @escaping (UIImage?) -> Void) {
    exportAsImage { image in
      guard let image = image else {
        completion(nil)
        return
      }

      // 缩放到指定尺寸
      let renderer = UIGraphicsImageRenderer(size: size)
      let scaledImage = renderer.image { context in
        image.draw(in: CGRect(origin: .zero, size: size))
      }

      completion(scaledImage)
    }
  }

  /// 导出正方形地图图片，轨迹按 exportTrackFraction 占比适配画面
  /// - Parameters:
  ///   - sideLength: 正方形边长（像素），默认1080
  ///   - completion: 完成回调，返回UIImage
  func exportSquareImage(sideLength: CGFloat = 1080, completion: @escaping (UIImage?) -> Void) {
    var allPoints = trackSegments.flatMap { $0 }.map(\.coordinate)

    // 如果没有轨迹数据，使用用户当前位置作为默认点
    let useDefaultLocation = allPoints.count < 2
    if useDefaultLocation {
      if let currentLocation = LocationManager.shared.currentLocation {
        // 使用当前位置生成一个小范围的两点（确保可以绘制）
        let center = currentLocation.coordinate
        allPoints = [
          center,
          CLLocationCoordinate2D(
            latitude: center.latitude + 0.0001, longitude: center.longitude + 0.0001),
        ]
      } else {
        // 没有位置数据，无法导出
        completion(nil)
        return
      }
    }

    // 配置Snapshotter
    let size = CGSize(width: sideLength, height: sideLength)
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

    // 相机取景：轨迹按 exportTrackFraction 占比适配画面（占比换算为四周等宽边距）
    let fraction = min(max(exportTrackFraction, 0.1), 1.0)
    let inset = sideLength * (1 - fraction) / 2
    var cameraOptions = snapshotter.camera(
      for: allPoints,
      padding: UIEdgeInsets(top: inset, left: inset, bottom: inset, right: inset),
      bearing: nil,
      pitch: nil
    )
    if useDefaultLocation {
      // 无轨迹数据时使用固定街道级缩放
      cameraOptions.zoom = 15
    } else if let zoom = cameraOptions.zoom {
      // 钳制到 Mapbox 有效范围
      cameraOptions.zoom = max(0, min(zoom, 22))
    }
    BUDLog("Export camera — fraction: \(fraction), zoom: \(cameraOptions.zoom ?? -1)")
    snapshotter.setCamera(to: cameraOptions)

    // 保持对snapshotter的引用，防止被释放
    self.currentSnapshotter = snapshotter

    // 等待样式加载完成
    snapshotter.onStyleLoaded.observeNext { [weak self] _ in
      guard let self = self else {
        completion(nil)
        return
      }

      // 添加轨迹图层到snapshotter
      if useDefaultLocation {
        // 只添加位置标记点
        self.addLocationMarkerToSnapshotter(snapshotter, at: allPoints[0])
      } else {
        self.addTrackLayersToSnapshotter(snapshotter)
      }

      // 生成快照
      snapshotter.start(overlayHandler: nil) { [weak self] result in
        guard let strongSelf = self else { return }

        strongSelf.currentSnapshotter = nil
        switch result {
        case .success(let image):
          completion(image)
        case .failure(let error):
          BUDLog("Snapshot failed: \(error)")
          completion(nil)
        }
      }
    }.store(in: &cancellables)
  }

  /// 当前的Snapshotter实例（保持引用防止被释放）
  private var currentSnapshotter: Snapshotter?

  /// 向Snapshotter添加单个位置标记（无轨迹时使用）
  private func addLocationMarkerToSnapshotter(
    _ snapshotter: Snapshotter, at coordinate: CLLocationCoordinate2D
  ) {
    // 添加位置标记
    var source = GeoJSONSource(id: "snapshot-location-source")
    source.data = .feature(Feature(geometry: .point(Point(coordinate))))
    try? snapshotter.addSource(source)

    // 创建位置标记图片
    if let locationImage = createMarkerImage(color: config.routeEndColor, size: 28) {
      try? snapshotter.addImage(locationImage, id: "snapshot-location-marker")
    }

    var layer = SymbolLayer(id: "snapshot-location-layer", source: "snapshot-location-source")
    layer.iconImage = .constant(.name("snapshot-location-marker"))
    layer.iconAllowOverlap = .constant(true)
    try? snapshotter.addLayer(layer)
  }

  /// 向Snapshotter添加轨迹图层
  private func addTrackLayersToSnapshotter(_ snapshotter: Snapshotter) {
    let allPoints = trackSegments.flatMap { $0 }.map(\.coordinate)
    guard allPoints.count >= 2 else { return }

    // 创建路线
    let combinedLine = LineString(allPoints)
    let geoJSON = Feature(geometry: .lineString(combinedLine))

    // 添加路线源
    var source = GeoJSONSource(id: "snapshot-route-source")
    source.data = .feature(geoJSON)
    source.lineMetrics = true
    try? snapshotter.addSource(source)

    // 添加阴影图层
    var shadowLayer = LineLayer(id: "snapshot-route-shadow", source: "snapshot-route-source")
    shadowLayer.lineColor = .constant(StyleColor(config.shadowColor))
    shadowLayer.lineWidth = .constant(config.routeWidth + config.shadowOffset)
    shadowLayer.lineCap = .constant(.round)
    shadowLayer.lineJoin = .constant(.round)
    shadowLayer.lineBlur = .constant(4.0)
    shadowLayer.lineTranslate = .constant([0, config.shadowOffset])
    try? snapshotter.addLayer(shadowLayer)

    // 添加路线图层
    var routeLayer = LineLayer(id: "snapshot-route-line", source: "snapshot-route-source")
    let routeStartColor = config.routeStartColor
    let routeEndColor = config.routeEndColor
    routeLayer.lineGradient = .expression(
      Exp(.interpolate) {
        Exp(.linear)
        Exp(.lineProgress)
        0.0
        routeStartColor
        1.0
        routeEndColor
      }
    )
    routeLayer.lineWidth = .constant(config.routeWidth)
    routeLayer.lineCap = .constant(.round)
    routeLayer.lineJoin = .constant(.round)
    try? snapshotter.addLayer(routeLayer)

    // 添加起点标记
    //        if let startPoint = allPoints.first {
    //            var startSource = GeoJSONSource(id: "snapshot-start-source")
    //            startSource.data = .feature(Feature(geometry: .point(Point(startPoint))))
    //            try? snapshotter.addSource(startSource)
    //
    //            if let startImage = createMarkerImage(color: UIColor(hexString: "#22C55E"), size: 24) {
    //                try? snapshotter.addImage(startImage, id: "snapshot-start-marker")
    //            }
    //
    //            var startLayer = SymbolLayer(id: "snapshot-start-layer", source: "snapshot-start-source")
    //            startLayer.iconImage = .constant(.name("snapshot-start-marker"))
    //            startLayer.iconAllowOverlap = .constant(true)
    //            try? snapshotter.addLayer(startLayer)
    //        }
    //
    //        // 添加终点标记
    //        if let endPoint = allPoints.last, allPoints.count > 1 {
    //            var endSource = GeoJSONSource(id: "snapshot-end-source")
    //            endSource.data = .feature(Feature(geometry: .point(Point(endPoint))))
    //            try? snapshotter.addSource(endSource)
    //
    //            if let endImage = createMarkerImage(color: UIColor(hexString: "#EF4444"), size: 24) {
    //                try? snapshotter.addImage(endImage, id: "snapshot-end-marker")
    //            }
    //
    //            var endLayer = SymbolLayer(id: "snapshot-end-layer", source: "snapshot-end-source")
    //            endLayer.iconImage = .constant(.name("snapshot-end-marker"))
    //            endLayer.iconAllowOverlap = .constant(true)
    //            try? snapshotter.addLayer(endLayer)
    //        }
  }

  // MARK: - Private Methods - 图层更新

  private func updateRouteLayers() {
    let allPoints = trackSegments.flatMap { $0 }.map(\.coordinate)
    guard allPoints.count >= 2 else {
      removeRouteLayers()
      return
    }

    // 创建多段LineString
    var lineStrings: [LineString] = []
    for segment in trackSegments where segment.count >= 2 {
      lineStrings.append(LineString(segment.map(\.coordinate)))
    }

    guard !lineStrings.isEmpty else {
      removeRouteLayers()
      return
    }

    // 合并为单个LineString（用于整体显示）
    let combinedLine = LineString(allPoints)

    // 更新或添加路线源
    let geoJSON = Feature(geometry: .lineString(combinedLine))

    if mapView.mapboxMap.sourceExists(withId: SourceID.route) {
      // 更新现有源
      mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.route, geoJSON: .feature(geoJSON))
    } else {
      // 创建新源
      var source = GeoJSONSource(id: SourceID.route)
      source.data = .feature(geoJSON)
      source.lineMetrics = true

      try? mapView.mapboxMap.addSource(source)

      // 添加阴影图层
      addShadowLayer()

      // 添加路线图层
      addRouteLayer()
    }
  }

  private func addShadowLayer() {
    var shadowLayer = LineLayer(id: LayerID.routeShadow, source: SourceID.route)
    shadowLayer.lineColor = .constant(StyleColor(config.shadowColor))
    shadowLayer.lineWidth = .constant(config.routeWidth + config.shadowOffset)
    shadowLayer.lineCap = .constant(.round)
    shadowLayer.lineJoin = .constant(.round)
    shadowLayer.lineBlur = .constant(4.0)
    shadowLayer.lineTranslate = .constant([0, config.shadowOffset])

    try? mapView.mapboxMap.addLayer(shadowLayer)
  }

  private func addRouteLayer() {
    var routeLayer = LineLayer(id: LayerID.routeLine, source: SourceID.route)

    // 渐变色 - 橙色到金黄色
    routeLayer.lineGradient = .expression(
      Exp(.interpolate) {
        Exp(.linear)
        Exp(.lineProgress)
        0.0
        UIColor(hexString: "#FF680A")  // 起始颜色 - 橙色
        1.0
        UIColor(hexString: "#FE9E19")  // 结束颜色 - 金黄色
      }
    )

    routeLayer.lineWidth = .constant(config.routeWidth)
    routeLayer.lineCap = .constant(.round)
    routeLayer.lineJoin = .constant(.round)

    try? mapView.mapboxMap.addLayer(routeLayer)
  }

  private func removeRouteLayers() {
    try? mapView.mapboxMap.removeLayer(withId: LayerID.routeLine)
    try? mapView.mapboxMap.removeLayer(withId: LayerID.routeShadow)
    try? mapView.mapboxMap.removeSource(withId: SourceID.route)
  }

  private func updateMarkerLayers() {
    updateStartPointLayer()
    updateEndPointLayer()
    updatePausePointsLayer()
  }

  private func updateStartPointLayer() {
    guard let firstSegment = trackSegments.first, let startPoint = firstSegment.first else {
      removeStartPointLayer()
      return
    }

    let feature = Feature(geometry: .point(Point(startPoint.coordinate)))

    if mapView.mapboxMap.sourceExists(withId: SourceID.startPoint) {
      mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.startPoint, geoJSON: .feature(feature))
    } else {
      var source = GeoJSONSource(id: SourceID.startPoint)
      source.data = .feature(feature)
      try? mapView.mapboxMap.addSource(source)

      var layer = SymbolLayer(id: LayerID.startPoint, source: SourceID.startPoint)
      layer.iconImage = .constant(.name(ImageID.startMarker))
      layer.iconAllowOverlap = .constant(true)
      try? mapView.mapboxMap.addLayer(layer)
    }
  }

  private func removeStartPointLayer() {
    try? mapView.mapboxMap.removeLayer(withId: LayerID.startPoint)
    try? mapView.mapboxMap.removeSource(withId: SourceID.startPoint)
  }

  private func updateEndPointLayer() {
    let allPoints = trackSegments.flatMap { $0 }
    guard let endPoint = allPoints.last, allPoints.count > 1 else {
      removeEndPointLayer()
      return
    }

    let feature = Feature(geometry: .point(Point(endPoint.coordinate)))

    if mapView.mapboxMap.sourceExists(withId: SourceID.endPoint) {
      mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.endPoint, geoJSON: .feature(feature))
    } else {
      var source = GeoJSONSource(id: SourceID.endPoint)
      source.data = .feature(feature)
      try? mapView.mapboxMap.addSource(source)

      var layer = SymbolLayer(id: LayerID.endPoint, source: SourceID.endPoint)
      layer.iconImage = .constant(.name(ImageID.endMarker))
      layer.iconAllowOverlap = .constant(true)
      try? mapView.mapboxMap.addLayer(layer)
    }
  }

  private func removeEndPointLayer() {
    try? mapView.mapboxMap.removeLayer(withId: LayerID.endPoint)
    try? mapView.mapboxMap.removeSource(withId: SourceID.endPoint)
  }

  private func updatePausePointsLayer() {
    guard !pausePoints.isEmpty else {
      removePausePointsLayer()
      return
    }

    let features = pausePoints.map { Feature(geometry: .point(Point($0.coordinate))) }
    let featureCollection = FeatureCollection(features: features)

    if mapView.mapboxMap.sourceExists(withId: SourceID.pausePoints) {
      mapView.mapboxMap.updateGeoJSONSource(
        withId: SourceID.pausePoints, geoJSON: .featureCollection(featureCollection))
    } else {
      var source = GeoJSONSource(id: SourceID.pausePoints)
      source.data = .featureCollection(featureCollection)
      try? mapView.mapboxMap.addSource(source)

      var layer = SymbolLayer(id: LayerID.pausePoints, source: SourceID.pausePoints)
      layer.iconImage = .constant(.name(ImageID.pauseMarker))
      layer.iconAllowOverlap = .constant(true)
      try? mapView.mapboxMap.addLayer(layer)
    }
  }

  private func removePausePointsLayer() {
    try? mapView.mapboxMap.removeLayer(withId: LayerID.pausePoints)
    try? mapView.mapboxMap.removeSource(withId: SourceID.pausePoints)
  }

  private func removeAllLayers() {
    removeRouteLayers()
    removeStartPointLayer()
    removeEndPointLayer()
    removePausePointsLayer()
  }

  // MARK: - Private Methods - 用户位置

  private func restoreUserLocationAnnotationIfNeeded() {
    guard isMapLoaded,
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

  private func updateUserLocationVisibility() {
    if showsUserLocation {
      restoreUserLocationAnnotationIfNeeded()
    }
    locationAnnotation?.visible = showsUserLocation
  }

  // MARK: - Public Methods - 位置刷新

  /// 强制刷新用户位置显示（权限变化后调用）
  func refreshUserLocation() {
    guard isMapLoaded else { return }
    BUDLog("Refreshing user location display")

    guard let location = LocationManager.shared.currentLocation else { return }
    updateUserLocation(location.coordinate)
    centerTo(location.coordinate, zoom: 15, animated: true)
  }

  /// 添加位置变化监听（当位置更新时自动居中，仅首次）
  func setupLocationObserver() {
    LocationManager.shared.$currentLocation
      .compactMap { $0 }
      .first()  // 只取第一次有效位置
      .receive(on: DispatchQueue.main)
      .sink { [weak self] location in
        guard let self = self, self.isMapLoaded else { return }
        BUDLog("First location received, centering map")
        self.centerTo(location.coordinate, zoom: 15, animated: true)
      }
      .store(in: &cancellables)
  }
}

// MARK: - UserLocationAnnotationView

/// 用户定位标注：方向锥 + 蓝紫定位点 + 外层光晕呼吸动画（设计稿 1762-14274）
final class UserLocationAnnotationView: UIView {
  private enum Metrics {
    static let size = CGSize(width: 63, height: 60)
    static let locationCenter = CGPoint(x: 32, y: 48)
    static let haloSize: CGFloat = 24
    static let middleHaloSize: CGFloat = 52 / 3
    static let coreSize: CGFloat = 12
    static let pulseScale: CGFloat = 2.0
    static let pulseDuration: TimeInterval = 1.6
    static let headingAnimationDuration: TimeInterval = 0.2
  }

  private static let pulseAnimationKey = "user-location-pulse"
  private static let headingAnimationKey = "user-location-heading"

  /// 方向锥容器，以定位点中心为旋转锚点
  private let headingLayer = CALayer()
  private let directionGradientLayer = CAGradientLayer()
  private let directionMaskLayer = CAShapeLayer()
  /// 最外层光晕，向外扩散并渐隐
  private let pulseLayer = CALayer()
  /// 中层光晕
  private let middleHaloLayer = CALayer()
  /// 实心核
  private let coreLayer = CALayer()
  private var currentHeadingRadians: CGFloat = 0

  override init(frame: CGRect) {
    super.init(frame: frame)
    commonInit()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    commonInit()
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  override var intrinsicContentSize: CGSize {
    Metrics.size
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil {
      startPulsing()
    } else {
      pulseLayer.removeAnimation(forKey: Self.pulseAnimationKey)
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()

    headingLayer.bounds = bounds
    headingLayer.anchorPoint = CGPoint(
      x: Metrics.locationCenter.x / Metrics.size.width,
      y: Metrics.locationCenter.y / Metrics.size.height
    )
    headingLayer.position = Metrics.locationCenter
    directionGradientLayer.frame = headingLayer.bounds

    let directionPath = UIBezierPath()
    directionPath.move(to: Metrics.locationCenter)
    directionPath.addLine(to: CGPoint(x: 58.7798, y: 12))
    directionPath.addLine(to: CGPoint(x: 4.2202, y: 12))
    directionPath.close()
    directionMaskLayer.path = directionPath.cgPath

    pulseLayer.frame = circleFrame(size: Metrics.haloSize)
    pulseLayer.cornerRadius = Metrics.haloSize / 2
    middleHaloLayer.frame = circleFrame(size: Metrics.middleHaloSize)
    middleHaloLayer.cornerRadius = Metrics.middleHaloSize / 2
    coreLayer.frame = circleFrame(size: Metrics.coreSize)
    coreLayer.cornerRadius = Metrics.coreSize / 2
  }

  func updateHeading(_ heading: CLLocationDirection, animated: Bool) {
    guard heading.isFinite, heading >= 0 else { return }

    let targetRadians = CGFloat(heading.truncatingRemainder(dividingBy: 360)) * .pi / 180
    let presentationValue =
      headingLayer.presentation()?
      .value(forKeyPath: "transform.rotation.z") as? NSNumber
    let displayedRadians =
      presentationValue.map { CGFloat(truncating: $0) }
      ?? currentHeadingRadians
    let difference = targetRadians - displayedRadians
    let resolvedRadians = displayedRadians + atan2(sin(difference), cos(difference))
    currentHeadingRadians = resolvedRadians

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    headingLayer.transform = CATransform3DMakeRotation(resolvedRadians, 0, 0, 1)
    CATransaction.commit()

    headingLayer.removeAnimation(forKey: Self.headingAnimationKey)
    guard animated else { return }

    let animation = CABasicAnimation(keyPath: "transform.rotation.z")
    animation.fromValue = displayedRadians
    animation.toValue = resolvedRadians
    animation.duration = Metrics.headingAnimationDuration
    animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    headingLayer.add(animation, forKey: Self.headingAnimationKey)
  }

  // MARK: - Private

  private func commonInit() {
    isUserInteractionEnabled = false
    layer.masksToBounds = false

    snp.makeConstraints { make in
      make.size.equalTo(Metrics.size)
    }

    directionGradientLayer.colors = [
      UIColor.white.withAlphaComponent(0).cgColor,
      UIColor(hexString: "#B4B8FA", alpha: 0.307692).cgColor,
      UIColor(hexString: "#6D75F6", alpha: 0.6).cgColor,
    ]
    directionGradientLayer.locations = [0.192308, 0.384615, 0.754808]
    directionGradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
    directionGradientLayer.endPoint = CGPoint(x: 0.5, y: 0.8)
    directionGradientLayer.mask = directionMaskLayer
    headingLayer.addSublayer(directionGradientLayer)
    layer.addSublayer(headingLayer)

    let locationColor = UIColor(hexString: "#6D76F6")
    pulseLayer.backgroundColor = locationColor.withAlphaComponent(0.3).cgColor
    layer.addSublayer(pulseLayer)

    middleHaloLayer.backgroundColor = locationColor.withAlphaComponent(0.5).cgColor
    layer.addSublayer(middleHaloLayer)

    coreLayer.backgroundColor = locationColor.cgColor
    layer.addSublayer(coreLayer)

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(startPulsing),
      name: UIApplication.willEnterForegroundNotification,
      object: nil
    )
  }

  private func circleFrame(size: CGFloat) -> CGRect {
    CGRect(
      x: Metrics.locationCenter.x - size / 2,
      y: Metrics.locationCenter.y - size / 2,
      width: size,
      height: size
    )
  }

  /// 启动光晕脉冲（重复调用安全：先移除旧动画）
  @objc private func startPulsing() {
    pulseLayer.removeAnimation(forKey: Self.pulseAnimationKey)

    let scale = CABasicAnimation(keyPath: "transform.scale")
    scale.fromValue = 1.0
    scale.toValue = Metrics.pulseScale

    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 1.0
    fade.toValue = 0.0

    let group = CAAnimationGroup()
    group.animations = [scale, fade]
    group.duration = Metrics.pulseDuration
    group.repeatCount = .infinity
    group.timingFunction = CAMediaTimingFunction(name: .easeOut)
    pulseLayer.add(group, forKey: Self.pulseAnimationKey)
  }
}
