//
//  HomeActivitiesPagerView.swift
//  Pathy
//
//  Created by Pan on 2026/07/01.
//

import UIKit
import Combine
import SnapKit

// MARK: - HomeActivitiesPagerView

/// 按天横向分页的活动列表容器（UIKit + 复用 `PagingCollectionView`）
///
/// - 每页对应一天，左右滑动切换选中日期并刷新当天数据；不可滑动到未来。
/// - 通过 Combine 订阅 `WeekCalendarViewModel` 的天窗口状态驱动 UI，与周日历共用同一份选中日期。
final class HomeActivitiesPagerView: UIView {

    // MARK: - Public API

    /// 提供某一天的活动记录（同步读取缓存快照；nil 表示尚未加载完成，页面显示 loading）
    var recordsProvider: ((Date) -> [ActivityRecordViewModel]?)?

    /// 某一天数据缺失时的按需加载钩子；加载完成后通过回调刷新可见页
    var onNeedsLoad: ((Date, @escaping () -> Void) -> Void)?

    /// 是否使用英里
    var useMiles: Bool = true

    /// 点击记录回调
    var onTap: ((String) -> Void)?

    /// 菜单记录回调（携带记录 id 与菜单按钮，作为 popover 锚点）
    var onMenu: ((String, UIView) -> Void)?

    // MARK: - Properties

    private let viewModel: WeekCalendarViewModel
    private var cancellables = Set<AnyCancellable>()

    /// 本地的天数据副本，供 dataSource 使用
    private var days: [Date] = []

    /// 标记当前的滚动是否由代码触发，避免触发用户滑动回调形成回环
    private var isProgrammaticScroll = false

    // MARK: - Subviews

    private lazy var pageCollectionView: PagingCollectionView = {
        let collectionView = PagingCollectionView()
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(DayActivitiesPageCell.self,
                                forCellWithReuseIdentifier: DayActivitiesPageCell.reuseID)
        collectionView.onBoundsReady = { [weak self] in
            self?.scrollToCurrentDay(animated: false)
        }
        // 尺寸变化（iPad 旋转/分屏）后按新页宽恢复到当前天
        collectionView.onBoundsChanged = { [weak self] in
            self?.scrollToCurrentDay(animated: false)
        }
        return collectionView
    }()

    // MARK: - Initialization

    init(viewModel: WeekCalendarViewModel) {
        self.viewModel = viewModel
        super.init(frame: .zero)
        backgroundColor = .clear
        setupUI()
        setupBindings()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    private func setupUI() {
        addSubview(pageCollectionView)
        pageCollectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    private func setupBindings() {
        viewModel.$dayPages
            .receive(on: DispatchQueue.main)
            .sink { [weak self] days in
                guard let self else { return }
                self.days = days
                self.pageCollectionView.reloadData()
                self.pageCollectionView.layoutIfNeeded()
                self.scrollToCurrentDay(animated: false)
            }
            .store(in: &cancellables)

        viewModel.$currentDayIndex
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.scrollToCurrentDay(animated: false)
            }
            .store(in: &cancellables)
    }

    // MARK: - Public Methods

    /// 刷新当前可见页的数据（返回页面后调用）
    func reloadVisiblePages() {
        for case let cell as DayActivitiesPageCell in pageCollectionView.visibleCells {
            guard let indexPath = pageCollectionView.indexPath(for: cell),
                  indexPath.item < days.count else { continue }
            configure(cell, at: indexPath.item)
        }
    }

    /// 带动画删除当前可见页中的指定记录
    func deleteRecord(id: String) {
        for case let cell as DayActivitiesPageCell in pageCollectionView.visibleCells {
            cell.deleteRecord(id: id)
        }
    }

    // MARK: - Scroll Sync

    /// 滚动到 ViewModel 当前选中的天
    private func scrollToCurrentDay(animated: Bool) {
        let width = pageCollectionView.bounds.width
        let index = viewModel.currentDayIndex
        guard width > 0, index >= 0, index < days.count else { return }

        isProgrammaticScroll = true
        let target = CGPoint(x: CGFloat(index) * width, y: 0)
        pageCollectionView.setContentOffset(target, animated: animated)
        if !animated {
            isProgrammaticScroll = false
        }
    }

    /// 用户滑动结束后，把当前页同步给 ViewModel
    private func syncPageFromScroll() {
        let width = pageCollectionView.bounds.width
        guard !isProgrammaticScroll, width > 0 else { return }

        let page = Int((pageCollectionView.contentOffset.x / width).rounded())
        guard page != viewModel.currentDayIndex, page >= 0, page < days.count else { return }

        // ViewModel 会更新 currentDayIndex（必要时向头部插入历史天）并联动周日历，
        // 进而通过 Combine 回调 scrollToCurrentDay 还原到同一天的新下标。
        viewModel.scrollToDay(at: page)
    }

    // MARK: - Cell Configuration

    private func configure(_ cell: DayActivitiesPageCell, at index: Int) {
        let date = days[index]
        let records = recordsProvider?(date)
        cell.configure(
            records: records,
            useMiles: useMiles,
            onTap: { [weak self] id in self?.onTap?(id) },
            onMenu: { [weak self] id, source in self?.onMenu?(id, source) }
        )
        onNeedsLoad?(date) { [weak self] in
            self?.reloadVisiblePages()
        }
    }
}

// MARK: - UICollectionViewDataSource

extension HomeActivitiesPagerView: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        days.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: DayActivitiesPageCell.reuseID,
            for: indexPath
        ) as? DayActivitiesPageCell, indexPath.item < days.count else {
            return UICollectionViewCell()
        }
        configure(cell, at: indexPath.item)
        return cell
    }
}

// MARK: - UICollectionViewDelegate

extension HomeActivitiesPagerView: UICollectionViewDelegate {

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

// MARK: - DayActivitiesPageCell

/// 单页（某一天）的内容：有记录显示列表，无记录显示空状态
final class DayActivitiesPageCell: UICollectionViewCell {

    static let reuseID = "DayActivitiesPageCell"

    // MARK: - Subviews

    private lazy var listView = HomeActivitiesListView()
    private lazy var emptyView = HomeEmptyView()

    // MARK: - Initialization

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .clear
        contentView.addSubview(emptyView)
        contentView.addSubview(listView)
        emptyView.snp.makeConstraints { make in
					make.edges.equalTo(contentView.safeAreaLayoutGuide)
        }
        listView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Configure

    func configure(
        records: [ActivityRecordViewModel]?,
        useMiles: Bool,
        onTap: @escaping (String) -> Void,
        onMenu: @escaping (String, UIView) -> Void
    ) {
        // 数据尚未加载完成：先不展示内容（加载 HUD 由网络层 PathyAPIPlugin 统一显示）
        guard let records else {
            listView.isHidden = true
            emptyView.isHidden = true
            return
        }

        let isEmpty = records.isEmpty
        listView.alpha = 1
        emptyView.alpha = 1
        emptyView.isHidden = !isEmpty
        listView.isHidden = isEmpty

        listView.useMiles = useMiles
        listView.records = records
        listView.onTap = onTap
        listView.onMenu = onMenu
    }

    /// 带动画删除记录；若删空则淡入空状态
    func deleteRecord(id: String) {
        listView.deleteRecord(id: id) { [weak self] in
            guard let self, self.listView.isEmpty else { return }
            self.emptyView.alpha = 0
            self.emptyView.isHidden = false
            UIView.animate(withDuration: 0.25) {
                self.listView.alpha = 0
                self.emptyView.alpha = 1
            } completion: { _ in
                self.listView.isHidden = true
                self.listView.alpha = 1
            }
        }
    }
}
