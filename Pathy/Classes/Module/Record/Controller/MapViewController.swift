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
    
    // MARK: - UI Components
    
    /// 地图视图
    private lazy var mapView: TrackingMapView = {
        let view = TrackingMapView()
        view.showsUserLocation = true
        view.onMapLoaded = { [weak self] in
            self?.handleMapLoaded()
        }
        return view
    }()
    
    /// 底部面板视图
    private lazy var bottomPanelView: MapBottomPanelHostingView = {
        let view = MapBottomPanelHostingView()
        view.tripName = viewModel.tripName
        view.useMiles = viewModel.useMiles
        view.onStart = { [weak self] in self?.handleStart() }
        view.onPause = { [weak self] in self?.handlePause() }
        view.onResume = { [weak self] in self?.handleResume() }
        view.onStop = { [weak self] in self?.handleStop() }
        view.onOpenSettings = { [weak self] in self?.handleOpenSettings() }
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
    
    // MARK: - Life Cycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupUI()
        setupBindings()
        requestLocationPermission()
    }
    
    // MARK: - Setup UI
    
    private func setupUI() {
        view.backgroundColor = .white
        
        // 添加地图视图
        view.addSubview(mapView)
        mapView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        // 添加底部面板
        view.addSubview(bottomPanelView)
        bottomPanelView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalTo(280 + kBottomSafeInset)
        }
        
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
    }
    
    // MARK: - Bindings
    
    private func setupBindings() {
        // 监听定位状态变化
        viewModel.$locationState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.bottomPanelView.locationState = state
                self?.updateLocationButtonState(state)
            }
            .store(in: &cancellables)
        
        // 监听追踪状态变化
        viewModel.$trackingState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.bottomPanelView.trackingState = state
                self?.updateBackButtonVisibility(state)
            }
            .store(in: &cancellables)
        
        // 监听时长变化
        viewModel.$duration
            .receive(on: DispatchQueue.main)
            .sink { [weak self] duration in
                self?.bottomPanelView.duration = duration
            }
            .store(in: &cancellables)
        
        // 监听距离变化
        viewModel.$distance
            .receive(on: DispatchQueue.main)
            .sink { [weak self] distance in
                self?.bottomPanelView.distance = distance
            }
            .store(in: &cancellables)
        
        // 监听平均速度变化
        viewModel.$averageSpeed
            .receive(on: DispatchQueue.main)
            .sink { [weak self] speed in
                self?.bottomPanelView.averageSpeed = speed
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
        
        // 显示完成提示或导出选项
        showTrackCompletedAlert()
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
    
    private func showTrackCompletedAlert() {
        let alert = UIAlertController(
            title: "Track Completed!",
            message: "Would you like to save or share your track?",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Export Image", style: .default) { [weak self] _ in
            self?.exportTrackImage()
        })
        
        alert.addAction(UIAlertAction(title: "Done", style: .cancel) { [weak self] _ in
            self?.viewModel.resetTracking()
        })
        
        present(alert, animated: true)
    }
    
    // MARK: - Export
    
    /// 导出轨迹图片
    private func exportTrackImage() {
        mapView.exportAsImage { [weak self] image in
            guard let image = image else {
                BUDLog("Failed to export track image")
                return
            }
            
            // 分享图片
            let activityVC = UIActivityViewController(
                activityItems: [image],
                applicationActivities: nil
            )
            
            self?.present(activityVC, animated: true)
        }
    }
}
