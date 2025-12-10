//
//  Number+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/23.
//

import Foundation

extension Double {
    
    /// 四舍五入返回浮点数
    func roundToDouble(places: Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return (self * divisor).rounded() / divisor
    }
    
    /// 返回向下取整到指定小数位数的浮点数
    func floorToDouble(places: Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return floor(self * divisor) / divisor
    }
    
    /// 拆分double类型的整数和小数部分
    func split() -> (integer: Double, decimal: Double) {
        var integer: Double = 0
        let decimal = modf(self, &integer)
        return (integer, decimal)
    }
    
    /// 将数字做高精度格式化为字符串，会去除末尾无效的0
    /// - Parameter fractionDigits: 最多保留的的小数位位数
    /// - Parameter usesSeparator: 是否使用分隔符
    /// - Returns: 格式化的数字字符串
    func formatToString(_ fractionDigits: Int = 0, usesSeparator: Bool = true) -> String {
        /**
         •    Double 是基于 IEEE 754 规范的 64 位浮点数，无法精确表示所有十进制的小数。
         •    Decimal(value) 不会“智能”地修正 Double 的精度误差，它是按照 Double 存储的底层二进制近似值转换的。
         */
        
        // 1️⃣ 先转换成 String，确保 `Double` 误差被修正
        let stringValue = String(format: "%f", self)
        let decimalNumber = NSDecimalNumber(string: stringValue)
        
        // 2️⃣ 进行高精度四舍五入
        let roundingBehavior = NSDecimalNumberHandler(
            roundingMode: .plain, // 四舍五入
            scale: Int16(fractionDigits), // 保留的小数位数
            raiseOnExactness: false,
            raiseOnOverflow: false,
            raiseOnUnderflow: false,
            raiseOnDivideByZero: false
        )
        let roundedNumber = decimalNumber.rounding(accordingToBehavior: roundingBehavior)
        
        // 3️⃣ 使用 NumberFormatter 格式化输出
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = fractionDigits
        formatter.usesGroupingSeparator = usesSeparator
        return formatter.string(from: roundedNumber) ?? "\(roundedNumber)"
    }
    
    /// 可选类型的转换
    /// - Parameter intValue: 可选类型的Int值
    static func value(for intValue: Int?) -> Double? {
        guard let intValue = intValue else { return nil }
        return Double(intValue)
    }
    
}

public extension Decimal {
    
    func toDouble() -> Double {
        return NSDecimalNumber(decimal: self).doubleValue
    }
    
}
