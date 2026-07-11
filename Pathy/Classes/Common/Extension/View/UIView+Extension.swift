import UIKit

extension BUDWrapper where Base: UIView {

}

extension UIView {
	private enum AssociatedKeys {
		static var hapticEffectGenerator = UInt8()
	}
	private var hapticEffectGenerator: UIImpactFeedbackGenerator {
		getAssociatedValue(
			for: &AssociatedKeys.hapticEffectGenerator,
			default: UIImpactFeedbackGenerator()
		)
	}
	fileprivate func makeImpactHapticEffect() {
		let hapticEffectGenerator: UIImpactFeedbackGenerator
		if #available(iOS 17.5, *) {
			hapticEffectGenerator = UIImpactFeedbackGenerator(view: self)
		} else {
			// Fallback on earlier versions
			hapticEffectGenerator = self.hapticEffectGenerator
		}
		hapticEffectGenerator.impactOccurred()
	}
}

extension BUDWrapper where Base: UIView {
	func makeImpactHapticEffect() {
		base.makeImpactHapticEffect()
	}
}
