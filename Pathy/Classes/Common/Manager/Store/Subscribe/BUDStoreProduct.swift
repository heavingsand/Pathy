import StoreKit

/// StoreKit 产品模型
public struct BUDStoreProduct {
    /// 原始 StoreKit 产品
    public let product: Product
    /// 产品ID
    public let id: String
    /// 产品类型
    public let type: Product.ProductType
    /// 产品价格
    public let price: Decimal
    /// 产品本地化价格
    public let localizedPrice: String
    /// 产品本地化标题
    public let localizedTitle: String
    /// 产品本地化描述
    public let localizedDescription: String
    /// 订阅周期
    public let subscriptionPeriod: Product.SubscriptionPeriod?
    /// 订阅组
    public let subscriptionGroup: String?
    
    /// 初始化方法
    /// - Parameter product: StoreKit 产品
    public init(product: Product) {
        self.product = product
        self.id = product.id
        self.type = product.type
        self.price = product.price
        self.localizedPrice = product.displayPrice
        self.localizedTitle = product.displayName
        self.localizedDescription = product.description
        self.subscriptionPeriod = product.subscription?.subscriptionPeriod
        self.subscriptionGroup = product.subscription?.subscriptionGroupID
    }
}

extension Product {
    /// 从 displayPrice 提取货币符号（支持前置或后置）
    var currencySymbol: String? {
        let s = displayPrice.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        if let firstDigitIndex = s.firstIndex(where: { $0.isNumber }) {
            // 前缀
            let prefix = s[..<firstDigitIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            if !prefix.isEmpty { return String(prefix) }

            // 后缀
            if let lastDigitIndex = s.lastIndex(where: { $0.isNumber }) {
                let suffixStart = s.index(after: lastDigitIndex)
                let suffix = s[suffixStart...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !suffix.isEmpty { return String(suffix) }
            }
        }

        return nil
    }
}
