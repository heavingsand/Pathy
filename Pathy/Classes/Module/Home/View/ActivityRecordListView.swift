//
//  ActivityRecordListView.swift
//  Pathy
//
//  Created by Pan on 2025/12/18.
//

import SwiftUI

// MARK: - 活动记录列表视图

/// 活动记录列表视图 - 显示某一天的所有活动记录
struct ActivityRecordListView: View {
    
    // MARK: - Properties
    
    /// 活动记录列表
    let records: [ActivityRecordViewModel]
    
    /// 是否使用英里
    let useMiles: Bool
    
    /// 点击记录回调
    var onTap: ((String) -> Void)?
    
    /// 菜单记录回调
    var onMenu: ((String) -> Void)?
    
    // MARK: - Body
    
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 20) {
                ForEach(records) { record in
                    ActivityRecordCardView(
                        record: record,
                        useMiles: useMiles,
                        onTap: {
                            onTap?(record.id)
                        },
                        onMenu: {
                            onMenu?(record.id)
                        }
                    )
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 100) // 为底部添加按钮留出空间
        }
    }
}

// MARK: - 活动记录卡片视图

/// 单个活动记录卡片
struct ActivityRecordCardView: View {
    
    // MARK: - Properties
    
    let record: ActivityRecordViewModel
    let useMiles: Bool
    var onTap: (() -> Void)?
    var onMenu: (() -> Void)?
    
    // MARK: - Body
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 标题行
            titleRow
            
            // 可点击内容区域
            tappableContent
        }
        .background(Color.white)
    }
    
    // MARK: - Subviews
    
    /// 标题行（包含标题和菜单按钮）
    private var titleRow: some View {
        HStack {
            // 标题（可点击）
            Text(record.title)
                .font(.avenirBlack(16))
                .foregroundColor(.black)
                .contentShape(Rectangle())
                .onTapGesture {
                    onTap?()
                }
            
            Spacer()
            
            // 更多选项按钮
            Button {
                onMenu?()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.black)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
        }
    }
    
    /// 可点击的内容区域（不包括菜单按钮）
    private var tappableContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 统计数据行
            statsRow
            
            // 地图图片（正方形）
            if let image = record.trackImage {
                mapImageView(image)
            }
            
            // 备注信息
            if !record.notes.isEmpty {
                notesView
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onTap?()
        }
    }
    
    /// 统计数据行
    private var statsRow: some View {
        HStack(spacing: 24) {
            // 距离
            statItem(
                label: "Distance",
                value: useMiles ? record.distanceMiles : record.distanceKm
            )
            
            // 时间
            statItem(
                label: "Time",
                value: record.formattedDuration
            )
            
            // 平均速度
            statItem(
                label: "Average Speed",
                value: useMiles ? record.speedMph : record.speedKmh
            )
            
            Spacer()
        }
    }
    
    /// 单个统计项
    private func statItem(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.avenirRoman(10))
                .foregroundColor(Color(hex: "#43423F"))
            
            Text(value)
                .font(.avenirBlack(16))
                .foregroundColor(.black)
        }
    }
    
    /// 地图图片视图（正方形）
    private func mapImageView(_ image: UIImage) -> some View {
        GeometryReader { geometry in
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: geometry.size.width, height: geometry.size.width)
                .clipShape(Rectangle())
        }
        .aspectRatio(1, contentMode: .fit)
    }
    
    /// 备注视图
    private var notesView: some View {
        Text(record.notes)
            .font(.avenirRoman(14))
            .foregroundColor(Color(hex: "#242424"))
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 活动记录视图模型

/// 活动记录视图模型（用于UI显示）
struct ActivityRecordViewModel: Identifiable {
    let id: String
    let title: String
    let notes: String
    let duration: TimeInterval
    let distance: Double
    let averageSpeed: Double
    let trackImage: UIImage?
    let createdAt: Date
    
    /// 格式化的时长
    var formattedDuration: String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        let seconds = Int(duration) % 60
        
        if hours > 0 {
            return String(format: "%dh %dm", hours, minutes)
        } else {
            return String(format: "%dm %ds", minutes, seconds)
        }
    }
    
    /// 距离（英里）
    var distanceMiles: String {
        let miles = distance / 1609.34
        return String(format: "%.2f mi", miles)
    }
    
    /// 距离（公里）
    var distanceKm: String {
        let km = distance / 1000.0
        return String(format: "%.2f km", km)
    }
    
    /// 速度（英里/小时）
    var speedMph: String {
        guard averageSpeed > 0 else { return "-.- mph" }
        let mph = averageSpeed * 2.237
        return String(format: "%.0f mph", mph)
    }
    
    /// 速度（公里/小时）
    var speedKmh: String {
        guard averageSpeed > 0 else { return "-.- km/h" }
        let kmh = averageSpeed * 3.6
        return String(format: "%.0f km/h", kmh)
    }
    
    /// 从 ActivityRecord 创建视图模型
    init(from record: ActivityRecord) {
        self.id = record.id
        self.title = record.title
        self.notes = record.notes
        self.duration = record.duration
        self.distance = record.distance
        self.averageSpeed = record.averageSpeed
        self.trackImage = record.trackImage
        self.createdAt = record.createdAt
    }
}

// MARK: - UIKit Hosting View

/// UIKit 包装的活动记录列表视图
final class ActivityRecordListHostingView: UIView {
    
    // MARK: - Properties
    
    private var hostingController: UIHostingController<ActivityRecordListView>?
    
    /// 活动记录列表
    var records: [ActivityRecordViewModel] = [] {
        didSet { updateContent() }
    }
    
    /// 是否使用英里
    var useMiles: Bool = true {
        didSet { updateContent() }
    }
    
    /// 点击记录回调
    var onTap: ((String) -> Void)?
    
    /// 菜单记录回调
    var onMenu: ((String) -> Void)?
    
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
    
    private func createContentView() -> ActivityRecordListView {
        ActivityRecordListView(
            records: records,
            useMiles: useMiles,
            onTap: { [weak self] id in
                self?.onTap?(id)
            },
            onMenu: { [weak self] id in
                self?.onMenu?(id)
            }
        )
    }
    
    private func updateContent() {
        hostingController?.rootView = createContentView()
    }
}

// MARK: - Preview

#Preview {
    ActivityRecordListView(
        records: [
            ActivityRecordViewModel(
                from: {
                    let record = ActivityRecord()
                    record.title = "Lunch Walk"
                    record.duration = 122
                    record.distance = 1335.0
                    record.averageSpeed = 32.2
                    return record
                }()
            )
        ],
        useMiles: true
    )
}

