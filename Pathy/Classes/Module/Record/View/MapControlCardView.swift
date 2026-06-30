//
//  MapControlCardView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import SwiftUI

// MARK: - 控制卡片视图

/// 地图控制卡片视图 - 显示开始/暂停/停止按钮
struct MapControlCardView: View {
    
    // MARK: - Properties
    
    /// 当前追踪状态
    let trackingState: TrackingState
    
    /// 定位服务状态
    let locationState: LocationServiceState
    
    /// 开始按钮回调
    let onStart: () -> Void
    
    /// 暂停按钮回调
    let onPause: () -> Void
    
    /// 恢复按钮回调
    let onResume: () -> Void
    
    /// 停止按钮回调
    let onStop: () -> Void
    
    // MARK: - Constants
    
    private let primaryColor = Color(hex: "#6366F1")
    private let dangerColor = Color(hex: "#EF4444")
    private let darkColor = Color(hex: "#3E3E3E")
    /// 渐变色
    private let gradientColors = [Color(hex: "#778EFE"), Color(hex: "#6665F1")]
    
    // MARK: - Body
	let kBottomSafeInset = UIApplication.shared.connectedScenes
	.compactMap({ $0 as? UIWindowScene }).first?.keyWindow?
	.safeAreaInsets.bottom ?? 0
    var body: some View {
        VStack(spacing: 0) {
            // 拖动指示条（仅在追踪中或暂停状态显示）
            if trackingState.isActive {
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(Color(hex: "#C2C1BB"))
                    .frame(width: 31, height: 5)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
            
            // 控制按钮
            controlContent
                .padding(.horizontal, 24)
                .padding(.top, trackingState.isActive ? 0 : 15)
                .padding(.bottom, kBottomSafeInset + 16)
        }
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white)
                .ignoresSafeArea(edges: .bottom)
        )
        .shadow(color: Color.black.opacity(0.1), radius: 9.6, x: 0, y: -3)
    }
    
    // MARK: - Subviews
    
    /// 控制内容
    @ViewBuilder
    private var controlContent: some View {
        switch trackingState {
        case .idle, .stopped:
            // 空闲或已停止状态 - 显示开始按钮
            startButton
            
        case .tracking:
            // 追踪中 - 只显示暂停按钮
            pauseButtonFull
            
        case .paused:
            // 已暂停 - 显示恢复和结束按钮
            HStack(spacing: 12) {
                // 恢复按钮
                resumeButtonPill
                
                // 结束按钮
                finishButtonPill
            }
        }
    }
    
    /// 开始按钮
    private var startButton: some View {
        Button(action: onStart) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: gradientColors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 72, height: 72)
                        .shadow(color: Color.black.opacity(0.15), radius: 7.1, x: 0, y: 3)
                    
                    Image(systemName: "play.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(.white)
                        .offset(x: 2) // 视觉居中调整
                }
                
                Text("Start")
                    .font(.dmSansSemiBold(size: 14))
                    .foregroundColor(primaryColor)
            }
        }
        .disabled(!locationState.isAvailable)
        .opacity(locationState.isAvailable ? 1.0 : 0.5)
    }
    
    /// 暂停按钮（全宽胶囊形）
    private var pauseButtonFull: some View {
        Button(action: onPause) {
            HStack(spacing: 8) {
                Image(systemName: "pause.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)
                
                Text("Pause")
                    .font(.dmSansSemiBold(size: 14))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: gradientColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
        }
    }
    
    /// 恢复按钮（胶囊形）
    private var resumeButtonPill: some View {
        Button(action: onResume) {
            HStack(spacing: 8) {
                Image(systemName: "play.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                
                Text("Resume")
                    .font(.dmSansSemiBold(size: 14))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: gradientColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
        }
    }
    
    /// 结束按钮（胶囊形）
    private var finishButtonPill: some View {
        Button(action: onStop) {
            HStack(spacing: 8) {
                Image(.recordFinish)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                
                Text("Finish")
                    .font(.dmSansSemiBold(size: 14))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                Capsule()
                    .fill(darkColor)
            )
        }
    }
}

// MARK: - Preview

#Preview {
    VStack {
        Spacer()
        
        // 空闲状态
        MapControlCardView(
            trackingState: .idle,
            locationState: .available,
            onStart: {},
            onPause: {},
            onResume: {},
            onStop: {}
        )
    }
    .background(Color.gray.opacity(0.2))
}

#Preview("Tracking") {
    VStack {
        Spacer()
        
        // 追踪中状态
        MapControlCardView(
            trackingState: .tracking,
            locationState: .available,
            onStart: {},
            onPause: {},
            onResume: {},
            onStop: {}
        )
    }
    .background(Color.gray.opacity(0.2))
}

#Preview("Paused") {
    VStack {
        Spacer()
        
        // 暂停状态
        MapControlCardView(
            trackingState: .paused,
            locationState: .available,
            onStart: {},
            onPause: {},
            onResume: {},
            onStop: {}
        )
    }
    .background(Color.gray.opacity(0.2))
}

