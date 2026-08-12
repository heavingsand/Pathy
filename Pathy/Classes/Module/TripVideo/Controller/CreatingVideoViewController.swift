//
//  CreatingVideoViewController.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import UIKit
import SnapKit

/// 足迹视频·生成中页：提示可浏览其他 Tab，支持取消生成（二次确认）
final class CreatingVideoViewController: BUDViewController {

	// MARK: - Source

	/// 入口来源，决定返回/取消后的去向
	enum Source {
		/// 新建流程（Edit content 提交后进入）→ 回 Map tab 首页
		case creation
		/// 从生成历史进入 → 回 History
		case history
	}

	/// 路由 ctx：入口来源 + 本页对应的任务 id
	/// （Cancel 与成片自动进播放器都按它定位任务，而非笼统取当前渲染任务）
	struct Context {
		let source: Source
		/// nil = 未知（冷启动恢复等场景），回退为当前渲染任务
		let taskId: String?

		init(source: Source = .creation, taskId: String? = nil) {
			self.source = source
			self.taskId = taskId
		}
	}

	// MARK: - Properties

	private let source: Source
	/// 本页对应的 video_task 行 id（可能是排队中任务，不一定是当前渲染任务）
	private let taskId: String?

	private static let accentColor = UIColor(hexString: "#778AFD")
	private static let breathAnimationKey = "creating.icon.breath"

	// MARK: - Subviews

	private lazy var contentView = UIView()

	private lazy var iconView = UIImageView(
		image: UIImage(named: "map-video-generating")
	).then {
		$0.contentMode = .scaleAspectFit
	}

	/// 文案随本页任务状态实时刷新（见 `updateTitle()`），初始给等待态避免首帧闪现
	private lazy var titleLabel = UILabel().then {
		$0.text = "Waiting to start..."
		$0.font = .bud.dmSansSemiBold(size: 17)
		$0.textColor = Self.accentColor
		$0.textAlignment = .center
	}

	private lazy var descriptionLabel = UILabel().then {
		$0.text = "You can browse other tabs. Just keep the app open until it's ready."
		$0.font = .bud.dmSansRegular(size: 13)
		$0.textColor = UIColor(hexString: "#AFAFAF")
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	/// 描边次按钮（自带描边能力的 ButtonStyle.stroke 首次使用）
	private lazy var cancelButton = UIButton.bud.create(
		using: .plain().normal({ style in
			style.title = "Cancel video"
			style.font = .bud.medium(size: 14)
			style.textColor = Self.accentColor
			style.backgroundColor = .clear
			style.cornerStyle = .fixed
			style.cornerRadius = 5
			style.stroke = StrokeStyle(width: 1, color: Self.accentColor)
			style.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 13, bottom: 8, trailing: 13)
		})
	).then {
		$0.bud.addAction { [weak self] _ in self?.handleCancelTapped() }
	}

	// MARK: - Lifecycle

	init(context: Context = Context()) {
		source = context.source
		taskId = context.taskId
		super.init(nibName: nil, bundle: nil)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		updateIconAnimation()
	}

	override func viewWillDisappear(_ animated: Bool) {
		super.viewWillDisappear(animated)
		iconView.layer.removeAnimation(forKey: Self.breathAnimationKey)
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	private func addSubviews() {
		view.addSubview(contentView)
		contentView.addSubview(iconView)
		contentView.addSubview(titleLabel)
		contentView.addSubview(descriptionLabel)
		contentView.addSubview(cancelButton)
	}

	private func layoutSubviews() {
		// 整块内容（图标到按钮）在安全区内垂直居中
		contentView.snp.makeConstraints { make in
			make.centerY.equalTo(safeAreaLayoutGuide)
			make.left.right.equalToSuperview().inset(30)
		}
		iconView.snp.makeConstraints { make in
			make.top.equalToSuperview()
			make.centerX.equalToSuperview()
			make.width.height.equalTo(50)
		}
		titleLabel.snp.makeConstraints { make in
			make.top.equalTo(iconView.snp.bottom).offset(22)
			make.left.right.equalToSuperview()
		}
		descriptionLabel.snp.makeConstraints { make in
			make.top.equalTo(titleLabel.snp.bottom).offset(15)
			make.centerX.equalToSuperview()
			make.width.lessThanOrEqualTo(295)
		}
		cancelButton.snp.makeConstraints { make in
			make.top.equalTo(descriptionLabel.snp.bottom).offset(40)
			make.centerX.equalToSuperview()
			make.bottom.equalToSuperview()
		}
	}

	private func configure() {
		view.backgroundColor = .white
		navBar.setTitle("Creating your video")
		// 冷启动恢复的待续渲任务随本页出现实际开渲
		VideoGenerationManager.shared.resumeGenerationIfNeeded()
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleGenerationStateChanged),
			name: .videoGenerationStateDidChange,
			object: nil
		)
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(handleTaskDidComplete(_:)),
			name: .videoGenerationTaskDidComplete,
			object: nil
		)
		// 队列结构变化（本页排队任务被拉起、别的任务取消/完成）也要刷新标题
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(updateTitle),
			name: .videoTaskQueueDidChange,
			object: nil
		)
		// 进后台时 CAAnimation 会被系统摘除，回前台需重加
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(updateIconAnimation),
			name: UIApplication.willEnterForegroundNotification,
			object: nil
		)
		NotificationCenter.default.addObserver(
			self,
			selector: #selector(updateIconAnimation),
			name: UIAccessibility.reduceMotionStatusDidChangeNotification,
			object: nil
		)
		updateTitle()
	}

	// MARK: - Icon Animation

	/// 星星图标呼吸：缩放 + 明暗循环。先摘再加避免重复叠加，减弱动态效果时静止
	@objc private func updateIconAnimation() {
		iconView.layer.removeAnimation(forKey: Self.breathAnimationKey)
		guard viewIfLoaded?.window != nil, !UIAccessibility.isReduceMotionEnabled else { return }

		let scale = CABasicAnimation(keyPath: "transform.scale")
		scale.fromValue = 1
		scale.toValue = 1.12

		let fade = CABasicAnimation(keyPath: "opacity")
		fade.fromValue = 1
		fade.toValue = 0.65

		let animation = CAAnimationGroup()
		animation.animations = [scale, fade]
		animation.duration = 1
		// 一去一回构成「呼吸」，整周期 2s
		animation.autoreverses = true
		animation.repeatCount = .infinity
		animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
		iconView.layer.add(animation, forKey: Self.breathAnimationKey)
	}

	// MARK: - Generation State

	/// 标题随本页任务状态实时刷新：本页任务推进中 → 进度；排队中/真的停住了 → 等待文案。
	/// 失败但已排上自动续渲的任务算「推进中」——它几秒后就会从断点接上，
	/// 若也显示等待文案，用户无从分辨「马上回来」与「彻底停住」
	@objc private func updateTitle() {
		let manager = VideoGenerationManager.shared
		// taskId 为 nil（冷启动恢复等）时回退为当前渲染任务，口径与 Cancel 一致
		guard let id = taskId ?? manager.currentTaskId, id == manager.currentTaskId else {
			titleLabel.text = "Waiting to start..."
			return
		}
		let isWorking: Bool
		switch manager.state {
		case .generating:
			isWorking = true
		case .failed:
			isWorking = manager.isAutoRetrying
		case .idle:
			isWorking = false
		}
		guard isWorking else {
			titleLabel.text = "Waiting to start..."
			return
		}
		// .failed 待续渲时 currentProgress 给的是断点估算，与渲染中同一口径
		let percent = Int(min(max(manager.currentProgress, 0), 1) * 100)
		titleLabel.text = "Rendering · \(percent)%"
	}

	/// 失败 → 只有在确实停住（自动续渲已排不上）时才提示，
	/// 否则每次可自愈的失败都弹一次错误，而任务几秒后就自己接上了
	@objc private func handleGenerationStateChanged() {
		updateTitle()
		let manager = VideoGenerationManager.shared
		switch manager.state {
		case .failed where !manager.isAutoRetrying:
			HUD.showError("Failed to create video")
		case .failed, .idle, .generating:
			break
		}
	}

	/// 成片且本页可见 → 自动进播放器（并把本页移出导航栈）
	@objc private func handleTaskDidComplete(_ notification: Notification) {
		guard viewIfLoaded?.window != nil,
			navigationController?.topViewController === self else { return }
		guard let record = notification.userInfo?["record"] as? TripVideoRecord else { return }
		// 只响应本页对应任务的成片（成片记录 id 即任务行 id）；
		// 从 History 进入排队任务时，别的任务完成不应把本页顶进它的播放器
		guard taskId == nil || record.id == taskId else { return }
		Task { [weak self] in
			guard let self else { return }
			await view.window?.bud.router?.open(route: .videoPlayer, ctx: record)
			navigationController?.viewControllers.removeAll { $0 === self }
		}
	}

	// MARK: - Actions

	/// 返回箭头：生成任务继续，直接回入口来源页
	override func handleBack() {
		exitToSource()
	}

	private func handleCancelTapped() {
		let popupView = CancelVideoPopupView()
		let popupController = presentation.presentPopup(popupView)
		popupView.onKeep = { [weak popupController] in
			popupController?.dismiss(animated: true)
		}
		// 先等弹窗关闭动画完成再取消并回退
		popupView.onConfirm = { [weak self, weak popupController] in
			popupController?.dismiss(animated: true) {
				guard let self else { return }
				// 取消本页对应的任务（排队中任务仅移除，不影响正在渲染的）；
				// 未携带 id 时回退为当前渲染任务
				let manager = VideoGenerationManager.shared
				if let taskId = self.taskId ?? manager.currentTaskId {
					manager.cancel(taskId: taskId)
				}
				self.exitToSource()
			}
		}
	}

	// MARK: - Private

	/// 按入口来源回退：新建流程回 Map tab 首页（栈根即 MapViewController）；历史入口回上一页
	private func exitToSource() {
		switch source {
		case .creation:
			navigationController?.popToRootViewController(animated: true)
		case .history:
			super.handleBack()
		}
	}
}
