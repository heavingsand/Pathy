//
//  TrackingMapView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import MapKit
import CoreLocation
import Combine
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
    routeStartColor: UIColor(hexString: "#FF680A"),
    routeEndColor: UIColor(hexString: "#FE9E19"),
    routeWidth: 3.0,
    shadowColor: UIColor(hexString: "#FF680A", alpha: 0.3),
    shadowOffset: 1.0,
    mapPadding: UIEdgeInsets(top: 80, left: 40, bottom: 300, right: 40)
  )
}

// MARK: - 轨迹点模型

/// 地图轨迹点
struct TrackPoint {
  let coordinate: CLLocationCoordinate2D
  let timestamp: Date
  let speed: Double
}

// MARK: - 轨迹覆盖层

private final class TrackPolyline: MKPolyline {
  enum Kind {
    case shadow
    case main
  }

  private(set) var kind: Kind = .main

  static func make(points: [CLLocationCoordinate2D], kind: Kind) -> TrackPolyline {
    var coordinates = points
    let polyline = TrackPolyline(coordinates: &coordinates, count: coordinates.count)
    polyline.kind = kind
    return polyline
  }
}

// MARK: - 地图标注

private final class TrackMarkerAnnotation: MKPointAnnotation {
  enum Kind: Hashable {
    case start
    case end
    case pause
  }

  let kind: Kind

  init(kind: Kind, coordinate: CLLocationCoordinate2D) {
    self.kind = kind
    super.init()
    self.coordinate = coordinate
  }
}

private final class UserLocationAnnotation: MKPointAnnotation { }

private final class UserLocationMarkerAnnotationView: MKAnnotationView {
  private let markerView = UserLocationAnnotationView()

  override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
    super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
    commonInit()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    commonInit()
  }

  private func commonInit() {
    bounds = CGRect(x: 0, y: 0, width: 24, height: 24)
    isEnabled = false
    addSubview(markerView)
    markerView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }
  }
}

// MARK: - 地图视图

/// 追踪地图视图 - 封装MapKit，提供轨迹显示、渐变路线、起止点标记等功能
final class TrackingMapView: UIView {
  // MARK: - Properties

  /// 地图视图
  private let mapView = MKMapView()

  /// 地图配置
  private let config: TrackingMapConfig

  /// 当前轨迹段
  private var trackSegments: [[CLLocationCoordinate2D]] = []

  /// 暂停点
  private var pausePoints: [CLLocationCoordinate2D] = []

  /// 地图是否已加载完成
  private(set) var isMapLoaded: Bool = false

  /// 地图加载完成回调
  var onMapLoaded: (() -> Void)?

  /// 待执行的居中操作（地图未加载完成或视图尺寸为空时缓存）
  private var pendingCenterOperation: (() -> Void)?

  /// 是否显示用户位置
  var showsUserLocation: Bool = true {
    didSet {
      updateUserLocationVisibility()
    }
  }

  /// 用户定位标注（手动管理，随 currentLocation 更新）
  private var locationAnnotation: UserLocationAnnotation?

  /// 轨迹最大跨度（最边缘两点连线）占导出图边长的比例（0.1~1.0）
  var exportTrackFraction: CGFloat = 0.6

  /// 相机居中时的视口内边距（底部被遮挡时由外部设置，使目标点位于可视区域中心）
  var cameraPadding: UIEdgeInsets = .zero

  private var shadowOverlay: TrackPolyline?
  private var routeOverlay: TrackPolyline?
  private var startAnnotation: TrackMarkerAnnotation?
  private var endAnnotation: TrackMarkerAnnotation?
  private var pauseAnnotations: [TrackMarkerAnnotation] = []
  private var currentSnapshotter: MKMapSnapshotter?
  private var cancellables = Set<AnyCancellable>()

  private lazy var markerImages: [TrackMarkerAnnotation.Kind: UIImage] = {
    var images: [TrackMarkerAnnotation.Kind: UIImage] = [:]
    images[.start] = createMarkerImage(color: UIColor(hexString: "#22C55E"), size: 24)
    images[.end] = createMarkerImage(color: UIColor(hexString: "#EF4444"), size: 24)
    images[.pause] = createMarkerImage(color: UIColor(hexString: "#F97316"), size: 16)
    return images
  }()

  // MARK: - Initialization

  init(frame: CGRect = .zero, config: TrackingMapConfig = .default) {
    self.config = config
    super.init(frame: frame)
    setupMapView()
  }

  required init?(coder: NSCoder) {
    config = .default
    super.init(coder: coder)
    setupMapView()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard isMapLoaded, !bounds.isEmpty, let pendingCenterOperation else { return }
    self.pendingCenterOperation = nil
    pendingCenterOperation()
  }

  // MARK: - Setup

  private func setupMapView() {
    mapView.preferredConfiguration = makeMapConfiguration()
    mapView.showsUserLocation = false
    mapView.showsCompass = false
    mapView.showsScale = false
    mapView.isRotateEnabled = false
    mapView.isPitchEnabled = false
    mapView.delegate = self
    mapView.register(MKAnnotationView.self, forAnnotationViewWithReuseIdentifier: "track-marker")
    mapView.register(
      UserLocationMarkerAnnotationView.self,
      forAnnotationViewWithReuseIdentifier: "user-location"
    )

    addSubview(mapView)
    mapView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }

    let center = CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839)
    mapView.setRegion(
      MKCoordinateRegion(center: center, latitudinalMeters: 3000, longitudinalMeters: 3000),
      animated: false
    )
  }

  private func makeMapConfiguration() -> MKStandardMapConfiguration {
    MKStandardMapConfiguration(emphasisStyle: .muted)
  }

  private func markMapLoadedIfNeeded() {
    guard !isMapLoaded else { return }
    isMapLoaded = true

    if !bounds.isEmpty, let pendingCenterOperation {
      self.pendingCenterOperation = nil
      pendingCenterOperation()
    }

    onMapLoaded?()
  }

  /// 创建圆形标记图片
  private func createMarkerImage(color: UIColor, size: CGFloat) -> UIImage {
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
    return renderer.image { context in
      let borderWidth: CGFloat = 3
      UIColor.white.setFill()
      context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: size, height: size))

      color.setFill()
      context.cgContext.fillEllipse(
        in: CGRect(
          x: borderWidth,
          y: borderWidth,
          width: size - borderWidth * 2,
          height: size - borderWidth * 2
        )
      )
    }
  }

  // MARK: - Public Methods - 轨迹操作

  /// 更新轨迹
  /// - Parameters:
  ///   - segments: 轨迹段数组（每段是连续的点，段与段之间是暂停断点）
  ///   - animated: 是否动画
  func updateTrack(segments: [[CLLocationCoordinate2D]], animated: Bool = true) {
    trackSegments = segments

    pausePoints = []
    for (index, segment) in segments.enumerated() {
      if index < segments.count - 1, let lastPoint = segment.last {
        pausePoints.append(lastPoint)
      }
    }

    updateRouteLayers()
    updateMarkerLayers()
  }

  /// 添加单个点到当前轨迹段
  /// - Parameter coordinate: 坐标点
  func appendPoint(_ coordinate: CLLocationCoordinate2D) {
    if trackSegments.isEmpty {
      trackSegments = [[]]
    }

    let lastIndex = trackSegments.count - 1

    if let lastPoint = trackSegments[lastIndex].last {
      if isCoordinateEqual(coordinate, lastPoint) {
        return
      }
    }

    if trackSegments[lastIndex].isEmpty, lastIndex > 0 {
      if let previousLastPoint = trackSegments[lastIndex - 1].last {
        if isCoordinateEqual(coordinate, previousLastPoint) {
          return
        }
      }
    }

    trackSegments[lastIndex].append(coordinate)
    updateRouteLayers()
    updateEndPointLayer()
  }

  /// 开始新的轨迹段（暂停恢复后）
  func startNewSegment() {
    if let lastSegment = trackSegments.last, lastSegment.isEmpty {
      return
    }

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
  /// - Parameter animated: 是否动画
  func zoomToFitTrack(animated: Bool = true) {
    let allPoints = trackSegments.flatMap { $0 }
    guard let firstPoint = allPoints.first else { return }

    let mapRect = mapRect(for: allPoints)
    guard !mapRect.isNull, !mapRect.isEmpty else {
      centerTo(firstPoint, zoom: 15, animated: animated)
      return
    }

    mapView.setVisibleMapRect(mapRect, edgePadding: config.mapPadding, animated: animated)
  }

  /// 居中到指定位置
  /// - Parameters:
  ///   - coordinate: 坐标
  ///   - zoom: 缩放级别
  ///   - animated: 是否动画
  func centerTo(_ coordinate: CLLocationCoordinate2D, zoom: CGFloat? = nil, animated: Bool = true) {
    guard isMapLoaded, !bounds.isEmpty else {
      pendingCenterOperation = { [weak self] in
        self?.centerTo(coordinate, zoom: zoom, animated: animated)
      }
      return
    }

    let span = zoom.map {
      coordinateSpan(forZoom: $0, latitude: coordinate.latitude, size: bounds.size)
    } ?? mapView.region.span
    let center = paddedCenter(for: coordinate, span: span)
    mapView.setRegion(MKCoordinateRegion(center: center, span: span), animated: animated)
  }

  /// 居中到用户位置
  func centerToUserLocation(animated: Bool = true) {
    guard let location = LocationManager.shared.currentLocation else { return }
    centerTo(location.coordinate, animated: animated)
  }

  /// 更新用户位置标注（首次调用创建，之后移动）
  func updateUserLocation(_ coordinate: CLLocationCoordinate2D) {
    if let locationAnnotation {
      locationAnnotation.coordinate = coordinate
    } else {
      BUDLog("Adding user location annotation at \(coordinate)")
      let annotation = UserLocationAnnotation()
      annotation.coordinate = coordinate
      mapView.addAnnotation(annotation)
      locationAnnotation = annotation
      updateUserLocationVisibility()
    }
  }

  // MARK: - Public Methods - 测试

  /// 生成测试路线（基于指定位置生成一条模拟路线）
  /// - Parameters:
  ///   - center: 中心位置，默认使用当前用户位置
  ///   - pointCount: 路线点数量，默认50个点
  ///   - radius: 螺旋半径（度），默认 0.003（约300米）；传小值可生成短轨迹（如 0.0002 ≈ 40米跨度）
  /// - Returns: 生成的测试路线坐标数组
  func generateTestTrack(
    center: CLLocationCoordinate2D? = nil,
    pointCount: Int = 50,
    radius: Double = 0.003
  ) -> [[CLLocationCoordinate2D]] {
    let centerCoord: CLLocationCoordinate2D
    if let center {
      centerCoord = center
    } else if let location = LocationManager.shared.currentLocation {
      centerCoord = location.coordinate
    } else {
      centerCoord = CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839)
    }

    var points: [CLLocationCoordinate2D] = []
    let baseRadius = radius
    let startAngle: Double = 0

    for index in 0..<pointCount {
      let progress = Double(index) / Double(pointCount - 1)
      let angle = startAngle + progress * 3 * .pi
      let radius = baseRadius * (0.3 + progress * 0.7)
      let randomOffset = Double.random(in: (-baseRadius / 15)...(baseRadius / 15))
      let latitude = centerCoord.latitude + radius * sin(angle) + randomOffset
      let longitude = centerCoord.longitude + radius * cos(angle) + randomOffset
      points.append(CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
    }

    return [points]
  }

  /// 显示测试路线并自动缩放
  /// - Parameter center: 中心位置，默认使用当前用户位置
  func showTestTrack(center: CLLocationCoordinate2D? = nil) {
    let testSegments = generateTestTrack(center: center)
    updateTrack(segments: testSegments, animated: true)
    zoomToFitTrack(animated: true)
  }

  // MARK: - Public Methods - 截图

  /// 导出地图为图片
  /// - Parameter completion: 完成回调，返回UIImage
  func exportAsImage(completion: @escaping (UIImage?) -> Void) {
    zoomToFitTrack(animated: false)

    Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(500))
      guard let self else {
        completion(nil)
        return
      }

      let renderer = UIGraphicsImageRenderer(bounds: mapView.bounds)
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
      guard let image else {
        completion(nil)
        return
      }

      let renderer = UIGraphicsImageRenderer(size: size)
      let scaledImage = renderer.image { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
      }
      completion(scaledImage)
    }
  }

  /// 导出正方形地图图片，轨迹按 exportTrackFraction 占比适配画面
  /// - Parameters:
  ///   - sideLength: 正方形边长（点，输出像素 = 边长 × 屏幕 scale），默认1080
  ///   - completion: 完成回调，返回UIImage
  func exportSquareImage(sideLength: CGFloat = 1080, completion: @escaping (UIImage?) -> Void) {
    var allPoints = trackSegments.flatMap { $0 }

    let useDefaultLocation = allPoints.count < 2
    if useDefaultLocation {
      if let currentLocation = LocationManager.shared.currentLocation {
        let center = currentLocation.coordinate
        allPoints = [
          center,
          CLLocationCoordinate2D(
            latitude: center.latitude + 0.0001,
            longitude: center.longitude + 0.0001
          )
        ]
      } else {
        completion(nil)
        return
      }
    }

    let size = CGSize(width: sideLength, height: sideLength)
    let options = MKMapSnapshotter.Options()
    options.size = size
    if #available(iOS 17.0, *) {
      options.preferredConfiguration = makeMapConfiguration()
    } else {
      options.mapType = .standard
    }
    options.traitCollection = UITraitCollection(
      traitsFrom: [
        UITraitCollection(userInterfaceStyle: .light),
        UITraitCollection(displayScale: UIScreen.main.scale)
      ]
    )

    if useDefaultLocation {
      let span = coordinateSpan(forZoom: 15, latitude: allPoints[0].latitude, size: size)
      options.region = MKCoordinateRegion(center: allPoints[0], span: span)
    } else {
      options.mapRect = snapshotMapRect(for: allPoints)
    }

    currentSnapshotter?.cancel()
    let snapshotter = MKMapSnapshotter(options: options)
    currentSnapshotter = snapshotter
    snapshotter.start(with: .main) { [weak self] snapshot, error in
      guard let self else {
        completion(nil)
        return
      }

      if currentSnapshotter === snapshotter {
        currentSnapshotter = nil
      }

      guard error == nil, let snapshot else {
        if let error {
          BUDLog("Snapshot failed: \(error)")
        }
        completion(nil)
        return
      }

      let renderer = UIGraphicsImageRenderer(size: size)
      let image = renderer.image { context in
        snapshot.image.draw(at: .zero)
        if useDefaultLocation {
          self.drawLocationMarker(at: allPoints[0], snapshot: snapshot)
        } else {
          self.drawTrack(allPoints, snapshot: snapshot, context: context.cgContext)
        }
      }
      completion(image)
    }
  }

  // MARK: - Private Methods - 轨迹更新

  private func isCoordinateEqual(
    _ firstCoordinate: CLLocationCoordinate2D,
    _ secondCoordinate: CLLocationCoordinate2D
  ) -> Bool {
    let latitudeDifference = abs(firstCoordinate.latitude - secondCoordinate.latitude)
    let longitudeDifference = abs(firstCoordinate.longitude - secondCoordinate.longitude)
    let threshold: Double = 0.00001
    return latitudeDifference < threshold && longitudeDifference < threshold
  }

  private func updateRouteLayers() {
    let allPoints = trackSegments.flatMap { $0 }
    guard allPoints.count >= 2 else {
      removeRouteLayers()
      return
    }

    let newShadowOverlay = TrackPolyline.make(points: allPoints, kind: .shadow)
    let newRouteOverlay = TrackPolyline.make(points: allPoints, kind: .main)
    mapView.addOverlay(newShadowOverlay, level: .aboveRoads)
    mapView.addOverlay(newRouteOverlay, level: .aboveRoads)

    if let shadowOverlay {
      mapView.removeOverlay(shadowOverlay)
    }
    if let routeOverlay {
      mapView.removeOverlay(routeOverlay)
    }

    shadowOverlay = newShadowOverlay
    routeOverlay = newRouteOverlay
  }

  private func removeRouteLayers() {
    if let routeOverlay {
      mapView.removeOverlay(routeOverlay)
    }
    if let shadowOverlay {
      mapView.removeOverlay(shadowOverlay)
    }
    routeOverlay = nil
    shadowOverlay = nil
  }

  private func updateMarkerLayers() {
    updateStartPointLayer()
    updateEndPointLayer()
    updatePausePointsLayer()
  }

  private func updateStartPointLayer() {
    guard let startPoint = trackSegments.first?.first else {
      removeStartPointLayer()
      return
    }

    if let startAnnotation {
      startAnnotation.coordinate = startPoint
    } else {
      let annotation = TrackMarkerAnnotation(kind: .start, coordinate: startPoint)
      mapView.addAnnotation(annotation)
      startAnnotation = annotation
    }
  }

  private func removeStartPointLayer() {
    guard let startAnnotation else { return }
    mapView.removeAnnotation(startAnnotation)
    self.startAnnotation = nil
  }

  private func updateEndPointLayer() {
    let allPoints = trackSegments.flatMap { $0 }
    guard allPoints.count > 1, let endPoint = allPoints.last else {
      removeEndPointLayer()
      return
    }

    if let endAnnotation {
      endAnnotation.coordinate = endPoint
    } else {
      let annotation = TrackMarkerAnnotation(kind: .end, coordinate: endPoint)
      mapView.addAnnotation(annotation)
      endAnnotation = annotation
    }
  }

  private func removeEndPointLayer() {
    guard let endAnnotation else { return }
    mapView.removeAnnotation(endAnnotation)
    self.endAnnotation = nil
  }

  private func updatePausePointsLayer() {
    if !pauseAnnotations.isEmpty {
      mapView.removeAnnotations(pauseAnnotations)
    }
    pauseAnnotations = pausePoints.map {
      TrackMarkerAnnotation(kind: .pause, coordinate: $0)
    }
    mapView.addAnnotations(pauseAnnotations)
  }

  private func removePausePointsLayer() {
    mapView.removeAnnotations(pauseAnnotations)
    pauseAnnotations = []
  }

  private func removeAllLayers() {
    removeRouteLayers()
    removeStartPointLayer()
    removeEndPointLayer()
    removePausePointsLayer()
  }

  // MARK: - Private Methods - 相机

  private func coordinateSpan(
    forZoom zoom: CGFloat,
    latitude: CLLocationDegrees,
    size: CGSize
  ) -> MKCoordinateSpan {
    let safeWidth = max(size.width, 1)
    let safeHeight = max(size.height, 1)
    let longitudeDelta = safeWidth * 360 / (512 * pow(2, zoom))
    let latitudeDelta = longitudeDelta
      * cos(latitude * .pi / 180)
      * (safeHeight / safeWidth)
    return MKCoordinateSpan(latitudeDelta: latitudeDelta, longitudeDelta: longitudeDelta)
  }

  private func paddedCenter(
    for coordinate: CLLocationCoordinate2D,
    span: MKCoordinateSpan
  ) -> CLLocationCoordinate2D {
    let horizontalOffset = (cameraPadding.left - cameraPadding.right) / 2
    let verticalOffset = (cameraPadding.top - cameraPadding.bottom) / 2
    return CLLocationCoordinate2D(
      latitude: coordinate.latitude + verticalOffset * span.latitudeDelta / max(bounds.height, 1),
      longitude: coordinate.longitude - horizontalOffset * span.longitudeDelta / max(bounds.width, 1)
    )
  }

  private func mapRect(for points: [CLLocationCoordinate2D]) -> MKMapRect {
    points.reduce(MKMapRect.null) { partialResult, coordinate in
      let point = MKMapPoint(coordinate)
      let pointRect = MKMapRect(x: point.x, y: point.y, width: 0, height: 0)
      return partialResult.union(pointRect)
    }
  }

  private func snapshotMapRect(for points: [CLLocationCoordinate2D]) -> MKMapRect {
    let boundingRect = mapRect(for: points)
    let centerPoint = MKMapPoint(x: boundingRect.midX, y: boundingRect.midY)
    let centerCoordinate = centerPoint.coordinate
    let minimumSide = 10 * MKMapPointsPerMeterAtLatitude(centerCoordinate.latitude)
    let contentSide = max(max(boundingRect.width, boundingRect.height), minimumSide)
    let fraction = min(max(exportTrackFraction, 0.1), 1.0)
    let visibleSide = contentSide / fraction
    return MKMapRect(
      x: centerPoint.x - visibleSide / 2,
      y: centerPoint.y - visibleSide / 2,
      width: visibleSide,
      height: visibleSide
    )
  }

  // MARK: - Private Methods - 快照绘制

  private func drawLocationMarker(
    at coordinate: CLLocationCoordinate2D,
    snapshot: MKMapSnapshotter.Snapshot
  ) {
    let markerImage = createMarkerImage(color: config.routeEndColor, size: 28)
    let point = snapshot.point(for: coordinate)
    markerImage.draw(
      at: CGPoint(
        x: point.x - markerImage.size.width / 2,
        y: point.y - markerImage.size.height / 2
      )
    )
  }

  private func drawTrack(
    _ points: [CLLocationCoordinate2D],
    snapshot: MKMapSnapshotter.Snapshot,
    context: CGContext
  ) {
    guard points.count >= 2 else { return }
    let snapshotPoints = points.map { snapshot.point(for: $0) }
    let path = UIBezierPath()
    path.move(to: snapshotPoints[0])
    for point in snapshotPoints.dropFirst() {
      path.addLine(to: point)
    }

    context.saveGState()
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setLineWidth(config.routeWidth + config.shadowOffset)
    context.setStrokeColor(config.shadowColor.cgColor)
    context.setShadow(
      offset: CGSize(width: 0, height: config.shadowOffset),
      blur: 4,
      color: config.shadowColor.cgColor
    )
    context.addPath(path.cgPath)
    context.strokePath()
    context.setShadow(offset: .zero, blur: 0, color: nil)
    context.restoreGState()

    let distances = segmentDistances(for: points)
    let totalDistance = max(distances.reduce(0, +), .leastNonzeroMagnitude)
    var traversedDistance: CLLocationDistance = 0

    context.saveGState()
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setLineWidth(config.routeWidth)
    for index in 0..<snapshotPoints.count - 1 {
      let progress = CGFloat(traversedDistance / totalDistance)
      context.setStrokeColor(interpolatedRouteColor(at: progress).cgColor)
      context.move(to: snapshotPoints[index])
      context.addLine(to: snapshotPoints[index + 1])
      context.strokePath()
      traversedDistance += distances[index]
    }
    context.restoreGState()
  }

  private func segmentDistances(for points: [CLLocationCoordinate2D]) -> [CLLocationDistance] {
    zip(points, points.dropFirst()).map { firstPoint, secondPoint in
      CLLocation(latitude: firstPoint.latitude, longitude: firstPoint.longitude)
        .distance(from: CLLocation(latitude: secondPoint.latitude, longitude: secondPoint.longitude))
    }
  }

  private func interpolatedRouteColor(at progress: CGFloat) -> UIColor {
    var startRed: CGFloat = 0
    var startGreen: CGFloat = 0
    var startBlue: CGFloat = 0
    var startAlpha: CGFloat = 0
    var endRed: CGFloat = 0
    var endGreen: CGFloat = 0
    var endBlue: CGFloat = 0
    var endAlpha: CGFloat = 0
    config.routeStartColor.getRed(
      &startRed,
      green: &startGreen,
      blue: &startBlue,
      alpha: &startAlpha
    )
    config.routeEndColor.getRed(
      &endRed,
      green: &endGreen,
      blue: &endBlue,
      alpha: &endAlpha
    )
    return UIColor(
      red: startRed + (endRed - startRed) * progress,
      green: startGreen + (endGreen - startGreen) * progress,
      blue: startBlue + (endBlue - startBlue) * progress,
      alpha: startAlpha + (endAlpha - startAlpha) * progress
    )
  }

  // MARK: - Private Methods - 用户位置

  private func updateUserLocationVisibility() {
    guard let locationAnnotation,
          let annotationView = mapView.view(for: locationAnnotation) else { return }
    annotationView.isHidden = !showsUserLocation
  }

  // MARK: - Public Methods - 位置刷新

  /// 强制刷新用户位置显示（权限变化后调用）
  func refreshUserLocation() {
    guard isMapLoaded else { return }
    BUDLog("Refreshing user location display")

    if let location = LocationManager.shared.currentLocation {
      updateUserLocation(location.coordinate)
      centerTo(location.coordinate, zoom: 15, animated: true)
    }
  }

  /// 添加位置变化监听（当位置更新时自动居中，仅首次）
  func setupLocationObserver() {
    LocationManager.shared.$currentLocation
      .compactMap { $0 }
      .first()
      .receive(on: DispatchQueue.main)
      .sink { [weak self] location in
        guard let self, isMapLoaded else { return }
        BUDLog("First location received, centering map")
        centerTo(location.coordinate, zoom: 15, animated: true)
      }
      .store(in: &cancellables)
  }
}

// MARK: - MKMapViewDelegate

extension TrackingMapView: MKMapViewDelegate {
  func mapViewDidFinishLoadingMap(_ mapView: MKMapView) {
    markMapLoadedIfNeeded()
  }

  func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {
    markMapLoadedIfNeeded()
  }

  func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
    guard let trackPolyline = overlay as? TrackPolyline else {
      return MKOverlayRenderer(overlay: overlay)
    }

    switch trackPolyline.kind {
    case .main:
      let renderer = MKGradientPolylineRenderer(polyline: trackPolyline)
      renderer.setColors(
        [config.routeStartColor, config.routeEndColor],
        locations: [0.0, 1.0]
      )
      renderer.lineWidth = config.routeWidth
      renderer.lineCap = .round
      renderer.lineJoin = .round
      return renderer
    case .shadow:
      let renderer = MKPolylineRenderer(polyline: trackPolyline)
      renderer.strokeColor = config.shadowColor
      renderer.lineWidth = 8
      renderer.lineCap = .round
      renderer.lineJoin = .round
      return renderer
    }
  }

  func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
    if let markerAnnotation = annotation as? TrackMarkerAnnotation {
      let annotationView = mapView.dequeueReusableAnnotationView(
        withIdentifier: "track-marker",
        for: markerAnnotation
      )
      annotationView.image = markerImages[markerAnnotation.kind]
      annotationView.displayPriority = .required
      return annotationView
    }

    if annotation is UserLocationAnnotation {
      let annotationView = mapView.dequeueReusableAnnotationView(
        withIdentifier: "user-location",
        for: annotation
      )
      annotationView.zPriority = .max
      annotationView.isHidden = !showsUserLocation
      return annotationView
    }

    return nil
  }
}

// MARK: - UserLocationAnnotationView

/// 用户定位标注：实心橙核 + 浅橙光晕 + 光晕脉冲呼吸动画（设计稿 1506-3941）
final class UserLocationAnnotationView: UIView {
  private enum Metrics {
    static let size: CGFloat = 24
    static let coreSize: CGFloat = 12
    static let pulseScale: CGFloat = 2.0
    static let pulseDuration: TimeInterval = 1.6
  }

  private static let pulseAnimationKey = "user-location-pulse"

  /// 呼吸脉冲（向外扩散渐隐）
  private let pulseLayer = CALayer()
  /// 静态光晕
  private let haloLayer = CALayer()
  /// 实心核
  private let coreLayer = CALayer()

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
    CGSize(width: Metrics.size, height: Metrics.size)
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil {
      startPulsing()
    }
  }

  // MARK: - Private

  private func commonInit() {
    isUserInteractionEnabled = false
    layer.masksToBounds = false

    snp.makeConstraints { make in
      make.width.height.equalTo(Metrics.size)
    }

    let haloColor = UIColor(hexString: "#FF680A", alpha: 0.3).cgColor
    let fullFrame = CGRect(x: 0, y: 0, width: Metrics.size, height: Metrics.size)

    pulseLayer.frame = fullFrame
    pulseLayer.backgroundColor = haloColor
    pulseLayer.cornerRadius = Metrics.size / 2
    layer.addSublayer(pulseLayer)

    haloLayer.frame = fullFrame
    haloLayer.backgroundColor = haloColor
    haloLayer.cornerRadius = Metrics.size / 2
    layer.addSublayer(haloLayer)

    let coreInset = (Metrics.size - Metrics.coreSize) / 2
    coreLayer.frame = CGRect(
      x: coreInset,
      y: coreInset,
      width: Metrics.coreSize,
      height: Metrics.coreSize
    )
    coreLayer.backgroundColor = UIColor(hexString: "#FF680A").cgColor
    coreLayer.cornerRadius = Metrics.coreSize / 2
    layer.addSublayer(coreLayer)

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(startPulsing),
      name: UIApplication.willEnterForegroundNotification,
      object: nil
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
