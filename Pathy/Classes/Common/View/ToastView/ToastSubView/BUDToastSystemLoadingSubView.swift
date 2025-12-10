//
//  BUDToastSystemLoadingSubView.swift
//  Selfie2pro
//
//  Created by Pan on 2025/5/6.
//

import UIKit

class BUDToastSystemLoadingSubView: UIView, ToastProtocol {

    // MARK: - Property
    
    /// 配置信息
    public var configuration: ToastConfiguration = ToastConfiguration()
    
    var activityIndicatorView: UIActivityIndicatorView!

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
    
    deinit {
        BUDLog("BUDToastLoadingSubView销毁")
    }
    
    // MARK: - UI布局
    
    private func setupUI() {
        activityIndicatorView = UIActivityIndicatorView(style: .large)
        addSubview(activityIndicatorView)
        activityIndicatorView.color = UIColor(hexString: "#848484")
        activityIndicatorView.startAnimating()
    }
    
    private func setupLayout() {
        calculateWidth = maxWidth + 40
        activityIndicatorView.snp.remakeConstraints { make in
            make.edges.equalToSuperview()
            make.height.equalTo(maxWidth)
        }
    }
}
