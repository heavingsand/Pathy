import UIKit
import Combine

final class PopupPresentationController: UIPresentationController {
	var onTapBackground: (() -> Void)?
	var onDismiss: (() -> Void)?
	var backgroundColor: UIColor? {
		didSet {
			dimmingView.backgroundColor = backgroundColor
		}
	}
	private lazy var cancellables = Set<AnyCancellable>()
	private var keyboardHeight: CGFloat = 0
	override init(
		presentedViewController: UIViewController,
		presenting presentingViewController: UIViewController?
	) {
		super.init(
			presentedViewController: presentedViewController,
			presenting: presentingViewController
		)
		commonInit()
	}

	private func commonInit() {
		// registerForTraitChanges 是 iOS 17+ API；iOS 16 下容器 bounds 变化时
		// containerViewWillLayoutSubviews 已会重排，无需额外处理
		if #available(iOS 17.0, *) {
			registerForTraitChanges([UITraitVerticalSizeClass.self]) {
				(self: Self, previousTraitCollection) in
				// 注意：这里的 previousTraitCollection 是变化前的
				if self.traitCollection.verticalSizeClass
					!= previousTraitCollection.verticalSizeClass
				{
					self.handleVerticalSizeClassChange(
						to: self.traitCollection.verticalSizeClass
					)
				}
			}
		}
	}

	private func handleVerticalSizeClassChange(
		to newValue: UIUserInterfaceSizeClass
	) {
		// 更新布局
		containerView?.setNeedsLayout()
		containerView?.layoutIfNeeded()
	}

	private lazy var dimmingView: UIView = {
		let view = UIView(frame: containerView?.bounds ?? .zero)
		view.backgroundColor = UIColor.black.withAlphaComponent(0.6)
		view.alpha = 0
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		view.addGestureRecognizer(tap)
		return view
	}()

	override var frameOfPresentedViewInContainerView: CGRect {
		guard let containerView, let presentedView else {
			return super.frameOfPresentedViewInContainerView
		}
		let view: UIView
		if presentedView.subviews.count == 1, let v = presentedView.subviews.first {
			view = v
		} else {
			view = presentedView
		}
		
		let size = view.fittingSize(in: containerView.bounds.width)
		let frame = CGRect(
			x: max(0, (containerView.bounds.width - size.width)) / 2,
			y: max(0, (containerView.bounds.height - size.height)) / 2,
			width: min(containerView.bounds.width, size.width),
			height: size.height
		)
		
		let containerHeight = containerView.bounds.height
		let adjustOffset = max(0, frame.maxY + keyboardHeight - containerHeight)
		 
		return frame.offsetBy(dx: 0, dy: -adjustOffset)
	}

	override func presentationTransitionWillBegin() {
		guard let containerView else { return }
		dimmingView.frame = containerView.bounds
		containerView.insertSubview(dimmingView, at: 0)
		presentedView?.frame = frameOfPresentedViewInContainerView

		presentedViewController.transitionCoordinator?.animate(
			alongsideTransition: { _ in
				self.dimmingView.alpha = 1
			})
	}

	override func presentationTransitionDidEnd(_ completed: Bool) {
		super.presentationTransitionDidEnd(completed)
		adjustKeyboardIfNeeded()
	}
	
	
	private func adjustKeyboardIfNeeded() {
		guard let presentedView else { return }
		guard presentedView.containsSubview(typed: UITextField.self)
			|| presentedView.containsSubview(typed: UITextView.self)
		else {
			return
		}

		NotificationCenter.default
			.publisher(for: UIResponder.keyboardWillChangeFrameNotification)
			.sink { [weak self] notification in
				guard
					let self,
					let containerView = self.containerView,
					let endFrame = notification.userInfo?[
						UIResponder.keyboardFrameEndUserInfoKey
					] as? CGRect
				else { return }
				keyboardHeight = max(0, containerView.bounds.maxY - endFrame.minY)
				// iOS 17 的 animate(springDuration:) 不可用于部署目标 16.0，用等效 spring 参数
				UIView.animate(
					withDuration: 0.4,
					delay: 0,
					usingSpringWithDamping: 0.8,
					initialSpringVelocity: 0
				) {
					containerView.setNeedsLayout()
					containerView.layoutIfNeeded()
				}
			}
			.store(in: &cancellables)
	}
	
	
	override func dismissalTransitionWillBegin() {
		presentedViewController.transitionCoordinator?.animate(
			alongsideTransition: { _ in
				self.dimmingView.alpha = 0
			}) { [weak self] _ in
				self?.dimmingView.removeFromSuperview()
			}
	}
	override func dismissalTransitionDidEnd(_ completed: Bool) {
		if completed {
			TransitionStore.remove(for: presentedViewController)
			NotificationCenter.default.post(name: .presentationDidDismiss, object: nil)
			// 通知外部清理引用（presentPopup 依赖它释放 base.popup）
			onDismiss?()
		}

		super.dismissalTransitionDidEnd(completed)
	}

	override func containerViewWillLayoutSubviews() {
		dimmingView.frame = containerView?.bounds ?? .zero
		presentedView?.frame = frameOfPresentedViewInContainerView
	}

	@objc private func handleTap() {
		defer {
			self.onTapBackground?()
		}
		if self.delegate?.presentationControllerShouldDismiss?(self) == true {
			presentedViewController.dismiss(animated: true)
		}
	}
}

extension UIViewController {

	/// 计算控制器根视图在指定宽度下的 fitting size
	/// - Parameter width: 期望的最大宽度
	/// - Returns: 经过 Auto Layout 计算后的最小尺寸
	func fittingSize(in width: CGFloat) -> CGSize {
		// 1️⃣ 触发布局
		view.setNeedsLayout()
		view.layoutIfNeeded()

		// 2️⃣ 组装目标尺寸
		let targetSize = CGSize(
			width: width,
			height: UIView.layoutFittingCompressedSize.height
		)

		// 3️⃣ 让系统根据约束计算
		let size = view.systemLayoutSizeFitting(
			targetSize,
			withHorizontalFittingPriority: .required,  // 宽度必须满足
			verticalFittingPriority: .fittingSizeLevel  // 高度尽量压缩
		)
		return size
	}
	var fittingSize: CGSize {
		// 1️⃣ 触发布局
		view.setNeedsLayout()
		view.layoutIfNeeded()

		// 2️⃣ 组装目标尺寸
		return view.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
	}
}
extension UIView {

	/// 递归查找是否包含指定类型的子视图
	fileprivate func containsSubview<T: UIView>(typed type: T.Type) -> Bool {
		if self is T { return true }
		return subviews.contains { $0.containsSubview(typed: type) }
	}

	/// 计算视图在指定宽度下的 fitting size
	/// - Parameter width: 期望的最大宽度
	/// - Returns: 经过 Auto Layout 计算后的最小尺寸
	func fittingSize(in width: CGFloat) -> CGSize {

		let targetSize = CGSize(
			width: width,
			height: UIView.layoutFittingCompressedSize.height
		)

		let size = systemLayoutSizeFitting(
			targetSize,
			withHorizontalFittingPriority: .defaultHigh,  // 宽度必须满足
			verticalFittingPriority: .fittingSizeLevel  // 高度尽量压缩
		)
		return size
	}
}
