//
//  BUDCollectionViewCell.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import UIKit

open class BUDBaseCollectionViewCell: UICollectionViewCell, RegisterCellFromNib {
    
    // MARK: - Properties
    
    static var reuseIdentifier: String {
        return String(describing: self)
    }
    
    // MARK: - Initialization
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - UI Setup
    
    func setupUI() {
        // Override in subclass
    }
}

open class BUDCollectionViewCell: BUDBaseCollectionViewCell, SelectCollectionViewCellProtocol {
    open var selectionStyle: BUDCollectionViewCellSelectionStyle = .default
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
    }
    
    open override var isHighlighted: Bool {
        didSet {
            updateSelectionState(isSelected: isHighlighted, selectionContainerView: contentView)
        }
    }
    
    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

open class BUDBoxCollectionViewCell: BUDBaseCollectionViewCell, SelectCollectionViewCellProtocol {
    open var selectionStyle: BUDCollectionViewCellSelectionStyle = .default
    open lazy var containerView = BUDBoxView()
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        
        contentView.addSubview(containerView)
        containerView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }
    
    open override var isHighlighted: Bool {
        didSet {
            updateSelectionState(isSelected: isHighlighted, selectionContainerView: containerView.contentView)
        }
    }
    
    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

fileprivate protocol SelectCollectionViewCellProtocol {
    var selectionStyle: BUDCollectionViewCellSelectionStyle { get set }
    var selectedBackgroundColor: UIColor { get }
    func updateSelectionState(isSelected: Bool, selectionContainerView: UIView)
}

fileprivate extension SelectCollectionViewCellProtocol where Self: UICollectionViewCell {
    
    var selectedBackgroundColor: UIColor {
        switch selectionStyle {
        case .default:
            return UIColor(hexString: "#F1F1F1")
        case .none:
            return .clear
        }
    }
    
    func updateSelectionState(isSelected: Bool, selectionContainerView: UIView) {
        if selectionStyle == .none { return }
        
        if isSelected {
            if selectionContainerView.subviews
                .first(where: { $0.accessibilityIdentifier == "selectedView" }) == nil {
                
                let selectedView = UIView()
                selectedView.backgroundColor = selectedBackgroundColor
                selectedView.accessibilityIdentifier = "selectedView"
                selectionContainerView.insertSubview(selectedView, at: 0)
                
                selectedView.snp.makeConstraints { make in
                    make.edges.equalToSuperview()
                }
            }
        } else {
            if let existingView = selectionContainerView.subviews
                .first(where: { $0.accessibilityIdentifier == "selectedView" }) {
                existingView.removeFromSuperview()
            }
        }
    }
}

public enum BUDCollectionViewCellSelectionStyle {
    case `default`
    case none
}
