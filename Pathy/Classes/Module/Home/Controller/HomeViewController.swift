//
//  HomeViewController.swift
//  Pathy
//
//  Created by Pan on 2025/12/10.
//

import UIKit
import SnapKit
import SVProgressHUD

class HomeViewController: BaseViewController {

    // MARK: - Properties

    private let viewModel = HomeViewModel()

    // MARK: - Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()

        setupUI()
        preWarmLocationManager()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        // 每次显示时刷新当前可见页的数据（覆盖从地图记录返回、删除后的场景）
        activitiesPagerView.reloadVisiblePages()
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
			navBar.setBackButtonHidden(true)
        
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
        
        // 添加按天翻页的活动列表容器
        view.addSubview(activitiesPagerView)
        activitiesPagerView.snp.makeConstraints { make in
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
    private func handleMenuTapped(id: String, sourceView: UIView) {
        presentHomeMenu(
            title: nil,
            message: nil,
            sourceView: sourceView,
            actions: [
                ActionSheetAction(title: "Delete", style: .destructive) { [weak self] in
                    self?.deleteRecord(id: id)
                },
                ActionSheetAction(title: "Cancel", style: .cancel)
            ]
        )
    }

    /// 请求后端删除记录，成功后做列表移除动画，失败提示用户
    private func deleteRecord(id: String) {
        Task { [weak self] in
            guard let self else { return }
            let success = await self.viewModel.deleteRecord(id: id)
            if success {
                self.activitiesPagerView.deleteRecord(id: id)
            } else {
                SVProgressHUD.showError(withStatus: "Failed to delete. Please try again.")
            }
        }
    }
    
    /// 显示日期选择器
	private func showDatePicker() {
		let currentDate = viewModel.getCurrentSelectedDate()
		let datePicker = DatePickerSheetController(initialDate: currentDate)
		
		datePicker.onDateSelected = { [weak self] selectedDate in
			self?.viewModel.jumpToDate(selectedDate)
		}

		// 呈现前按控制器自适应高度设置好 sheet detent
		if let sheet = datePicker.sheetPresentationController {
			let height = datePicker.view.systemLayoutSizeFitting(
				CGSize(width: view.bounds.width, height: UIView.layoutFittingCompressedSize.height),
				withHorizontalFittingPriority: .required,
				verticalFittingPriority: .fittingSizeLevel
			).height
			sheet.detents = [.custom { _ in height }]
			sheet.preferredCornerRadius = 20
			sheet.prefersGrabberVisible = false
		}

		present(datePicker, animated: true)
    }
    
    // MARK: - Lazyload
    
    /// 标题标签
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Pathy"
        label.font = .bud.dmSansBold(size: 24)
        label.textColor = .black
        return label
    }()
    
    /// 副标题标签
    private lazy var subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Your Record"
        label.font = .bud.blackAvenir(size: 16)
        label.textColor = .black
        return label
    }()
    
    /// 周日历视图
    private lazy var weekCalendarView: HomeRecordCalendarView = {
        let view = HomeRecordCalendarView(viewModel: viewModel.weekCalendarViewModel)
        view.onCalendarButtonTapped = { [weak self] in
            self?.showDatePicker()
        }
        return view
    }()
    
    /// 按天翻页的活动列表容器
    private lazy var activitiesPagerView: HomeActivitiesPagerView = {
        let view = HomeActivitiesPagerView(viewModel: viewModel.weekCalendarViewModel)
        view.useMiles = viewModel.useMiles
        view.recordsProvider = { [weak viewModel] date in
            viewModel?.records(for: date)
        }
        view.onNeedsLoad = { [weak viewModel] date, onUpdate in
            viewModel?.loadRecordsIfNeeded(for: date, onUpdate: onUpdate)
        }
        view.onTap = { [weak self] id in
            self?.handleRecordTapped(id: id)
        }
        view.onMenu = { [weak self] id, source in
            self?.handleMenuTapped(id: id, sourceView: source)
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
