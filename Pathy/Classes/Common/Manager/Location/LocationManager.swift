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

    /// 该活动类型的合理速度上限（米/秒）：用于轨迹防瞬移与速度毛刺过滤
    var maxReasonableSpeed: Double {
        switch self {
        case .walking:
            return 10.0     // 约36km/h，快速奔跑
        case .running:
            return 15.0     // 约54km/h，极限短跑
        case .cycling:
            return 30.0     // 约108km/h
        case .driving:
            return 70.0     // 约252km/h
        case .other:
            return 50.0     // 约180km/h（地铁最高速度）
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

    /// 当前朝向（角度，正北为 0，顺时针增加）
    @Published private(set) var currentHeading: CLLocationDirection?
    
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

    /// 平滑后的速度
    private var smoothedSpeed: Double = 0
    
    /// 上次位置更新时间
    private var lastLocationUpdateTime: Date?
    
    /// 连续无效位置计数（用于自适应精度阈值）
    private var invalidLocationCount: Int = 0
    
    /// 当前动态精度阈值
    private var dynamicAccuracyThreshold: Double = 100.0

    /// 当前是否有可靠的设备罗盘朝向
    private var hasValidDeviceHeading: Bool = false

    /// 录制页面当前是否需要展示用户位置
    private var isCurrentLocationRequested: Bool = false

    /// 展示位置使用的最大实时数据年龄
    private let maximumLiveLocationAge: TimeInterval = 10

    /// 首次定位允许使用的最大缓存数据年龄
    private let maximumInitialCachedLocationAge: TimeInterval = 60
    
    // MARK: - Initialization
    
    private override init() {
        super.init()
        setupLocationManager()
        updateAuthorizationStatus()
        // 初始化不启动定位：单次定位由页面按需请求，持续定位仅在记录期间开启
    }
    
    // MARK: - Setup
    
    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = kCLDistanceFilterNone // 接收所有位置更新，在代码中过滤
        locationManager.headingFilter = 2
        // 后台定位仅在记录期间开启（见 startTracking/stopTracking），非记录状态退后台即停止定位
        locationManager.allowsBackgroundLocationUpdates = false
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
    
    /// 开始更新当前位置（非追踪模式，录制页可见期间使用，离开页面须调用 stopUpdatingCurrentLocation）
    func startUpdatingCurrentLocation() {
        isCurrentLocationRequested = true
        startCurrentLocationUpdatesIfPossible()
    }

    /// 停止更新当前位置（追踪中调用无效，追踪的定位由 stopTracking 统一停止）
    func stopUpdatingCurrentLocation() {
        isCurrentLocationRequested = false
        locationManager.stopUpdatingHeading()

        guard !isTracking else { return }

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

        // 起点种子：当前位置若达到记录级标准（新鲜度 + 精度阈值）先入轨作为第一个点，
        // 避免等首个有效定位回调期间丢掉行程头段、起点标记偏离用户点 Start 的位置
        if let location = currentLocation, validateLocation(location) {
            recordTrackPoint(location)
        }

        // 仅记录期间允许后台持续定位
        locationManager.allowsBackgroundLocationUpdates = true
        startUpdatingHeadingIfAvailable()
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
        // 记录结束，关闭后台定位
        locationManager.allowsBackgroundLocationUpdates = false
        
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
        lastLocationUpdateTime = nil
        invalidLocationCount = 0
        dynamicAccuracyThreshold = activityType.accuracyThreshold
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
    
}

// MARK: - CLLocationManagerDelegate

extension LocationManager: CLLocationManagerDelegate {
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        updateAuthorizationStatus()
        BUDLog("Location authorization changed: \(authorizationStatus)")

        switch authorizationStatus {
        case .authorized:
            if isCurrentLocationRequested {
                startCurrentLocationUpdatesIfPossible()
            }
        case .denied, .restricted:
            manager.stopUpdatingLocation()
            manager.stopUpdatingHeading()
        case .notDetermined:
            break
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }

        // 展示用当前位置（居中/蓝点）只要求新鲜度，不受记录级精度阈值限制——
        // 否则精确位置关闭或 GPS 精度差时 currentLocation 永远为空，定位按钮与首次居中全部失效
        let age = abs(Date().timeIntervalSince(location.timestamp))
        let isLiveLocation = age < maximumLiveLocationAge
        let isUsableInitialCache = currentLocation == nil
            && age < maximumInitialCachedLocationAge
        if location.horizontalAccuracy >= 0,
           isLiveLocation || isUsableInitialCache {
            currentLocation = location
            if isLiveLocation {
                updateHeadingFromCourseIfNeeded(location)
            }
        }

        // 检查位置有效性（使用动态精度阈值）——仅用于速度计算与轨迹记录
        let isValidLocation = validateLocation(location)

        if isValidLocation {
            // 重置无效位置计数
            invalidLocationCount = 0

            // 计算并更新速度
            updateSpeed(with: location)

            // 如果正在追踪，记录轨迹
            if isTracking && !isPaused {
                recordTrackPoint(location)
            }
        } else {
            // 增加无效位置计数
            invalidLocationCount += 1

            // 自适应调整精度阈值：如果连续收到多个无效位置，放宽阈值
            if invalidLocationCount >= 5 {
                adaptAccuracyThreshold()
            }

            // 位置无效拿不到可信速度，让展示速度平滑回落而不是冻在最后的值
            if isTracking && !isPaused {
                decaySpeed()
            }
        }
        
        lastLocationUpdateTime = Date()
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if let locationError = error as? CLError {
            switch locationError.code {
            case .locationUnknown:
                // Core Location 会继续尝试定位，等待下一次位置更新即可。
                return
            case .headingFailure:
                hasValidDeviceHeading = false
                if let currentLocation {
                    updateHeadingFromCourseIfNeeded(currentLocation)
                }
                return
            case .denied:
                manager.stopUpdatingLocation()
                manager.stopUpdatingHeading()
                updateAuthorizationStatus()
                logLocationError(error)
                return
            default:
                break
            }
        }

        logLocationError(error)

        // 位置获取失败拿不到可信速度，让展示速度平滑回落
        if isTracking && !isPaused {
            decaySpeed()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard newHeading.headingAccuracy >= 0 else {
            hasValidDeviceHeading = false
            if let currentLocation {
                updateHeadingFromCourseIfNeeded(currentLocation)
            }
            return
        }

        let heading = newHeading.trueHeading >= 0
            ? newHeading.trueHeading
            : newHeading.magneticHeading
        guard heading >= 0 else { return }

        hasValidDeviceHeading = true
        currentHeading = normalizedHeading(heading)
    }
    
    // MARK: - Private Methods - 位置验证

    private func startCurrentLocationUpdatesIfPossible() {
        updateAuthorizationStatus()

        guard authorizationStatus.isAuthorized else {
            BUDLog("Location not authorized, cannot update location")
            return
        }

        startUpdatingHeadingIfAvailable()

        // 追踪中持续定位已开启，无需重复开启
        guard !isTracking else { return }

        locationManager.startUpdatingLocation()
        BUDLog("Started updating current location")
    }

    private func startUpdatingHeadingIfAvailable() {
        guard CLLocationManager.headingAvailable() else {
            hasValidDeviceHeading = false
            return
        }

        locationManager.startUpdatingHeading()
    }

    private func updateHeadingFromCourseIfNeeded(_ location: CLLocation) {
        guard !hasValidDeviceHeading, location.course >= 0 else { return }
        currentHeading = normalizedHeading(location.course)
    }

    private func normalizedHeading(_ heading: CLLocationDirection) -> CLLocationDirection {
        let normalized = heading.truncatingRemainder(dividingBy: 360)
        return normalized >= 0 ? normalized : normalized + 360
    }

    private func logLocationError(_ error: Error) {
        let locationError = error as NSError
        BUDLog(
            "Location manager error: domain=\(locationError.domain), "
                + "code=\(locationError.code), "
                + "authorization=\(locationManager.authorizationStatus.rawValue), "
                + "description=\(locationError.localizedDescription)"
        )
    }
    
    /// 验证位置是否有效
    private func validateLocation(_ location: CLLocation) -> Bool {
        // 基本有效性检查
        guard location.horizontalAccuracy >= 0 else { return false }
        
        // 使用动态精度阈值
        guard location.horizontalAccuracy <= dynamicAccuracyThreshold else { return false }
        
        // 检查位置时间戳（过滤过旧的位置）
        let age = Date().timeIntervalSince(location.timestamp)
        guard age < 10.0 else { return false } // 10秒内的位置数据
        
        // 检查位置是否合理（防止跳点）：按活动类型的合理速度上限防瞬移
        if let lastLocation = lastRecordedLocation {
            let distance = location.distance(from: lastLocation)
            let timeDiff = location.timestamp.timeIntervalSince(lastLocation.timestamp)

            if timeDiff > 0 {
                let impliedSpeed = distance / timeDiff
                if impliedSpeed > activityType.maxReasonableSpeed {
                    BUDLog("Location rejected: implied speed \(impliedSpeed) m/s exceeds max \(activityType.maxReasonableSpeed) m/s")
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
    
    /// 更新速度：只信芯片的多普勒测速（`CLLocation.speed`），无效就衰减。
    ///
    /// 不做两点坐标相除的位移测速——坐标相除会放大定位误差
    /// （几十米抖动 ÷ 1 秒 = 上百 km/h 的假速度），多普勒测速不经过坐标，没有这个问题。
    /// 毛刺样本丢弃走衰减分支，不做 clamp——毛刺不该以任何权重进入平滑
    private func updateSpeed(with location: CLLocation) {
        let gpsSpeed = location.speed
        #if targetEnvironment(simulator)
        // 模拟器的定位模拟（simctl location --speed）给出精确 speed 但 speedAccuracy 恒为 -1，
        // 跳过精度校验，否则模拟器上速度永远是 0，没法验证
        let hasReliableSpeedAccuracy = true
        #else
        let hasReliableSpeedAccuracy = location.speedAccuracy >= 0 && location.speedAccuracy < 5.0
        #endif
        let isGpsSpeedValid = gpsSpeed >= 0
            && hasReliableSpeedAccuracy
            && gpsSpeed <= activityType.maxReasonableSpeed

        guard isGpsSpeedValid else {
            decaySpeed()
            return
        }

        // 应用指数移动平均平滑
        let alpha = activityType.speedSmoothingFactor
        smoothedSpeed = alpha * smoothedSpeed + (1 - alpha) * gpsSpeed
        currentSpeed = max(0, smoothedSpeed)
    }

    /// 拿不到可信速度时让展示速度平滑回落（每次约 -10%），而不是冻在最后的值
    private func decaySpeed() {
        smoothedSpeed *= 0.9
        currentSpeed = max(0, smoothedSpeed)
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
