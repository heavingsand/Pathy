//
//  HomeViewController.swift
//  Pathy
//
//  Created by Pan on 2025/12/10.
//

import Combine
import Defaults
import SnapKit
import UIKit

class HomeViewController: BUDViewController {

	// MARK: - Properties

	private let viewModel = HomeViewModel()
	private var cancellables = Set<AnyCancellable>()
	private lazy var settingButton = NavigationButton(image: .homeSettings).then {
		$0.style = .plain
		$0.bud.addAction { [weak self] button in
			self?.gotoSettings()
		}
	}
	private lazy var paywallButton = NavigationButton.bud.create(
		using: .prominentGlass()
		.normal({ style in
			style.title = "Upgrade"
			style.font = .bud.medium(size: 14)
			style.cornerStyle = .capsule
			style.contentInsets = .init(top: 4, leading: 13, bottom: 4, trailing: 13)
		})
	).then {
		$0.style = .prominentGlass
		$0.bud.addAction { [weak self] _ in
			self?.gotoPaywall()
		}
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
		 label.font = .bud.black(size: 16)
		 label.textColor = .black
		 return label
	 }()

	 /// 周日历视图
	 private lazy var weekCalendarView: HomeRecordCalendarView = {
		 let view = HomeRecordCalendarView(
			 viewModel: viewModel.weekCalendarViewModel
		 )
		 view.onCalendarButtonTapped = { [weak self] in
			 self?.showDatePicker()
		 }
		 return view
	 }()

	 /// 按天翻页的活动列表容器
	 private lazy var activitiesPagerView: HomeActivitiesPagerView = {
		 let view = HomeActivitiesPagerView(
			 viewModel: viewModel.weekCalendarViewModel
		 )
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
		 let button = UIButton.bud.create(using: .prominentGlass().normal({ style in
			 style.image = .homeAdd
			 style.cornerStyle = .capsule
		 }))
		 button.layer.shadowColor =
			 UIColor(red: 0, green: 0, blue: 0, alpha: 0.25).cgColor
		 button.layer.shadowOpacity = 1
		 button.layer.shadowRadius = 6.5
		 button.layer.shadowOffset = CGSize(width: 0, height: 0)
		 button.layer.shadowPath = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 65, height: 65)).cgPath
		 button.bud.addAction { [weak self] _ in
			 self?.handleAddButtonTapped()
		 }
		 return button
	 }()

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()

		setupUI()
		preWarmLocationManager()
		observeSubscriptionStatus()
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)

		// 每次显示时刷新当前可见页的数据（覆盖从地图记录返回、删除后的场景）
		activitiesPagerView.reloadVisiblePages()
		// 剩余天数随日期变化，回到页面时重算；退订发生在 App 外且无交易事件，主动刷新捕捉
		refreshPaywallButton()
		Task { await SubscriptionManager.shared.refreshSubscriptionInfo() }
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
		view.addSubview(titleLabel)
		titleLabel.snp.makeConstraints { make in
			make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(8)
			make.leading.equalToSuperview().offset(18)
		}

		// 添加副标题
		view.addSubview(subtitleLabel)
		subtitleLabel.snp.makeConstraints { make in
			make.top.equalTo(titleLabel.snp.bottom).offset(24)
			make.leading.equalToSuperview().offset(20)
		}

		// 添加pro按钮
		view.addSubview(paywallButton)
		paywallButton.snp.makeConstraints { make in
			make.right.equalTo(view.safeAreaLayoutGuide).inset(15)
			make.centerY.equalTo(titleLabel)
		}
		
			// 添加设置按钮
		view.addSubview(settingButton)
		settingButton.snp.makeConstraints { make in
			make.right.equalTo(paywallButton.snp.left).offset(-10)
			make.centerY.equalTo(paywallButton)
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

	// MARK: - Subscription

	private func observeSubscriptionStatus() {
		refreshPaywallButton()
		NotificationCenter.default.publisher(for: .subscriptionStatusDidChange)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.refreshPaywallButton()
			}
			.store(in: &cancellables)
	}

	/// 按订阅态刷新右上角按钮：
	/// 订阅中显示 PRO（不可点）；已取消续订显示剩余天数；未订阅显示 Upgrade（后两者点击拉起付费墙）
	private func refreshPaywallButton() {
		let title: String
		var isTappable = true
		switch SubscriptionManager.shared.subscriptionInfo {
		case .subscribed:
			title = "PRO"
			isTappable = false
		case .cancelled(let until):
			if let until {
				let days = max(1, Int(ceil(until.timeIntervalSinceNow / 86400)))
				title = days == 1 ? "1 Day Left" : "\(days) Days Left"
			} else {
				title = "Upgrade"
			}
		case .notSubscribed:
			title = "Upgrade"
		}
		paywallButton.bud.update { cfg in
			cfg.updateNormal { $0.title = title }
		}
		paywallButton.isUserInteractionEnabled = isTappable
	}

	// MARK: - Actions

	private func handleAddButtonTapped() {
		Task { [weak self] in
			guard let self else { return }
			// 非会员先过付费墙，订阅成功才继续记录
			guard await Paywall.tryPass(from: self) else { return }
			viewModel.addNewRecord()
			// 跳转到地图页面
			navigationController?.pushViewController(
				MapViewController(),
				animated: true
			)
		}
	}

	/// 处理记录点击：跳转活动详情（详情数据由路由 resolver 拉取）
	private func handleRecordTapped(id: String) {
		Task { [weak self] in
			await self?.view.window?.bud.router?.open(route: .activityDetail(id: id))
		}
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
				ActionSheetAction(title: "Cancel", style: .cancel),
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
				HUD.showError("Failed to delete. Please try again.")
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
				CGSize(
					width: view.bounds.width,
					height: UIView.layoutFittingCompressedSize.height
				),
				withHorizontalFittingPriority: .required,
				verticalFittingPriority: .fittingSizeLevel
			).height
			sheet.detents = [.custom { _ in height }]
			sheet.preferredCornerRadius = 20
			sheet.prefersGrabberVisible = false
		}

		present(datePicker, animated: true)
	}

}

extension HomeViewController {
	private func gotoSettings() {
		Task { [weak self] in
			await self?.view.window?.bud.router?.open(route: .settings)
		}
	}

	private func gotoPaywall() {
		// 订阅中 / 订阅过的用户可关闭付费墙，从未订阅过的不可关闭
		let closable = SubscriptionManager.shared.isSubscribed || Defaults[.hasSubscribed]
		Task { [weak self] in
			await self?.view.window?.bud.router?.open(route: .paywall(closable: closable))
		}
	}
}
