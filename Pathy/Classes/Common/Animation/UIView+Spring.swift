//
//  UIView+Spring.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import UIKit

extension UIView {

	/// SwiftUI 风格弹簧动画，参数语义同 `Animation.spring(duration:bounce:)`
	/// - Parameters:
	///   - duration: 感知时长（秒）
	///   - bounce: 弹性。0 为临界阻尼不回弹；(0, 1) 越大回弹越明显；(-1, 0) 过阻尼更平缓
	///   - animations: 动画闭包
	///   - completion: 动画结束回调
	static func spring(
		duration: TimeInterval = 0.35,
		bounce: CGFloat = 0,
		animations: @escaping () -> Void,
		completion: ((Bool) -> Void)? = nil
	) {
		if #available(iOS 17.0, *) {
			animate(
				springDuration: duration,
				bounce: bounce,
				animations: animations,
				completion: completion
			)
		} else {
			// iOS 16 降级：SwiftUI spring 的阻尼换算为 dampingRatio = 1 - bounce
			animate(
				withDuration: duration,
				delay: 0,
				usingSpringWithDamping: min(max(1 - bounce, 0.01), 1),
				initialSpringVelocity: 0,
				options: [.allowUserInteraction],
				animations: animations,
				completion: completion
			)
		}
	}
}
