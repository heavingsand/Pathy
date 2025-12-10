//
//  BUDBoxView.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import UIKit
import SnapKit

open class BUDBoxView: UIView {
    
    public var isSelected: Bool = false {
        didSet {
            if isSelected {
                contentView.layer.borderWidth = 1
                contentView.layer.borderColor = UIColor.white.cgColor
            } else {
                contentView.layer.borderWidth = 0
                contentView.layer.borderColor = UIColor.clear.cgColor
            }
        }
    }
    
    public var contentColor: UIColor = .white {
        didSet {
            contentView.backgroundColor = contentColor
        }
    }
    
    public var cornerRadius: CGFloat = 5.0 {
        didSet {
            contentView.layer.cornerRadius = cornerRadius
        }
    }
    
    // MARK: - Life cycle
    
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override public init(frame: CGRect) {
        super.init(frame: frame)
        
        addSubview(contentView)
        contentView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }
    
    // MARK: - Lazy
    
    open lazy var contentView: UIView = {
        let view = UIView()
        view.backgroundColor = contentColor
        view.layer.cornerRadius = 5
        view.layer.masksToBounds = true
        return view
    }()
    
}
