//
//  BUDHomeEmptyView.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import UIKit
import SnapKit

/// 首页空状态视图
class HomeEmptyView: UIView {
    
    // MARK: - UI Components
    
    /// 空状态图片
    private lazy var imageView: UIImageView = {
        let imageView = UIImageView()
        imageView.image = UIImage(named: "home_empty")
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()
    
    /// 提示标签
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.text = "You haven't logged any routes yet."
        label.font = .bud.romanAvenir(size: 12)
        label.textColor = UIColor(hexString: "#666666")
        label.textAlignment = .center
        return label
    }()
    
    /// 副提示标签
    private lazy var subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Start your first track now!"
        label.font = .bud.romanAvenir(size: 12)
        label.textColor = UIColor(hexString: "#666666")
        label.textAlignment = .center
        return label
    }()
    
    // MARK: - Initialization
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Setup
    
    private func setupUI() {
        addSubview(imageView)
        addSubview(titleLabel)
        addSubview(subtitleLabel)
        
        imageView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview().offset(-40)
        }
        
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(imageView.snp.bottom).offset(16)
            make.centerX.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().offset(20)
            make.trailing.lessThanOrEqualToSuperview().offset(-20)
        }
        
        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom)
            make.centerX.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().offset(20)
            make.trailing.lessThanOrEqualToSuperview().offset(-20)
        }
    }
    
    // MARK: - Public Methods
    
    /// 配置视图
    /// - Parameters:
    ///   - imageName: 图片名称
    ///   - title: 主标题
    ///   - subtitle: 副标题
    func configure(imageName: String? = nil, title: String? = nil, subtitle: String? = nil) {
        if let imageName = imageName {
            imageView.image = UIImage(named: imageName)
        }
        if let title = title {
            titleLabel.text = title
        }
        if let subtitle = subtitle {
            subtitleLabel.text = subtitle
        }
    }
}

