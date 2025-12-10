//
//  BUDBaseNavigationBar.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import UIKit

class BaseNavigationBar: UIView {
    
    // MARK: - 子视图
    let backButton = UIButton()
    let titleLabel = UILabel()
    let rightStackView = UIStackView()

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
        backButton.setImage(UIImage(named: "nav_back"), for: .normal)

        // 标题样式
        titleLabel.font = .mediumAvenir(size: 18)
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
            make.height.equalTo(30)
        }

        titleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalTo(backButton.snp.centerY)
            make.trailing.lessThanOrEqualTo(rightStackView.snp.leading).offset(-8)
        }

        rightStackView.snp.makeConstraints { make in
            make.trailing.equalToSuperview().inset(16)
            make.centerY.equalTo(backButton.snp.centerY)
            make.height.equalTo(30)
        }
    }

    // MARK: - 公共方法
    func setTitle(_ title: String) {
        titleLabel.text = title
    }

    func setRightButtons(_ buttons: [UIButton]) {
        rightStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        buttons.forEach { rightStackView.addArrangedSubview($0) }
    }

}
