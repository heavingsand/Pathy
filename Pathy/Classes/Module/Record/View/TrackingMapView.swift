//
//  TrackingMapView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import MapboxMaps
import CoreLocation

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
        routeStartColor: UIColor(hexString: "#6366F1"),  // 紫蓝色
        routeEndColor: UIColor(hexString: "#8B5CF6"),    // 紫色
        routeWidth: 6.0,
        shadowColor: UIColor(hexString: "#6366F1", alpha: 0.3),
        shadowOffset: 4.0,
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
    
    private var cancellables = Set<AnyCancelable>()
    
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
        trackSegments[lastIndex].append(coordinate)
        
        updateRouteLayers()
        updateEndPointLayer()
    }
    
    /// 开始新的轨迹段（暂停恢复后）
    func startNewSegment() {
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
            try? mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.route, geoJSON: .feature(geoJSON))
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
        
        // 渐变色
        routeLayer.lineGradient = .expression(
            Exp(.interpolate) {
                Exp(.linear)
                Exp(.lineProgress)
                0.0
                UIColor(hexString: "#6366F1") // 起始颜色
                1.0
                UIColor(hexString: "#EC4899") // 结束颜色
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
            try? mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.startPoint, geoJSON: .feature(feature))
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
            try? mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.endPoint, geoJSON: .feature(feature))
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
            try? mapView.mapboxMap.updateGeoJSONSource(withId: SourceID.pausePoints, geoJSON: .featureCollection(featureCollection))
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
}

