//
//  HomeRecordCalendarView.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import UIKit
import Combine
import QuickLayout

// MARK: - HomeRecordCalendarView

/// 周日历视图（UIKit + QuickLayout 实现）
///
/// - 横向分页展示每一周，滑动到头部时自动加载更多历史周。
/// - 通过 Combine 订阅 `WeekCalendarViewModel` 的状态变化驱动 UI 更新。
@QuickLayout
final class HomeRecordCalendarView: UIView {

    // MARK: - Properties

    /// 点击日历按钮的回调
    var onCalendarButtonTapped: (() -> Void)?

    private let viewModel: WeekCalendarViewModel
    private var cancellables = Set<AnyCancellable>()

    /// 本地的周数据副本，供 dataSource 使用
    private var weeks: [BUDWeekData] = []

    /// 标记当前的滚动是否由代码触发，避免触发用户滑动回调形成回环
    private var isProgrammaticScroll = false

    // MARK: - Subviews

    private lazy var weekCollectionView: PagingCollectionView = {
        let collectionView = PagingCollectionView()
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(WeekPageCell.self, forCellWithReuseIdentifier: WeekPageCell.reuseID)
        collectionView.onBoundsReady = { [weak self] in
            self?.scrollToCurrentWeek(animated: false)
        }
        // 尺寸变化（iPad 旋转/分屏）后按新页宽恢复到当前周
        collectionView.onBoundsChanged = { [weak self] in
            self?.scrollToCurrentWeek(animated: false)
        }
        return collectionView
    }()

    private lazy var dividerView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor(hexString: "#E5E5E5")
        return view
    }()

    private lazy var calendarButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "calendar"), for: .normal)
        button.imageView?.contentMode = .scaleAspectFit
        button.addTarget(self, action: #selector(handleCalendarButtonTapped), for: .touchUpInside)
        return button
    }()

    // MARK: - Layout

    var body: Layout {
        HStack(spacing: 0) {
            weekCollectionView
            dividerView.frame(width: 1, height: 44).padding(.leading, 8)
            calendarButton.frame(width: 24, height: 24)
                .padding(.leading, 12)
                .padding(.trailing, 4)
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Initialization

    init(viewModel: WeekCalendarViewModel) {
        self.viewModel = viewModel
        super.init(frame: .zero)
        backgroundColor = .clear
        setupBindings()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Bindings

    private func setupBindings() {
        viewModel.$weeks
            .receive(on: DispatchQueue.main)
            .sink { [weak self] weeks in
                guard let self else { return }
                // 仅在周数据结构变化（重建 / 加载更多历史周）时无动画地恢复位置；
                // 纯高亮刷新（refreshAllWeeks）不触碰滚动位置，跨周滚动交给 currentWeekIndex 的动画处理。
                let structurallyChanged = self.weeks.count != weeks.count
                    || self.weeks.first?.weekStartDate != weeks.first?.weekStartDate
                    || self.weeks.last?.weekStartDate != weeks.last?.weekStartDate
                self.weeks = weeks
                self.weekCollectionView.reloadData()
                self.weekCollectionView.layoutIfNeeded()
                if structurallyChanged {
                    self.scrollToCurrentWeek(animated: false)
                }
            }
            .store(in: &cancellables)

        viewModel.$currentWeekIndex
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.scrollToCurrentWeek(animated: true)
            }
            .store(in: &cancellables)
    }

    // MARK: - Scroll Sync

    /// 滚动到 ViewModel 当前选中的周
    private func scrollToCurrentWeek(animated: Bool) {
        let width = weekCollectionView.bounds.width
        let index = viewModel.currentWeekIndex
        guard width > 0, index >= 0, index < weeks.count else { return }

        let target = CGPoint(x: CGFloat(index) * width, y: 0)
        // 仅动画滚动需要"已在目标位置则跳过"（避免动画回调不触发导致 isProgrammaticScroll 卡死）；
        // 结构重建后的无动画恢复必须强制重设——reloadData 前后数值相同的 offset 不可信
        if animated, abs(weekCollectionView.contentOffset.x - target.x) <= 0.5 {
            return
        }

        isProgrammaticScroll = true
        weekCollectionView.setContentOffset(target, animated: animated)
        if !animated {
            isProgrammaticScroll = false
        }
    }

    /// 用户滑动结束后，把当前页同步给 ViewModel
    private func syncPageFromScroll() {
        let width = weekCollectionView.bounds.width
        guard !isProgrammaticScroll, width > 0 else { return }

        let page = Int((weekCollectionView.contentOffset.x / width).rounded())
        guard page != viewModel.currentWeekIndex, page >= 0, page < weeks.count else { return }

        // ViewModel 会更新 currentWeekIndex（必要时向头部插入历史周），
        // 进而通过 Combine 回调 scrollToCurrentWeek 还原到同一周的新下标。
        viewModel.scrollToWeek(at: page)
    }

    // MARK: - Actions

    @objc private func handleCalendarButtonTapped() {
        onCalendarButtonTapped?()
    }
}

// MARK: - UICollectionViewDataSource

extension HomeRecordCalendarView: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        weeks.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: WeekPageCell.reuseID,
            for: indexPath
        ) as? WeekPageCell, indexPath.item < weeks.count else {
            return UICollectionViewCell()
        }

        cell.configure(week: weeks[indexPath.item]) { [weak self] date in
            self?.viewModel.selectDay(date)
        }
        return cell
    }
}

// MARK: - UICollectionViewDelegate

extension HomeRecordCalendarView: UICollectionViewDelegate {

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        syncPageFromScroll()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            syncPageFromScroll()
        }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        isProgrammaticScroll = false
    }
}

// MARK: - WeekPageCell

/// 一周的分页单元格，内部横向平铺 7 个 `DayItemView`
@QuickLayout
final class WeekPageCell: UICollectionViewCell {

    static let reuseID = "WeekPageCell"

    private let dayViews: [DayItemView] = (0..<7).map { _ in DayItemView() }

    var body: Layout {
        HStack(spacing: 0) {
            for dayView in dayViews {
                dayView.frame(maxWidth: .infinity)
            }
        }
    }

    /// 配置一周的数据
    /// - Parameters:
    ///   - week: 这一周的数据
    ///   - onSelect: 点击某天的回调，参数为该天日期
    func configure(week: BUDWeekData, onSelect: @escaping (Date) -> Void) {
        for (index, day) in week.days.enumerated() where index < dayViews.count {
            let dayView = dayViews[index]
            dayView.configure(day: day)
            dayView.onTap = { onSelect(day.date) }
        }
        setNeedsLayout()
    }
}

// MARK: - DayItemView

/// 单个日期列：周符号 + 日期圆点，选中时显示渐变胶囊背景
@QuickLayout
final class DayItemView: UIView {

    // MARK: - Properties

    /// 点击回调（未来日期不触发）
    var onTap: (() -> Void)?

    private(set) var day: BUDDayItem?

    // MARK: - Subviews

    private lazy var capsuleView = GradientCapsuleView()

    private lazy var weekdayLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.black(size: 14)
        label.textAlignment = .center
        return label
    }()

    private lazy var numberCircleView: UIView = {
        let view = UIView()
        view.layer.cornerRadius = 14
        view.clipsToBounds = true
        return view
    }()

    private lazy var numberLabel: UILabel = {
        let label = UILabel()
        label.font = .bud.black(size: 12)
        label.textAlignment = .center
        return label
    }()

    // MARK: - Layout

    var body: Layout {
        ZStack {
            if day?.isSelected == true {
                capsuleView.frame(width: 34, height: 62)
            }
            VStack(spacing: 0) {
                weekdayLabel.padding(.top, 8)
                Spacer()
                ZStack {
                    numberCircleView.frame(width: 28, height: 28)
                    numberLabel
                }
                .padding(.bottom, 3)
            }
            .frame(height: 62)
        }
    }

    // MARK: - Initialization

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        backgroundColor = .clear
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
    }

    // MARK: - Configure

    func configure(day: BUDDayItem) {
        self.day = day

        weekdayLabel.text = day.weekdaySymbol
        weekdayLabel.textColor = symbolColor(for: day)

        numberLabel.text = "\(day.dayNumber)"
        numberLabel.textColor = numberColor(for: day)

        if day.isSelected {
            numberCircleView.backgroundColor = .white
            numberCircleView.layer.borderWidth = 0
        } else {
            numberCircleView.backgroundColor = .clear
            numberCircleView.layer.borderWidth = 1.5
            numberCircleView.layer.borderColor = UIColor(hexString: "#E0E0DE").cgColor
        }

        alpha = day.isFuture ? 0.4 : 1.0
        setNeedsLayout()
    }

    // MARK: - Actions

    @objc private func handleTap() {
        guard day?.isFuture == false else { return }
        onTap?()
    }

    // MARK: - Color Helpers

    private func symbolColor(for day: BUDDayItem) -> UIColor {
        if day.isSelected {
            return .white
        } else if day.isFuture {
            return UIColor(hexString: "#CCCCCC")
        } else {
            return .black
        }
    }

    private func numberColor(for day: BUDDayItem) -> UIColor {
        if day.isSelected {
            return UIColor(hexString: "#6C71F5")
        } else if day.isFuture {
            return UIColor(hexString: "#CCCCCC")
        } else {
            return .black
        }
    }
}

// MARK: - PagingCollectionView

/// 横向整页分页的 CollectionView，每页宽度等于自身 bounds
final class PagingCollectionView: UICollectionView {

    /// bounds 首次有效时回调，用于完成初始定位
    var onBoundsReady: (() -> Void)?

    /// bounds 尺寸变化时回调（如 iPad 旋转/分屏），用于把 contentOffset 重新对齐到当前页
    var onBoundsChanged: (() -> Void)?

    private var didReportBounds = false

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        super.init(frame: .zero, collectionViewLayout: layout)

        isPagingEnabled = true
        showsHorizontalScrollIndicator = false
        backgroundColor = .clear
        contentInsetAdjustmentBehavior = .never
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard bounds.width > 0, bounds.height > 0 else { return }

        if let layout = collectionViewLayout as? UICollectionViewFlowLayout,
           layout.itemSize != bounds.size {
            layout.itemSize = bounds.size
            layout.invalidateLayout()
            // 首次上报走 onBoundsReady；后续尺寸变化（旋转/分屏）通知外部重新对齐页偏移
            if didReportBounds {
                onBoundsChanged?()
            }
        }

        if !didReportBounds {
            didReportBounds = true
            onBoundsReady?()
        }
    }
}

// MARK: - GradientCapsuleView

/// 竖向渐变胶囊背景（选中态使用）
final class GradientCapsuleView: UIView {

    private let gradientLayer = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        gradientLayer.colors = [
            UIColor(hexString: "#778EFE").cgColor,
            UIColor(hexString: "#6665F1").cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
        layer.addSublayer(gradientLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
        gradientLayer.cornerRadius = bounds.width / 2
    }
}
