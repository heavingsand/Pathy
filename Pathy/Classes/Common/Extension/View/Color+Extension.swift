//
//  Color+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/11/25.
//

import SwiftUI

extension Color {
    init(hex: String) {
        let hexString = hex.trimmingCharacters(in: .whitespacesAndNewlines)
                           .replacingOccurrences(of: "#", with: "")
                           .replacingOccurrences(of: "0x", with: "")
        
        // 只接受 6 或 8 位
//        guard hexString.count == 6 || hexString.count == 8 else { return nil }

        var hexValue: UInt64 = 0
        Scanner(string: hexString).scanHexInt64(&hexValue)

        let r, g, b, a: Double

        if hexString.count == 6 {
            r = Double((hexValue & 0xFF0000) >> 16) / 255
            g = Double((hexValue & 0x00FF00) >> 8) / 255
            b = Double(hexValue & 0x0000FF) / 255
            a = 1.0
        } else {
            a = Double((hexValue & 0xFF000000) >> 24) / 255
            r = Double((hexValue & 0x00FF0000) >> 16) / 255
            g = Double((hexValue & 0x0000FF00) >> 8) / 255
            b = Double(hexValue & 0x000000FF) / 255
        }

        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}
