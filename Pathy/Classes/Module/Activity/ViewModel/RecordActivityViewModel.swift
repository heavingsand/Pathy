//
//  RecordActivityViewModel.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import Foundation
import Combine
import CoreLocation
import Defaults

/// 地图页面的ViewModel - 管理追踪状态、统计数据
final class RecordActivityViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    /// 追踪状态
    @Published private(set) var trackingState: TrackingState = .idle
    
    /// 定位服务状态
    @Published private(set) var locationState: LocationServiceState = .checking
    
    /// 追踪时长（秒）
    @Published private(set) var duration: TimeInterval = 0
    
    /// 总距离（米）
    @Published private(set) var distance: Double = 0
    
    /// 平均速度（米/秒）
    @Published private(set) var averageSpeed: Double = 0
    
    /// 当前速度（米/秒）- 实时速度
    @Published private(set) var currentSpeed: Double = 0
    
    /// 当前位置
    @Published private(set) var currentLocation: CLLocation?

    /// 当前朝向（角度，正北为 0，顺时针增加）
    @Published private(set) var currentHeading: CLLocationDirection?
    
    /// 轨迹段
    @Published private(set) var trackSegments: [[CLLocation]] = []

    // MARK: - Properties

    /// 开始录制的时刻（创建活动时作为 startTime 上传）
    private(set) var startDate: Date?

    /// 计时锚点 = 等效开始时刻（已扣除累计暂停时长）
    ///
    /// 时长由锚点与当前墙上时钟推导，而非定时器累加，App 被短暂挂起也不会少计时；
    /// 同一个锚点交给 Live Activity 的 `Text(timerInterval:pauseTime:)` 由系统自绘跳动计时，
    /// 保证灵动岛与计时页显示完全一致。
    private(set) var timerAnchor: Date?

    /// 暂停时刻；nil = 行驶中
    private(set) var pausedAt: Date?

    /// 行程名称（根据当前时间自动生成）
    var tripName: String {
        return Self.generateTripName()
    }
    
    /// 是否使用英里
	private(set) lazy var useMiles: Bool = Defaults[.user]?.speedUnit != .kmh
    
    /// 当前活动类型
    var activityType: ActivityType {
        get { locationManager.activityType }
        set { locationManager.setActivityType(newValue) }
    }
    
    // MARK: - Static Methods
    
    /// 根据指定时间（默认当前）所在时段生成行程名称
    static func generateTripName(for date: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        
        switch hour {
        case 5...7:
            return "Early morning drive"
        case 8...10:
            return "Morning drive"
        case 11...13:
            return "Midday drive"
        case 14...16:
            return "Afternoon drive"
        case 17...18:
            return "Evening drive"
        case 19...21:
            return "Night drive"
        case 22...23:
            return "Late night drive"
        default: // 0...4
            return "Midnight drive"
        }
    }
    
    /// 定位管理器
    private let locationManager = LocationManager.shared

    /// 灵动岛 / 锁屏卡片
    private let liveActivity = RecordTripLiveActivityService()

    /// 计时器（仅作为刷新节拍，时间来源是 timerAnchor）
    private var timer: Timer?
    
    /// 订阅存储
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Initialization
    
    init() {
        setupBindings()
    }
    
    deinit {
        stopTimer()
    }
    
    // MARK: - Setup
    
    private func setupBindings() {
        // 监听定位授权状态变化
        locationManager.$authorizationStatus
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                self?.updateLocationState(from: status)
            }
            .store(in: &cancellables)
        
        // 监听当前位置变化
        locationManager.$currentLocation
            .receive(on: DispatchQueue.main)
            .sink { [weak self] location in
                self?.currentLocation = location
            }
            .store(in: &cancellables)

        // 监听设备朝向（罗盘优先，移动方向兜底）
        locationManager.$currentHeading
            .receive(on: DispatchQueue.main)
            .sink { [weak self] heading in
                self?.currentHeading = heading
            }
            .store(in: &cancellables)
        
        // 监听追踪距离变化
        locationManager.$totalDistance
            .receive(on: DispatchQueue.main)
            .sink { [weak self] distance in
                self?.distance = distance
            }
            .store(in: &cancellables)
        
        // 监听轨迹段变化
        locationManager.$trackSegments
            .receive(on: DispatchQueue.main)
            .sink { [weak self] segments in
                self?.trackSegments = segments
            }
            .store(in: &cancellables)
        
        // 监听实时速度变化
        locationManager.$currentSpeed
            .receive(on: DispatchQueue.main)
            .sink { [weak self] speed in
                self?.currentSpeed = speed
            }
            .store(in: &cancellables)
    }
    
    private func updateLocationState(from status: LocationAuthorizationStatus) {
        switch status {
        case .notDetermined:
            locationState = .checking
        case .authorized:
            locationState = .available
        case .denied:
            locationState = .denied
        case .restricted:
            locationState = .disabled
        }
    }
    
    // MARK: - Public Methods - 权限
    
    /// 请求定位权限
    func requestLocationPermission() {
        locationManager.requestAuthorization()
    }
    
    /// 打开系统设置
    func openSettings() {
        locationManager.openSettings()
    }

    /// 开始更新当前位置（录制页可见期间调用，避免 VC 直接依赖 LocationManager）
    func startUpdatingCurrentLocation() {
        locationManager.startUpdatingCurrentLocation()
    }

    /// 停止更新当前位置（离开录制页/退后台时调用，追踪中由 LocationManager 内部忽略）
    func stopUpdatingCurrentLocation() {
        locationManager.stopUpdatingCurrentLocation()
    }
    
    // MARK: - Public Methods - 追踪控制
    
    /// 开始追踪
    func startTracking() {
        guard locationState.isAvailable else {
            BUDLog("Cannot start tracking: location not available")
            return
        }
        
        // 重置数据
        duration = 0
        distance = 0
        averageSpeed = 0
        startDate = Date()
        timerAnchor = startDate
        pausedAt = nil

        // 按用户选择的载具类型调校定位参数（记录点间距/精度阈值/速度平滑）
        #if DEBUG
        // DEBUG：优先用设置页调试项覆盖的活动类型（如步行实测选 walking），未覆盖则跟随用户设置
        let debugOverride = Defaults[.debugActivityTypeOverride].flatMap(ActivityType.init(rawValue:))
        locationManager.setActivityType(debugOverride ?? Defaults[.user]?.vehicleType?.activityType ?? .driving)
        #else
        locationManager.setActivityType(Defaults[.user]?.vehicleType?.activityType ?? .driving)
        #endif

        // 开始定位追踪
        locationManager.startTracking()
        
        // 更新状态
        trackingState = .tracking
        
        // 启动计时器
        startTimer()

        // 开始记录即展示灵动岛 / 锁屏卡片
        if let timerAnchor {
            liveActivity.start(tripName: tripName, timerAnchor: timerAnchor, useMiles: useMiles)
        }

        BUDLog("Tracking started")
    }

    /// 暂停追踪
    func pauseTracking() {
        guard trackingState == .tracking else { return }

        locationManager.pauseTracking()
        trackingState = .paused

        // 冻结计时（锚点保持不变，数值由 pausedAt 截断）
        pausedAt = Date()
        refreshDuration()

        // 停止计时器
        stopTimer()

        // 立即切到 Paused 态，不等限流
        pushLiveActivityUpdate(force: true)

        BUDLog("Tracking paused")
    }

    /// 恢复追踪
    func resumeTracking() {
        guard trackingState == .paused else { return }

        locationManager.resumeTracking()
        trackingState = .tracking

        // 锚点回退已累计时长，等效于把暂停这段从计时里剔除
        timerAnchor = Date().addingTimeInterval(-duration)
        pausedAt = nil

        // 重新启动计时器
        startTimer()

        // 立即切回行驶态并同步新锚点
        pushLiveActivityUpdate(force: true)

        BUDLog("Tracking resumed")
    }

    /// 停止追踪
    func stopTracking() {
        guard trackingState == .tracking || trackingState == .paused else { return }

        locationManager.stopTracking()
        trackingState = .stopped

        // 停止计时器
        stopTimer()

        // 按锚点算出最终时长与平均速度
        refreshDuration()

        endLiveActivity()

        BUDLog("Tracking stopped, duration: \(duration)s, distance: \(distance)m")
    }

    /// 重置追踪
    func resetTracking() {
        locationManager.resetTrackingData()
        trackingState = .idle
        duration = 0
        distance = 0
        averageSpeed = 0
        trackSegments = []
        startDate = nil
        timerAnchor = nil
        pausedAt = nil

        endLiveActivity()

        BUDLog("Tracking reset")
    }

    /// 立即结束灵动岛 / 锁屏卡片（幂等）
    func endLiveActivity() {
        liveActivity.end()
    }

    /// 回前台时立即对齐时长显示（记录进行中调用）
    ///
    /// 定时器在 App 被挂起期间可能漏拍，回来先按锚点补算一次，不用等下一个 tick。
    func refreshDurationIfNeeded() {
        guard trackingState.isActive else { return }
        refreshDuration()
    }

    // MARK: - Private Methods - 计时器

    private func startTimer() {
        stopTimer()

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.refreshDuration()
            self.pushLiveActivityUpdate()
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    /// 按计时锚点重算时长与平均速度
    private func refreshDuration() {
        guard let timerAnchor else { return }
        duration = max(0, (pausedAt ?? Date()).timeIntervalSince(timerAnchor))
        if duration > 0 {
            averageSpeed = distance / duration
        }
    }

    /// 把最新数据推给灵动岛（时间由系统自绘，这里只推距离与实时速度）
    private func pushLiveActivityUpdate(force: Bool = false) {
        guard let timerAnchor else { return }
        liveActivity.update(
            timerAnchor: timerAnchor,
            pausedAt: pausedAt,
            distance: distance,
            currentSpeed: currentSpeed,
            force: force
        )
    }

    // MARK: - Public Methods - 数据获取
    
    /// 获取所有轨迹点
    func getAllTrackPoints() -> [CLLocation] {
        return trackSegments.flatMap { $0 }
    }
    
    /// 是否有轨迹数据
    var hasTrackData: Bool {
        return !trackSegments.flatMap { $0 }.isEmpty
    }
    
    #if DEBUG
    // MARK: - Debug Methods
    
    /// 设置测试轨迹数据（仅用于测试）
    func setTestTrackSegments(_ segments: [[CLLocation]]) {
        self.trackSegments = segments
        
        // 计算测试轨迹的总距离
        var totalDistance: Double = 0
        for segment in segments {
            for i in 1..<segment.count {
                totalDistance += segment[i - 1].distance(from: segment[i])
            }
        }
        self.distance = totalDistance
        
        // 设置一个模拟时长
        self.duration = totalDistance / 10.0 // 假设平均10米/秒
        self.averageSpeed = duration > 0 ? distance / duration : 0
        
        // 更新状态为已停止（方便测试导出）
        self.trackingState = .stopped
    }
    #endif
}

// MARK: - VehicleType 映射

extension VehicleType {

    /// 映射到定位活动类型（用于按载具调校 GPS 记录点间距、精度阈值与速度平滑参数）
    var activityType: ActivityType {
        switch self {
        case .car:       return .driving
        case .motorbike: return .driving
        }
    }
}

// MARK: - 活动类型调试覆盖

nonisolated extension Defaults.Keys {

    /// DEBUG：录制活动类型覆盖（存 ActivityType.rawValue；nil = 跟随用户设置的载具类型）
    static let debugActivityTypeOverride = Key<Int?>.init("debugActivityTypeOverride")

    /// DEBUG：保存 Activity 时使用 mock 轨迹（轨迹/时长/距离全部 mock，无法实测真实轨迹时用）
    static let debugMockActivitySave = Key<Bool>("debugMockActivitySave", default: false)

    /// DEBUG：Map 页热力图使用 mock 的 100 条轨迹（验证「越走越深」叠加效果）
    static let debugMockHeatmapTracks = Key<Bool>("debugMockHeatmapTracks", default: false)
}

extension ActivityType {

    /// 显示名（设置页调试项使用）
    var displayName: String {
        switch self {
        case .walking:  return "Walking"
        case .running:  return "Running"
        case .cycling:  return "Cycling"
        case .driving:  return "Driving"
        case .other:    return "Other"
        }
    }
}
