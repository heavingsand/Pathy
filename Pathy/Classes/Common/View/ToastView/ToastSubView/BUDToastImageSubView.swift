//
//  BUDToastImageSubView.swift
//  ZYLight
//
//  Created by Pan on 2022/11/15.
//

import UIKit

class BUDToastImageSubView: UIView, ToastProtocol {

    // MARK: - Property
    
    /// 配置信息
    public var configuration: ToastConfiguration = ToastConfiguration()
    
    /// 标题label
    private var imageView: UIImageView!

    // MARK: - Life Cycle
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
    }
    
    // MARK: - Getter && Setter
    
    var image: UIImage? {
        get {
            return imageView.image
        }
        set {
            imageView.image = newValue
        }
    }

}
