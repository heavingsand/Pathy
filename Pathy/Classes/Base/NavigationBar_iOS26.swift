//
//  NavigationBar_iOS26.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import UIKit

@available(iOS 26.0, *)
class NavigationBar_iOS26: UIView, NativeNavigationBar {
	weak var navigationItem: UINavigationItem? {
		didSet { applyBackButton() }
	}
	var onContentChanged: (() -> Void)?
	var hasVisibleContent: Bool {
		guard let navigationItem else { return false }
		let hasTitle = !(navigationItem.title ?? "").isEmpty
		let hasBack = !navigationItem.hidesBackButton
		let hasLeft = navigationItem.leftBarButtonItem != nil
		let hasRight = navigationItem.rightBarButtonItem.map { !$0.isHidden } ?? false
		return hasTitle || hasBack || hasLeft || hasRight
	}
	/// 自定义标题 label，让 iOS 26 系统导航栏标题字体与 iOS<26 自定义栏保持一致
	private lazy var titleLabel: UILabel = {
		let label = UILabel()
		label.font = .bud.heavy(size: 16)
		label.textColor = .black
		label.textAlignment = .center
		return label
	}()
	func setTitle(_ title: String) {
		titleLabel.text = title
		// 同时设置 title（语义/无障碍/hasVisibleContent）与 titleView（自定义字体）
		navigationItem?.title = title
		navigationItem?.titleView = title.isEmpty ? nil : titleLabel
		onContentChanged?()
	}
	private var onGoBack: (() -> Void)?
	private var onRightItemTapped: (() -> Void)?
	private var backButtonHidden = false
	private var backImage: UIImage?
	private var backStyle: NavigationButton.Style = .plain
	func setBackAction(_ action: (() -> Void)?) {
		self.onGoBack = action
		// 传 nil 表示该页无返回按钮
		self.backButtonHidden = (action == nil)
		applyBackButton()
	}
	/// 统一维护 backAction 与 hidesBackButton：
	/// 非 nil 的 backAction 会让系统持续显示返回按钮，单设 hidesBackButton 无法隐藏，
	/// 因此隐藏时必须同时清空 backAction。
	/// 自定义返回图标用 leftBarButtonItem 呈现——backBarButtonItem 只影响
	/// 下一个 push 页面的返回按钮外观，用它会把图标漏到下级页面（叠加系统 chevron 变成两个图标）。
	private func applyBackButton() {
		guard let navigationItem else { return }
		if backButtonHidden || onGoBack == nil {
			navigationItem.backAction = nil
			navigationItem.hidesBackButton = true
			navigationItem.leftBarButtonItem = nil
		} else if let backImage {
			// 自定义图标：隐藏系统返回按钮，用左侧按钮替代
			navigationItem.backAction = nil
			navigationItem.hidesBackButton = true
			navigationItem.leftBarButtonItem = .init(
				image: backImage,
				style: backStyle == .plain ? .plain : .prominent,
				target: self,
				action: #selector(handleGoBack)
			)
		} else {
			// 系统会忽略 backBarButtonItem 的 target/action，需用 backAction 才能拦截返回
			navigationItem.backAction = UIAction { [weak self] _ in
				self?.onGoBack?()
			}
			navigationItem.hidesBackButton = false
			navigationItem.leftBarButtonItem = nil
		}
		onContentChanged?()
	}
	func setBackImage(_ image: String, style: NavigationButton.Style) {
		backImage = UIImage(named: image)
		backStyle = style
		applyBackButton()
	}
	func setBackButtonHidden(_ hidden: Bool) {
		self.backButtonHidden = hidden
		applyBackButton()
	}
	func setRightItem(
		image: UIImage?,
		style: NavigationButton.Style,
		action: (
			() -> Void
		)?
	) {
		self.onRightItemTapped = action
		self.navigationItem?.rightBarButtonItem = .init(
			image: image,
			style: style == .plain ? .plain : .prominent,
			target: self,
			action: #selector(rightItemAction)
		)
		onContentChanged?()
	}
	func setRightItem(
		title: String,
		font: UIFont?,
		color: UIColor?,
		style: NavigationButton.Style,
		action: (() -> Void)?
	) {
		self.onRightItemTapped = action
		let item = UIBarButtonItem(
			title: title,
			style: style == .plain ? .plain : .prominent,
			target: self,
			action: #selector(rightItemAction)
		)
		var attributes: [NSAttributedString.Key: Any] = [:]
		if let font {
			attributes[.font] = font
		}
		if let color {
			attributes[.foregroundColor] = color
		}
		if !attributes.isEmpty {
			item.setTitleTextAttributes(attributes, for: .normal)
			item.setTitleTextAttributes(attributes, for: .highlighted)
		}
		self.navigationItem?.rightBarButtonItem = item
		onContentChanged?()
	}
	func setRightItemTintColor(_ color: UIColor?) {
		navigationItem?.rightBarButtonItem?.tintColor = color
	}
	func setRightItemHidden(_ hidden: Bool) {
		navigationItem?.rightBarButtonItem?.isHidden = hidden
		onContentChanged?()
	}
	@objc private func rightItemAction() {
		onRightItemTapped?()
	}

	@objc private func handleGoBack() {
		onGoBack?()
	}
}
