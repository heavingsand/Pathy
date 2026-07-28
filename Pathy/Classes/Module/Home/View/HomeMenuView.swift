//
//  HomeMenuView.swift
//  Pathy
//
//  Created by Pan on 2025/12/26.
//

import QuickLayout
import SnapKit
import UIKit

public struct ActionSheetAction {

	public enum Style {
		case `default`
		case destructive
		case cancel
	}

	public let title: String
	public let style: Style
	/// 非 nil 时覆盖 style 的默认文本颜色
	public let textColor: UIColor?
	public let handler: (() -> Void)?

	public init(
		title: String,
		style: Style = .default,
		textColor: UIColor? = nil,
		handler: (() -> Void)? = nil
	) {
		self.title = title
		self.style = style
		self.textColor = textColor
		self.handler = handler
	}
}

public extension UIViewController {

	/// 弹出自定义样式的底部操作条（替代系统 `UIAlertController(.actionSheet)`）
	/// - Parameters:
	///   - title: 已废弃，自定义样式无标题区，保留参数兼容旧调用
	///   - message: 已废弃，同上
	///   - sourceView: 已废弃，底部操作条全宽呈现，无需 popover 锚点
	///   - actions: 操作项列表
	///   - dimmingColor: 背景蒙层颜色
	func presentHomeMenu(
		title: String? = nil,
		message: String? = nil,
		sourceView: UIView? = nil,
		actions: [ActionSheetAction],
		dimmingColor: UIColor = UIColor.black.withAlphaComponent(0.6)
	) {
		let controller = ActionSheetController(actions: actions, dimmingColor: dimmingColor)
		present(controller, animated: false)
	}
}

// MARK: - ActionSheetView

/// 底部操作条内容：按 action 顺序纵向排列的圆角按钮
@QuickLayout
private final class ActionSheetView: UIView {

	/// 点击某个操作项（含 cancel）
	var onSelect: ((ActionSheetAction) -> Void)?

	private let actions: [ActionSheetAction]
	private let buttons: [UIButton]

	private static let buttonHeight: CGFloat = 49
	private static let buttonSpacing: CGFloat = 6
	private static let horizontalInset: CGFloat = 7

	init(actions: [ActionSheetAction]) {
		self.actions = actions
		self.buttons = actions.map { Self.makeButton(for: $0) }
		super.init(frame: .zero)
		for (index, button) in buttons.enumerated() {
			button.tag = index
			button.addTarget(self, action: #selector(handleTap(_:)), for: .touchUpInside)
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	var body: Layout {
		VStack(spacing: Self.buttonSpacing) {
			for button in buttons {
				button.resizable().frame(height: Self.buttonHeight)
			}
		}
		.padding(.horizontal, Self.horizontalInset)
	}

	/// 高度固定由按钮数决定，宽度交给外部约束
	override var intrinsicContentSize: CGSize {
		let count = CGFloat(buttons.count)
		let height = count * Self.buttonHeight + max(0, count - 1) * Self.buttonSpacing
		return CGSize(width: UIView.noIntrinsicMetric, height: height)
	}

	@objc private func handleTap(_ sender: UIButton) {
		guard actions.indices.contains(sender.tag) else { return }
		onSelect?(actions[sender.tag])
	}

	private static func makeButton(for action: ActionSheetAction) -> UIButton {
		UIButton(type: .system).then {
			$0.setTitle(action.title, for: .normal)
			$0.titleLabel?.font = .bud.medium(size: 16)
			$0.layer.cornerRadius = 10
			$0.layer.masksToBounds = true
			switch action.style {
			case .default:
				$0.backgroundColor = UIColor(hexString: "#F1F1F1")
				$0.setTitleColor(.black, for: .normal)
			case .destructive:
				$0.backgroundColor = UIColor(hexString: "#F1F1F1")
				$0.setTitleColor(UIColor(hexString: "#FF383C"), for: .normal)
			case .cancel:
				$0.backgroundColor = .white
				$0.setTitleColor(UIColor(hexString: "#007AFF"), for: .normal)
			}
			if let textColor = action.textColor {
				$0.setTitleColor(textColor, for: .normal)
			}
		}
	}
}

// MARK: - ActionSheetController

/// 承载操作条的全屏透明控制器：遮罩淡入 + 操作条从底部滑入，
/// 点按钮或遮罩收起后再回调 handler（语义与 UIAlertController 一致）
private final class ActionSheetController: UIViewController {

	private let actions: [ActionSheetAction]
	private let dimmingColor: UIColor
	private var isDismissing = false

	private static let animationDuration: TimeInterval = 0.25
	/// 无底部安全区设备（无 Home 指示条）的兜底下边距
	private static let fallbackBottomInset: CGFloat = 8

	private lazy var dimmingView = UIView().then {
		$0.backgroundColor = dimmingColor
		$0.alpha = 0
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleBackgroundTap))
		$0.addGestureRecognizer(tap)
	}

	private lazy var sheetView = ActionSheetView(actions: actions).then {
		$0.onSelect = { [weak self] action in
			self?.dismissSheet(then: action.handler)
		}
	}

	init(
		actions: [ActionSheetAction],
		dimmingColor: UIColor = UIColor.black.withAlphaComponent(0.6)
	) {
		self.actions = actions
		self.dimmingColor = dimmingColor
		super.init(nibName: nil, bundle: nil)
		modalPresentationStyle = .overFullScreen
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		view.backgroundColor = .clear
		view.addSubview(dimmingView)
		view.addSubview(sheetView)
		dimmingView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		sheetView.snp.makeConstraints { make in
			make.leading.trailing.equalToSuperview()
			// 贴安全区底；无安全区设备退让为距屏幕底 8pt
			make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide)
			make.bottom.equalToSuperview()
				.offset(-Self.fallbackBottomInset)
				.priority(.high)
		}
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		// 布局定型后把操作条移出屏幕底，等 didAppear 播放滑入动画
		view.layoutIfNeeded()
		sheetView.transform = CGAffineTransform(
			translationX: 0,
			y: view.bounds.height - sheetView.frame.minY
		)
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		UIView.animate(withDuration: Self.animationDuration) {
			self.dimmingView.alpha = 1
			self.sheetView.transform = .identity
		}
	}

	@objc private func handleBackgroundTap() {
		dismissSheet(then: nil)
	}

	/// 播放收起动画并 dismiss，完成后回调 handler
	private func dismissSheet(then handler: (() -> Void)?) {
		guard !isDismissing else { return }
		isDismissing = true
		UIView.animate(withDuration: Self.animationDuration) {
			self.dimmingView.alpha = 0
			self.sheetView.transform = CGAffineTransform(
				translationX: 0,
				y: self.view.bounds.height - self.sheetView.frame.minY
			)
		} completion: { _ in
			self.dismiss(animated: false) {
				handler?()
			}
		}
	}
}
