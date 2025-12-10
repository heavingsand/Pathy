//
//  UICollectionView+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import UIKit

public extension UICollectionView {
    
    /// 注册Cell
    func bud_registerCell<T: UICollectionViewCell>(cell: T.Type) where T: RegisterCellFromNib {
        register(cell, forCellWithReuseIdentifier: T.identifier)
    }
    
    /// 注册Cell
    func bud_registerNibCell<T: UICollectionViewCell>(cell: T.Type) where T: RegisterCellFromNib {
        register(T.xib, forCellWithReuseIdentifier: T.identifier)
    }
    
    /// 获取可重用的Cell
    func bud_dequeueReusableCell<T: UICollectionViewCell>(indexPath: IndexPath) -> T where T: RegisterCellFromNib {
        return dequeueReusableCell(withReuseIdentifier: T.identifier, for: indexPath) as! T
    }
    
    /// 注册头部视图
    func bud_registerSupplementaryHeaderView<T: UICollectionReusableView>(reusableView: T.Type) where T: RegisterCellFromNib {
        register(reusableView, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: T.identifier)
    }
    
    /// 注册头部视图
    func bud_registerNibSupplementaryHeaderView<T: UICollectionReusableView>(reusableView: T.Type) where T: RegisterCellFromNib {
        register(T.xib, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: T.identifier)
    }
    
    /// 获取可重用的头部
    func bud_dequeueReusableSupplementaryHeaderView<T: UICollectionReusableView>(indexPath: IndexPath) -> T where T: RegisterCellFromNib {
        return dequeueReusableSupplementaryView(ofKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: T.identifier, for: indexPath) as! T
    }
    
    /// 注册尾部视图
    func bud_registerSupplementaryFooterView<T: UICollectionReusableView>(reusableView: T.Type) where T: RegisterCellFromNib {
        register(reusableView, forSupplementaryViewOfKind: UICollectionView.elementKindSectionFooter, withReuseIdentifier: T.identifier)
    }
    
    /// 注册尾部视图
    func bud_registerNibSupplementaryFooterView<T: UICollectionReusableView>(reusableView: T.Type) where T: RegisterCellFromNib {
        register(T.xib, forSupplementaryViewOfKind: UICollectionView.elementKindSectionFooter, withReuseIdentifier: T.identifier)
    }
    
    /// 获取可重用的尾部
    func bud_dequeueReusableSupplementaryFooterView<T: UICollectionReusableView>(indexPath: IndexPath) -> T where T: RegisterCellFromNib {
        return dequeueReusableSupplementaryView(ofKind: UICollectionView.elementKindSectionFooter, withReuseIdentifier: T.identifier, for: indexPath) as! T
    }
    
    /// 调整底部内容插入，以适应设备的安全区域和额外的偏移量。
    func adjustBottomInset(additionalOffset: CGFloat = 28) {
        contentInset.bottom = kSafeAreaInsets.bottom + additionalOffset
    }
    
}

public extension UICollectionViewCell {

    /// Cell标识
    static var cellIdentifier: String {
        get {
            let classString = NSStringFromClass(self)
            let className = classString.split(separator: ".").last
            return String(className!)
        }
    }
}

extension NSCollectionLayoutSection {
    
    /// 创建自动计算高度的layout section
    static func sectionForAutoItemHeight(estimated: CGFloat) -> NSCollectionLayoutSection {
        let itemSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0),
                                              heightDimension: .estimated(estimated))
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: itemSize, subitems: [item])
        return NSCollectionLayoutSection(group: group)
    }
    
    /// 创建固定计算高度的layout section
    static func section(for height: CGFloat) -> NSCollectionLayoutSection {
        let itemSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0),
                                              heightDimension: .absolute(height))
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: itemSize, subitems: [item])
        return NSCollectionLayoutSection(group: group)
    }
    
}

