//
//  BUDAlertView.swift
//  ZYLight
//
//  Created by Pan on 2022/10/21.
//

import UIKit

public class BUDAlertView: UIView, BUDAlertProtocol {

    // MARK: - Property
    
    /// 弹框配置
    public var configuration: BUDAlertConfiguration = BUDAlertConfiguration()
    
    /// alert子视图
    private(set) var alertSubviews: Array<BUDAlertProtocol> = []
    
    /// 关闭回调
    var closeHanlder: (((() -> ())?) -> Void)?
    
    // MARK: - Life Cycle
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        backgroundColor = backColor
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        BUDLog("\(self.classForCoder) deinit")
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        
        addCorner(alertCorners, radius: alertCornerRadius)
        
        var lastView: BUDAlertProtocol?
        
        for alertSubview in alertSubviews {
            alertSubview.snp.remakeConstraints { make in
                make.left.equalTo(alertSubview.leftMargin)
                make.right.equalTo(-alertSubview.rightMargin)
                
                if alertSubview.isEqual(alertSubviews.first) {
                    make.top.equalTo(alertSubview.topMargin)
                }
                
                if alertSubview.isEqual(alertSubviews.last) {
                    make.bottom.equalTo(-alertSubview.bottomMargin)
                }
                
                if let lastView = lastView {
                    make.top.equalTo(lastView.snp.bottom).offset(alertSubview.topMargin)
                }
            }
            
            lastView = alertSubview
        }
    }
    
    // MARK: - Public Method
    
    /// 添加子视图
    /// - Parameter alertSubview: alert子视图
    public func addAlertSubview(_ alertSubview: BUDAlertProtocol) {
        alertSubviews.append(alertSubview)
        addSubview(alertSubview)
    }
    
}
