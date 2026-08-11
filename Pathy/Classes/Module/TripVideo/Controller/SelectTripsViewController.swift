//
//  SelectTripsViewController.swift
//  Pathy
//
//  Created by liujie on 2026/8/7.
//

import UIKit
import MJRefresh
import SnapKit

/// 足迹视频·选择行程页：分页展示有效行程，最多勾选 10 条后进入内容编辑
final class SelectTripsViewController: BUDViewController {

	// MARK: - Properties

	private let viewModel = SelectTripsViewModel()
	/// 空状态（加载成功且无任何行程）：隐藏计数副标题，底部按钮变 "Back to Map"
	private var isEmptyState = false

	// MARK: - Subviews

	private lazy var subtitleLabel = UILabel().then {
		$0.font = .bud.dmSansRegular(size: 14)
		$0.textColor = UIColor(hexString: "#7D7D7D")
		$0.textAlignment = .left
	}

	private lazy var tableView = UITableView(frame: .zero, style: .plain).then {
		$0.backgroundColor = .clear
		$0.separatorStyle = .none
		$0.rowHeight = UITableView.automaticDimension
		$0.estimatedRowHeight = 98
		$0.showsVerticalScrollIndicator = false
		// 列表底边在按钮上方，无需为悬浮按钮预留滚动空间
		$0.contentInset = UIEdgeInsets(top: 5, left: 0, bottom: 0, right: 0)
		$0.register(TripSelectCell.self, forCellReuseIdentifier: TripSelectCell.reuseID)
		$0.dataSource = self
		$0.delegate = self
	}

	/// 首页加载指示器（分页 footer 只覆盖后续页），与 footer 同款菊花
	private lazy var loadingIndicator = LoadingIndicatorView().then {
		$0.isHidden = true
	}

	private lazy var emptyStateView = TripVideoEmptyStateView(
		title: "No trips yet",
		message: "Record a few drives, then come back to create your video."
	).then {
		$0.isHidden = true
	}

	/// prominentGlass 自带品牌渐变胶囊背景（iOS 26 为 Liquid Glass），无需额外渐变容器
	private lazy var continueButton = UIButton.bud.create(
		using: .prominentGlass().normal({ style in
			style.textColor = .white
			style.font = .bud.dmSansSemiBold(size: 15)
			style.cornerStyle = .capsule
		})
	).then {
		$0.bud.addAction(for: .touchDown) { $0.bud.makeImpactHapticEffect() }
		$0.bud.addAction { [weak self] _ in self?.handleContinue() }
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	private func addSubviews() {
		view.addSubview(subtitleLabel)
		view.addSubview(tableView)
		view.addSubview(loadingIndicator)
		view.addSubview(emptyStateView)
		view.addSubview(continueButton)
	}

	private func layoutSubviews() {
		subtitleLabel.snp.makeConstraints { make in
			make.top.equalTo(safeAreaLayoutGuide).offset(10)
			make.left.right.equalToSuperview().inset(16)
		}
		tableView.snp.makeConstraints { make in
			make.top.equalTo(subtitleLabel.snp.bottom).offset(5)
			make.left.right.equalToSuperview()
			make.bottom.equalTo(continueButton.snp.top).offset(-5)
		}
		loadingIndicator.snp.makeConstraints { make in
			make.center.equalTo(tableView)
			make.width.height.equalTo(TripLoadMoreFooter.indicatorSide)
		}
		emptyStateView.snp.makeConstraints { make in
			make.center.equalTo(tableView)
		}
		continueButton.snp.makeConstraints { make in
			make.left.right.equalTo(view.safeAreaLayoutGuide).inset(16)
			make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-15)
			make.height.equalTo(48)
		}
	}

	private func configure() {
		view.backgroundColor = UIColor(hexString: "#F2F2F3")
		navBar.setTitle("Select trips")
		navBar.setRightItem(title: "My video", style: .plain) { [weak self] in
			self?.handleHistory()
		}

		tableView.mj_footer = TripLoadMoreFooter { [weak self] in
			guard let self else { return }
			Task { await self.viewModel.loadNextPage() }
		}

		viewModel.onPageLoaded = { [weak self] succeeded in
			self?.handlePageLoaded(succeeded: succeeded)
		}

		updateSelectionUI()
		loadingIndicator.isHidden = false
		loadingIndicator.startAnimating()
		Task { await viewModel.loadNextPage() }
	}

	// MARK: - Actions

	private func handleContinue() {
		if isEmptyState {
			handleBack()
			return
		}
		let selected = viewModel.selectedActivities
		guard !selected.isEmpty else { return }
		// Edit content 页删除行程时经此回调同步本页勾选态
		let context = EditVideoContentContext(
			trips: selected,
			onDeselect: { [weak self] id in
				self?.handleDeselect(id: id)
			}
		)
		Task { [weak self] in
			guard let self else { return }
			await view.window?.bud.router?.open(route: .videoEditContent, ctx: context)
		}
	}

	/// Edit content 页删除行程后的同步：取消勾选 + 刷新对应可见行 + 更新计数
	private func handleDeselect(id: String) {
		viewModel.deselect(id: id)
		if let index = viewModel.items.firstIndex(where: { $0.id == id }) {
			let indexPath = IndexPath(row: index, section: 0)
			if let cell = tableView.cellForRow(at: indexPath) as? TripSelectCell {
				cell.setChecked(false)
			}
		}
		updateSelectionUI()
	}

	private func handleHistory() {
		Task { [weak self] in
			guard let self else { return }
			await view.window?.bud.router?.open(route: .videoHistory)
		}
	}

	// MARK: - Private

	private func handlePageLoaded(succeeded: Bool) {
		loadingIndicator.stopAnimating()
		loadingIndicator.isHidden = true
		tableView.reloadData()
		// 加载成功且确无行程才显示空状态（失败留给 footer 重试，避免误导）
		isEmptyState = succeeded && viewModel.items.isEmpty
		emptyStateView.isHidden = !isEmptyState
		subtitleLabel.isHidden = isEmptyState
		updateSelectionUI()
		guard let footer = tableView.mj_footer else { return }
		if !succeeded {
			// 失败复位 footer，用户继续上拉即可重试
			footer.endRefreshing()
			return
		}
		if viewModel.hasMore {
			footer.endRefreshing()
		} else {
			footer.endRefreshingWithNoMoreData()
		}
	}

	private func updateSelectionUI() {
		if isEmptyState {
			continueButton.bud.update { cfg in
				cfg.updateNormal { style in
					style.title = "Back to Map"
				}
			}
			continueButton.isEnabled = true
			continueButton.alpha = 1
			return
		}
		let count = viewModel.selectedIDs.count
		let max = SelectTripsViewModel.maxSelection
		subtitleLabel.text = "\(count)/\(max) trips selected"
		continueButton.bud.update { cfg in
			cfg.updateNormal { style in
				style.title = "Continue · \(count)/\(max) selected"
			}
		}
		// 置灰惯例：isEnabled=false + alpha 0.5。
		// iOS 26 以下 prominentGlass 的 alpha 由样式引擎按状态重算（禁用即 0.5），
		// 这里的手动赋值覆盖 iOS 26 的 Liquid Glass 路径
		continueButton.isEnabled = count > 0
		continueButton.alpha = count > 0 ? 1 : 0.5
	}
}

// MARK: - UITableViewDataSource

extension SelectTripsViewController: UITableViewDataSource {

	func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
		viewModel.items.count
	}

	func tableView(
		_ tableView: UITableView,
		cellForRowAt indexPath: IndexPath
	) -> UITableViewCell {
		let cell = tableView.dequeueReusableCell(
			withIdentifier: TripSelectCell.reuseID,
			for: indexPath
		)
		if let cell = cell as? TripSelectCell {
			let activity = viewModel.items[indexPath.row]
			cell.configure(
				activity: activity,
				isChecked: viewModel.isSelected(id: activity.id)
			)
		}
		return cell
	}
}

// MARK: - UITableViewDelegate

extension SelectTripsViewController: UITableViewDelegate {

	func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
		let activity = viewModel.items[indexPath.row]
		// 满 10 条时未勾选行禁止勾选（无变化则不刷新）
		guard viewModel.toggleSelection(id: activity.id) else { return }
		if let cell = tableView.cellForRow(at: indexPath) as? TripSelectCell {
			cell.setChecked(viewModel.isSelected(id: activity.id))
		}
		updateSelectionUI()
	}
}
