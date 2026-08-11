//
//  EditVideoContentViewController.swift
//  Pathy
//
//  Created by liujie on 2026/8/7.
//

import UIKit
import SnapKit

/// Edit content 页的路由 ctx：勾选行程 + 取消勾选回调（同步 Select trips 的勾选态）
struct EditVideoContentContext {
	let trips: [PagedActivity]
	let onDeselect: (_ id: String) -> Void
}

/// 足迹视频·内容编辑页：每条选中行程一个编辑模块（caption ≤50 字 + Delete），
/// Create video 选档后提交生成任务
final class EditVideoContentViewController: BUDViewController {

	// MARK: - Properties

	private var trips: [PagedActivity]
	private let onDeselect: (_ id: String) -> Void
	/// activityId → caption（随输入实时更新，提交时过滤空串）
	private var captions: [String: String] = [:]

	// MARK: - Subviews

	private lazy var subtitleLabel = UILabel().then {
		$0.font = .bud.dmSansRegular(size: 14)
		$0.textColor = UIColor(hexString: "#7D7D7D")
	}

	private lazy var scrollView = UIScrollView().then {
		$0.showsVerticalScrollIndicator = false
		$0.keyboardDismissMode = .interactive
		$0.contentInset = UIEdgeInsets(top: 15, left: 0, bottom: 15, right: 0)
	}

	private lazy var stackView = UIStackView().then {
		$0.axis = .vertical
		// 行间分隔线在各行顶部：上一行输入框 —15— 分隔线 —15— 下一行标题
		$0.spacing = 15
	}

	private lazy var createButton = UIButton.bud.create(
		using: .prominentGlass().normal({ style in
			style.title = "Create video"
			style.textColor = .white
			style.font = .bud.dmSansSemiBold(size: 15)
			style.cornerStyle = .capsule
		})
	).then {
		$0.bud.addAction(for: .touchDown) { $0.bud.makeImpactHapticEffect() }
		$0.bud.addAction { [weak self] _ in self?.handleCreateVideo() }
	}

	// MARK: - Lifecycle

	init(context: EditVideoContentContext) {
		trips = context.trips
		onDeselect = context.onDeselect
		super.init(nibName: nil, bundle: nil)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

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
		view.addSubview(scrollView)
		view.addSubview(createButton)
		scrollView.addSubview(stackView)
	}

	private func layoutSubviews() {
		subtitleLabel.snp.makeConstraints { make in
			make.top.equalTo(safeAreaLayoutGuide).offset(10)
			make.left.right.equalToSuperview().inset(16)
		}
		scrollView.snp.makeConstraints { make in
			make.top.equalTo(subtitleLabel.snp.bottom)
			make.left.right.equalToSuperview()
			// 键盘收起时贴按钮上方；弹出时随自定义 safeArea 抬高，保证输入框可见
			make.bottom.lessThanOrEqualTo(createButton.snp.top).offset(-5)
			make.bottom.equalTo(safeAreaLayoutGuide).priority(.high)
		}
		stackView.snp.makeConstraints { make in
			make.edges.equalTo(scrollView.contentLayoutGuide).inset(
				UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
			)
			make.width.equalTo(scrollView.frameLayoutGuide).offset(-32)
		}
		createButton.snp.makeConstraints { make in
			make.left.right.equalTo(safeAreaLayoutGuide).inset(16)
			make.bottom.equalTo(safeAreaLayoutGuide).offset(-15)
			make.height.equalTo(48)
		}
	}

	private func configure() {
		view.backgroundColor = .white
		navBar.setTitle("Edit content")
		for (index, trip) in trips.enumerated() {
			let row = makeRow(for: trip)
			row.showsTopDivider = index > 0
			stackView.addArrangedSubview(row)
		}
		updateSubtitle()
		// 点输入区以外的空白收起键盘；不拦截触摸，按钮/聚焦各自照常响应
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleBlankTap))
		tap.cancelsTouchesInView = false
		tap.delegate = self
		view.addGestureRecognizer(tap)
	}

	private func makeRow(for trip: PagedActivity) -> TripCaptionEditRowView {
		let row = TripCaptionEditRowView(activity: trip)
		row.onCaptionChanged = { [weak self] caption in
			self?.captions[trip.id] = caption
		}
		row.onDelete = { [weak self, weak row] in
			guard let self, let row else { return }
			removeRow(row)
		}
		return row
	}

	// MARK: - Actions

	private func handleCreateVideo() {
		view.endEditing(true)
		presentQualityPicker()
	}

	@objc private func handleBlankTap() {
		view.endEditing(true)
	}

	// MARK: - Private

	/// 删除一条行程：移除编辑模块 + 同步取消 Select trips 勾选；删空则提示并返回
	private func removeRow(_ row: TripCaptionEditRowView) {
		let id = row.activityId
		trips.removeAll { $0.id == id }
		captions[id] = nil
		onDeselect(id)
		updateSubtitle()
		// 删的是首行时，下一行升为首行，隐藏其顶部分隔线（非首行删除时该行本就是隐藏，无副作用）
		stackView.arrangedSubviews
			.compactMap { $0 as? TripCaptionEditRowView }
			.first { $0 !== row }?
			.showsTopDivider = false
		UIView.animate(
			withDuration: 0.25,
			animations: {
				row.isHidden = true
				row.alpha = 0
			},
			completion: { _ in
				row.removeFromSuperview()
			}
		)
		if trips.isEmpty {
			HUD.showMessage("All trips removed")
			handleBack()
		}
	}

	private func updateSubtitle() {
		subtitleLabel.text = "\(trips.count) trips selected — add a caption"
	}

	/// 弹出 Video quality 选档；选中后提交生成任务并进入 Creating 页
	private func presentQualityPicker() {
		let picker = VideoQualitySheetController()
		picker.onSelect = { [weak self] quality in
			self?.submitGeneration(quality: quality)
		}
		// 呈现前按控制器自适应高度设置好 sheet detent（同单位选择弹窗）
		if let sheet = picker.sheetPresentationController {
			let height = picker.view.systemLayoutSizeFitting(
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
		present(picker, animated: true)
	}

	private func submitGeneration(quality: VideoQuality) {
		let request = VideoGenerationRequest(
			trips: trips,
			captions: captions.filter { !$0.value.isEmpty },
			quality: quality
		)
		let task = VideoGenerationManager.shared.submit(request)
		Task { [weak self] in
			guard let self else { return }
			// 携带任务 id：排队场景下 Creating 页的 Cancel 才能取消本次任务而非当前渲染任务
			await view.window?.bud.router?.open(
				route: .videoCreating,
				ctx: CreatingVideoViewController.Context(source: .creation, taskId: task?.id)
			)
			// 任务已提交，选行程/编辑内容页使命结束：移出导航栈，
			// Creating 页无论点返回还是侧滑都直接回 Map tab 首页
			navigationController?.viewControllers.removeAll {
				$0 is SelectTripsViewController || $0 === self
			}
		}
	}
}

// MARK: - UIGestureRecognizerDelegate

extension EditVideoContentViewController: UIGestureRecognizerDelegate {

	/// 空白收键盘的手势只吃真正的空白：按钮（Delete/清空/Create video）与输入框
	/// 走各自的行为，行内输入区（含空白处）点击是聚焦而非收起
	func gestureRecognizer(
		_ gestureRecognizer: UIGestureRecognizer,
		shouldReceive touch: UITouch
	) -> Bool {
		guard let view = touch.view else { return true }
		if view is UIControl || view is UITextField { return false }
		let inInputArea = stackView.arrangedSubviews
			.compactMap { $0 as? TripCaptionEditRowView }
			.contains { view.isDescendant(of: $0.captionInputArea) }
		return !inInputArea
	}
}
