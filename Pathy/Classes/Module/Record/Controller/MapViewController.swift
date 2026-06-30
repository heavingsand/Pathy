//
//  MapViewController.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import SnapKit
import Combine
import CoreLocation

/// 地图追踪页面 - 显示地图、轨迹、统计数据和控制按钮
final class MapViewController: BaseViewController {
    
    // MARK: - Properties
    
    /// 视图模型
    private let viewModel = MapViewModel()
    
    /// 订阅存储
    private var cancellables = Set<AnyCancellable>()
    
    /// 是否已完成初始定位
    private var hasInitialLocationCentered = false
    
    /// 上一次的定位状态（用于检测权限变化）
    private var previousLocationState: LocationServiceState = .checking
    
    // MARK: - Life Cycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupUI()
        setupBindings()
        setupNotifications()
        requestLocationPermission()
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    // MARK: - Setup UI
    
    private func setupUI() {
        view.backgroundColor = .white
        
        // 添加地图视图
        view.addSubview(mapView)
        mapView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        // 添加底部数据视图与控制视图（数据视图在下层，控制视图在上层）
        view.addSubview(statsView)
        view.addSubview(controlView)

        controlView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
        }
        statsView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(14)
            make.trailing.equalToSuperview().offset(-14)
            make.bottom.equalTo(controlView.snp.top).offset(-15)
        }
        
        #if DEBUG
        // 添加返回按钮
        view.addSubview(backButton)
        backButton.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(12)
            make.leading.equalToSuperview().offset(16)
            make.width.height.equalTo(40)
        }
        
        // 添加定位按钮
        view.addSubview(locationButton)
        locationButton.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(12)
            make.trailing.equalToSuperview().offset(-16)
            make.width.height.equalTo(40)
        }
        
        // 添加测试按钮（仅DEBUG模式，悬浮在最顶层）
        view.addSubview(testButton)
        testButton.snp.makeConstraints { make in
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-300)
            make.trailing.equalToSuperview().offset(-16)
            make.width.height.equalTo(40)
        }
        // 确保测试按钮始终在最顶层
        view.bringSubviewToFront(testButton)
        #endif
    }
    
    /// 开始/结束记录时更新两视图布局（数据视图放大全屏、控制视图高度自适应）
    private func updateRecordingLayout(for state: TrackingState) {
        let isTracking = state.isActive
        
        UIView.animate(withDuration: 0.3) {
            // 追踪时隐藏地图，显示全屏统计
            self.mapView.alpha = isTracking ? 0 : 1
            // 数据视图：紧凑卡片 ↔ 全屏；控制视图高度由 intrinsicContentSize 自适应
            self.statsView.mode = isTracking ? .expanded : .compact
            self.statsView.snp.remakeConstraints { make in
                if isTracking {
                    make.top.leading.trailing.equalToSuperview()
                    make.bottom.equalTo(self.controlView.snp.top)
                } else {
                    make.leading.equalToSuperview().offset(14)
                    make.trailing.equalToSuperview().offset(-14)
                    make.bottom.equalTo(self.controlView.snp.top).offset(-15)
                }
            }
            
            // 隐藏/显示导航按钮
            self.backButton.alpha = isTracking ? 0 : 1
            self.locationButton.alpha = isTracking ? 0 : 1
            
            // 测试按钮始终可见，不隐藏
            
            self.view.layoutIfNeeded()
            
            #if DEBUG
            // 确保测试按钮始终在最顶层
            self.view.bringSubviewToFront(self.testButton)
            #endif
        }
    }
    
    // MARK: - Bindings
    
    private func setupBindings() {
        // 监听定位状态变化
        viewModel.$locationState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self = self else { return }
                self.statsView.locationState = state
                self.controlView.locationState = state
                self.updateLocationButtonState(state)
                
                // 检测是否从未授权变为已授权
                if state == .available && self.previousLocationState != .available {
                    BUDLog("Location permission granted, refreshing map location")
                    // 权限刚授予，刷新地图位置显示
                    self.hasInitialLocationCentered = false
                    self.mapView.refreshUserLocation()
                }
                self.previousLocationState = state
            }
            .store(in: &cancellables)
        
        // 监听追踪状态变化
        viewModel.$trackingState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.controlView.state = state
                self?.updateBackButtonVisibility(state)
                self?.updateRecordingLayout(for: state)
            }
            .store(in: &cancellables)
        
        // 监听时长变化
        viewModel.$duration
            .receive(on: DispatchQueue.main)
            .sink { [weak self] duration in
                self?.statsView.duration = duration
            }
            .store(in: &cancellables)
        
        // 监听距离变化
        viewModel.$distance
            .receive(on: DispatchQueue.main)
            .sink { [weak self] distance in
                self?.statsView.distance = distance
            }
            .store(in: &cancellables)
        
        // 监听平均速度变化
        viewModel.$averageSpeed
            .receive(on: DispatchQueue.main)
            .sink { [weak self] speed in
                self?.statsView.averageSpeed = speed
            }
            .store(in: &cancellables)
        
        // 监听实时速度变化（预留给下一版 UI 使用）
        viewModel.$currentSpeed
            .receive(on: DispatchQueue.main)
            .sink { speed in
                // 下一版在 UI 上显示实时速度
                BUDLog("Current speed: \(speed) m/s")
            }
            .store(in: &cancellables)
        
        // 监听当前位置变化
        viewModel.$currentLocation
            .receive(on: DispatchQueue.main)
            .sink { [weak self] location in
                guard let location = location else { return }
                self?.handleLocationUpdate(location)
            }
            .store(in: &cancellables)
        
        // 监听轨迹段变化
        viewModel.$trackSegments
            .receive(on: DispatchQueue.main)
            .sink { [weak self] segments in
                self?.mapView.updateTrack(segments: segments, animated: false)
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Permission
    
    private func requestLocationPermission() {
        viewModel.requestLocationPermission()
    }
    
    // MARK: - Notifications
    
    private func setupNotifications() {
        // 监听 App 从后台回到前台
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }
    
    @objc private func handleAppWillEnterForeground() {
        BUDLog("App will enter foreground, checking location permission")
        
        // 重新检查权限状态并请求位置
        if viewModel.locationState.isAvailable {
            // 已有权限，请求位置更新
            LocationManager.shared.startUpdatingCurrentLocation()
            
            // 刷新地图的用户位置显示
            mapView.refreshUserLocation()
            
            // 如果当前有位置，居中到用户位置
            if let location = viewModel.currentLocation {
                mapView.centerTo(location.coordinate, animated: true)
            } else {
                // 没有位置，重置标记以便下次位置更新时居中
                hasInitialLocationCentered = false
            }
        }
    }
    
    // MARK: - Actions
    
    @objc private func handleBackTapped() {
        // 如果正在追踪，先询问是否停止
        if viewModel.trackingState == .tracking || viewModel.trackingState == .paused {
            showStopConfirmAlert()
        } else {
            navigationController?.popViewController(animated: true)
        }
    }
    
    @objc private func handleLocationTapped() {
        if viewModel.locationState.isAvailable {
            mapView.centerToUserLocation()
        } else {
            // 定位不可用时，打开设置
            viewModel.openSettings()
        }
    }
    
    
    
    private func handleStart() {
        viewModel.startTracking()
        
        // 居中到用户位置
        mapView.centerToUserLocation()
    }
    
    private func handlePause() {
        viewModel.pauseTracking()
        
        // 开始新的轨迹段
        mapView.startNewSegment()
    }
    
    private func handleResume() {
        viewModel.resumeTracking()
    }
    
    private func handleStop() {
        viewModel.stopTracking()
        
        // 缩放到完整轨迹
        mapView.zoomToFitTrack()
        
        // 导出轨迹图片并跳转到保存页面
        navigateToSaveActivity()
    }
    
    // MARK: - Private Methods
    
    private func handleLocationUpdate(_ location: CLLocation) {
        // 如果正在追踪，添加点到地图
        if viewModel.trackingState == .tracking {
            mapView.appendPoint(location.coordinate)
        }
        
        // 首次获取位置时，居中地图（只执行一次）
        if !hasInitialLocationCentered && viewModel.trackingState == .idle {
            hasInitialLocationCentered = true
            mapView.centerTo(location.coordinate, zoom: 15, animated: true)
        }
    }
    
    /// 地图加载完成后的处理
    private func handleMapLoaded() {
        BUDLog("Map loaded")
        
        // 如果还没有居中过，且有当前位置，则居中到当前位置
        if !hasInitialLocationCentered, let location = viewModel.currentLocation {
            hasInitialLocationCentered = true
            mapView.centerTo(location.coordinate, zoom: 15, animated: true)
        }
    }
    
    /// 处理打开设置
    private func handleOpenSettings() {
        viewModel.openSettings()
    }
    
    private func updateLocationButtonState(_ state: LocationServiceState) {
        switch state {
        case .available:
            locationButton.tintColor = UIColor(hexString: "#6366F1")
            locationButton.alpha = 1.0
        case .denied, .disabled:
            locationButton.tintColor = UIColor(hexString: "#EF4444")
            locationButton.alpha = 0.8
        case .checking:
            locationButton.tintColor = .gray
            locationButton.alpha = 0.6
        }
    }
    
    private func updateBackButtonVisibility(_ state: TrackingState) {
        // 追踪中时隐藏返回按钮
        let shouldHide = state == .tracking
        UIView.animate(withDuration: 0.2) {
            self.backButton.alpha = shouldHide ? 0 : 1
        }
    }
    
    // MARK: - Navigation
    
    /// 跳转到保存活动页面
    private func navigateToSaveActivity() {
        // 创建活动数据
        let activityData = ActivityData(
            duration: viewModel.duration,
            distance: viewModel.distance,
            averageSpeed: viewModel.averageSpeed,
            trackSegments: viewModel.trackSegments,
            useMiles: viewModel.useMiles,
            tripName: viewModel.tripName
        )
        
        // 跳转到保存页面，传入图片导出闭包
        let saveVC = SaveActivityViewController(activityData: activityData) { [weak self] completion in
					self?.mapView
						.exportSquareImage(
							sideLength: UIScreen.main.bounds.width,
							completion: completion
						)
        }
        saveVC.onSaveSuccess = { [weak self] in
            self?.viewModel.resetTracking()
        }
        
        navigationController?.pushViewController(saveVC, animated: true)
    }
    
    // MARK: - Alerts
    
    private func showStopConfirmAlert() {
        let alert = UIAlertController(
            title: "Stop Tracking?",
            message: "Are you sure you want to stop tracking? Your progress will be saved.",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Stop & Exit", style: .destructive) { [weak self] _ in
            self?.viewModel.stopTracking()
            self?.navigationController?.popViewController(animated: true)
        })
        
        present(alert, animated: true)
    }
    
    // MARK: - Lazyload
    
    /// 地图视图
    private lazy var mapView: TrackingMapView = {
        let view = TrackingMapView()
        view.showsUserLocation = true
        view.onMapLoaded = { [weak self] in
            self?.handleMapLoaded()
        }
        return view
    }()
    
    /// 数据记录视图（顶部）
    private lazy var statsView: ActivityRecordingStatsView = {
        let view = ActivityRecordingStatsView()
        view.mode = .compact
        view.tripName = viewModel.tripName
        view.useMiles = viewModel.useMiles
        view.onOpenSettings = { [weak self] in self?.handleOpenSettings() }
        return view
    }()

    /// 控制视图（底部）
    private lazy var controlView: ActivityRecordingControlView = {
        let view = ActivityRecordingControlView()
        view.onStart = { [weak self] in self?.handleStart() }
        view.onPause = { [weak self] in self?.handlePause() }
        view.onResume = { [weak self] in self?.handleResume() }
        view.onStop = { [weak self] in self?.handleStop() }
        return view
    }()
    
    /// 返回按钮
    private lazy var backButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        button.tintColor = .darkGray
        button.backgroundColor = UIColor.white.withAlphaComponent(0.9)
        button.layer.cornerRadius = 20
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowRadius = 4
        button.layer.shadowOpacity = 0.1
        button.addTarget(self, action: #selector(handleBackTapped), for: .touchUpInside)
        return button
    }()
    
    /// 定位按钮
    private lazy var locationButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "location.fill"), for: .normal)
        button.tintColor = UIColor(hexString: "#6366F1")
        button.backgroundColor = UIColor.white.withAlphaComponent(0.9)
        button.layer.cornerRadius = 20
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowRadius = 4
        button.layer.shadowOpacity = 0.1
        button.addTarget(self, action: #selector(handleLocationTapped), for: .touchUpInside)
        return button
    }()
    
    #if DEBUG
    /// 测试按钮（仅DEBUG模式显示）
    private lazy var testButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "waveform.path.ecg"), for: .normal)
        button.tintColor = UIColor(hexString: "#FF680A")
        button.backgroundColor = UIColor.white.withAlphaComponent(0.9)
        button.layer.cornerRadius = 20
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowRadius = 4
        button.layer.shadowOpacity = 0.1
        button.addTarget(self, action: #selector(handleTestTapped), for: .touchUpInside)
        return button
    }()
    #endif
    
}

// MARK: - Testing

extension MapViewController {
    
    #if DEBUG
    @objc private func handleTestTapped() {
        // 生成测试路线
        let testSegments = mapView.generateTestTrack()
        
        // 显示测试路线
        mapView.updateTrack(segments: testSegments, animated: true)
        
        // 延迟确保路线渲染完成后导出
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self = self else { return }
            
            ToastView.showActivity()
            
            // 导出正方形图片
            self.mapView.exportSquareImage(sideLength:  UIScreen.main.bounds.width) { [weak self] image in
                guard let self = self else { return }
                
                // 计算测试数据
                var totalDistance: Double = 0
                for segment in testSegments {
                    for i in 1..<segment.count {
                        let from = CLLocation(latitude: segment[i-1].latitude, longitude: segment[i-1].longitude)
                        let to = CLLocation(latitude: segment[i].latitude, longitude: segment[i].longitude)
                        totalDistance += from.distance(from: to)
                    }
                }
                let duration = totalDistance / 10.0 // 假设平均10米/秒
                let averageSpeed = duration > 0 ? totalDistance / duration : 0
                
                // 保存图片
                var imageName = ""
                if let image = image {
                    imageName = ActivityRecord.saveTrackImage(image) ?? ""
                }
                
                // 创建活动记录
                let record = ActivityRecord(
                    title: self.viewModel.tripName,
                    notes: "Test track generated for debugging",
                    duration: duration,
                    distance: totalDistance,
                    averageSpeed: averageSpeed,
                    trackImageName: imageName,
                    trackSegments: testSegments
                )
                
                // 保存到数据库
                do {
                    try ActivityRecordService.shared.save(record)
                    BUDLog("Test activity saved successfully: \(record.id)")
                    ToastView.hidden()
                    ToastView.show(with: "Test track saved!")
                    
                    // 清除地图上的测试路线
                    self.mapView.clearTrack()
                } catch {
                    BUDLog("Failed to save test activity: \(error)")
                    ToastView.hidden()
                    ToastView.show(with: "Failed to save test track")
                }
            }
        }
    }
    #endif
    
}
