//
//  MapStatsCardView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import SwiftUI

// MARK: - 追踪状态枚举

/// 追踪状态
enum TrackingState {
    case idle           // 空闲状态（未开始）
    case tracking       // 追踪中
    case paused         // 已暂停
    case stopped        // 已停止（有数据）
    
    /// 是否可以开始
    var canStart: Bool {
        return self == .idle || self == .stopped
    }
    
    /// 是否正在运行
    var isRunning: Bool {
        return self == .tracking
    }
    
    /// 是否处于活动状态（追踪或暂停）
    var isActive: Bool {
        return self == .tracking || self == .paused
    }
}

// MARK: - 定位状态

/// 定位服务状态
enum LocationServiceState {
    case checking       // 检查中
    case available      // 可用
    case denied         // 被拒绝
    case disabled       // 未启用
    
    /// 是否可用
    var isAvailable: Bool {
        return self == .available
    }
}

// MARK: - 追踪统计视图（追踪中/暂停时的全屏统计）

/// 追踪中的统计显示视图 - 显示时间、距离、平均速度（垂直布局）
struct TrackingStatsView: View {
    
    // MARK: - Properties
    
    /// 追踪时间（秒）
    let duration: TimeInterval
    
    /// 距离（米）
    let distance: Double
    
    /// 平均速度（米/秒）
    let averageSpeed: Double
    
    /// 是否使用英里
    let useMiles: Bool
    
    // MARK: - Body
    
    var body: some View {
        VStack(spacing: 0) {
            // 时间 - 最大字体
            Text(formattedDuration)
                .font(.avenirHeavy(68))
                .foregroundColor(.black)
                .padding(.top, kNavigationBarHeight)
            
            Spacer()
            
            // 距离 - 中等大字体
            VStack(spacing: -20) {
                Text(formattedDistance)
                    .font(.avenirHeavy(118))
                    .foregroundColor(.black)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                
                Text(useMiles ? "Distance (mi)" : "Distance (km)")
                    .font(.avenirHeavy(20))
                    .foregroundColor(Color(hex: "#717171"))
            }
            
            Spacer()
            
            // 平均速度
            VStack(spacing: -20) {
                Text(formattedAverageSpeed)
                    .font(.avenirBlack(96))
                    .foregroundColor(.black)
                
                Text(useMiles ? "Avg. speed (mph)" : "Avg. speed (km/h)")
                    .font(.avenirHeavy(20))
                    .foregroundColor(Color(hex: "#717171"))
            }
            .padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity)
    }
    
    // MARK: - Formatted Values
    
    /// 格式化时长
    private var formattedDuration: String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        let seconds = Int(duration) % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
    
    /// 格式化距离
    private var formattedDistance: String {
        if useMiles {
            let miles = distance / 1609.34
            return String(format: "%.2f", miles)
        } else {
            let km = distance / 1000.0
            return String(format: "%.2f", km)
        }
    }
    
    /// 格式化平均速度
    private var formattedAverageSpeed: String {
        guard averageSpeed > 0 else { return "-.-" }
        
        if useMiles {
            let mph = averageSpeed * 2.237
            return String(format: "%.1f", mph)
        } else {
            let kmh = averageSpeed * 3.6
            return String(format: "%.1f", kmh)
        }
    }
}

// MARK: - 统计卡片视图

/// 地图统计卡片视图 - 显示行程名称、时间、距离、平均速度
struct MapStatsCardView: View {
    
    // MARK: - Properties
    
    /// 行程名称
    let tripName: String
    
    /// 定位服务状态
    let locationState: LocationServiceState
    
    /// 追踪时间（秒）
    let duration: TimeInterval
    
    /// 距离（米）
    let distance: Double
    
    /// 平均速度（米/秒）
    let averageSpeed: Double
    
    /// 是否使用英里
    let useMiles: Bool
    
    /// 打开设置回调（定位权限被拒绝时点击标题触发）
    var onOpenSettings: (() -> Void)?
    
    // MARK: - Body
    
    var body: some View {
        VStack(spacing: 16) {
            // 标题行
            titleRow
            
            // 统计数据行
            statsRow
        }
        .padding(.horizontal, 24)
        .padding(.top, 15)
        .padding(.bottom, 0) // 底部 padding 由 statsRow 内部控制
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white)
        )
        .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 3)
        .padding(.horizontal, 14)
    }
    
    // MARK: - Subviews
    
    /// 标题行
    private var titleRow: some View {
        Group {
            if locationState == .denied {
                Button(action: {
                    onOpenSettings?()
                }) {
                    Text("Location Services Off")
                        .font(.avenirMedium(16))
                        .foregroundColor(Color(hex: "#EF4444"))
                }
            } else {
                Text(tripName)
                    .font(.avenirMedium(16))
                    .foregroundColor(Color(hex: "#1F2937"))
            }
        }
    }
    
    /// 统计数据行
    private var statsRow: some View {
        // 使用底部对齐，确保所有 unit 在同一水平线
        HStack(alignment: .bottom, spacing: 16) {
            // 时间 - 左侧
            statItem(
                value: formattedDuration,
                valueSize: 20,
                unit: "Time"
            )
            
            // 距离 - 中心（大字体）
            statItem(
                value: formattedDistance,
                valueSize: 36,
                unit: useMiles ? "Distance (mi)" : "Distance (km)"
            )
            
            // 平均速度 - 右侧
            statItem(
                value: formattedAverageSpeed,
                valueSize: 20,
                unit: useMiles ? "Avg. speed (mph)" : "Avg. speed (km/h)"
            )
        }
        .padding(.bottom, 30) // 子标题距离父视图底部固定 30pt
    }
    
    /// 单个统计项 - value 和 unit 在 Y 轴居中对齐，unit 水平对齐
    private func statItem(value: String, valueSize: CGFloat, unit: String) -> some View {
        VStack(spacing: 0) { // 固定间距 4pt
            Text(value)
                .font(.avenirBlack(valueSize))
                .foregroundColor(.black)
                .multilineTextAlignment(.center)
            
            Text(unit)
                .font(.avenirMedium(10))
                .foregroundColor(.black)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity) // 三等分宽度
    }
    
    // MARK: - Formatted Values
    
    /// 格式化时长
    private var formattedDuration: String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        let seconds = Int(duration) % 60
        
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }
    
    /// 格式化距离
    private var formattedDistance: String {
        if useMiles {
            // 转换为英里 (1英里 = 1609.34米)
            let miles = distance / 1609.34
            return String(format: "%.2f", miles)
        } else {
            // 转换为公里
            let km = distance / 1000.0
            return String(format: "%.2f", km)
        }
    }
    
    /// 格式化平均速度
    private var formattedAverageSpeed: String {
        guard averageSpeed > 0 else { return "-.-" }
        
        if useMiles {
            // 转换为英里/小时 (米/秒 * 2.237 = 英里/小时)
            let mph = averageSpeed * 2.237
            return String(format: "%.1f", mph)
        } else {
            // 转换为公里/小时 (米/秒 * 3.6 = 公里/小时)
            let kmh = averageSpeed * 3.6
            return String(format: "%.1f", kmh)
        }
    }
}

// MARK: - Preview

#Preview {
    VStack {
        Spacer()
        
        MapStatsCardView(
            tripName: "Lunch Drive",
            locationState: .available,
            duration: 0,
            distance: 0,
            averageSpeed: 0,
            useMiles: true
        )
        
        MapStatsCardView(
            tripName: "Lunch Drive",
            locationState: .denied,
            duration: 3661,
            distance: 5230,
            averageSpeed: 8.5,
            useMiles: true
        )
        
        Spacer()
    }
    .background(Color.gray.opacity(0.2))
}

#Preview("Tracking Stats") {
    TrackingStatsView(
        duration: 0,
        distance: 0,
        averageSpeed: 0,
        useMiles: true
    )
    .background(Color.white)
}

