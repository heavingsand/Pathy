//
//  BUDAlertActionSubView.swift
//  ZYLight
//
//  Created by Pan on 2022/10/20.
//

import UIKit

public class BUDAlertActionSubView: UIView, BUDAlertProtocol {

    // MARK: - Property

    /// 弹框配置
    public var configuration: BUDAlertConfiguration = BUDAlertConfiguration()
    
    /// 按钮事件
    public var actions: Array<BUDAlertButtonAction> = []
    
    /// 线条颜色
    private let lineColor: UIColor = UIColor(hexString: "#FFFFFF", alpha: 0.15)

    /// 线条高度
    private let lineWidth: Double = 0.5
    
    // MARK: - Life Cycle
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        backgroundColor = lineColor
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        
        switch actions.count {
        case 1:
            buttonsVerticalLayout()
        case 2:
            // 文字过长就切换到竖直布局
            let leftAction = actions.first!
            let rightAction = actions.last!
            let leftWidth = leftAction.actionButton.titleLabel?.sizeThatFits(CGSizeMake(0, leftAction.actionHeight)).width ?? 0.0
            let rightWidth = rightAction.actionButton.titleLabel?.sizeThatFits(CGSizeMake(0, rightAction.actionHeight)).width ?? 0.0
            if leftWidth > (alertWidth / 2 - 24) || rightWidth > (alertWidth / 2 - 24) {
                buttonsVerticalLayout()
            } else {
                buttonsHorizontalLayout()
            }
        case 3...:
            buttonsVerticalLayout()
        default:
            buttonsVerticalLayout()
        }
    }
    
    // MARK: - Public Method
    
    /// 添加按钮事件
    public func add(action: BUDAlertButtonAction) {
        actions.append(action)
        addSubview(action.actionButton)
        action.actionButton.addTarget(self, action: #selector(actionClick(_:)), for: .touchUpInside)
        
        setNeedsLayout()
    }
    
    /// 批量添加按钮事件
    public func add(actions: Array<BUDAlertButtonAction>) {
        for action in actions {
            self.actions.append(action)
            addSubview(action.actionButton)
            action.actionButton.addTarget(self, action: #selector(actionClick(_:)), for: .touchUpInside)
        }
        
        setNeedsLayout()
    }
    
    // MARK: - Private Method
    
    /// button横向布局
    private func buttonsHorizontalLayout() {
        var lastButton: UIButton?
        
        for action in actions {
            action.actionButton.snp.remakeConstraints { make in
                make.height.equalTo(action.actionHeight)
                make.bottom.equalToSuperview()
                make.top.equalTo(lineWidth)
                
                if action.actionButton.isEqual(actions.first?.actionButton) {
                    make.left.equalToSuperview()
                }
                
                if action.actionButton.isEqual(actions.last?.actionButton) {
                    make.right.equalToSuperview()
                }
                
                if let lastButton = lastButton {
                    make.left.equalTo(lastButton.snp.right).offset(lineWidth)
                    make.width.equalTo(lastButton)
                }
            }
            
            lastButton = action.actionButton
        }
    }
    
    /// button竖向布局
    private func buttonsVerticalLayout() {
        var lastButton: UIButton?
        
        for action in actions {
            action.actionButton.snp.remakeConstraints { make in
                make.height.equalTo(action.actionHeight)
                make.left.right.equalToSuperview()
                
                if action.actionButton.isEqual(actions.first?.actionButton) {
                    make.top.equalTo(lineWidth)
                }
                
                if action.actionButton.isEqual(actions.last?.actionButton) {
                    make.bottom.equalToSuperview()
                }
                
                if let lastButton = lastButton {
                    make.top.equalTo(lastButton.snp.bottom).offset(lineWidth)
                }
            }
            
            lastButton = action.actionButton
        }
    }
    
    @objc private func actionClick(_ sender: UIButton) {
        
        for index in 0..<actions.count {
            if actions[index].actionButton.isEqual(sender) {
                
                if let closeHandler = actions[index].closeHandler {
                    closeHandler(nil)
                } else {
                    if let handler = actions[index].handler {
                        handler(nil)
                    }
                }
                
                break
            }
        }
        
    }
}
