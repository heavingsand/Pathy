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
    
    private let viewModel = BUDHomeViewModel()
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - UI Components
    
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
    private lazy var emptyStateView: BUDHomeEmptyView = {
        let view = BUDHomeEmptyView()
        return view
    }()
    
    /// 添加按钮
    private lazy var addButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "home_add"), for: .normal)
        button.addTarget(self, action: #selector(handleAddButtonTapped), for: .touchUpInside)
        return button
    }()
    
    // MARK: - Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupUI()
        setupBindings()
        preWarmLocationManager()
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
        view.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(8)
            make.leading.equalToSuperview().offset(20)
        }
        
        // 添加副标题
        view.addSubview(subtitleLabel)
        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(24)
            make.leading.equalToSuperview().offset(20)
        }
        
        // 添加周日历
        view.addSubview(weekCalendarView)
        weekCalendarView.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(12)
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
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Actions
    
    @objc private func handleAddButtonTapped() {
        viewModel.addNewRecord()
        // 跳转到地图页面
        navigationController?.pushViewController(MapViewController(), animated: true)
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
}
