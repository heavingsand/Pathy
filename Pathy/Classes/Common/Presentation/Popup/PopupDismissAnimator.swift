import UIKit

final class PopupDismissAnimator: NSObject,
	UIViewControllerAnimatedTransitioning
{
	private let duration: TimeInterval
	init(duration: TimeInterval) { self.duration = duration }

	func transitionDuration(
		using context: UIViewControllerContextTransitioning?
	) -> TimeInterval { duration }

	func animateTransition(using ctx: UIViewControllerContextTransitioning) {
		guard let fromView = ctx.view(forKey: .from) else { return }

		// iOS 17 的 animate(springDuration:) 不可用于部署目标 16.0，用等效 spring 参数
		UIView.animate(
			withDuration: duration,
			delay: 0,
			usingSpringWithDamping: 0.8,
			initialSpringVelocity: 0
		) {
			fromView.transform = .identity.scaledBy(x: 1.1, y: 1.1)
			fromView.alpha = 0.0
		} completion: { _ in
			ctx.completeTransition(!ctx.transitionWasCancelled)
		}
	}
}
