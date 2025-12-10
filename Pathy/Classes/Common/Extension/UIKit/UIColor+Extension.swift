//
//  UIColor+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/7.
//

import Foundation
import UIKit

public extension UIColor {
    
    // MARK: Init methods

    /// Create a UIColor with a hex string
    ///
    /// - parameter hexString: RRGGBB or #RRGGBB
    /// - parameter alpha:     An alpha value from 0.0 to 1.0
    ///
    /// - returns: UIColor instance
    convenience init(hexString:String, alpha: CGFloat = 1.0) {
        let scanner = Scanner(string: hexString)
        
        if (hexString.hasPrefix("#")) {
            _ = scanner.scanString("#")
        }
        
        if hexString.hasPrefix("0x") {
            _ = scanner.scanString("0x")
        }
        
        var color: UInt64 = 0
        scanner.scanHexInt64(&color)
        
        let mask = 0x000000FF
        let r = Int(color >> 16) & mask
        let g = Int(color >> 8) & mask
        let b = Int(color) & mask
        
        let red   = CGFloat(r) / 255.0
        let green = CGFloat(g) / 255.0
        let blue  = CGFloat(b) / 255.0
        
        self.init(red:red, green:green, blue:blue, alpha:alpha)
    }

    // MARK: Helpers
    func hexString() -> String {
        var r:CGFloat = 0
        var g:CGFloat = 0
        var b:CGFloat = 0
        var a:CGFloat = 0
        
        getRed(&r, green: &g, blue: &b, alpha: &a)
        
        let rgb:Int = (Int)(r*255)<<16 | (Int)(g*255)<<8 | (Int)(b*255)<<0
        
        return String(format:"%06X", rgb).uppercased()
    }
    
    // 颜色插值函数
    static func interpolateColor(from color1: UIColor, to color2: UIColor, with fraction: CGFloat) -> UIColor {
        var red1: CGFloat = 0, green1: CGFloat = 0, blue1: CGFloat = 0, alpha1: CGFloat = 0
        var red2: CGFloat = 0, green2: CGFloat = 0, blue2: CGFloat = 0, alpha2: CGFloat = 0

        color1.getRed(&red1, green: &green1, blue: &blue1, alpha: &alpha1)
        color2.getRed(&red2, green: &green2, blue: &blue2, alpha: &alpha2)

        let red = red1 + (red2 - red1) * fraction
        let green = green1 + (green2 - green1) * fraction
        let blue = blue1 + (blue2 - blue1) * fraction
        let alpha = alpha1 + (alpha2 - alpha1) * fraction

        return UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
    
}


