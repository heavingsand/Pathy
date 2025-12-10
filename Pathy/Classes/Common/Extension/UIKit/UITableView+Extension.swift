//
//  UITableView+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import UIKit

public extension UITableView {
    
    /// 注册Cell
    func bud_registerCell<T: UITableViewCell>(cell: T.Type) where T: RegisterCellFromNib {
        register(cell, forCellReuseIdentifier: T.identifier)
    }
    
    /// 注册Cell
    func bud_registerNibCell<T: UITableViewCell>(cell: T.Type) where T: RegisterCellFromNib {
        register(T.xib, forCellReuseIdentifier: T.identifier)
    }
    
    /// 获取可重用Cell
    func bud_dequeueReusableCell<T: UITableViewCell>(indexPath: IndexPath) -> T where T: RegisterCellFromNib {
        return dequeueReusableCell(withIdentifier: T.identifier, for: indexPath) as! T
    }
}

public extension UITableViewCell {
    
    /// Cell标识
    static var cellIdentifier: String {
        get {
            let classString = NSStringFromClass(self)
            let className = classString.split(separator: ".").last
            return String(className!)
        }
    }
}
