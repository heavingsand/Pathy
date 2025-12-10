//
//  BUDAlertContentSubView.swift
//  ZYLight
//
//  Created by Pan on 2022/10/21.
//

import UIKit

class BUDAlertContentSubView: UIView, BUDAlertProtocol {
    
    // MARK: - Property
    
    /// 弹框配置
    var configuration: BUDAlertConfiguration = BUDAlertConfiguration()
    
    /// 容器视图
    private var containerView: UIView!
    private var scrollView: UIScrollView!
    private var scrollContainerView: UIView!
    
    /// 标题label
    private var titleLabel: UILabel!
    
    /// 内容label
    private var contentLabel: UILabel!
    
    /// 通用间距
    private let space: Double = 4
    
    /// 内容左右边距
    private let contentLeftRightPadding: Double = 0
    
    /// 容器最小高度
    private let minContainerHeight: Double = 86
    
    // MARK: - Life Cycle
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        containerView = UIView()
        
        scrollView = UIScrollView()
        
        scrollContainerView = UIView()
        
        titleLabel = UILabel()
        titleLabel.textAlignment = .center
        titleLabel.textColor = titleColor
        titleLabel.font = titleFont
        titleLabel.numberOfLines = 0
        titleLabel.text = titleText
        
        contentLabel = UILabel()
        contentLabel.textAlignment = .center
        contentLabel.textColor = contentColor
        contentLabel.font = contentFont
        contentLabel.numberOfLines = 0
        contentLabel.text = contentText
        
        addSubview(containerView)
        
        containerView.addSubview(scrollView)
        
        scrollView.addSubview(scrollContainerView)
        
        scrollContainerView.addSubview(titleLabel)
        scrollContainerView.addSubview(contentLabel)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        
        if configuration.titleLineHeight != nil {
            titleLabel.textAlignment = configuration.titleAlignment
        }
        if configuration.contentLineHeight != nil {
            contentLabel.textAlignment = configuration.contentAlignment
        }
        let titleHeight = titleLabel.sizeThatFits(CGSizeMake(frame.size.width - 2 * contentLeftRightPadding, 0)).height
        let contentHeight = contentLabel.sizeThatFits(CGSizeMake(frame.size.width - 2 * contentLeftRightPadding, 0)).height
        let space = contentHeight > 0 ? self.space : 0.0
        containerView.snp.remakeConstraints { make in
            make.edges.equalToSuperview()
            make.height.equalTo(titleHeight + contentHeight + space)
        }
        
        scrollView.snp.remakeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        scrollContainerView.snp.remakeConstraints { make in
            make.edges.equalToSuperview()
            make.width.equalTo(scrollView)
        }
        
        titleLabel.snp.remakeConstraints { make in
            make.top.left.right.equalToSuperview()
            make.height.equalTo(titleHeight)
        }
        
        contentLabel.snp.remakeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(space)
            make.left.right.equalToSuperview()
            make.height.equalTo(contentHeight)
            make.bottom.equalToSuperview()
        }
        
    }
    
    override func updateConstraints() {
        super.updateConstraints()
    }

    override class var requiresConstraintBasedLayout: Bool {
        return true
    }
    
    // MARK: - Getter && Setter
    
    /// 标题
    var titleText: String {
        get {
            return configuration.titleText
        }
        set {
            configuration.titleText = newValue
            titleLabel.text = newValue
        }
    }
    
    /// 内容
    var contentText: String {
        get {
            return configuration.contentText
        }
        set {
            configuration.contentText = newValue
            contentLabel.text = newValue
        }
    }

}
