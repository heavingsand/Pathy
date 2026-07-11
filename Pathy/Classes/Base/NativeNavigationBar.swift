//
//  NativeNavigationBar.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import UIKit

/// 导航栏右侧按钮描述（多按钮场景）
struct NavBarItem {
	let image: UIImage?
	let style: NavigationButton.Style
	let action: (() -> Void)?

	init(
		image: UIImage?,
		style: NavigationButton.Style = .bordered,
		action: (() -> Void)? = nil
	) {
		self.image = image
		self.style = style
		self.action = action
	}

	init(
		image: String,
		style: NavigationButton.Style = .bordered,
		action: (() -> Void)? = nil
	) {
		self.init(image: UIImage(named: image), style: style, action: action)
	}
}

protocol NativeNavigationBar: UIView {
	func setTitle(_ title: String)

	// MARK: - 返回按钮

	/// 设置返回按钮点击回调；传 `nil` 时隐藏返回按钮
	func setBackAction(_ action: (() -> Void)?)
	func setBackImage(_ image: String, style: NavigationButton.Style)
	/// 动态显示/隐藏返回按钮（如追踪过程中临时隐藏）
	func setBackButtonHidden(_ hidden: Bool)
	/// 旋转返回按钮图标（弧度，0 复原）；iOS 26 系统栏无法动画，直接替换旋转后的图标
	func setBackButtonRotation(_ angle: CGFloat, animated: Bool)

	// MARK: - 右侧主按钮

	func setRightItem(
		image: UIImage?,
		style: NavigationButton.Style,
		action: (
			() -> Void
		)?
	)
	/// 右侧主按钮（文字），font / color 传 nil 时使用默认字体与颜色
	func setRightItem(
		title: String,
		font: UIFont?,
		color: UIColor?,
		style: NavigationButton.Style,
		action: (
			() -> Void
		)?
	)
	/// 更新右侧主按钮的着色
	func setRightItemTintColor(_ color: UIColor?)
	/// 动态显示/隐藏右侧主按钮
	func setRightItemHidden(_ hidden: Bool)
	/// 右侧多按钮，数组顺序为视觉上从左到右；会替换已有的右侧按钮
	func setRightItems(_ items: [NavBarItem])

	// MARK: - 自动显隐

	/// 当前是否有可见内容（返回按钮 / 左右按钮 / 标题），用于驱动整个导航栏的自动显隐
	var hasVisibleContent: Bool { get }
	/// 内容变化回调，外部据此自动显示/隐藏整个导航栏
	var onContentChanged: (() -> Void)? { get set }
}

extension NativeNavigationBar {
	func setRightItem(
		image: String,
		style: NavigationButton.Style,
		action: (
			() -> Void
		)?
	) {
		setRightItem(image: UIImage(named: image), style: style, action: action)
	}

	/// 右侧主按钮（文字），使用默认字体与颜色
	func setRightItem(
		title: String,
		style: NavigationButton.Style,
		action: (
			() -> Void
		)?
	) {
		setRightItem(title: title, font: nil, color: nil, style: style, action: action)
	}

	/// 右侧主按钮（文字），使用默认颜色
	func setRightItem(
		title: String,
		font: UIFont?,
		style: NavigationButton.Style,
		action: (
			() -> Void
		)?
	) {
		setRightItem(title: title, font: font, color: nil, style: style, action: action)
	}
}
