//
//  VideoHistoryViewController.swift
//  Pathy
//
//  Created by liujie on 2026/8/7.
//

import SnapKit
import UIKit

/// 足迹视频·生成历史页：全部任务列表（渲染中 → 排队中 → 已完成），
/// 未完成任务可取消（二次确认），成片可分享/回看
final class VideoHistoryViewController: BUDViewController {

	// MARK: - Properties

	private var tasks: [VideoTask] = []

	// MARK: - Subviews

	private lazy var tableView = UITableView(frame: .zero, style: .plain).then {
		$0.backgroundColor = .clear
		$0.separatorStyle = .none
		$0.rowHeight = UITableView.automaticDimension
		$0.estimatedRowHeight = 73
		$0.showsVerticalScrollIndicator = false
		$0.contentInset = UIEdgeInsets(top: 12, left: 0, bottom: 12, right: 0)
		$0.register(VideoHistoryCell.self, forCellReuseIdentifier: VideoHistoryCell.reuseID)
		$0.dataSource = self
		$0.delegate = self
	}

	private lazy var emptyStateView = TripVideoEmptyStateView(
		title: "No videos yet",
		message: "Create a footprint video from the Map tab."
	).then {
		$0.isHidden = true
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		reload()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		// 冷启动恢复的待续渲任务/排队队头随本页出现拉起
		VideoGenerationManager.shared.resumeGenerationIfNeeded()
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	private func addSubviews() {
		view.addSubview(tableView)
		view.addSubview(emptyStateView)
	}

	private func layoutSubviews() {
		tableView.snp.makeConstraints { make in
			make.top.equalTo(safeAreaLayoutGuide)
			make.left.right.bottom.equalToSuperview()
		}
		emptyStateView.snp.makeConstraints { make in
			make.center.equalTo(safeAreaLayoutGuide)
		}
	}

	private func configure() {
		view.backgroundColor = .white
		navBar.setTitle("My video")
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleQueueChanged),
			name: .videoTaskQueueDidChange,
			object: nil
		)
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleGenerationStateChanged),
			name: .videoGenerationStateDidChange,
			object: nil
		)
	}

	// MARK: - Data

	private func reload() {
		tasks = VideoTaskDatabase.shared.allTasksForHistory()
		emptyStateView.isHidden = !tasks.isEmpty
		tableView.reloadData()
	}

	@objc private func handleQueueChanged() {
		reload()
	}

	/// 渲染进度只原位刷新当前任务行的副标题，避免整表 reload 闪烁
	@objc private func handleGenerationStateChanged() {
		switch VideoGenerationManager.shared.state {
		case .generating(let progress):
			guard let currentId = VideoGenerationManager.shared.currentTaskId,
				let row = tasks.firstIndex(where: { $0.id == currentId }),
				let cell = tableView.cellForRow(at: IndexPath(row: row, section: 0))
					as? VideoHistoryCell
			else { return }
			cell.updateProgress(progress)
		case .idle, .failed:
			reload()
		}
	}

	// MARK: - Actions

	/// 最右侧按钮：未完成 → 取消生成；成片 → 删除（均二次确认）
	private func handleAction(for task: VideoTask) {
		switch task.state {
		case .waiting, .rendering:
			presentCancelPopup(taskId: task.id)
		case .completed:
			presentDeletePopup(task: task)
		}
	}

	private func presentCancelPopup(taskId: String) {
		let popupView = CancelVideoPopupView()
		let popupController = presentation.presentPopup(popupView)
		popupView.onKeep = { [weak popupController] in
			popupController?.dismiss(animated: true)
		}
		// 先等弹窗关闭动画完成再取消（队列变化通知会驱动列表刷新）
		popupView.onConfirm = { [weak popupController] in
			popupController?.dismiss(animated: true) {
				VideoGenerationManager.shared.cancel(taskId: taskId)
			}
		}
	}

	private func presentDeletePopup(task: VideoTask) {
		let popupView = DeleteVideoConfirmPopupView()
		let popupController = presentation.presentPopup(popupView)
		popupView.onCancel = { [weak popupController] in
			popupController?.dismiss(animated: true)
		}
		// 先等弹窗关闭动画完成再删除，避免删除后列表刷新与转场动画打架
		popupView.onDelete = { [weak self, weak popupController] in
			popupController?.dismiss(animated: true) {
				self?.deleteVideo(task: task)
			}
		}
	}

	/// 删除成片：先删本地 mp4 再删数据库行，最后带动画移除该行
	private func deleteVideo(task: VideoTask) {
		if let record = task.record {
			VideoTaskStore.deleteVideo(for: record)
		}
		VideoTaskDatabase.shared.delete(id: task.id)
		guard let row = tasks.firstIndex(where: { $0.id == task.id }) else {
			reload()
			return
		}
		tableView.performBatchUpdates {
			tasks.remove(at: row)
			tableView.deleteRows(at: [IndexPath(row: row, section: 0)], with: .fade)
		} completion: { [weak self] _ in
			// 等行淡出结束再显示空态，避免空态从正在消失的行后面透出来
			guard let self else { return }
			emptyStateView.isHidden = !tasks.isEmpty
		}
	}
}

// MARK: - UITableViewDataSource

extension VideoHistoryViewController: UITableViewDataSource {

	func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
		tasks.count
	}

	func tableView(
		_ tableView: UITableView,
		cellForRowAt indexPath: IndexPath
	) -> UITableViewCell {
		let cell = tableView.dequeueReusableCell(
			withIdentifier: VideoHistoryCell.reuseID,
			for: indexPath
		)
		let task = tasks[indexPath.row]
		if let cell = cell as? VideoHistoryCell {
			let manager = VideoGenerationManager.shared
			let progress = task.id == manager.currentTaskId ? manager.currentProgress : nil
			cell.configure(task: task, progress: progress)
			cell.onAction = { [weak self] in
				self?.handleAction(for: task)
			}
			cell.onShare = { [weak self, weak cell] in
				guard let self, let cell, let record = task.record else { return }
				TripVideoSharing.presentShareSheet(for: record, from: self, sourceView: cell)
			}
		}
		return cell
	}
}

// MARK: - UITableViewDelegate

extension VideoHistoryViewController: UITableViewDelegate {

	/// 整行点击：未完成 → 生成中页；成片 → 播放器回看
	func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
		let task = tasks[indexPath.row]
		Task { [weak self] in
			guard let self else { return }
			switch task.state {
			case .waiting, .rendering:
				await view.window?.bud.router?.open(
					route: .videoCreating,
					ctx: CreatingVideoViewController.Context(source: .history, taskId: task.id)
				)
			case .completed:
				guard let record = task.record else { return }
				await view.window?.bud.router?.open(route: .videoPlayer, ctx: record)
			}
		}
	}
}
