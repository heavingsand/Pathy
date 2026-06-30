//
//  LocationManager.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import Foundation
import CoreLocation
import Combine
import UIKit

// MARK: - 定位授权状态

/// 定位权限状态枚举
enum LocationAuthorizationStatus {
    case notDetermined      // 未决定
    case authorized         // 已授权（包括始终和使用期间）
    case denied             // 拒绝
    case restricted         // 受限
    
    /// 是否已授权
    var isAuthorized: Bool {
        return self == .authorized
    }
    
    /// 从系统状态转换
    static func from(_ status: CLAuthorizationStatus) -> LocationAuthorizationStatus {
        switch status {
        case .notDetermined:
            return .notDetermined
        case .authorizedAlways, .authorizedWhenInUse:
            return .authorized
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .notDetermined
        }
    }
}

// MARK: - 活动类型（用于不同场景的定位策略）

/// 活动类型枚举
enum ActivityType: Int {
    case walking = 0        // 步行
    case running = 1        // 跑步
    case cycling = 2        // 骑行
    case driving = 3        // 开车
    case other = 4          // 其他（如地铁、室内）
    
    /// 精度阈值（米）- 低于此精度的位置点可接受
    var accuracyThreshold: Double {
        switch self {
        case .walking, .running:
            return 50.0     // 步行/跑步需要较高精度
        case .cycling:
            return 100.0    // 骑行可以接受稍低精度
        case .driving:
            return 150.0    // 开车可以接受更低精度
        case .other:
            return 500.0    // 地铁/室内接受最低精度
        }
    }
    
    /// 最小记录距离（米）
    var minimumRecordDistance: Double {
        switch self {
        case .walking:
            return 2.0
        case .running:
            return 3.0
        case .cycling:
            return 5.0
        case .driving:
            return 10.0
        case .other:
            return 3.0      // 室内/地铁使用较小阈值
        }
    }
    
    /// 速度平滑因子（0-1，越大越平滑）
    var speedSmoothingFactor: Double {
        switch self {
        case .walking, .running:
            return 0.3
        case .cycling:
            return 0.4
        case .driving:
            return 0.5
        case .other:
            return 0.6      // 室内/地铁需要更强平滑
        }
    }
}

// MARK: - 定位管理器

/// 定位管理器 - 负责处理位置权限和GPS追踪
final class LocationManager: NSObject, ObservableObject {
    
    // MARK: - Singleton
    
    static let shared = LocationManager()
    
    // MARK: - Published Properties
    
    /// 当前授权状态
    @Published private(set) var authorizationStatus: LocationAuthorizationStatus = .notDetermined
    
    /// 当前位置
    @Published private(set) var currentLocation: CLLocation?
    
    /// 是否正在追踪
    @Published private(set) var isTracking: Bool = false
    
    /// 追踪的轨迹点（包含暂停断点信息）
    @Published private(set) var trackSegments: [[CLLocation]] = [[]]
    
    /// 追踪的总距离（米）
    @Published private(set) var totalDistance: Double = 0
    
    /// 追踪开始时间
    @Published private(set) var trackingStartTime: Date?
    
    /// 当前速度（米/秒）
    @Published private(set) var currentSpeed: Double = 0
    
    /// 当前活动类型
    @Published var activityType: ActivityType = .driving
    
    // MARK: - Private Properties
    
    private let locationManager = CLLocationManager()
    
    /// 上一个有效位置点
    private var lastRecordedLocation: CLLocation?
    
    /// 是否暂停中
    private var isPaused: Bool = false
    
    /// 是否正在更新位置（非追踪模式）
    private var isUpdatingLocation: Bool = false
    
    /// 位置历史队列（用于计算平滑速度）
    private var locationHistory: [CLLocation] = []
    
    /// 历史位置最大数量
    private let maxLocationHistoryCount = 5
    
    /// 平滑后的速度
    private var smoothedSpeed: Double = 0
    
    /// 上次位置更新时间
    private var lastLocationUpdateTime: Date?
    
    /// 连续无效位置计数（用于自适应精度阈值）
    private var invalidLocationCount: Int = 0
    
    /// 当前动态精度阈值
    private var dynamicAccuracyThreshold: Double = 100.0
    
    // MARK: - Initialization
    
    private override init() {
        super.init()
        setupLocationManager()
        updateAuthorizationStatus()
        
        // 如果已有权限，立即开始获取位置
        if authorizationStatus.isAuthorized {
            startUpdatingCurrentLocation()
        }
    }
    
    // MARK: - Setup
    
    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = kCLDistanceFilterNone // 接收所有位置更新，在代码中过滤
        locationManager.allowsBackgroundLocationUpdates = true // 开启后台定位
        locationManager.showsBackgroundLocationIndicator = true // 后台定位时显示蓝色状态栏指示器
        locationManager.pausesLocationUpdatesAutomatically = false
        locationManager.activityType = .otherNavigation // 使用导航活动类型以获得更好的位置更新
    }
    
    private func updateAuthorizationStatus() {
        let status = locationManager.authorizationStatus
        authorizationStatus = LocationAuthorizationStatus.from(status)
    }
    
    // MARK: - Public Methods - 权限相关
    
    /// 请求定位权限
    func requestAuthorization() {
        let status = locationManager.authorizationStatus
        
        switch status {
        case .notDetermined:
            // 首先请求使用期间权限
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            // 已有使用期间权限，请求始终权限以支持后台定位
            locationManager.requestAlwaysAuthorization()
        default:
            break
        }
    }
    
    /// 打开系统设置
    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        }
    }
    
    // MARK: - Public Methods - 活动类型
    
    /// 设置活动类型（会自动调整定位策略）
    func setActivityType(_ type: ActivityType) {
        activityType = type
        dynamicAccuracyThreshold = type.accuracyThreshold
        
        // 根据活动类型调整系统定位活动类型
        switch type {
        case .walking, .running:
            locationManager.activityType = .fitness
        case .cycling:
            locationManager.activityType = .fitness
        case .driving:
            locationManager.activityType = .automotiveNavigation
        case .other:
            locationManager.activityType = .other
        }
        
        BUDLog("Activity type set to: \(type), accuracy threshold: \(dynamicAccuracyThreshold)m")
    }
    
    // MARK: - Public Methods - 位置更新
    
    /// 开始更新当前位置（非追踪模式，仅用于获取当前位置）
    func startUpdatingCurrentLocation() {
        guard authorizationStatus.isAuthorized else {
            BUDLog("Location not authorized, cannot update location")
            return
        }
        
        // 如果正在追踪，不需要额外开启
        guard !isTracking else { return }
        
        isUpdatingLocation = true
        locationManager.startUpdatingLocation()
        BUDLog("Started updating current location")
    }
    
    /// 停止更新当前位置
    func stopUpdatingCurrentLocation() {
        // 如果正在追踪，不要停止
        guard !isTracking else { return }
        
        isUpdatingLocation = false
        locationManager.stopUpdatingLocation()
        BUDLog("Stopped updating current location")
    }
    
    // MARK: - Public Methods - 追踪相关
    
    /// 开始追踪
    func startTracking() {
        guard authorizationStatus.isAuthorized else {
            BUDLog("Location not authorized, cannot start tracking")
            return
        }
        
        // 重置数据
        resetTrackingData()
        
        isTracking = true
        isPaused = false
        trackingStartTime = Date()
        invalidLocationCount = 0
        dynamicAccuracyThreshold = activityType.accuracyThreshold
        
        locationManager.startUpdatingLocation()
        BUDLog("Location tracking started with activity type: \(activityType)")
    }
    
    /// 暂停追踪
    func pauseTracking() {
        guard isTracking, !isPaused else { return }
        
        isPaused = true
        locationManager.stopUpdatingLocation()
        
        // 保存当前段的最后一个点，用于恢复时检查距离
        // 不清空 lastRecordedLocation，这样恢复后可以正确计算距离
        
        // 只有当前段有数据时才创建新段
        if let currentSegment = trackSegments.last, !currentSegment.isEmpty {
            trackSegments.append([])
        }
        
        BUDLog("Location tracking paused")
    }
    
    /// 恢复追踪
    func resumeTracking() {
        guard isTracking, isPaused else { return }
        
        isPaused = false
        locationManager.startUpdatingLocation()
        
        BUDLog("Location tracking resumed")
    }
    
    /// 停止追踪
    func stopTracking() {
        isTracking = false
        isPaused = false
        locationManager.stopUpdatingLocation()
        
        // 移除空的轨迹段
        trackSegments = trackSegments.filter { !$0.isEmpty }
        
        BUDLog("Location tracking stopped, total segments: \(trackSegments.count)")
    }
    
    /// 重置追踪数据
    func resetTrackingData() {
        trackSegments = [[]]
        totalDistance = 0
        trackingStartTime = nil
        currentSpeed = 0
        smoothedSpeed = 0
        lastRecordedLocation = nil
        locationHistory.removeAll()
        lastLocationUpdateTime = nil
        invalidLocationCount = 0
        dynamicAccuracyThreshold = activityType.accuracyThreshold
    }
    
    /// 获取所有轨迹点（扁平化）
    func getAllTrackPoints() -> [CLLocation] {
        return trackSegments.flatMap { $0 }
    }
    
    /// 获取追踪时长（秒）
    func getTrackingDuration() -> TimeInterval {
        guard let startTime = trackingStartTime else { return 0 }
        return Date().timeIntervalSince(startTime)
    }
    
    /// 获取平均速度（米/秒）
    func getAverageSpeed() -> Double {
        let duration = getTrackingDuration()
        guard duration > 0 else { return 0 }
        return totalDistance / duration
    }
    
    // MARK: - 单次定位
    
    /// 请求单次定位
    func requestSingleLocation(completion: @escaping (CLLocation?) -> Void) {
        guard authorizationStatus.isAuthorized else {
            completion(nil)
            return
        }
        
        locationManager.requestLocation()
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationManager: CLLocationManagerDelegate {
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let previousStatus = authorizationStatus
        updateAuthorizationStatus()
        BUDLog("Location authorization changed: \(authorizationStatus)")
        
        // 权限变更后，如果已授权则开始获取位置
        if authorizationStatus.isAuthorized {
            startUpdatingCurrentLocation()
            
            // 如果是从未授权变为已授权，立即请求一次位置
            if !previousStatus.isAuthorized {
                BUDLog("Authorization granted, requesting immediate location")
                locationManager.requestLocation()
            }
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        
        // 检查位置有效性（使用动态精度阈值）
        let isValidLocation = validateLocation(location)
        
        if isValidLocation {
            // 重置无效位置计数
            invalidLocationCount = 0
            
            // 更新当前位置
            currentLocation = location
            
            // 计算并更新速度
            updateSpeed(with: location)
            
            // 如果正在追踪，记录轨迹
            if isTracking && !isPaused {
                recordTrackPoint(location)
            }
            
            // 更新位置历史
            updateLocationHistory(location)
        } else {
            // 增加无效位置计数
            invalidLocationCount += 1
            
            // 自适应调整精度阈值：如果连续收到多个无效位置，放宽阈值
            if invalidLocationCount >= 5 {
                adaptAccuracyThreshold()
            }
            
            // 即使位置精度不理想，仍然尝试计算速度
            // 这对于地铁/室内场景很重要
            if isTracking && !isPaused {
                updateSpeedFromHistory()
            }
        }
        
        lastLocationUpdateTime = Date()
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        BUDLog("Location manager error: \(error.localizedDescription)")
        
        // 位置获取失败时，尝试使用历史数据计算速度
        if isTracking && !isPaused {
            updateSpeedFromHistory()
        }
    }
    
    // MARK: - Private Methods - 位置验证
    
    /// 验证位置是否有效
    private func validateLocation(_ location: CLLocation) -> Bool {
        // 基本有效性检查
        guard location.horizontalAccuracy >= 0 else { return false }
        
        // 使用动态精度阈值
        guard location.horizontalAccuracy <= dynamicAccuracyThreshold else { return false }
        
        // 检查位置时间戳（过滤过旧的位置）
        let age = Date().timeIntervalSince(location.timestamp)
        guard age < 10.0 else { return false } // 10秒内的位置数据
        
        // 检查位置是否合理（防止跳点）
        if let lastLocation = lastRecordedLocation {
            let distance = location.distance(from: lastLocation)
            let timeDiff = location.timestamp.timeIntervalSince(lastLocation.timestamp)
            
            // 防止瞬移：根据活动类型设置最大速度
            let maxReasonableSpeed: Double
            switch activityType {
            case .walking:
                maxReasonableSpeed = 10.0    // 约36km/h，快速奔跑
            case .running:
                maxReasonableSpeed = 15.0    // 约54km/h，极限短跑
            case .cycling:
                maxReasonableSpeed = 30.0    // 约108km/h
            case .driving:
                maxReasonableSpeed = 70.0    // 约252km/h
            case .other:
                maxReasonableSpeed = 50.0    // 约180km/h（地铁最高速度）
            }
            
            if timeDiff > 0 {
                let impliedSpeed = distance / timeDiff
                if impliedSpeed > maxReasonableSpeed {
                    BUDLog("Location rejected: implied speed \(impliedSpeed) m/s exceeds max \(maxReasonableSpeed) m/s")
                    return false
                }
            }
        }
        
        return true
    }
    
    /// 自适应调整精度阈值
    private func adaptAccuracyThreshold() {
        // 逐步放宽精度阈值，但不超过最大值
        let maxThreshold: Double = 1000.0 // 最大1000米
        let increment: Double = 50.0
        
        if dynamicAccuracyThreshold < maxThreshold {
            dynamicAccuracyThreshold = min(dynamicAccuracyThreshold + increment, maxThreshold)
            BUDLog("Adapted accuracy threshold to: \(dynamicAccuracyThreshold)m")
        }
        
        // 重置计数
        invalidLocationCount = 0
    }
    
    // MARK: - Private Methods - 速度计算
    
    /// 更新速度（综合GPS速度和计算速度）
    private func updateSpeed(with location: CLLocation) {
        var calculatedSpeed: Double = 0
        
        // 方法1：使用GPS速度（如果可用且有效）
        let gpsSpeed = location.speed
        let isGpsSpeedValid = gpsSpeed >= 0 && location.speedAccuracy >= 0 && location.speedAccuracy < 5.0
        
        // 方法2：通过位置变化计算速度
        if let lastLocation = locationHistory.last {
            let distance = location.distance(from: lastLocation)
            let timeDiff = location.timestamp.timeIntervalSince(lastLocation.timestamp)
            
            if timeDiff > 0 && timeDiff < 30 { // 30秒内的数据才有效
                calculatedSpeed = distance / timeDiff
            }
        }
        
        // 综合判断使用哪个速度
        var rawSpeed: Double
        if isGpsSpeedValid && gpsSpeed > 0 {
            // GPS速度有效，使用GPS速度
            rawSpeed = gpsSpeed
        } else if calculatedSpeed > 0 {
            // GPS速度无效，使用计算速度
            rawSpeed = calculatedSpeed
        } else {
            // 都无效，保持当前速度但逐渐衰减
            rawSpeed = smoothedSpeed * 0.9
        }
        
        // 应用指数移动平均平滑
        let alpha = activityType.speedSmoothingFactor
        smoothedSpeed = alpha * smoothedSpeed + (1 - alpha) * rawSpeed
        
        // 更新发布的速度值
        currentSpeed = max(0, smoothedSpeed)
    }
    
    /// 从历史位置更新速度（用于精度不佳时）
    private func updateSpeedFromHistory() {
        guard locationHistory.count >= 2 else { return }
        
        // 使用最近两个点计算速度
        let recentLocations = locationHistory.suffix(2)
        guard let first = recentLocations.first, let last = recentLocations.last else { return }
        
        let distance = last.distance(from: first)
        let timeDiff = last.timestamp.timeIntervalSince(first.timestamp)
        
        if timeDiff > 0 {
            let calculatedSpeed = distance / timeDiff
            
            // 平滑处理
            let alpha = activityType.speedSmoothingFactor
            smoothedSpeed = alpha * smoothedSpeed + (1 - alpha) * calculatedSpeed
            currentSpeed = max(0, smoothedSpeed)
        }
    }
    
    /// 更新位置历史
    private func updateLocationHistory(_ location: CLLocation) {
        locationHistory.append(location)
        
        // 保持历史队列大小
        if locationHistory.count > maxLocationHistoryCount {
            locationHistory.removeFirst()
        }
    }
    
    // MARK: - Private Methods - 轨迹记录
    
    private func recordTrackPoint(_ location: CLLocation) {
        // 确保有当前段
        if trackSegments.isEmpty {
            trackSegments = [[]]
        }
        
        let currentSegmentIndex = trackSegments.count - 1
        let minimumDistance = activityType.minimumRecordDistance
        
        // 检查与上一个点的距离
        if let lastLocation = lastRecordedLocation {
            let distance = location.distance(from: lastLocation)
            
            // 过滤过于密集的点（距离小于阈值则跳过）
            guard distance >= minimumDistance else { return }
            
            // 累加距离（只在同一段内累加，跨段不累加）
            if !trackSegments[currentSegmentIndex].isEmpty {
                totalDistance += distance
            }
        } else if currentSegmentIndex > 0 {
            // 新段的第一个点，检查与上一段最后一个点的距离
            if let previousSegment = trackSegments[safe: currentSegmentIndex - 1],
               let previousLastLocation = previousSegment.last {
                let distance = location.distance(from: previousLastLocation)
                
                // 如果距离太近，跳过这个点
                guard distance >= minimumDistance else { return }
            }
        }
        
        // 添加到当前段
        trackSegments[currentSegmentIndex].append(location)
        lastRecordedLocation = location
    }
}

extension Collection {
		subscript(safe index: Index) -> Element? {
				indices.contains(index) ? self[index] : nil
		}
}
