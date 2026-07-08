//
//  TrackingMapView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import MapboxMaps
import CoreLocation
import Combine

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
        routeEndColor: UIColor(hexString: "#FE9E19"),    // 金黄色
        routeWidth: 3.0,
        shadowColor: UIColor(hexString: "#FF680A", alpha: 0.3),
        shadowOffset: 1.0,
        mapPadding: UIEdgeInsets(top: 80, left: 40, bottom: 300, right: 40)
    )
}

/// 导出图缩放策略（短轨迹放大边界的三种方案，对比评估用）
enum ExportZoomMode: Int, CaseIterable {
    /// 上限 = 导出时实况地图相机缩放（与屏幕所见视觉比例一致）
    case screenScale
    /// 完全按轨迹跨度比例适配（仅受 Mapbox 最大 22 限制）
    case fitTrack
    /// 固定街道级上限（zoom 17，底图保有街道细节）
    case streetLevel
}

// MARK: - 轨迹点模型

/// 地图轨迹点
struct TrackPoint {
    let coordinate: CLLocationCoordinate2D
    let timestamp: Date
    let speed: Double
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
    private var mapView: MapView!
    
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
    
    /// 待执行的居中操作（地图未加载完成时缓存）
    private var pendingCenterOperation: (() -> Void)?
    
    /// 是否显示用户位置
    var showsUserLocation: Bool = true {
        didSet {
            updateUserLocationVisibility()
        }
    }

    /// 导出图缩放策略（短轨迹放大边界，默认与屏幕视觉比例一致）
    var exportZoomMode: ExportZoomMode = .screenScale
    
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
    
    private func setupMapView() {
        // 配置MapView
        let resourceOptions = MapInitOptions(
            cameraOptions: CameraOptions(
                center: CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839), // 默认位置
                zoom: 14.0
            ),
            styleURI: .streets // 使用街道样式
        )
        
        mapView = MapView(frame: bounds, mapInitOptions: resourceOptions)
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mapView.ornaments.options.scaleBar.visibility = .hidden
        mapView.ornaments.options.compass.visibility = .hidden
        mapView.ornaments.options.logo.margins = CGPoint(x: 8, y: 8)
        mapView.ornaments.options.attributionButton.margins = CGPoint(x: 8, y: 8)
        
        addSubview(mapView)
        
        // 地图加载完成后设置
        mapView.mapboxMap.onMapLoaded.observeNext { [weak self] _ in
            guard let self = self else { return }
            self.isMapLoaded = true
            self.setupMapStyle()
            self.updateUserLocationVisibility()
            
            // 执行待处理的居中操作
            if let pendingOperation = self.pendingCenterOperation {
                pendingOperation()
                self.pendingCenterOperation = nil
            }
            
            // 通知外部地图已加载
            self.onMapLoaded?()
        }.store(in: &cancellables)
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
            context.cgContext.fillEllipse(in: CGRect(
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
    func updateTrack(segments: [[CLLocationCoordinate2D]], animated: Bool = true) {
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
    /// - Parameter coordinate: 坐标点
    func appendPoint(_ coordinate: CLLocationCoordinate2D) {
        if trackSegments.isEmpty {
            trackSegments = [[]]
        }
        
        let lastIndex = trackSegments.count - 1
        
        // 检查是否与当前段的最后一个点相同（或非常接近）
        if let lastPoint = trackSegments[lastIndex].last {
            if isCoordinateEqual(coordinate, lastPoint) {
                return // 跳过重复点
            }
        }
        
        // 如果当前段为空，检查是否与上一段的最后一个点相同
        if trackSegments[lastIndex].isEmpty, lastIndex > 0 {
            if let previousLastPoint = trackSegments[lastIndex - 1].last {
                if isCoordinateEqual(coordinate, previousLastPoint) {
                    return // 跳过重复点
                }
            }
        }
        
        trackSegments[lastIndex].append(coordinate)
        
        updateRouteLayers()
        updateEndPointLayer()
    }
    
    /// 检查两个坐标是否相同（或非常接近，距离小于1米）
    private func isCoordinateEqual(_ coord1: CLLocationCoordinate2D, _ coord2: CLLocationCoordinate2D) -> Bool {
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
    /// - Parameter animated: 是否动画
    func zoomToFitTrack(animated: Bool = true) {
        let allPoints = trackSegments.flatMap { $0 }
        guard !allPoints.isEmpty else { return }
        
        do {
             let camera = try mapView.mapboxMap.camera(
                for: allPoints,
                camera: CameraOptions(),
                coordinatesPadding: config.mapPadding,
                maxZoom: nil,
                offset: nil
            )
            
            mapView.camera.ease(to: camera, duration: animated ? 0.5 : 0)
        } catch  {
            print("zoomToFitTrack fail: \(error)")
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
        
        var cameraOptions = CameraOptions(center: coordinate)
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
    
    // MARK: - Public Methods - 测试
    
    /// 生成测试路线（基于指定位置生成一条模拟路线）
    /// - Parameters:
    ///   - center: 中心位置，默认使用当前用户位置
    ///   - pointCount: 路线点数量，默认50个点
    ///   - radius: 螺旋半径（度），默认 0.003（约300米）；传小值可生成短轨迹（如 0.0002 ≈ 40米跨度）
    /// - Returns: 生成的测试路线坐标数组
    func generateTestTrack(center: CLLocationCoordinate2D? = nil, pointCount: Int = 50, radius: Double = 0.003) -> [[CLLocationCoordinate2D]] {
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
        var points: [CLLocationCoordinate2D] = []
        
        // 基础参数
        let baseRadius: Double = radius
        let startAngle: Double = 0

        for i in 0..<pointCount {
            let progress = Double(i) / Double(pointCount - 1)

            // 螺旋形路线 + 随机扰动
            let angle = startAngle + progress * 3 * .pi // 1.5圈
            let radius = baseRadius * (0.3 + progress * 0.7) // 从小到大的螺旋

            // 添加一些随机扰动使路线更自然（幅度随半径缩放，默认半径时与原先 ±0.0002 一致）
            let randomOffset = Double.random(in: (-baseRadius / 15)...(baseRadius / 15))

            let lat = centerCoord.latitude + radius * sin(angle) + randomOffset
            let lon = centerCoord.longitude + radius * cos(angle) + randomOffset
            
            points.append(CLLocationCoordinate2D(latitude: lat, longitude: lon))
        }
        
        return [points]
    }
    
    /// 显示测试路线并自动缩放
    /// - Parameter center: 中心位置，默认使用当前用户位置
    func showTestTrack(center: CLLocationCoordinate2D? = nil) {
        let testSegments = generateTestTrack(center: center)
        updateTrack(segments: testSegments, animated: true)
        
        // 延迟一点确保图层已添加
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.zoomToFitTrack(animated: true)
        }
    }
    
    // MARK: - Public Methods - 截图
    
    /// 导出地图为图片
    /// - Parameter completion: 完成回调，返回UIImage
    func exportAsImage(completion: @escaping (UIImage?) -> Void) {
        // 先缩放到适合的范围
        zoomToFitTrack(animated: false)
        
        // 稍微延迟以确保地图渲染完成
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else {
                completion(nil)
                return
            }
            
            // 截取地图视图
            let renderer = UIGraphicsImageRenderer(bounds: self.mapView.bounds)
            let image = renderer.image { context in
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
    
    /// 导出正方形地图图片，完整展示轨迹并保留边距
    /// - Parameters:
    ///   - sideLength: 正方形边长（像素），默认1080
    ///   - padding: 轨迹距离图片边缘的边距比例（0-0.5），默认0.1（即10%）
    ///   - completion: 完成回调，返回UIImage
    func exportSquareImage(sideLength: CGFloat = 1080, padding: CGFloat = 0.1, completion: @escaping (UIImage?) -> Void) {
        var allPoints = trackSegments.flatMap { $0 }
        
        // 如果没有轨迹数据，使用用户当前位置作为默认点
        let useDefaultLocation = allPoints.count < 2
        if useDefaultLocation {
            if let currentLocation = LocationManager.shared.currentLocation {
                // 使用当前位置生成一个小范围的两点（确保可以绘制）
                let center = currentLocation.coordinate
                allPoints = [
                    center,
                    CLLocationCoordinate2D(latitude: center.latitude + 0.0001, longitude: center.longitude + 0.0001)
                ]
            } else {
                // 没有位置数据，无法导出
                completion(nil)
                return
            }
        }
        
        // 计算轨迹的边界框
        let bounds = calculateBoundingBox(for: allPoints)
        
        // 计算正方形区域（包含边距）
        let squareCoordinateBounds = calculateSquareBounds(from: bounds, padding: padding)
        
        // 配置Snapshotter
        let size = CGSize(width: sideLength, height: sideLength)
        
        // 计算相机位置：按轨迹跨度比例适配，再按策略钳制放大边界
        let fitZoom = calculateZoomLevel(for: squareCoordinateBounds, targetSize: size)
        let cameraZoom = mapView.mapboxMap.cameraState.zoom
        let zoomLevel: CGFloat
        if useDefaultLocation {
            zoomLevel = 15.0
        } else {
            switch exportZoomMode {
            case .screenScale: zoomLevel = min(fitZoom, cameraZoom)
            case .fitTrack:    zoomLevel = fitZoom
            case .streetLevel: zoomLevel = min(fitZoom, 17)
            }
        }
        BUDLog("Export zoom — mode: \(exportZoomMode), fit: \(fitZoom), camera: \(cameraZoom), final: \(zoomLevel)")
        let cameraOptions = CameraOptions(
            center: squareCoordinateBounds.center,
            padding: UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0),
            zoom: zoomLevel
        )
        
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
                    print("Snapshot failed: \(error)")
                    completion(nil)
                }
            }
        }.store(in: &cancellables)
    }
    
    /// 当前的Snapshotter实例（保持引用防止被释放）
    private var currentSnapshotter: Snapshotter?
    
    /// 计算坐标点的边界框
    private func calculateBoundingBox(for coordinates: [CLLocationCoordinate2D]) -> CoordinateBounds {
        var minLat = coordinates[0].latitude
        var maxLat = coordinates[0].latitude
        var minLon = coordinates[0].longitude
        var maxLon = coordinates[0].longitude
        
        for coord in coordinates {
            minLat = min(minLat, coord.latitude)
            maxLat = max(maxLat, coord.latitude)
            minLon = min(minLon, coord.longitude)
            maxLon = max(maxLon, coord.longitude)
        }
        
        return CoordinateBounds(
            southwest: CLLocationCoordinate2D(latitude: minLat, longitude: minLon),
            northeast: CLLocationCoordinate2D(latitude: maxLat, longitude: maxLon)
        )
    }
    
    /// 将边界框扩展为正方形（以中心点为基准，取较长边）
    private func calculateSquareBounds(from bounds: CoordinateBounds, padding: CGFloat) -> CoordinateBounds {
        let center = bounds.center
        
        // 计算经纬度跨度
        let latSpan = bounds.northeast.latitude - bounds.southwest.latitude
        let lonSpan = bounds.northeast.longitude - bounds.southwest.longitude
        
        // 考虑纬度对经度距离的影响（简化计算）
        let latRadians = center.latitude * .pi / 180
        let lonSpanAdjusted = lonSpan * cos(latRadians)
        
        // 取较大的跨度作为正方形边长
        let maxSpan = max(latSpan, lonSpanAdjusted)
        
        // 添加边距
        let paddedSpan = maxSpan * (1 + padding * 2)
        
        // 计算正方形边界
        let halfLatSpan = paddedSpan / 2
        let halfLonSpan = halfLatSpan / cos(latRadians)
        
        return CoordinateBounds(
            southwest: CLLocationCoordinate2D(
                latitude: center.latitude - halfLatSpan,
                longitude: center.longitude - halfLonSpan
            ),
            northeast: CLLocationCoordinate2D(
                latitude: center.latitude + halfLatSpan,
                longitude: center.longitude + halfLonSpan
            )
        )
    }
    
    /// 计算适合显示指定边界的缩放级别
    private func calculateZoomLevel(for bounds: CoordinateBounds, targetSize: CGSize) -> CGFloat {
        let latSpan = bounds.northeast.latitude - bounds.southwest.latitude
        let lonSpan = bounds.northeast.longitude - bounds.southwest.longitude
        
        // 计算适合的缩放级别
        let latZoom = log2(360.0 / latSpan)
        let lonZoom = log2(360.0 / lonSpan)
        
        // 取较小的缩放级别，确保边界完全可见
        // 注意：padding 已经在 calculateSquareBounds 中应用了，这里不需要额外减小
        let zoom = min(latZoom, lonZoom)

        // 只钳制到 Mapbox 有效范围，短轨迹允许高 zoom；放大边界由 exportZoomMode 策略控制
        return max(0, min(zoom, 22))
    }
    
    /// 向Snapshotter添加单个位置标记（无轨迹时使用）
    private func addLocationMarkerToSnapshotter(_ snapshotter: Snapshotter, at coordinate: CLLocationCoordinate2D) {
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
        let allPoints = trackSegments.flatMap { $0 }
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
        let allPoints = trackSegments.flatMap { $0 }
        guard allPoints.count >= 2 else {
            removeRouteLayers()
            return
        }
        
        // 创建多段LineString
        var lineStrings: [LineString] = []
        for segment in trackSegments where segment.count >= 2 {
            lineStrings.append(LineString(segment))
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
                UIColor(hexString: "#FF680A") // 起始颜色 - 橙色
                1.0
                UIColor(hexString: "#FE9E19") // 结束颜色 - 金黄色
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
        
        let feature = Feature(geometry: .point(Point(startPoint)))
        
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
        
        let feature = Feature(geometry: .point(Point(endPoint)))
        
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
        
        let features = pausePoints.map { Feature(geometry: .point(Point($0))) }
        let featureCollection = FeatureCollection(features: features)
        
        if mapView.mapboxMap.sourceExists(withId: SourceID.pausePoints) {
            mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.pausePoints, geoJSON: .featureCollection(featureCollection))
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
    
    private func updateUserLocationVisibility() {
        if showsUserLocation {
            // 配置用户位置标记（带方向箭头）
            let puckConfig = Puck2DConfiguration.makeDefault(showBearing: true)
            mapView.location.options.puckType = .puck2D(puckConfig)
            
            // 启用方向跟踪
            mapView.location.options.puckBearing = .heading
            mapView.location.options.puckBearingEnabled = true
        } else {
            mapView.location.options.puckType = nil
        }
    }
    
    // MARK: - Public Methods - 位置刷新
    
    /// 强制刷新用户位置显示（权限变化后调用）
    func refreshUserLocation() {
        guard isMapLoaded else { return }
        
        BUDLog("Refreshing user location display")
        
        // 先禁用再启用，强制刷新位置 puck
        mapView.location.options.puckType = nil
        
        // 短暂延迟后重新启用
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self = self, self.showsUserLocation else { return }
            
            let puckConfig = Puck2DConfiguration.makeDefault(showBearing: true)
            self.mapView.location.options.puckType = .puck2D(puckConfig)
            self.mapView.location.options.puckBearing = .heading
            self.mapView.location.options.puckBearingEnabled = true
            
            // 如果有当前位置，居中显示
            if let location = LocationManager.shared.currentLocation {
                self.centerTo(location.coordinate, zoom: 15, animated: true)
            }
        }
    }
    
    /// 添加位置变化监听（当位置更新时自动居中，仅首次）
    func setupLocationObserver() {
        LocationManager.shared.$currentLocation
            .compactMap { $0 }
            .first() // 只取第一次有效位置
            .receive(on: DispatchQueue.main)
            .sink { [weak self] location in
                guard let self = self, self.isMapLoaded else { return }
                BUDLog("First location received, centering map")
                self.centerTo(location.coordinate, zoom: 15, animated: true)
            }
            .store(in: &cancellables)
    }
}

