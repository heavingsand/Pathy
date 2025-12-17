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
    /// 渐变色
    private let gradientColors = [Color(hex: "#778EFE"), Color(hex: "#6665F1")]
    
    // MARK: - Body
    
    var body: some View {
        VStack(spacing: 6) {
            controlContent
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 15)
        .padding(.bottom, kBottomSafeInset)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white)
                .ignoresSafeArea(edges: .bottom)
        )
        .shadow(color: Color.black.opacity(0.1), radius: 9.6, x: 0, y: 3)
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
            // 追踪中 - 显示暂停和停止按钮
            HStack(spacing: 40) {
                // 停止按钮
                stopButton
                
                // 暂停按钮
                pauseButton
            }
            
        case .paused:
            // 已暂停 - 显示恢复和停止按钮
            HStack(spacing: 40) {
                // 停止按钮
                stopButton
                
                // 恢复按钮
                resumeButton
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
    
    /// 暂停按钮
    private var pauseButton: some View {
        Button(action: onPause) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(primaryColor)
                        .frame(width: 72, height: 72)
                    
                    Image(systemName: "pause.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(.white)
                }
                
                Text("Pause")
                    .font(.dmSansSemiBold(size: 14))
                    .foregroundColor(primaryColor)
            }
        }
    }
    
    /// 恢复按钮
    private var resumeButton: some View {
        Button(action: onResume) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(primaryColor)
                        .frame(width: 72, height: 72)
                    
                    Image(systemName: "play.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(.white)
                        .offset(x: 2)
                }
                
                Text("Resume")
                    .font(.dmSansSemiBold(size: 14))
                    .foregroundColor(primaryColor)
            }
        }
    }
    
    /// 停止按钮
    private var stopButton: some View {
        Button(action: onStop) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .stroke(dangerColor, lineWidth: 3)
                        .frame(width: 72, height: 72)
                    
                    RoundedRectangle(cornerRadius: 4)
                        .fill(dangerColor)
                        .frame(width: 24, height: 24)
                }
                
                Text("Stop")
                    .font(.dmSansSemiBold(size: 14))
                    .foregroundColor(dangerColor)
            }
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

