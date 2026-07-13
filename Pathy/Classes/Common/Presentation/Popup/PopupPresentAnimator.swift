import UIKit

final class PopupPresentAnimator: NSObject,
	UIViewControllerAnimatedTransitioning
{
	private let duration: TimeInterval
	init(duration: TimeInterval) { self.duration = duration }
	func transitionDuration(using context: UIViewControllerContextTransitioning?)
		-> TimeInterval
	{ duration }

	func animateTransition(using ctx: UIViewControllerContextTransitioning) {
		guard let toVC = ctx.viewController(forKey: .to),
			let toView = toVC.view
		else { return }
		toView.setNeedsLayout()
		toView.layoutIfNeeded()
		let container = ctx.containerView
		toView.transform = .identity.scaledBy(x: 1.1, y: 1.1)
		toView.alpha = 0.0
		container.addSubview(toView)
		// iOS 17 的 animate(springDuration:) 不可用于部署目标 16.0，用等效 spring 参数
		UIView.animate(
			withDuration: duration,
			delay: 0,
			usingSpringWithDamping: 0.8,
			initialSpringVelocity: 0
		) {
			toView.alpha = 1.0
			toView.transform = .identity
		} completion: { finished in
			ctx.completeTransition(finished)
		}
	}
}
