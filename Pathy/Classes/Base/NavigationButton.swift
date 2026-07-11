//
//  NavigationButton.swift
//  Pathy
//
//  Created by liujie on 2026/6/30.
//

import UIKit

/// iOS 26.0 一下用
class NavigationButton: UIButton {
	var onTap: (() -> Void)?
	enum Style {
		case plain
		case bordered
		case glass
		case prominentGlass
	}
	var style: Style = .bordered {
		didSet { updateUI() }
	}
	
	private var _image: UIImage?
	private var _title: String?
	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}
	init(image: UIImage?) {
		super.init(frame: .zero)
		self._image = image
		setImage(image, for: .normal)
		commonInit()
	}
	convenience init(image: String) {
		self.init(image: UIImage(named: image))
	}
	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}
	
	@objc private func handleTap() {
		onTap?()
	}

	/// 更新按钮图标（存入 _image，跨样式切换保持）
	func updateImage(_ image: UIImage?) {
		_image = image
		if cfg == nil {
			setImage(image, for: .normal)
			return
		}
		cfg?.updateNormal { style in
			style.image = image
		}
	}
	
	private func commonInit() {
		setBorderedStyle()
		self.addTarget(self, action: #selector(self.handleTap), for: .touchUpInside)
		
	}
	private func setBorderedStyle() {
		if cfg != nil {
			self.cfg?.updateNormal { style in
				style.base = .plain
				style.image = _image ?? style.image
				style.backgroundColor = UIColor.white.withAlphaComponent(0.9)
				style.cornerRadius = 20
				style.shadow = .init(color: UIColor.black, opacity: 0.1, radius: 4, offset: CGSize(width: 0, height: 2))
			}
			return
		}
		self.cfg = .plain().normal({ style in
			style.image = _image
			style.backgroundColor = UIColor.white.withAlphaComponent(0.9)
			style.cornerRadius = 20
			style.shadow = .init(color: UIColor.black, opacity: 0.1, radius: 4, offset: CGSize(width: 0, height: 2))
		})
	}
	private func setPlainStyle() {
		if cfg != nil {
			cfg?.updateNormal { style in
				style.base = .plain
				style.backgroundColor = .clear
				style.cornerRadius = 0
				style.shadow = .init(
					color: UIColor.clear,
					opacity: 0.0
				)
				style.image = _image ?? style.image
			}
			return
		}
		self.cfg = .plain().normal(
			{ style in
				style.backgroundColor = .clear
				style.cornerRadius = 0
				style.shadow = .init(
					color: UIColor.clear,
					opacity: 0.0
				)
				style.image = _image
			})

	}
	/// iOS 26 以下的降级（毛玻璃胶囊）由 cfg 内部处理
	private func setLiquidGlassStyle() {
		if cfg != nil {
			cfg?.updateNormal { style in
				style.base = .glass
				style.image = _image ?? style.image
				// 清掉 bordered 遗留，让玻璃材质生效
				style.backgroundColor = nil
				style.cornerRadius = nil
				style.shadow = nil
			}
			return
		}
		self.cfg = .glass().normal { style in
			style.image = _image
		}
	}
	/// iOS 26 以下的降级（渐变胶囊 + 白色前景）由 cfg 内部处理
	private func setProminentGlassStyle() {
		if cfg != nil {
			cfg?.updateNormal { style in
				style.base = .prominentGlass
				style.image = _image ?? style.image
				// 清掉 bordered 遗留，让渐变/玻璃背景生效
				style.backgroundColor = nil
				style.cornerRadius = nil
				style.shadow = nil
			}
			return
		}
		cfg = .prominentGlass().normal { style in
			style.image = _image
		}
	}
	private func updateUI() {
		switch style {
		case .plain:
			setPlainStyle()
		case .bordered:
			setBorderedStyle()
		case .glass:
			if #available(iOS 26.0, *) {
				setLiquidGlassStyle()
				return
			}
			setPlainStyle()
		case .prominentGlass:
			setProminentGlassStyle()
		}
	}

	override var intrinsicContentSize: CGSize {
		switch style {
		case .plain, .glass, .prominentGlass:
			return super.intrinsicContentSize
		case .bordered:
			return CGSize(width: 40, height: 40)
		}
	}
}
