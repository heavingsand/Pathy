//
//  MapBottomPanelView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import SwiftUI
import UIKit

// MARK: - 底部面板 SwiftUI 视图

/// 地图底部面板视图 - 包含统计卡片和控制卡片
struct MapBottomPanelView: View {
    
    // MARK: - Properties
    
    /// 行程名称
    let tripName: String
    
    /// 定位服务状态
    let locationState: LocationServiceState
    
    /// 追踪状态
    let trackingState: TrackingState
    
    /// 追踪时间（秒）
    let duration: TimeInterval
    
    /// 距离（米）
    let distance: Double
    
    /// 平均速度（米/秒）
    let averageSpeed: Double
    
    /// 是否使用英里
    let useMiles: Bool
    
    /// 开始回调
    let onStart: () -> Void
    
    /// 暂停回调
    let onPause: () -> Void
    
    /// 恢复回调
    let onResume: () -> Void
    
    /// 停止回调
    let onStop: () -> Void
    
    /// 打开设置回调
    let onOpenSettings: () -> Void
    
    // MARK: - Body
    
    var body: some View {
        if trackingState.isActive {
            // 追踪中或暂停状态 - 不显示地图，只显示统计和控制
            trackingContent
        } else {
            // 空闲状态 - 显示统计卡片和控制卡片
            idleContent
        }
    }
    
    // MARK: - Idle Content
    
    /// 空闲状态内容
    private var idleContent: some View {
        VStack(spacing: 0) {
            Spacer()
            
            // 统计卡片
            MapStatsCardView(
                tripName: tripName,
                locationState: locationState,
                duration: duration,
                distance: distance,
                averageSpeed: averageSpeed,
                useMiles: useMiles,
                onOpenSettings: onOpenSettings
            )
            .padding(.bottom, 15)
            
            // 控制卡片
            MapControlCardView(
                trackingState: trackingState,
                locationState: locationState,
                onStart: onStart,
                onPause: onPause,
                onResume: onResume,
                onStop: onStop
            )
        }
    }
    
    // MARK: - Tracking Content
    
    /// 追踪中/暂停状态内容
    private var trackingContent: some View {
        VStack(spacing: 0) {
            // 全屏统计视图
            TrackingStatsView(
                duration: duration,
                distance: distance,
                averageSpeed: averageSpeed,
                useMiles: useMiles
            )
            
            Spacer()
            
            // 控制卡片
            MapControlCardView(
                trackingState: trackingState,
                locationState: locationState,
                onStart: onStart,
                onPause: onPause,
                onResume: onResume,
                onStop: onStop
            )
        }
        .background(Color.white)
    }
}

// MARK: - UIKit Hosting View

/// UIKit 包装的底部面板视图
final class MapBottomPanelHostingView: UIView {
    
    // MARK: - Properties
    
    private var hostingController: UIHostingController<MapBottomPanelView>?
    
    /// 行程名称
    var tripName: String = "Lunch Drive" {
        didSet { updateContent() }
    }
    
    /// 定位服务状态
    var locationState: LocationServiceState = .checking {
        didSet { updateContent() }
    }
    
    /// 追踪状态
    var trackingState: TrackingState = .idle {
        didSet { updateContent() }
    }
    
    /// 追踪时间（秒）
    var duration: TimeInterval = 0 {
        didSet { updateContent() }
    }
    
    /// 距离（米）
    var distance: Double = 0 {
        didSet { updateContent() }
    }
    
    /// 平均速度（米/秒）
    var averageSpeed: Double = 0 {
        didSet { updateContent() }
    }
    
    /// 是否使用英里
    var useMiles: Bool = true {
        didSet { updateContent() }
    }
    
    // MARK: - Callbacks
    
    /// 开始回调
    var onStart: (() -> Void)?
    
    /// 暂停回调
    var onPause: (() -> Void)?
    
    /// 恢复回调
    var onResume: (() -> Void)?
    
    /// 停止回调
    var onStop: (() -> Void)?
    
    /// 打开设置回调
    var onOpenSettings: (() -> Void)?
    
    // MARK: - Initialization
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupHostingView()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupHostingView()
    }
    
    // MARK: - Setup
    
    private func setupHostingView() {
        backgroundColor = .clear
        
        let contentView = createContentView()
        hostingController = UIHostingController(rootView: contentView)
        hostingController?.view.backgroundColor = .clear
        
        if let hostView = hostingController?.view {
            hostView.translatesAutoresizingMaskIntoConstraints = false
            addSubview(hostView)
            
            NSLayoutConstraint.activate([
                hostView.topAnchor.constraint(equalTo: topAnchor),
                hostView.leadingAnchor.constraint(equalTo: leadingAnchor),
                hostView.trailingAnchor.constraint(equalTo: trailingAnchor),
                hostView.bottomAnchor.constraint(equalTo: bottomAnchor)
            ])
        }
    }
    
    // MARK: - Private Methods
    
    private func createContentView() -> MapBottomPanelView {
        MapBottomPanelView(
            tripName: tripName,
            locationState: locationState,
            trackingState: trackingState,
            duration: duration,
            distance: distance,
            averageSpeed: averageSpeed,
            useMiles: useMiles,
            onStart: { [weak self] in self?.onStart?() },
            onPause: { [weak self] in self?.onPause?() },
            onResume: { [weak self] in self?.onResume?() },
            onStop: { [weak self] in self?.onStop?() },
            onOpenSettings: { [weak self] in self?.onOpenSettings?() }
        )
    }
    
    private func updateContent() {
        hostingController?.rootView = createContentView()
    }
    
    // MARK: - Public Methods
    
    /// 批量更新数据（减少多次刷新）
    func updateStats(duration: TimeInterval, distance: Double, averageSpeed: Double) {
        self.duration = duration
        self.distance = distance
        self.averageSpeed = averageSpeed
    }
}

// MARK: - Preview

#Preview {
    MapBottomPanelView(
        tripName: "Lunch Drive",
        locationState: .available,
        trackingState: .idle,
        duration: 0,
        distance: 0,
        averageSpeed: 0,
        useMiles: true,
        onStart: {},
        onPause: {},
        onResume: {},
        onStop: {},
        onOpenSettings: {}
    )
    .background(Color.gray.opacity(0.3))
}

