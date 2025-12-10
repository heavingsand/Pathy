//
//  BUDGradientButton.swift
//  PicSlide
//
//  Created by Pan on 2025/8/21.
//

import UIKit
import SnapKit

class BUDGradientButton: UIButton {
    
    // MARK: - Properties
    
    /// 渐变文字
    private var gradientText: String = ""
    
    /// 是否启用渐变文字
    var isGradientEnabled: Bool = true {
        didSet {
            updateGradientText()
        }
    }
    
    // MARK: - Life Cycle
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupButton()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupButton()
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        // 延迟更新渐变文字，确保 bounds 已正确设置
        DispatchQueue.main.async { [weak self] in
            self?.updateGradientText()
        }
    }
    
    // MARK: - Setup
    
    private func setupButton() {
        // 默认设置
        titleLabel?.font = .mediumAvenir(size: 12)
        setTitleColor(.white, for: .normal)
    }
    
    // MARK: - Public Methods
    
    /// 设置按钮文字（支持渐变）
    override func setTitle(_ title: String?, for state: UIControl.State) {
        super.setTitle(title, for: state)
        if state == .normal {
            gradientText = title ?? ""
            updateGradientText()
        }
    }
    
    /// 设置渐变文字
    func setGradientTitle(_ title: String) {
        gradientText = title
        super.setTitle(title, for: .normal)
        // 立即尝试更新，如果 bounds 还没准备好，会在 layoutSubviews 中再次更新
        updateGradientText()
    }
    
    /// 强制更新渐变文字
    func forceUpdateGradient() {
        updateGradientText()
    }
    
    /// 更新渐变文字
    private func updateGradientText() {
        guard isGradientEnabled,
              let titleLabel = titleLabel,
              !gradientText.isEmpty,
              titleLabel.bounds.width > 0,
              titleLabel.bounds.height > 0 else { return }
        
        // 先移除旧的渐变图层
        titleLabel.removeGradientText()
        
        titleLabel.setGradientText(
            fullText: gradientText,
            gradientText: gradientText,
            gradientColors: Define.gradientColors,
            normalAttributes: [
                .font: titleLabel.font ?? .systemFont(ofSize: 12)
            ],
            gradientAttributes: [
                .font: titleLabel.font ?? .systemFont(ofSize: 12)
            ]
        )
    }
    
    /// 禁用渐变文字，恢复普通文字
    func disableGradient() {
        isGradientEnabled = false
        super.setTitle(gradientText, for: .normal)
    }
    
    /// 启用渐变文字
    func enableGradient() {
        isGradientEnabled = true
        updateGradientText()
    }
}

// MARK: - Convenience Initializers

extension BUDGradientButton {
    
    /// 创建渐变按钮的便利方法
    static func create(
        title: String,
        font: UIFont = .mediumAvenir(size: 12),
        titleColor: UIColor = .white,
        backgroundColor: UIColor = .black,
        cornerRadius: CGFloat = 13,
        size: CGSize? = nil
    ) -> BUDGradientButton {
        let button = BUDGradientButton()
        button.titleLabel?.font = font
        button.setTitleColor(titleColor, for: .normal)
        button.backgroundColor = backgroundColor
        button.layer.cornerRadius = cornerRadius
        button.setGradientTitle(title)
        
        if let size = size {
            button.snp.makeConstraints { make in
                make.size.equalTo(size)
            }
        }
        
        // 延迟一点时间确保布局完成后再更新渐变
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            button.forceUpdateGradient()
        }
        
        return button
    }
}
