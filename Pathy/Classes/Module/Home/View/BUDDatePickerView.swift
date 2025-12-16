//
//  BUDDatePickerView.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import SwiftUI
import UIKit

/// 日期选择器SwiftUI视图
struct BUDDatePickerView: View {
    @ObservedObject var viewModel: BUDDatePickerViewModel
    
    /// 关闭回调
    var onDismiss: (() -> Void)?
    
    /// 确认回调
    var onConfirm: ((Date) -> Void)?
    
    /// 月份名称列表（静态数据确保始终有值）
    private let monthNames = ["January", "February", "March", "April", "May", "June",
                              "July", "August", "September", "October", "November", "December"]
    
    /// 渐变色
    private let gradientColors = [Color(hex: "#778EFE"), Color(hex: "#6665F1")]
    
    var body: some View {
        VStack(spacing: 0) {
            // 顶部拖拽指示器
            RoundedRectangle(cornerRadius: 2.5)
                .fill(Color(hex: "#D9D9D9"))
                .frame(width: 35, height: 5)
                .padding(.top, 10)
            
            // 关闭按钮
            HStack {
                Button(action: {
                    onDismiss?()
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color(hex: "#5D5FEF"))
                        .frame(width: 38, height: 38)
                        .background(Color(hex: "#F5F5F5"))
                        .clipShape(Circle())
                }
                .padding(.leading, 28)
                
                Spacer()
            }
            .padding(.top, 7)
            
            // 日期选择器
            datePickerSection
            
            // 确认按钮（渐变背景）
            Button(action: {
                let selectedDate = viewModel.getSelectedDate()
                onConfirm?(selectedDate)
            }) {
                Text("Continue")
                    .font(.avenirHeavy(16))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(
                        LinearGradient(
                            colors: gradientColors,
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(21)
            }
            .padding(.horizontal, 62)
            .padding(.top, 16)
            .padding(.bottom, 15)
        }
        .background(Color.white)
        .cornerRadius(20, corners: [.topLeft, .topRight])
    }
    
    // MARK: - Date Picker Section
    
    private var datePickerSection: some View {
        ZStack {
            // 选中行的背景（连在一起的整体）
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(hex: "#E1E1E3"))
                .frame(height: 32)
                .padding(.horizontal, 36)
            
            // Picker容器
            HStack(spacing: 7) {
                // 月份选择器
                Picker("Month", selection: $viewModel.selectedMonth) {
                    ForEach(1...12, id: \.self) { month in
                        Text(monthNames[month - 1])
                            .font(.avenirRoman(22))
                            .foregroundStyle(.black)
                            .tag(month)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .clipped()
                
                // 日期选择器
                Picker("Day", selection: $viewModel.selectedDay) {
                    ForEach(1...31, id: \.self) { day in
                        if viewModel.availableDays.contains(day) {
                            Text("\(day)")
                                .font(.avenirRoman(22))
                                .foregroundStyle(.black)
                                .tag(day)
                        }
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 50)
                .clipped()
                
                // 年份选择器
                Picker("Year", selection: $viewModel.selectedYear) {
                    ForEach(2020...2025, id: \.self) { year in
                        Text("\(year)")
                            .font(.avenirRoman(22))
                            .foregroundStyle(.black)
                            .tag(year)
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 100)
                .clipped()
            }
            .padding(.horizontal, 32)
        }
        .frame(height: 200)
    }
}

// MARK: - Corner Radius Extension

extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

// MARK: - UIKit Date Picker Controller

/// 日期选择器控制器（底部弹出）
class BUDDatePickerController: UIViewController {
    
    // MARK: - Properties
    
    private let viewModel: BUDDatePickerViewModel
    private var hostingController: UIHostingController<BUDDatePickerView>?
    
    /// 日期选择完成回调
    var onDateSelected: ((Date) -> Void)?
    
    // 背景遮罩
    private lazy var dimmingView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        view.alpha = 0
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleDismiss))
        view.addGestureRecognizer(tap)
        return view
    }()
    
    // 内容容器
    private lazy var containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 24
        view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        return view
    }()
    
    // MARK: - Initialization
    
    init(initialDate: Date = Date()) {
        self.viewModel = BUDDatePickerViewModel(initialDate: initialDate)
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .coverVertical
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Life Cycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        showPicker()
        hidePickerSelectionBackground()
    }
    
    /// 隐藏 Picker 的默认选中行背景
    private func hidePickerSelectionBackground() {
        DispatchQueue.main.async { [weak self] in
            self?.findAndHidePickerBackgrounds(in: self?.view)
        }
    }
    
    /// 递归查找并隐藏所有 UIPickerView 的选中行背景
    private func findAndHidePickerBackgrounds(in view: UIView?) {
        guard let view = view else { return }
        
        for subview in view.subviews {
            if let pickerView = subview as? UIPickerView {
                // 隐藏选中行的背景
                pickerView.subviews.forEach { pickerSubview in
                    pickerSubview.backgroundColor = .clear
                    // 隐藏选中行的分隔线背景
                    pickerSubview.subviews.forEach { innerSubview in
                        if innerSubview.frame.height < 1 {
                            innerSubview.isHidden = true
                        }
                    }
                }
            }
            // 递归查找
            findAndHidePickerBackgrounds(in: subview)
        }
    }
    
    // MARK: - Setup
    
    private func setupUI() {
        view.backgroundColor = .clear
        
        // 添加遮罩
        view.addSubview(dimmingView)
        dimmingView.frame = view.bounds
        dimmingView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        
        // 添加内容容器
        view.addSubview(containerView)
        
        // 创建SwiftUI视图
        let datePickerView = BUDDatePickerView(
            viewModel: viewModel,
            onDismiss: { [weak self] in
                self?.handleDismiss()
            },
            onConfirm: { [weak self] date in
                self?.onDateSelected?(date)
                self?.handleDismiss()
            }
        )
        
        let hostingController = UIHostingController(rootView: datePickerView)
        hostingController.view.backgroundColor = .clear
        
        addChild(hostingController)
        containerView.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.topAnchor.constraint(equalTo: containerView.topAnchor),
            hostingController.view.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        
        self.hostingController = hostingController
        
        // 初始位置在屏幕外
        let containerHeight: CGFloat = 380
        containerView.frame = CGRect(
            x: 0,
            y: view.bounds.height,
            width: view.bounds.width,
            height: containerHeight
        )
    }
    
    // MARK: - Animation
    
    private func showPicker() {
        let containerHeight: CGFloat = 380
        
        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseOut) {
            self.dimmingView.alpha = 1
            self.containerView.frame = CGRect(
                x: 0,
                y: self.view.bounds.height - containerHeight,
                width: self.view.bounds.width,
                height: containerHeight
            )
        }
    }
    
    @objc private func handleDismiss() {
        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseIn) {
            self.dimmingView.alpha = 0
            self.containerView.frame = CGRect(
                x: 0,
                y: self.view.bounds.height,
                width: self.view.bounds.width,
                height: self.containerView.bounds.height
            )
        } completion: { _ in
            self.dismiss(animated: false)
        }
    }
}

// MARK: - Preview

#Preview {
    BUDDatePickerView(viewModel: BUDDatePickerViewModel())
}
