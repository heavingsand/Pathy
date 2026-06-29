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
    
    // MARK: - AVenir
    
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
    
    // MARK: - DMSans
    
    static func dmSansBlack(size: CGFloat) -> UIFont {
        return UIFont(name: "DMSans-Black", size: size)!
    }
    
    static func dmSansBold(size: CGFloat) -> UIFont {
        return UIFont(name: "DMSans-Bold", size: size)!
    }
    
    static func dmSansMedium(size: CGFloat) -> UIFont {
        return UIFont(name: "DMSans-Medium", size: size)!
    }
    
    static func dmSansSemiBold(size: CGFloat) -> UIFont {
        return UIFont(name: "DMSans-SemiBold", size: size)!
    }
    
    static func dmSansExtraBold(size: CGFloat) -> UIFont {
        return UIFont(name: "DMSans-ExtraBold", size: size)!
    }
    
    static func dmSansExtraLight(size: CGFloat) -> UIFont {
        return UIFont(name: "DMSans-ExtraLight", size: size)!
    }
    
    static func dmSansRegular(size: CGFloat) -> UIFont {
        return UIFont(name: "DMSans-Regular", size: size)!
    }
    
}
