import UIKit

public final class PopupTransitioningDelegate: NSObject,
	UIViewControllerTransitioningDelegate
{

	private let style: PopupStyle
	var onDismiss: (() -> Void)?
	public weak var delegate: PresentationDelegate?
	public init(style: PopupStyle) {
		//        self.animatorDuration = animatorDuration
		self.style = style
		super.init()
	}

	// MARK: - <UIViewControllerTransitioningDelegate>

	public func presentationController(
		forPresented presented: UIViewController,
		presenting: UIViewController?,
		source: UIViewController
	) -> UIPresentationController? {
		let pc = PopupPresentationController(
			presentedViewController: presented,
			presenting: presenting
		)
		pc.backgroundColor = style.backgroundColor
		pc.delegate = self
		pc.onDismiss = onDismiss
		pc.onTapBackground = { [weak self, weak pc] in
			if let pc {
				self?.delegate?.didTapBackground?(pc)
			}
		}
		return pc
	}

	public func animationController(
		forPresented presented: UIViewController,
		presenting: UIViewController,
		source: UIViewController
	) -> UIViewControllerAnimatedTransitioning? {
		PopupPresentAnimator(duration: style.animationDuration)
	}

	public func animationController(forDismissed dismissed: UIViewController)
		-> UIViewControllerAnimatedTransitioning?
	{
		PopupDismissAnimator(duration: style.animationDuration)
	}
}
extension PopupTransitioningDelegate: UIAdaptivePresentationControllerDelegate {
	public func presentationControllerShouldDismiss(
		_ presentationController: UIPresentationController
	) -> Bool {
		delegate?.presentationControllerShouldDismiss?(presentationController)
			?? false
	}
}

private class Box {
	weak var pointee: AnyObject?
}

extension UIViewController {
	fileprivate var popup: UIViewController? {
		get { getAssociatedValue(for: &AssociatedKeys.popup) }
		set { setAssociatedValue(newValue, for: &AssociatedKeys.popup) }
	}
}

extension PresentableInstance where Base: UIViewController {
	var popup: UIViewController? { base.popup }
	public func presentPopup(
		_ viewController: UIViewController,
		style: PopupStyle = PopupStyle(),
		delegate dlg: PresentationDelegate? = nil,
		completion: (() -> Void)? = nil
	) {
		let delegate = PopupTransitioningDelegate(style: style)
		delegate.delegate = dlg
		viewController.modalPresentationStyle = .custom
		viewController.transitioningDelegate = delegate
		delegate.onDismiss = { [weak base] in
			base?.popup = nil
		}
		// 让 delegate 保持引用，防止被释放
		TransitionStore.save(delegate, for: viewController)

		base.present(
			viewController,
			animated: true,
			completion: { [weak base] in
				completion?()
				base?.popup = viewController
			}
		)
	}
	@discardableResult
	public func presentPopup(
		_ view: UIView,
		style: PopupStyle = PopupStyle(),
		delegate dlg: PresentationDelegate? = nil,
		completion: (() -> Void)? = nil
	) -> UIViewController {
		let vc = UIViewController()
		vc.view = view
		self.presentPopup(vc, style: style, delegate: dlg, completion: completion)
		return vc
	}
}

private enum AssociatedKeys {
	static var popup = UInt8()
	static var transitioningDelegateKey = UInt8()
	static var presentationDelegate = UInt8()
}
