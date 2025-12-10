//
//  BUDDefine.swift
//  PicSlide
//
//  Created by Pan on 2025/8/13.
//

import Foundation
import UIKit

struct Define {
    
    /// 统一渐变色
    static let gradientColors: [UIColor] = [
        UIColor(hexString: "#FFF878"),
        UIColor(hexString: "#2DFFF5")
    ]
    
    static var gradientCGColors: [CGColor] {
        return gradientColors.map { $0.cgColor }
    }
    
}
