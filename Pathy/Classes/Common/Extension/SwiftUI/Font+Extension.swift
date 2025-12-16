//
//  Font+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/11/25.
//

import SwiftUI

extension Font {
    
    // MARK: - AVenir
    
    static func avenirHeavy(_ size: CGFloat) -> Font {
        Font.custom("Avenir-Heavy", size: size)
    }
    
    static func avenirMedium(_ size: CGFloat) -> Font {
        Font.custom("Avenir-Medium", size: size)
    }
    
    static func avenirRoman(_ size: CGFloat) -> Font {
        Font.custom("Avenir-Roman", size: size)
    }
    
    static func avenirRegular(_ size: CGFloat) -> Font {
        Font.custom("Avenir-Book", size: size)
    }
    
    static func avenirBlack(_ size: CGFloat) -> Font {
        Font.custom("Avenir-Black", size: size)
    }
    
    static func avenirLight(_ size: CGFloat) -> Font {
        Font.custom("Avenir-Light", size: size)
    }
    
    // MARK: - DMSans
    
    static func dmSansBlack(size: CGFloat) -> Font {
        return Font.custom("DMSans-Black", size: size)
    }
    
    static func dmSansBold(size: CGFloat) -> Font {
        return Font.custom("DMSans-Bold", size: size)
    }
    
    static func dmSansMedium(size: CGFloat) -> Font {
        return Font.custom("DMSans-Medium", size: size)
    }
    
    static func dmSansSemiBold(size: CGFloat) -> Font {
        return Font.custom("DMSans-SemiBold", size: size)
    }
    
    static func dmSansExtraBold(size: CGFloat) -> Font {
        return Font.custom("DMSans-ExtraBold", size: size)
    }
    
    static func dmSansExtraLight(size: CGFloat) -> Font {
        return Font.custom("DMSans-ExtraLight", size: size)
    }
    
    static func dmSansRegular(size: CGFloat) -> Font {
        return Font.custom("DMSans-Regular", size: size)
    }
    
}
