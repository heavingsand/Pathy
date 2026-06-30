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
	}
	var style: Style = .bordered {
		didSet { updateUI() }
	}
	init(image: UIImage?) {
		super.init(frame: .zero)
		setImage(image , for: .normal)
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
	
	private func commonInit() {
		setBorderedStyle()
		self.addTarget(self, action: #selector(self.handleTap), for: .touchUpInside)
		
	}
	private func setBorderedStyle() {
		backgroundColor = UIColor.white.withAlphaComponent(0.9)
		layer.cornerRadius = 20
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOffset = CGSize(width: 0, height: 2)
		layer.shadowRadius = 4
		layer.shadowOpacity = 0.1
	}
	private func updateUI() {
		switch style {
		case .plain:
			backgroundColor = .clear
			layer.cornerRadius = 0
			layer.shadowColor = UIColor.clear.cgColor
			layer.shadowOffset = CGSize(width: 0, height: 0)
			layer.shadowRadius = 0
			layer.shadowOpacity = 0
		case .bordered:
			setBorderedStyle()
		}
	}
	override var intrinsicContentSize: CGSize {
		switch style {
		case .plain:
			return super.intrinsicContentSize
		case .bordered:
			return CGSize(width: 40, height: 40)
		}
	}
}
