//
//  BUDBaseNavigationBar.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import UIKit

class NavigationBar: UIView, NativeNavigationBar {

	// MARK: - 子视图
	let backButton = NavigationButton(image: "nav_back_plain")
	let titleLabel = UILabel()
	let rightStackView = UIStackView()

	// MARK: - 自动显隐
	var onContentChanged: (() -> Void)?
	var hasVisibleContent: Bool {
		let hasTitle = !(titleLabel.text ?? "").isEmpty
		let hasBack = !backButton.isHidden
		let hasRight = rightStackView.arrangedSubviews.contains { !$0.isHidden }
		return hasTitle || hasBack || hasRight
	}

	// MARK: - 初始化
	override init(frame: CGRect) {
		super.init(frame: frame)
		setupUI()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		setupUI()
	}

	// MARK: - UI 设置
	private func setupUI() {
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOpacity = 0.05
		layer.shadowOffset = CGSize(width: 0, height: 1)
		layer.shadowRadius = 2

		// 返回按钮样式
		backButton.style = .plain

		// 标题样式
		titleLabel.font = .bud.heavy(size: 16)
		titleLabel.textColor = .black
		titleLabel.textAlignment = .center

		// 右侧按钮区域
		rightStackView.axis = .horizontal
		rightStackView.spacing = 12
		rightStackView.alignment = .center

		// 添加到视图
		addSubview(backButton)
		addSubview(titleLabel)
		addSubview(rightStackView)

		// 布局（使用 SnapKit）
		backButton.snp.makeConstraints { make in
			make.leading.equalToSuperview().offset(16)
			make.bottom.equalToSuperview().inset(12)
//			make.height.equalTo(30)
		}

		titleLabel.snp.makeConstraints { make in
			make.centerX.equalToSuperview()
			make.centerY.equalTo(backButton.snp.centerY)
			make.trailing.lessThanOrEqualTo(rightStackView.snp.leading).offset(-8)
		}

		rightStackView.snp.makeConstraints { make in
			make.trailing.equalToSuperview().inset(16)
			make.centerY.equalTo(backButton.snp.centerY)
//			make.height.equalTo(30)
		}
		backButton.onTap = { [weak self] in
			self?.handleBack()
		}
	}

	// MARK: - 公共方法
	func setTitle(_ title: String) {
		titleLabel.text = title
		onContentChanged?()
	}

	func setRightButtons(_ buttons: [UIButton]) {
		rightStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
		buttons.forEach { rightStackView.addArrangedSubview($0) }
		onContentChanged?()
	}
	func setBackImage(_ image: String) {
		backButton.updateImage(UIImage(named: image))
	}
	func setBackImage(_ image: String, style: NavigationButton.Style) {
		// 必须走 updateImage 更新 _image：样式切换时会用 _image 回填图标，
		// 只改 cfg 的话随后的 style 赋值会把图标打回 _image 的旧值
		backButton.updateImage(UIImage(named: image))
		backButton.style = style
	}
	
	/// 右侧主按钮（单个），用于后续更新着色/显隐
	private var rightItemButton: NavigationButton?
	func setRightItem(
		image: UIImage?,
		style: NavigationButton.Style,
		action: (() -> Void)?
	) {
		// 保持单一主按钮：先移除旧的再添加新的
		rightStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
		let button = NavigationButton(image: image)
		button.style = style
		button.onTap = action
		rightStackView.addArrangedSubview(button)
		rightItemButton = button
		onContentChanged?()
	}

	func setRightItem(
		title: String,
		font: UIFont?,
		color: UIColor?,
		style: NavigationButton.Style,
		action: (() -> Void)?
	) {
		// 保持单一主按钮：先移除旧的再添加新的
		rightStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
		let button = NavigationButton(image: nil)
		button.style = style
		button.bud.update { cfg in
			cfg.updateNormal { normal in
				normal.title = title
				normal.font = font ?? .bud.medium(size: 14)
				// 默认黑色：不兜底时文字会落到样式引擎的默认色（非黑）
				normal.textColor = color ?? .black
			}
		}
		button.onTap = action
		rightStackView.addArrangedSubview(button)
		rightItemButton = button
		onContentChanged?()
	}

	func setRightItems(_ items: [NavBarItem]) {
		let buttons = items.map { item -> NavigationButton in
			let button = NavigationButton(image: item.image)
			button.style = item.style
			button.onTap = item.action
			return button
		}
		setRightButtons(buttons)
		// 兼容单按钮的着色/显隐接口，指向最后一个（最靠右）
		rightItemButton = buttons.last
	}

	func setRightItemTintColor(_ color: UIColor?) {
		rightItemButton?.tintColor = color
	}

	func setRightItemHidden(_ hidden: Bool) {
		rightItemButton?.isHidden = hidden
		onContentChanged?()
	}

	func setBackButtonHidden(_ hidden: Bool) {
		backButton.isHidden = hidden
		onContentChanged?()
	}

	func setBackButtonRotation(_ angle: CGFloat, animated: Bool) {
		// 旋转整个按钮而非 imageView：UIButton.Configuration 重布局会重置 imageView 的
		// transform；bordered 圆底旋转不变形，视觉上只有图标在转
		let transform = angle == 0 ? .identity : CGAffineTransform(rotationAngle: angle)
		guard animated else {
			backButton.transform = transform
			return
		}
		UIView.animate(withDuration: 0.25) {
			self.backButton.transform = transform
		}
	}

	private var goBackAction: (() -> Void)?
	func setBackAction(_ action: (() -> Void)?) {
		self.goBackAction = action
		// 与 iOS 26 行为一致：传 nil 时隐藏返回按钮
		setBackButtonHidden(action == nil)
	}

	@objc private func handleBack() {
		goBackAction?()
	}
}
