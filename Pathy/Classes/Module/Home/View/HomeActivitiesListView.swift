//
//  HomeActivitiesListView.swift
//  Pathy
//
//  Created by Pan on 2025/12/18.
//

import UIKit
import SnapKit
import QuickLayout

// MARK: - HomeActivitiesListView

/// 活动记录列表视图（UIKit + QuickLayout 实现）—— 显示某一天的所有活动记录
final class HomeActivitiesListView: UIView {

    // MARK: - Public API

    /// 活动记录列表
    var records: [ActivityRecordViewModel] = [] {
        didSet {
            guard !suppressReload else { return }
            tableView.reloadData()
        }
    }

    /// 是否使用英里
    var useMiles: Bool = true {
        didSet { tableView.reloadData() }
    }

    /// 列表是否为空
    var isEmpty: Bool { records.isEmpty }

    /// 抑制 records didSet 的整表刷新（动画增删期间使用）
    private var suppressReload = false

    /// 点击记录回调
    var onTap: ((String) -> Void)?

    /// 菜单记录回调（携带记录 id 与菜单按钮，作为 popover 锚点）
    var onMenu: ((String, UIView) -> Void)?

    // MARK: - Subviews

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.separatorStyle = .none
        tableView.backgroundColor = .clear
        tableView.showsVerticalScrollIndicator = false
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 250
        tableView.contentInset = UIEdgeInsets(top: 8, left: 0, bottom: 80, right: 0)
        tableView.register(ActivityRecordCardCell.self,
                           forCellReuseIdentifier: ActivityRecordCardCell.reuseID)
        return tableView
    }()

    // MARK: - Initialization

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }

    // MARK: - Setup

    private func setupUI() {
        backgroundColor = .clear
        addSubview(tableView)
        tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    // MARK: - Public Methods

    /// 带动画删除指定记录（行左滑移除）
    /// - Parameters:
    ///   - id: 记录 id
    ///   - completion: 动画结束回调
    func deleteRecord(id: String, completion: (() -> Void)? = nil) {
        guard let index = records.firstIndex(where: { $0.id == id }) else {
            completion?()
            return
        }
        suppressReload = true
        records.remove(at: index)
        suppressReload = false
        tableView.performBatchUpdates {
					tableView
						.deleteRows(at: [IndexPath(row: index, section: 0)], with: .fade)
        } completion: { _ in
            completion?()
        }
    }
}

// MARK: - UITableViewDataSource

extension HomeActivitiesListView: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        records.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: ActivityRecordCardCell.reuseID,
            for: indexPath
        ) as? ActivityRecordCardCell, indexPath.row < records.count else {
            return UITableViewCell()
        }

        let record = records[indexPath.row]
        cell.configure(record: record, useMiles: useMiles)
        cell.onMenu = { [weak self] sourceView in
            self?.onMenu?(record.id, sourceView)
        }
        return cell
    }
}

// MARK: - UITableViewDelegate

extension HomeActivitiesListView: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard indexPath.row < records.count else { return }
        onTap?(records[indexPath.row].id)
    }
}

// MARK: - ActivityRecordCardCell

/// 单个活动记录卡片
@QuickLayout
final class ActivityRecordCardCell: UITableViewCell {

    static let reuseID = "ActivityRecordCardCell"

    // MARK: - Properties

    /// 菜单按钮回调（携带菜单按钮自身，作为 popover 锚点）
    var onMenu: ((UIView) -> Void)?

    private var hasImage = false
    private var hasNotes = false

    // MARK: - Subviews

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.blackAvenir(size: 16)
        label.textColor = .black
        return label
    }()

    private lazy var menuButton: UIButton = {
        let button = UIButton(type: .system)
        let config = UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        button.setImage(UIImage(systemName: "ellipsis", withConfiguration: config), for: .normal)
        button.tintColor = .black
        button.addTarget(self, action: #selector(handleMenuTapped), for: .touchUpInside)
        return button
    }()

    private lazy var distanceStat = StatItemView()
    private lazy var timeStat = StatItemView()
    private lazy var speedStat = StatItemView()

    private lazy var mapImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        return imageView
    }()

    private lazy var notesLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.romanAvenir(size: 14)
        label.textColor = UIColor(hexString: "#242424")
        label.numberOfLines = 0
        return label
    }()

    // MARK: - Layout

    var body: Layout {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                titleLabel
                Spacer()
                menuButton.frame(width: 32, height: 32)
            }
            HStack(spacing: 24) {
                distanceStat
                timeStat
                speedStat
                Spacer()
            }
            if hasImage {
                mapImageView.resizable()
                    .aspectRatio(CGSize(width: 1, height: 1), contentMode: .fill)
                    .frame(maxWidth: .infinity)
            }
            if hasNotes {
                notesLabel
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }

    // MARK: - Initialization

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        contentView.backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Configure

    func configure(record: ActivityRecordViewModel, useMiles: Bool) {
        titleLabel.text = record.title

        distanceStat.configure(title: "Distance",
                               value: useMiles ? record.distanceMiles : record.distanceKm)
        timeStat.configure(title: "Time", value: record.formattedDuration)
        speedStat.configure(title: "Average Speed",
                            value: useMiles ? record.speedMph : record.speedKmh)

        mapImageView.image = record.trackImage
        hasImage = record.trackImage != nil

        notesLabel.text = record.notes
        hasNotes = !record.notes.isEmpty

        setNeedsLayout()
    }

    // MARK: - Reuse

    override func prepareForReuse() {
        super.prepareForReuse()
        mapImageView.image = nil
        hasImage = false
        hasNotes = false
        onMenu = nil
    }

    // MARK: - Self Sizing

    override func systemLayoutSizeFitting(
        _ targetSize: CGSize,
        withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
        verticalFittingPriority: UILayoutPriority
    ) -> CGSize {
        sizeThatFits(CGSize(width: targetSize.width, height: .greatestFiniteMagnitude))
    }

    // MARK: - Actions

    @objc private func handleMenuTapped() {
        onMenu?(menuButton)
    }
}

// MARK: - StatItemView

/// 单个统计项（标题 + 数值）
@QuickLayout
final class StatItemView: UIView {

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.romanAvenir(size: 10)
        label.textColor = UIColor(hexString: "#43423F")
        return label
    }()

    private lazy var valueLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.blackAvenir(size: 16)
        label.textColor = .black
        return label
    }()

    var body: Layout {
        VStack(alignment: .leading, spacing: 2) {
            titleLabel
            valueLabel
        }
    }

    func configure(title: String, value: String) {
        titleLabel.text = title
        valueLabel.text = value
        setNeedsLayout()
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
