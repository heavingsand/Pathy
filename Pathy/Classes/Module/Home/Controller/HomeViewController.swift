//
//  HomeViewController.swift
//  Pathy
//
//  Created by Pan on 2025/12/10.
//

import UIKit
import SnapKit
import Combine

class HomeViewController: BaseViewController {
    
    // MARK: - Properties
    
    private let viewModel = HomeViewModel()
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupUI()
        setupBindings()
        preWarmLocationManager()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        // 每次显示时刷新数据
        viewModel.refreshData()
    }
    
    // MARK: - Pre-warm
    
    /// 预热定位管理器，减少首次进入地图页面的卡顿
    private func preWarmLocationManager() {
        // 提前初始化 LocationManager 单例，避免在进入地图页面时才初始化
        _ = LocationManager.shared
    }
    
    // MARK: - Setup UI
    
    private func setupUI() {
        view.backgroundColor = .white
        
        // 添加标题
        let titleWidth = titleLabel.sizeThatFits(CGSize(width: 0, height: 26)).width
        let titleHeight = titleLabel.sizeThatFits(CGSize(width: titleWidth, height: 0)).height
        view.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(8)
            make.leading.equalToSuperview().offset(20)
            make.height.equalTo(titleHeight)
        }
        
        // 添加副标题
        let subTitleWidth = subtitleLabel.sizeThatFits(CGSize(width: 0, height: 18)).width
        let subTitleHeight = subtitleLabel.sizeThatFits(CGSize(width: subTitleWidth, height: 0)).height
        view.addSubview(subtitleLabel)
        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(24)
            make.leading.equalToSuperview().offset(20)
            make.height.equalTo(subTitleHeight)
        }
        
        // 添加周日历
        view.addSubview(weekCalendarView)
        weekCalendarView.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(10)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(80)
        }
        
        // 添加空状态视图
        view.addSubview(emptyStateView)
        emptyStateView.snp.makeConstraints { make in
            make.top.equalTo(weekCalendarView.snp.bottom)
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-100)
        }
        
        // 添加活动记录列表视图
        view.addSubview(activityListView)
        activityListView.snp.makeConstraints { make in
            make.top.equalTo(weekCalendarView.snp.bottom).offset(10)
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview()
        }
        
        // 添加按钮
        view.addSubview(addButton)
        addButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-13)
            make.width.height.equalTo(65)
        }
    }
    
    // MARK: - Bindings
    
    private func setupBindings() {
        // 监听空状态变化
        viewModel.$isEmptyState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isEmpty in
                self?.emptyStateView.isHidden = !isEmpty
                self?.activityListView.isHidden = isEmpty
            }
            .store(in: &cancellables)
        
        // 监听活动记录列表变化
        viewModel.$activityRecords
            .receive(on: DispatchQueue.main)
            .sink { [weak self] records in
                self?.activityListView.records = records
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Actions
    
    @objc private func handleAddButtonTapped() {
        viewModel.addNewRecord()
        // 跳转到地图页面
        navigationController?.pushViewController(MapViewController(), animated: true)
    }
    
    /// 处理记录点击
    private func handleRecordTapped(id: String) {
        // 可以添加查看详情的功能
        BUDLog("Record tapped: \(id)")
    }
    
    /// 处理记录菜单点击
    private func handleMenuTapped(id: String) {
        let alert = UIAlertController(
            title: nil,
            message: nil,
            preferredStyle: .actionSheet
        )

        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            self?.viewModel.deleteRecord(id: id)
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        present(alert, animated: true)
    }
    
    /// 显示日期选择器
    private func showDatePicker() {
        let currentDate = viewModel.getCurrentSelectedDate()
        let datePicker = BUDDatePickerController(initialDate: currentDate)
        
        datePicker.onDateSelected = { [weak self] selectedDate in
            self?.viewModel.jumpToDate(selectedDate)
        }
        
        present(datePicker, animated: false)
    }
    
    // MARK: - Lazyload
    
    /// 标题标签
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Pathy"
        label.font = .dmSansBold(size: 24)
        label.textColor = .black
        return label
    }()
    
    /// 副标题标签
    private lazy var subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Your Record"
        label.font = .blackAvenir(size: 16)
        label.textColor = .black
        return label
    }()
    
    /// 周日历视图
    private lazy var weekCalendarView: BUDWeekCalendarHostingView = {
        let view = BUDWeekCalendarHostingView(viewModel: viewModel.weekCalendarViewModel)
        view.onCalendarButtonTapped = { [weak self] in
            self?.showDatePicker()
        }
        return view
    }()
    
    /// 空状态视图
    private lazy var emptyStateView: HomeEmptyView = {
        let view = HomeEmptyView()
        return view
    }()
    
    /// 活动记录列表视图
    private lazy var activityListView: ActivityRecordListHostingView = {
        let view = ActivityRecordListHostingView()
        view.useMiles = viewModel.useMiles
        view.onTap = { [weak self] id in
            self?.handleRecordTapped(id: id)
        }
        view.onMenu = { [weak self] id in
            self?.handleMenuTapped(id: id)
        }
        return view
    }()
    
    /// 添加按钮
    private lazy var addButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "home_add"), for: .normal)
        button.addTarget(self, action: #selector(handleAddButtonTapped), for: .touchUpInside)
        button.layer.shadowColor = UIColor(red: 0, green: 0, blue: 0, alpha: 0.25).cgColor
        button.layer.shadowOpacity = 1
        button.layer.shadowRadius = 6.5
        button.layer.shadowOffset = CGSize(width: 0, height: 0)
        return button
    }()
    
}
