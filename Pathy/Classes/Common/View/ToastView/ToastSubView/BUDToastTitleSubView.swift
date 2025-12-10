//
//  ZYToastTitleSubView.swift
//  ZYLight
//
//  Created by Pan on 2022/11/15.
//

import UIKit

public class BUDToastTitleSubView: UIView, ToastProtocol {

    // MARK: - Property
    
    /// 配置信息
    public var configuration = ToastConfiguration()
    
    /// 标题label
    private var titleLabel: UILabel!

    // MARK: - Life Cycle
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        setupLayout()
    }
    
    // MARK: - Getter && Setter
    
    public var titleText: String {
        get {
            return configuration.titleText
        }
        set {
            configuration.titleText = newValue
            titleLabel.text = newValue
        }
    }
    
    public var titleColor: UIColor {
        get {
            return configuration.titleColor
        }
        set {
            configuration.titleColor = newValue
            titleLabel.textColor = newValue
        }
    }
    
    public var titleFont: UIFont {
        get {
            return configuration.titleFont
        }
        set {
            configuration.titleFont = newValue
            titleLabel.font = newValue
        }
    }
    
    public var titleAlignment: NSTextAlignment {
        get {
            return configuration.titleAlignment
        }
        set {
            configuration.titleAlignment = newValue
            titleLabel.textAlignment = newValue
        }
    }
    
    // MARK: - UI布局
    
    private func setupUI() {
        titleLabel = UILabel()
        titleLabel.textColor = titleColor
        titleLabel.font = titleFont
        titleLabel.textAlignment = titleAlignment
        titleLabel.numberOfLines = 0
        addSubview(titleLabel)
    }
    
    private func setupLayout() {
        calculateHeight = titleLabel.sizeThatFits(CGSize(width: maxWidth - leftMargin - rightMargin, height: 0)).height
        calculateWidth = titleLabel.sizeThatFits(CGSize(width: 0, height: calculateHeight!)).width
        titleLabel.snp.remakeConstraints { make in
            make.edges.equalToSuperview()
            make.height.equalTo(calculateHeight!)
        }
    }

}
