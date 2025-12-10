//
//  UIFont+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/7.
//

import Foundation
import UIKit

//MARK: 字体
extension UIFont {
    
    class func regularBigshotOne(size: CGFloat) -> UIFont {
        return UIFont(name: "BigshotOne-Regular", size: size)!
    }
    
    public static func boldItalicCormorant(size: CGFloat) -> UIFont {
        return UIFont(name: "CormorantGaramond-BoldItalic", size: size)!
    }
    
    public static func heavyAvenir(size: CGFloat) -> UIFont {
        return UIFont(name: "Avenir-Heavy", size: size)!
    }
    
    public static func mediumAvenir(size: CGFloat) -> UIFont {
        return UIFont(name: "Avenir-Medium", size: size)!
    }
    
    public static func romanAvenir(size: CGFloat) -> UIFont {
        return UIFont(name: "Avenir-Roman", size: size)!
    }
    
    public static func regularAvenir(size: CGFloat) -> UIFont {
        return UIFont(name: "Avenir-Book", size: size)!
    }
    
    public static func blackAvenir(size: CGFloat) -> UIFont {
        return UIFont(name: "Avenir-Black", size: size)!
    }
    
    public static func lightAvenir(size: CGFloat) -> UIFont {
        return UIFont(name: "Avenir-Light", size: size)!
    }
    
}
