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
    
    // MARK: - Private Properties
    
    private let locationManager = CLLocationManager()
    
    /// 最小记录距离（米），用于过滤过于密集的点
    private let minimumRecordDistance: Double = 5.0
    
    /// 上一个有效位置点
    private var lastRecordedLocation: CLLocation?
    
    /// 是否暂停中
    private var isPaused: Bool = false
    
    /// 是否正在更新位置（非追踪模式）
    private var isUpdatingLocation: Bool = false
    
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
        locationManager.distanceFilter = 3.0 // 每移动3米更新一次
        locationManager.allowsBackgroundLocationUpdates = false // 可根据需求开启后台定位
        locationManager.pausesLocationUpdatesAutomatically = false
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
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            // 如果需要后台定位，可以请求始终权限
//             locationManager.requestAlwaysAuthorization()
            break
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
        
        locationManager.startUpdatingLocation()
        BUDLog("Location tracking started")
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
        lastRecordedLocation = nil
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
        updateAuthorizationStatus()
        BUDLog("Location authorization changed: \(authorizationStatus)")
        
        // 权限变更后，如果已授权则开始获取位置
        if authorizationStatus.isAuthorized {
            startUpdatingCurrentLocation()
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        
        // 过滤无效位置
        guard location.horizontalAccuracy >= 0,
              location.horizontalAccuracy < 100 else { // 精度阈值100米
            return
        }
        
        // 更新当前位置
        currentLocation = location
        currentSpeed = max(0, location.speed)
        
        // 如果正在追踪，记录轨迹
        if isTracking && !isPaused {
            recordTrackPoint(location)
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        BUDLog("Location manager error: \(error.localizedDescription)")
    }
    
    // MARK: - Private Methods
    
    private func recordTrackPoint(_ location: CLLocation) {
        // 确保有当前段
        if trackSegments.isEmpty {
            trackSegments = [[]]
        }
        
        let currentSegmentIndex = trackSegments.count - 1
        
        // 检查与上一个点的距离
        if let lastLocation = lastRecordedLocation {
            let distance = location.distance(from: lastLocation)
            
            // 过滤过于密集的点（距离小于阈值则跳过）
            guard distance >= minimumRecordDistance else { return }
            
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
                guard distance >= minimumRecordDistance else { return }
            }
        }
        
        // 添加到当前段
        trackSegments[currentSegmentIndex].append(location)
        lastRecordedLocation = location
    }
}

