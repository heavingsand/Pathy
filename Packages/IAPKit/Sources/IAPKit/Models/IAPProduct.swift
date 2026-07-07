//
//  IAPProduct.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import StoreKit

/// 内购商品类型。
public enum IAPProductType: String, Sendable, Codable, Hashable {
    case consumable
    case nonConsumable
    case autoRenewable
    case nonRenewing
}

/// 订阅周期单位。
public enum PeriodUnit: String, Sendable, Codable, Hashable {
    case day
    case week
    case month
    case year
}

/// 订阅优惠的付费模式。
public enum PaymentMode: String, Sendable, Codable, Hashable {
    case payAsYouGo
    case payUpFront
    case freeTrial
    case unknown
}

/// 订阅优惠的轻量摘要（首购优惠 / 促销优惠）。
public struct OfferSummary: Sendable, Hashable {
    public let paymentMode: PaymentMode
    public let price: Decimal
    public let displayPrice: String
    public let periodUnit: PeriodUnit
    public let periodValue: Int
    /// 优惠持续的周期个数（如 payAsYouGo 按月付 3 个月）。
    public let periodCount: Int

    public init(
        paymentMode: PaymentMode,
        price: Decimal,
        displayPrice: String,
        periodUnit: PeriodUnit,
        periodValue: Int,
        periodCount: Int
    ) {
        self.paymentMode = paymentMode
        self.price = price
        self.displayPrice = displayPrice
        self.periodUnit = periodUnit
        self.periodValue = periodValue
        self.periodCount = periodCount
    }
}

/// 自动续期订阅的元信息（仅 `IAPProductType.autoRenewable` 商品非空）。
public struct SubscriptionMetadata: Sendable, Hashable {
    /// 订阅组 ID。
    public let groupID: String
    /// 订阅周期单位。
    public let periodUnit: PeriodUnit
    /// 订阅周期长度（如 1 个月、1 年）。
    public let periodValue: Int
    /// 首购优惠摘要，无优惠时为 nil。
    public let introductoryOffer: OfferSummary?

    public init(
        groupID: String,
        periodUnit: PeriodUnit,
        periodValue: Int,
        introductoryOffer: OfferSummary? = nil
    ) {
        self.groupID = groupID
        self.periodUnit = periodUnit
        self.periodValue = periodValue
        self.introductoryOffer = introductoryOffer
    }
}

/// 内购商品的值类型表示。
///
/// 对 StoreKit `Product` 的稳定字段包装，可公开构造，便于单元测试伪造。
public struct IAPProduct: Sendable, Identifiable {

    /// 商品 ID（productID）。
    public let id: String
    public let type: IAPProductType
    public let displayName: String
    /// 商品描述（避开与 `CustomStringConvertible.description` 冲突的命名）。
    public let productDescription: String
    public let price: Decimal
    /// 本地化价格字符串。
    public let displayPrice: String
    /// ISO 货币代码（如 "USD"），来源于商品所属店面；mock 构造或系统版本过低时为 nil。
    public let currencyCode: String?
    /// 订阅元信息，仅自动续期订阅非空。
    public let subscription: SubscriptionMetadata?
    /// 底层 StoreKit `Product`（真实加载时非空；mock 构造为 nil）。
    /// 仅用于需要原生类型的场景（如 `ProductView(for:)`）。
    public let underlying: Product?

    public init(
        id: String,
        type: IAPProductType,
        displayName: String,
        productDescription: String,
        price: Decimal,
        displayPrice: String,
        currencyCode: String? = nil,
        subscription: SubscriptionMetadata? = nil,
        underlying: Product? = nil
    ) {
        self.id = id
        self.type = type
        self.displayName = displayName
        self.productDescription = productDescription
        self.price = price
        self.displayPrice = displayPrice
        self.currencyCode = currencyCode
        self.subscription = subscription
        self.underlying = underlying
    }
}

// MARK: - Price Formatting

extension IAPProduct {

    /// 店面货币符号（如 "$"、"¥"、"€"），从 `displayPrice` 解析并经回渲校验；
    /// 解析失败时退回 ISO 货币代码。
    public var currencySymbol: String {
        if let format = PriceFormat(displayPrice: displayPrice, validating: price) {
            let symbol = (format.symbolPrefix + format.symbolSuffix)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !symbol.isEmpty {
                return symbol
            }
        }
        return currencyCode ?? ""
    }

    /// 以商品所属店面的货币格式渲染任意金额，与 `displayPrice` 严格同源。
    ///
    /// 优先从 `displayPrice`（店面对 `price` 的官方渲染）解析符号、位置、小数位与
    /// 分隔符，并用 `price` 回渲对比校验，只在解析完全正确时采用。
    /// - Note: 不直接使用 `priceFormatStyle`：沙盒及部分非美区账号下其 locale 与
    ///   店面不一致，会渲染出 "US$" / "USD" 等与 `displayPrice` 不同的符号；
    ///   仅在解析失败时才退回该样式（窄符号），最后退回 `currencyCode` 通用格式。
    public func formattedPrice(_ value: Decimal) -> String {
        if let format = PriceFormat(displayPrice: displayPrice, validating: price) {
            return format.render(value)
        }
        if #available(iOS 16.0, *), let style = underlying?.priceFormatStyle {
            return value.formatted(style.presentation(.narrow))
        }
        return value.formatted(
            .currency(code: currencyCode ?? "USD").presentation(.narrow)
        )
    }
}

// MARK: - PriceFormat

/// `displayPrice` 的结构化拆解：货币符号前后缀 + 数字格式。
/// 通过「解析 → 用已知 price 回渲对比」自校验，保证只在解析完全正确时可用。
internal struct PriceFormat {

    internal let symbolPrefix: String
    internal let symbolSuffix: String
    internal let decimalSeparator: String
    internal let groupingSeparator: String
    internal let fractionDigits: Int

    internal init?(displayPrice: String, validating price: Decimal) {
        let digits = CharacterSet.decimalDigits
        guard
            let firstDigit = displayPrice.rangeOfCharacter(from: digits),
            let lastDigit = displayPrice.rangeOfCharacter(from: digits, options: .backwards)
        else {
            return nil
        }
        symbolPrefix = String(displayPrice[..<firstDigit.lowerBound])
        symbolSuffix = String(displayPrice[lastDigit.upperBound...])
        let core = displayPrice[firstDigit.lowerBound..<lastDigit.upperBound]

        // 数字段内的非数字字符逆序收集：最后一个若只带 1-2 位尾随数字视为小数分隔符，
        // 其余为千分位分隔符（必须为同一字符，否则解析失败走回退）
        var separators: [(char: Character, trailingDigits: Int)] = []
        var trailingDigits = 0
        for char in core.reversed() {
            if char.isNumber {
                trailingDigits += 1
            } else {
                separators.append((char, trailingDigits))
                trailingDigits = 0
            }
        }
        if let last = separators.first, (1...2).contains(last.trailingDigits) {
            decimalSeparator = String(last.char)
            fractionDigits = last.trailingDigits
            separators.removeFirst()
        } else {
            decimalSeparator = "."
            fractionDigits = 0
        }
        let groupingChars = Set(separators.map(\.char))
        guard groupingChars.count <= 1 else { return nil }
        groupingSeparator = groupingChars.first.map(String.init) ?? ""

        // 回渲校验：用解析出的格式渲染 price，必须与 displayPrice 逐字符一致
        guard render(price) == displayPrice else { return nil }
    }

    internal func render(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.decimalSeparator = decimalSeparator
        formatter.usesGroupingSeparator = !groupingSeparator.isEmpty
        if !groupingSeparator.isEmpty {
            formatter.groupingSeparator = groupingSeparator
        }
        let number = formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
        return symbolPrefix + number + symbolSuffix
    }
}

// MARK: - Hashable

extension IAPProduct: Hashable {

    /// 相等性与哈希不含 `underlying`，保证 mock 构造值与真实加载值可比较。
    public static func == (lhs: IAPProduct, rhs: IAPProduct) -> Bool {
        lhs.id == rhs.id
            && lhs.type == rhs.type
            && lhs.displayName == rhs.displayName
            && lhs.productDescription == rhs.productDescription
            && lhs.price == rhs.price
            && lhs.displayPrice == rhs.displayPrice
            && lhs.subscription == rhs.subscription
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
