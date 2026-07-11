//
//  NativeNavigationBar.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import UIKit

protocol NativeNavigationBar: UIView {
	func setTitle(_ title: String)

	// MARK: - 返回按钮

	/// 设置返回按钮点击回调；传 `nil` 时隐藏返回按钮
	func setBackAction(_ action: (() -> Void)?)
	func setBackImage(_ image: String, style: NavigationButton.Style)
	/// 动态显示/隐藏返回按钮（如追踪过程中临时隐藏）
	func setBackButtonHidden(_ hidden: Bool)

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
