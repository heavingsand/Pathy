//
//  BUDWeekCalendarView.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import SwiftUI

/// 周日历视图
struct BUDWeekCalendarView: View {
    @ObservedObject var viewModel: BUDWeekCalendarViewModel
    
    /// 点击日历按钮的回调
    var onCalendarButtonTapped: (() -> Void)?
    
    /// 渐变色
    private let gradientColors = [Color(hex: "#778EFE"), Color(hex: "#6665F1")]
    
    // MARK: - Body
    
    var body: some View {
        HStack(spacing: 0) {
            // 周日历TabView
            TabView(selection: $viewModel.currentWeekIndex) {
                ForEach(Array(viewModel.weeks.enumerated()), id: \.element.id) { index, week in
                    weekView(week)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .onChange(of: viewModel.currentWeekIndex) { newIndex in
                viewModel.scrollToWeek(at: newIndex)
            }
            
            // 分隔线
            Rectangle()
                .fill(Color(hex: "#E5E5E5"))
                .frame(width: 1, height: 44)
                .padding(.leading, 8)
            
            // 日历按钮
            Button(action: {
                onCalendarButtonTapped?()
            }) {
                Image("calendar")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
            }
            .padding(.leading, 12)
            .padding(.trailing, 4)
        }
        .padding(.horizontal, 16)
    }
    
    // MARK: - Week View
    
    @ViewBuilder
    private func weekView(_ week: BUDWeekData) -> some View {
        HStack(spacing: 0) {
            ForEach(week.days) { day in
                dayItemView(day)
                    .frame(maxWidth: .infinity)
            }
        }
    }
    
    // MARK: - Day Item View
    
    @ViewBuilder
    private func dayItemView(_ day: BUDDayItem) -> some View {
        Button(action: {
            if !day.isFuture {
                viewModel.selectDay(day.date)
            }
        }) {
            ZStack {
                // 选中状态渐变背景（包含周标题和日期）
                if day.isSelected {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: gradientColors,
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 34, height: 62)
                }
                
                ZStack(alignment: .top) {
                    VStack(spacing: 0) {
                        // 周几符号 - 独立定位，只影响自己的位置
                        Text(day.weekdaySymbol)
                            .font(.avenirBlack(14))
                            .foregroundColor(daySymbolColor(day))
                            .padding(.top, 8)
                            .frame(maxWidth: .infinity)
                    }
                    
                    // 日期数字 - 使用alignment固定在底部
                    VStack {
                        Spacer()
                        ZStack {
                            // 日期背景圆形
                            Circle()
                                .fill(day.isSelected ? Color.white : Color.clear)
                                .frame(width: 28, height: 28)
                            
                            // 未选中时的边框
                            if !day.isSelected {
                                Circle()
                                    .stroke(Color(hex: "#E0E0DE"), lineWidth: 1.5)
                                    .frame(width: 28, height: 28)
                            }
                            
                            Text("\(day.dayNumber)")
                                .font(.avenirBlack(12))
                                .foregroundColor(dayNumberColor(day))
                        }
                        .padding(.bottom, 3)
                    }
                }
                .frame(height: 62)
            }
        }
        .disabled(day.isFuture)
        .opacity(day.isFuture ? 0.4 : 1.0)
    }
    
    // MARK: - Color Helpers
    
    private func daySymbolColor(_ day: BUDDayItem) -> Color {
        if day.isSelected {
            return .white
        } else if day.isFuture {
            return Color(hex: "#CCCCCC")
        } else {
            return .black
        }
    }
    
    private func dayNumberColor(_ day: BUDDayItem) -> Color {
        if day.isSelected {
            return Color(hex: "#6C71F5")
        } else if day.isFuture {
            return Color(hex: "#CCCCCC")
        } else {
            return .black
        }
    }
}

// MARK: - UIKit Wrapper

/// 用于在UIKit中使用的周日历包装视图
class BUDWeekCalendarHostingView: UIView {
    
    // MARK: - Properties
    
    private(set) var viewModel: BUDWeekCalendarViewModel
    private var hostingController: UIHostingController<BUDWeekCalendarView>?
    
    /// 点击日历按钮的回调
    var onCalendarButtonTapped: (() -> Void)?
    
    // MARK: - Initialization
    
    init(viewModel: BUDWeekCalendarViewModel) {
        self.viewModel = viewModel
        super.init(frame: .zero)
        setupView()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Setup
    
    private func setupView() {
        let swiftUIView = BUDWeekCalendarView(viewModel: viewModel) { [weak self] in
            self?.onCalendarButtonTapped?()
        }
        
        let hostingController = UIHostingController(rootView: swiftUIView)
        hostingController.view.backgroundColor = .clear
        
        addSubview(hostingController.view)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.topAnchor.constraint(equalTo: topAnchor),
            hostingController.view.leadingAnchor.constraint(equalTo: leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        
        self.hostingController = hostingController
    }
    
    /// 更新SwiftUI视图
    func updateView() {
        let swiftUIView = BUDWeekCalendarView(viewModel: viewModel) { [weak self] in
            self?.onCalendarButtonTapped?()
        }
        hostingController?.rootView = swiftUIView
    }
}

// MARK: - Preview

#Preview {
    BUDWeekCalendarView(viewModel: BUDWeekCalendarViewModel())
        .frame(height: 80)
}
