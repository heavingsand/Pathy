//
//  TrackingMapView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import Combine
import CoreLocation
// logo/attribution 的 visibility 选项在 Restricted SPI 内
@_spi(Restricted) import MapboxMaps
import SnapKit

// MARK: - 地图配置

/// 地图样式配置
struct TrackingMapConfig {
  /// 路线颜色
  let routeColor: UIColor
  /// 路线宽度
  let routeWidth: CGFloat
  /// 地图内边距（用于缩放到轨迹时的边距）
  let mapPadding: UIEdgeInsets

  /// 默认配置
  static let `default` = TrackingMapConfig(
    routeColor: UIColor(red: 0.4, green: 0.4, blue: 0.95, alpha: 1),
    routeWidth: 5.0,
    mapPadding: UIEdgeInsets(top: 80, left: 40, bottom: 300, right: 40)
  )
}

// MARK: - 地图视图

/// 追踪地图视图 - 封装MapboxMaps，提供轨迹显示、渐变路线、起止点标记等功能
final class TrackingMapView: UIView {

  // MARK: - Constants

  private enum LayerID {
    static let routeLine = "route-line-layer"
    static let startPoint = "start-point-layer"
    static let endPoint = "end-point-layer"
  }

  private enum SourceID {
    static let route = "route-source"
    static let startPoint = "start-point-source"
    static let endPoint = "end-point-source"
  }

  private enum ImageID {
    static let startMarker = "start-marker"
    static let endMarker = "end-marker"
  }

  /// 起点图标资源名（详情页标注与导出图共用，24×24 渲染）
  private static let startMarkerAssetName = "activity-track-start"

  /// 终点棋盘旗图标资源名
  private static let endMarkerAssetName = "activity-track-end"

  // MARK: - Properties

  /// 地图视图
  private lazy var mapView: MapView = makeMapView()

  /// 地图配置
  private let config: TrackingMapConfig

  /// 当前轨迹段
  private var trackSegments: [[CLLocation]] = []

  /// 地图是否已加载完成
  private(set) var isMapLoaded: Bool = false

  /// 地图加载完成回调
  var onMapLoaded: (() -> Void)?

  /// 用户手势打断跟随（脱离追踪态）时回调，供控制器同步按钮状态
  var onFollowingInterrupted: (() -> Void)?

  /// 地图相机 bearing 变化回调（指南针图标旋转用）
  var onBearingChanged: ((CLLocationDirection) -> Void)?

  /// 待执行的居中操作（地图未加载完成时缓存）
  private var pendingCenterOperation: (() -> Void)?

  /// 是否显示用户位置
  var showsUserLocation: Bool = true {
    didSet {
      updateUserLocationVisibility()
    }
  }

  /// 起点标记用详情页样式（24pt 纯实心圆标注）替代默认的光环+圆核 SymbolLayer
  internal var animatesStartPointMarker: Bool = false {
    didSet {
      guard animatesStartPointMarker != oldValue, isMapLoaded else { return }
      updateStartPointLayer()
    }
  }

  /// 是否显示轨迹终点标记（录制页关闭：终点与用户定位标注重叠，终点只在导出图与详情页显示）
  var showsEndMarker: Bool = true {
    didSet {
      guard showsEndMarker != oldValue, isMapLoaded else { return }
      updateEndPointLayer()
    }
  }

  /// 隐藏 Mapbox logo 与 attribution 角标（小尺寸预览场景）。
  /// 必须走 options 的 visibility：直接改 ornament 视图的 isHidden 会被 updateOrnaments() 重置
  var hidesMapboxOrnaments: Bool = false {
    didSet {
      let visibility: OrnamentVisibility = hidesMapboxOrnaments ? .hidden : .visible
      mapView.ornaments.options.logo.visibility = visibility
      mapView.ornaments.options.attributionButton.visibility = visibility
    }
  }

  /// 是否跟随用户（追踪态：持续居中用户位置，行驶方向朝上）
  var isFollowingUser: Bool = false {
    didSet {
      guard isFollowingUser != oldValue else { return }
      if isFollowingUser {
        // 进入跟随：立即居中并转向最新朝向；箭头固定朝上（地图代替箭头旋转）
        userLocationView.updateHeading(0, animated: true)
        applyFollowCamera()
      } else {
        // 退出跟随：恢复箭头按真实朝向旋转；相机由调用方处理（如 zoomToFitTrack）
        userLocationView.updateHeading(userHeading, animated: true)
      }
    }
  }

  /// 录制中把路线末端延伸到用户当前位置（录点有校验+最小距离两道闸，路线头部会滞后于定位标注）
  var extendsTrackToUserLocation: Bool = false {
    didSet {
      guard extendsTrackToUserLocation != oldValue, isMapLoaded else { return }
      updateRouteLayers()
    }
  }

  /// 轨迹起点的动态标注
  private var startPointAnnotation: ViewAnnotation?

  /// 轨迹起点的动态标注视图
  private lazy var startPointAnnotationView = TrackStartAnnotationView()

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

    // 用户手势脱离跟随 + bearing 变化驱动指南针旋转
    mapView.gestures.delegate = self
    mapView.mapboxMap.onCameraChanged.observe { [weak self] payload in
      self?.onBearingChanged?(payload.cameraState.bearing)
    }.store(in: &cancellables)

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
    // 起点：图标资源（与详情页/导出图一致），24×24 渲染
    if let startAsset = UIImage(named: Self.startMarkerAssetName) {
      let size = CGSize(width: 24, height: 24)
      let startImage = UIGraphicsImageRenderer(size: size).image { _ in
        startAsset.draw(in: CGRect(origin: .zero, size: size))
      }
      try? mapView.mapboxMap.addImage(startImage, id: ImageID.startMarker)
    }

    // 终点：棋盘旗图标资源，24×24 渲染（详情页规格；录制页不显示终点）
    if let endAsset = UIImage(named: Self.endMarkerAssetName) {
      let size = CGSize(width: 24, height: 24)
      let endImage = UIGraphicsImageRenderer(size: size).image { _ in
        endAsset.draw(in: CGRect(origin: .zero, size: size))
      }
      try? mapView.mapboxMap.addImage(endImage, id: ImageID.endMarker)
    }
  }

  // MARK: - Public Methods - 轨迹操作

  /// 更新轨迹
  /// - Parameters:
  ///   - segments: 轨迹段数组（每段是连续的点，段与段之间是暂停断点）
  ///   - animated: 是否动画
  func updateTrack(segments: [[CLLocation]], animated: Bool = true) {
    self.trackSegments = segments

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

    trackSegments.append([])
  }

  /// 清除轨迹
  func clearTrack() {
    trackSegments = []
    removeAllLayers()
  }

  /// 缩放到轨迹范围
  /// - Parameters:
  ///   - padding: 视口内边距，nil 时使用 config.mapPadding
  ///   - maxZoom: 最大缩放级别，用于钳制单点/极小轨迹的极端缩放
  ///   - animated: 是否动画
  /// - Returns: 相机是否成功应用。无轨迹点、地图尺寸未就绪（camera(for:) 按当前
  ///   地图尺寸取景，样式加载回调早于首次布局时会算错）或相机计算抛错返回 false，
  ///   调用方可据此择机重试
  @discardableResult
  func zoomToFitTrack(
    padding: UIEdgeInsets? = nil,
    maxZoom: Double? = nil,
    animated: Bool = true
  ) -> Bool {
    let allPoints = trackSegments.flatMap { $0 }.map(\.coordinate)
    guard !allPoints.isEmpty else { return false }
    guard mapView.bounds.width > 0, mapView.bounds.height > 0 else { return false }

    do {
      // bearing 显式回正北：跟随模式可能已把地图转向用户朝向
      let camera = try mapView.mapboxMap.camera(
        for: allPoints,
        camera: CameraOptions(bearing: 0),
        coordinatesPadding: padding ?? config.mapPadding,
        maxZoom: maxZoom,
        offset: nil
      )

      mapView.camera.ease(to: camera, duration: animated ? 0.5 : 0)
      return true
    } catch {
      BUDLog("zoomToFitTrack fail: \(error)")
      return false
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
      mapView.camera.ease(to: cameraOptions, duration: 0.5)
    } else {
      mapView.mapboxMap.setCamera(to: cameraOptions)
    }
  }

  /// 居中到用户位置
  func centerToUserLocation(animated: Bool = true) {
    guard let location = LocationManager.shared.currentLocation else { return }
    centerTo(location.coordinate, animated: animated)
  }

  /// 相机回正北（保持中心与缩放）
  func resetBearingToNorth(animated: Bool = true) {
    guard isMapLoaded else { return }
    let options = CameraOptions(bearing: 0)
    if animated {
      mapView.camera.ease(to: options, duration: 0.5)
    } else {
      mapView.mapboxMap.setCamera(to: options)
    }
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

    if isFollowingUser {
      applyFollowCamera()
    }
    // 绘制与定位标注同步刷新（线尾延伸到当前位置）
    if extendsTrackToUserLocation {
      updateRouteLayers()
    }
  }

  /// 更新用户朝向
  func updateUserHeading(_ heading: CLLocationDirection, animated: Bool = true) {
    guard heading.isFinite, heading >= 0 else { return }
    userHeading = heading.truncatingRemainder(dividingBy: 360)
    if isFollowingUser {
      // 跟随中箭头保持朝上，由相机 bearing 代替箭头旋转
      applyFollowCamera()
    } else {
      userLocationView.updateHeading(userHeading, animated: animated)
    }
  }

  /// 跟随相机：居中最新位置 + bearing 对齐最新朝向（heading-up）
  private func applyFollowCamera() {
    guard isMapLoaded, let coordinate = userLocationCoordinate else { return }
    let options = CameraOptions(
      center: coordinate,
      padding: cameraPadding,
      bearing: userHeading
    )
    mapView.camera.ease(to: options, duration: 0.5)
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
    let fraction = min(max(exportTrackFraction, 0.1), 1.0)
    let inset = sideLength * (1 - fraction) / 2
    exportImage(
      size: CGSize(width: sideLength, height: sideLength),
      edgePadding: UIEdgeInsets(top: inset, left: inset, bottom: inset, right: inset),
      completion: completion
    )
  }

  /// 快照轨迹的呈现方式
  enum SnapshotTrackRendering {
    /// 轨迹线 + 起终点标注（Mapbox 图层，与实时地图一致）
    case layers
    /// 仅轨迹线，绘制在全图渐变蒙层（透明→黑，自上而下）之上；分享卡片用
    case lineOverGradient
  }

  /// 导出任意尺寸地图图片，相机按显式边距取景轨迹
  /// - Parameters:
  ///   - size: 图片尺寸（点，实际像素乘屏幕 scale）
  ///   - edgePadding: 轨迹相对画面四边的边距
  ///   - rendering: 轨迹呈现方式，默认图层（线 + 起终点标注）
  ///   - completion: 完成回调，返回UIImage
  func exportImage(
    size: CGSize,
    edgePadding: UIEdgeInsets,
    rendering: SnapshotTrackRendering = .layers,
    completion: @escaping (UIImage?) -> Void
  ) {
    var allPoints = trackSegments.flatMap { $0 }.map(\.coordinate)

    // 轨迹点不足时取中心点：优先用仅有的轨迹单点，其次用户当前位置
    let useDefaultLocation = allPoints.count < 2
    if useDefaultLocation {
      guard
        let center = allPoints.first
          ?? LocationManager.shared.currentLocation?.coordinate
      else {
        // 没有任何位置数据，无法导出
        completion(nil)
        return
      }
      // 生成一个小范围的两点（确保相机可以取景）
      allPoints = [
        center,
        CLLocationCoordinate2D(
          latitude: center.latitude + 0.0001, longitude: center.longitude + 0.0001),
      ]
    }

    // 配置Snapshotter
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

    // 相机取景：轨迹按显式边距适配画面
    var cameraOptions: CameraOptions
    if useDefaultLocation {
      // 单点：固定街道级缩放，padding 保证点落在与轨迹相同的取景区域中心
      cameraOptions = CameraOptions(
        center: allPoints[0],
        padding: edgePadding,
        zoom: 15
      )
    } else {
      cameraOptions = snapshotter.camera(
        for: allPoints,
        padding: edgePadding,
        bearing: nil,
        pitch: nil
      )
      if let zoom = cameraOptions.zoom {
        // 钳制到 Mapbox 有效范围
        cameraOptions.zoom = max(0, min(zoom, 22))
      }
    }
    BUDLog("Export camera — padding: \(edgePadding), zoom: \(cameraOptions.zoom ?? -1)")
    snapshotter.setCamera(to: cameraOptions)

    // 保持对snapshotter的引用，防止被释放（并发导出各自持有）
    activeSnapshotters[ObjectIdentifier(snapshotter)] = snapshotter

    // 等待样式加载完成
    snapshotter.onStyleLoaded.observeNext { [weak self] _ in
      guard let self = self else {
        completion(nil)
        return
      }

      var overlayHandler: ((SnapshotOverlay) -> Void)?

      // layers 渲染：轨迹线走 snapshotter 图层；起终点标注改为 overlay 手绘
      // （Snapshotter 的运行时 addImage + SymbolLayer 不渲染，静默失败），
      // 样式与详情页地图一致：起点图标 + 终点棋盘旗，中心对齐坐标
      if rendering == .layers {
        if !useDefaultLocation {
          self.addTrackLayersToSnapshotter(snapshotter)
        }
        // 导出图起终点标记统一 24×24（与详情页一致）
        let markerSize: CGFloat = 24
        let startImage = UIImage(named: Self.startMarkerAssetName)
        // 单点兜底：只画起点标记
        let endImage = useDefaultLocation ? nil : UIImage(named: Self.endMarkerAssetName)
        let startCoordinate = allPoints[0]
        let endCoordinate = allPoints.last
        overlayHandler = { overlay in
          UIGraphicsPushContext(overlay.context)
          defer { UIGraphicsPopContext() }
          func draw(_ image: UIImage?, centeredAt coordinate: CLLocationCoordinate2D?) {
            guard let image, let coordinate else { return }
            let point = overlay.pointForCoordinate(coordinate)
            image.draw(
              in: CGRect(
                x: point.x - markerSize / 2,
                y: point.y - markerSize / 2,
                width: markerSize,
                height: markerSize
              )
            )
          }
          // 与实时地图图层顺序一致：先起点后终点（终点在上）
          draw(startImage, centeredAt: startCoordinate)
          draw(endImage, centeredAt: endCoordinate)
        }
      }

      // lineOverGradient：不加轨迹图层（无起终点标注），
      // 渲染完地图后先铺渐变蒙层，再按坐标手绘轨迹线（点不足时画单点圆点）
      if rendering == .lineOverGradient {
        let segments = self.trackSegments.map { $0.map(\.coordinate) }
        let fallbackCoordinate = allPoints[0]
        let lineColor = self.config.routeColor
        let lineWidth = self.config.routeWidth
        overlayHandler = { overlay in
          Self.drawGradientAndTrack(
            overlay: overlay,
            size: size,
            segments: segments,
            fallbackCoordinate: fallbackCoordinate,
            lineColor: lineColor,
            lineWidth: lineWidth
          )
        }
      }

      // 生成快照
      snapshotter.start(overlayHandler: overlayHandler) { [weak self] result in
        // 释放引用推迟到回调栈之外：在回调内同步置 nil 会触发 Snapshotter deinit，
        // 其内部销毁流程会同步调起另一并发快照的完成回调，
        // 对同一属性重入修改导致独占访问冲突崩溃
        Task { @MainActor [weak self] in
          self?.activeSnapshotters.removeValue(forKey: ObjectIdentifier(snapshotter))
        }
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

  /// 进行中的Snapshotter实例（保持引用防止被释放；支持多张快照并发生成）
  private var activeSnapshotters: [ObjectIdentifier: Snapshotter] = [:]

  /// 快照叠加绘制：全图渐变蒙层（透明→黑，自上而下）+ 轨迹线（无起终点标注）；
  /// 轨迹点不足 2 个时在 fallbackCoordinate 处画单点圆点
  private static func drawGradientAndTrack(
    overlay: SnapshotOverlay,
    size: CGSize,
    segments: [[CLLocationCoordinate2D]],
    fallbackCoordinate: CLLocationCoordinate2D,
    lineColor: UIColor,
    lineWidth: CGFloat
  ) {
    let context = overlay.context

    // 渐变蒙层在轨迹线之下、地图之上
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
      // 无可连线的轨迹：画单点圆点（取仅有的轨迹点，否则取景中心）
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

  /// 向Snapshotter添加轨迹线图层（起终点标注由 overlay 手绘，
  /// Snapshotter 的运行时 addImage + SymbolLayer 不渲染）
  private func addTrackLayersToSnapshotter(_ snapshotter: Snapshotter) {
    let allPoints = trackSegments.flatMap { $0 }.map(\.coordinate)
    guard allPoints.count >= 2 else { return }

    // 创建路线
    let combinedLine = LineString(allPoints)
    let geoJSON = Feature(geometry: .lineString(combinedLine))

    // 添加路线源
    var source = GeoJSONSource(id: "snapshot-route-source")
    source.data = .feature(geoJSON)
    try? snapshotter.addSource(source)

    // 添加路线图层（与实时地图同款：强调色实线）
    var routeLayer = LineLayer(id: "snapshot-route-line", source: "snapshot-route-source")
    routeLayer.lineColor = .constant(StyleColor(config.routeColor))
    routeLayer.lineWidth = .constant(config.routeWidth)
    routeLayer.lineCap = .constant(.round)
    routeLayer.lineJoin = .constant(.round)
    try? snapshotter.addLayer(routeLayer)
  }

  // MARK: - Private Methods - 图层更新

  private func updateRouteLayers() {
    var allPoints = trackSegments.flatMap { $0 }.map(\.coordinate)
    // 线尾延伸：路线头部实时跟到定位标注，消除录点阈值造成的滞后
    if extendsTrackToUserLocation, let userLocationCoordinate, !allPoints.isEmpty {
      allPoints.append(userLocationCoordinate)
    }
    guard allPoints.count >= 2 else {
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

      try? mapView.mapboxMap.addSource(source)

      // 添加路线图层
      addRouteLayer()
    }
  }

  private func addRouteLayer() {
    var routeLayer = LineLayer(id: LayerID.routeLine, source: SourceID.route)
    routeLayer.lineColor = .constant(StyleColor(config.routeColor))
    routeLayer.lineWidth = .constant(config.routeWidth)
    routeLayer.lineCap = .constant(.round)
    routeLayer.lineJoin = .constant(.round)

    try? mapView.mapboxMap.addLayer(routeLayer)
  }

  private func removeRouteLayers() {
    try? mapView.mapboxMap.removeLayer(withId: LayerID.routeLine)
    try? mapView.mapboxMap.removeSource(withId: SourceID.route)
  }

  private func updateMarkerLayers() {
    updateStartPointLayer()
    updateEndPointLayer()
  }

  private func updateStartPointLayer() {
    guard let firstSegment = trackSegments.first, let startPoint = firstSegment.first else {
      removeStartPointLayer()
      return
    }

    if animatesStartPointMarker {
      removeStartPointStyleLayer()
      updateStartPointAnnotation(coordinate: startPoint.coordinate)
      return
    }

    removeStartPointAnnotation()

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
    removeStartPointAnnotation()
    removeStartPointStyleLayer()
  }

  private func removeStartPointStyleLayer() {
    try? mapView.mapboxMap.removeLayer(withId: LayerID.startPoint)
    try? mapView.mapboxMap.removeSource(withId: SourceID.startPoint)
  }

  private func updateStartPointAnnotation(coordinate: CLLocationCoordinate2D) {
    if let startPointAnnotation {
      startPointAnnotation.annotatedFeature = .geometry(Point(coordinate))
      return
    }

    let annotation = ViewAnnotation(
      coordinate: coordinate,
      view: startPointAnnotationView
    )
    annotation.allowOverlap = true
    annotation.allowOverlapWithPuck = true
    annotation.priority = Int.max - 1
    annotation.variableAnchors = [ViewAnnotationAnchorConfig(anchor: .center)]
    mapView.viewAnnotations.add(annotation)
    startPointAnnotation = annotation
  }

  private func removeStartPointAnnotation() {
    startPointAnnotation?.remove()
    startPointAnnotation = nil
  }

  private func updateEndPointLayer() {
    guard showsEndMarker else {
      removeEndPointLayer()
      return
    }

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

  private func removeAllLayers() {
    removeRouteLayers()
    removeStartPointLayer()
    removeEndPointLayer()
  }

  // MARK: - Private Methods - 用户位置

  private func restoreUserLocationAnnotationIfNeeded() {
    guard isMapLoaded,
      locationAnnotation == nil,
      let userLocationCoordinate
    else { return }

    userLocationView.updateHeading(isFollowingUser ? 0 : userHeading, animated: false)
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

// MARK: - GestureManagerDelegate

extension TrackingMapView: GestureManagerDelegate {
  func gestureManager(_ gestureManager: GestureManager, didBegin gestureType: GestureType) {
    // 任意改变相机的手势（拖拽/缩放/旋转等）脱离跟随；单击不改变相机不算
    guard gestureType != .singleTap, isFollowingUser else { return }
    isFollowingUser = false
    onFollowingInterrupted?()
  }

  func gestureManager(
    _ gestureManager: GestureManager, didEnd gestureType: GestureType, willAnimate: Bool
  ) {}

  func gestureManager(_ gestureManager: GestureManager, didEndAnimatingFor gestureType: GestureType) {}
}

// MARK: - TrackStartAnnotationView

/// 轨迹起点标注：activity-track-start 图标 24×24（详情页样式，无动画）
private final class TrackStartAnnotationView: UIView {
  private enum Metrics {
    static let size = CGSize(width: 24, height: 24)
  }

  private let imageView = UIImageView(image: UIImage(named: "activity-track-start"))

  override init(frame: CGRect) {
    super.init(frame: frame)
    commonInit()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    commonInit()
  }

  override var intrinsicContentSize: CGSize {
    Metrics.size
  }

  // MARK: - Private

  private func commonInit() {
    isUserInteractionEnabled = false
    imageView.contentMode = .scaleAspectFit
    addSubview(imageView)

    snp.makeConstraints { make in
      make.size.equalTo(Metrics.size)
    }
    imageView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }
  }
}

// MARK: - UserLocationAnnotationView

/// 用户定位标注：方向锥 + 强调色定位点（与轨迹起点同款）+ 外层光晕向外扩散呼吸动画
final class UserLocationAnnotationView: UIView {
  private enum Metrics {
    static let size = CGSize(width: 63, height: 60)
    static let locationCenter = CGPoint(x: 32, y: 48)
    /// 涟漪基准尺寸（起点标记规格：28pt @ 25% 透明度，初始不可见）
    static let pulseSize: CGFloat = 28
    /// 实心核尺寸（起点标记规格：18pt）
    static let coreSize: CGFloat = 18
    static let pulseScale: CGFloat = 2
    static let pulseDuration: TimeInterval = 1.6
    static let headingAnimationDuration: TimeInterval = 0.2
  }

  private static let pulseAnimationKey = "user-location-pulse"
  private static let headingAnimationKey = "user-location-heading"

  /// 方向锥容器，以定位点中心为旋转锚点
  private let headingLayer = CALayer()
  private let directionGradientLayer = CAGradientLayer()
  private let directionMaskLayer = CAShapeLayer()
  /// 扩散涟漪（与轨迹起点同款：无静态外圈，仅动画期间向外扩散渐隐）
  private let pulseLayer = CALayer()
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
    updatePulseAnimation()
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

    pulseLayer.frame = circleFrame(size: Metrics.pulseSize)
    pulseLayer.cornerRadius = Metrics.pulseSize / 2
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

    // 实心核 + 扩散涟漪（无静态外圈），颜色与轨迹一致
    let locationColor = UIColor(red: 0.45, green: 0.51, blue: 0.98, alpha: 1)
    pulseLayer.backgroundColor = locationColor.withAlphaComponent(0.25).cgColor
    pulseLayer.opacity = 0
    layer.addSublayer(pulseLayer)

    coreLayer.backgroundColor = locationColor.cgColor
    coreLayer.borderColor = UIColor.white.cgColor
    coreLayer.borderWidth = 2
    layer.addSublayer(coreLayer)

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(updatePulseAnimation),
      name: UIApplication.willEnterForegroundNotification,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(updatePulseAnimation),
      name: UIAccessibility.reduceMotionStatusDidChangeNotification,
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

  @objc private func updatePulseAnimation() {
    pulseLayer.removeAnimation(forKey: Self.pulseAnimationKey)
    guard window != nil, !UIAccessibility.isReduceMotionEnabled else { return }

    let scale = CABasicAnimation(keyPath: "transform.scale")
    scale.fromValue = 1
    scale.toValue = Metrics.pulseScale

    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 1
    fade.toValue = 0

    let animation = CAAnimationGroup()
    animation.animations = [scale, fade]
    animation.duration = Metrics.pulseDuration
    animation.repeatCount = .infinity
    animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
    pulseLayer.add(animation, forKey: Self.pulseAnimationKey)
  }
}
