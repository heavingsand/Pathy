//
//  ActivityRecordingStatsView.swift
//  Pathy
//
//  Created by Pan on 2025/12/17.
//

import UIKit
import QuickLayout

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

// MARK: - ActivityRecordingStatsView

/// 活动记录数据视图（UIKit + QuickLayout）
///
/// - `.compact`：悬浮白色圆角小卡（行程名 + 时间/距离/速度三项），右上角放大按钮，暂停时顶部覆盖 "Stopped" 灰条。
/// - `.expanded`：占满全屏的大号统计（时长/距离/速度纵向排列），由用户点击放大按钮进入。
@QuickLayout
final class ActivityRecordingStatsView: UIView {

    /// 显示模式
    enum Mode {
        case compact
        case expanded
    }

    // MARK: - Public Properties

    /// 显示模式
    var mode: Mode = .compact {
        didSet { applyMode(); refresh() }
    }

    /// 行程名称
    var tripName: String = "" {
        didSet { refresh() }
    }

    /// 定位服务状态
    var locationState: LocationServiceState = .checking {
        didSet { refresh() }
    }

    /// 追踪时间（秒）
    var duration: TimeInterval = 0 {
        didSet { refresh() }
    }

    /// 距离（米）
    var distance: Double = 0 {
        didSet { refresh() }
    }

    /// 平均速度（米/秒）
    var averageSpeed: Double = 0 {
        didSet { refresh() }
    }

    /// 是否使用英里
    var useMiles: Bool = true {
        didSet { refresh() }
    }

    /// 追踪状态（驱动暂停灰条显隐）
    var trackingState: TrackingState = .idle {
        didSet { setNeedsLayout() }
    }

    /// 打开设置回调（定位权限被拒绝时点击标题触发）
    var onOpenSettings: (() -> Void)?

    /// 点击放大按钮回调
    var onExpand: (() -> Void)?

    // MARK: - Compact Subviews

    private lazy var tripNameLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.medium(size: 16)
        label.textColor = UIColor(hexString: "#1F2937")
        label.textAlignment = .center
        return label
    }()

    private lazy var deniedLabel: UILabel = {
        let label = UILabel()
        label.text = "Location Services Off"
        label.font = .bud.medium(size: 16)
        label.textColor = UIColor(hexString: "#EF4444")
        label.textAlignment = .center
        label.isUserInteractionEnabled = true
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleOpenSettings))
        label.addGestureRecognizer(tap)
        return label
    }()

    private lazy var timeStat = MapStatItemView()
    private lazy var distanceStat = MapStatItemView()
    private lazy var speedStat = MapStatItemView()

    private lazy var expandButton = UIButton(type: .custom).then {
        $0.setImage(UIImage(named: "activity-record-expand"), for: .normal)
        $0.addTarget(self, action: #selector(handleExpandTapped), for: .touchUpInside)
    }

    /// 暂停灰条（背景 + 居中文本直接用 UILabel 充当）
    private lazy var stoppedBar = UILabel().then {
        $0.text = "Stopped"
        $0.font = .bud.medium(size: 16)
        $0.textColor = UIColor(hexString: "#1F2937")
        $0.textAlignment = .center
        $0.backgroundColor = UIColor(hexString: "#D9D9D9")
        $0.layer.cornerRadius = 10
        $0.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        $0.layer.masksToBounds = true
    }

    // MARK: - Expanded Subviews

    private lazy var exDurationLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.heavy(size: 68)
        label.textColor = .black
        label.textAlignment = .center
        return label
    }()

    private lazy var exDistanceValueLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.heavy(size: 118)
        label.textColor = .black
        label.textAlignment = .center
        label.numberOfLines = 1
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        return label
    }()

    private lazy var exDistanceUnitLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.heavy(size: 20)
        label.textColor = UIColor(hexString: "#717171")
        label.textAlignment = .center
        return label
    }()

    private lazy var exSpeedValueLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.black(size: 96)
        label.textColor = .black
        label.textAlignment = .center
        return label
    }()

    private lazy var exSpeedUnitLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.heavy(size: 20)
        label.textColor = UIColor(hexString: "#717171")
        label.textAlignment = .center
        return label
    }()

    // MARK: - Layout

    var body: Layout {
        if mode == .expanded {
            expandedLayout
        } else {
            compactLayout
        }
    }

    /// 暂停灰条显隐（仅 compact 暂停态）
    private var showsStoppedBar: Bool { trackingState == .paused }

    /// 暂停灰条显隐（仅 compact 暂停态）
		private var showsExpandButton: Bool { trackingState != .idle }

    /// 紧凑卡片布局
    private var compactLayout: Layout {
        VStack(spacing: 16) {
            if locationState == .denied {
                deniedLabel
            } else {
                tripNameLabel
            }
            HStack(alignment: .bottom, spacing: 16) {
                timeStat.frame(maxWidth: .infinity)
                distanceStat.frame(maxWidth: .infinity)
                speedStat.frame(maxWidth: .infinity)
            }
            .padding(.bottom, 30)
        }
        .padding(.horizontal, 24)
        .padding(.top, 15)
        .overlay(alignment: .top) {
            if showsStoppedBar {
                stoppedBar.resizable().frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44)
            }
        }
        // 放大按钮 overlay 在灰条之后声明，z 序在灰条之上；44 触点 + 24pt 图标居中 → 视觉距顶/右各 10
        .overlay(alignment: .topTrailing) {
					if showsExpandButton {
						expandButton.resizable().frame(width: 44, height: 44)
					}
        }
    }

    /// 全屏大号布局
    private var expandedLayout: Layout {
        VStack(spacing: 0) {
					exDurationLabel.padding(.top, safeAreaInsets.top + 40)
            Spacer()
            VStack(spacing: -20) {
                exDistanceValueLabel.frame(maxWidth: .infinity)
                exDistanceUnitLabel
            }
            Spacer()
            VStack(spacing: -20) {
                exSpeedValueLabel
                exSpeedUnitLabel
            }
            .padding(.bottom, 74)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Initialization

    override init(frame: CGRect) {
        super.init(frame: frame)
        applyMode()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        applyMode()
    }

    // MARK: - Sizing

    override var intrinsicContentSize: CGSize {
			return sizeThatFits(CGSize(
				width: CGFloat.greatestFiniteMagnitude,
				height: CGFloat.greatestFiniteMagnitude
			))
    }

    // MARK: - Private

    private func applyMode() {
        backgroundColor = .white
        layer.masksToBounds = false
        switch mode {
        case .compact:
            layer.cornerRadius = 10
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOpacity = 0.1
            layer.shadowRadius = 4
            layer.shadowOffset = CGSize(width: 0, height: 3)
        case .expanded:
            layer.cornerRadius = 0
            layer.shadowOpacity = 0
        }
    }

    private func refresh() {
        // 紧凑卡片
        tripNameLabel.text = tripName
        timeStat.configure(value: compactDuration, valueSize: 20, unit: "Time")
        distanceStat.configure(value: distanceString, valueSize: 36,
                               unit: useMiles ? "Distance (mi)" : "Distance (km)")
        speedStat.configure(value: speedString, valueSize: 20,
                            unit: useMiles ? "Avg. speed (mph)" : "Avg. speed (km/h)")

        // 全屏大号
        exDurationLabel.text = expandedDuration
        exDistanceValueLabel.text = distanceString
        exDistanceUnitLabel.text = useMiles ? "Distance (mi)" : "Distance (km)"
        exSpeedValueLabel.text = speedString
        exSpeedUnitLabel.text = useMiles ? "Avg. speed (mph)" : "Avg. speed (km/h)"

        setNeedsLayout()
        invalidateIntrinsicContentSize()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings?()
    }

    @objc private func handleExpandTapped() {
        onExpand?()
    }

    // MARK: - Formatted Values

    /// 紧凑模式时长（无小时则只显示分:秒）
    private var compactDuration: String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        let seconds = Int(duration) % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }

    /// 全屏模式时长（始终 时:分:秒）
    private var expandedDuration: String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        let seconds = Int(duration) % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }

    private var distanceString: String {
        if useMiles {
            return String(format: "%.2f", distance / 1609.34)
        } else {
            return String(format: "%.2f", distance / 1000.0)
        }
    }

    private var speedString: String {
        guard averageSpeed > 0 else { return "-.-" }
        if useMiles {
            return String(format: "%.1f", averageSpeed * 2.237)
        } else {
            return String(format: "%.1f", averageSpeed * 3.6)
        }
    }
}

// MARK: - MapStatItemView

/// 紧凑卡片里的单个统计项（数值 + 单位）
@QuickLayout
final class MapStatItemView: UIView {

    private lazy var valueLabel: UILabel = {
        let label = UILabel()
        label.textColor = .black
        label.textAlignment = .center
        return label
    }()

    private lazy var unitLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.medium(size: 10)
        label.textColor = .black
        label.textAlignment = .center
        return label
    }()

    var body: Layout {
        VStack(spacing: 0) {
            valueLabel
            unitLabel
        }
    }

    func configure(value: String, valueSize: CGFloat, unit: String) {
        valueLabel.font = .bud.black(size: valueSize)
        valueLabel.text = value
        unitLabel.text = unit
        setNeedsLayout()
    }
}
