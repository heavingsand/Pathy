import Network
import StoreKit
import Foundation
import Combine

/// Store 管理器
/// 负责管理应用内购买相关的功能，包括：
/// 1. 产品信息的预加载
/// 2. 网络状态监听
/// 3. 首次启动处理
/// 4. 产品ID管理
/// 5. 订阅状态管理
public class StoreManager {
    
    /// 会员类型
    public enum MembershipType: String, CaseIterable {
        /// 免费用户
        case free = "free"
        /// Pro 会员
        case pro = "pro"
        /// Max 会员
        case max = "max"
        
        /// 获取显示名称
        public var displayName: String {
            switch self {
            case .free:
                return "免费"
            case .pro:
                return "Pro"
            case .max:
                return "Max"
            }
        }
        
        /// 获取优先级（数值越大优先级越高）
        public var priority: Int {
            switch self {
            case .free:
                return 0
            case .pro:
                return 1
            case .max:
                return 2
            }
        }
    }
    
    /// 订阅周期
    public enum SubscriptionPeriod: String, CaseIterable {
        /// 周订阅
        case weekly = "weekly"
        /// 年订阅
        case yearly = "yearly"
        
        /// 获取显示名称
        public var displayName: String {
            switch self {
            case .weekly:
                return "周订阅"
            case .yearly:
                return "年订阅"
            }
        }
    }
    
    /// 订阅产品类型
    public enum SubscriptionProduct: String, CaseIterable {
        /// Pro 周订阅产品
        case proWeekly = "PicSlideVIPWeeklyiOS"
        /// Pro 试用周订阅产品
        case proTrialWeekly = "PicSlideVIPWeeklyTrial"
        /// Pro 周订阅优惠产品
        case proDisCountWeekly = "PicSlideWeeklyDiscount"
        
        /// Pro 年订阅产品
        case proYearly = "PicSlideVIPYearlyiOS"
        /// Pro 试用年订阅产品
        case proTrialYearly = "PicSlideVIPYearlyTrial"
        /// Pro 年订阅优惠产品
        case proDiscountYearly = "PicSlideYearlyDiscount"
        /// Pro年订阅优惠产品2
        case proDiscountYearly2 = "PicSlideYearlyDiscount2"
        /// 获取产品ID
        /// - Returns: 产品的唯一标识符
        public var productID: String {
            return rawValue
        }
        
        /// 获取所有产品ID
        public static var allProductIDs: [String] {
            return allCases.map { $0.productID }
        }
        
        /// 获取会员类型
        public var membershipType: MembershipType {
            switch self {
            case .proWeekly, .proTrialWeekly, .proDisCountWeekly, .proYearly, .proDiscountYearly, .proTrialYearly, .proDiscountYearly2:
                return .pro
            }
        }
        
        /// 获取订阅周期
        public var subscriptionPeriod: SubscriptionPeriod {
            switch self {
            case .proWeekly, .proTrialWeekly, .proDisCountWeekly:
                return .weekly
            case .proYearly, .proDiscountYearly, .proTrialYearly, .proDiscountYearly2:
                return .yearly
            }
        }
        
        /// 价格
        public var price: Double {
            switch self {
            case .proWeekly, .proTrialWeekly:
                return 5.99
            case .proDisCountWeekly:
                return 3.99
            case .proYearly, .proTrialYearly:
                return 34.99
            case .proDiscountYearly:
                return 27.99
            case .proDiscountYearly2:
                return 24.99
            }
        }
        
        /// 根据会员类型和订阅周期获取产品
        /// - Parameters:
        ///   - membershipType: 会员类型
        ///   - period: 订阅周期
        /// - Returns: 对应的产品，如果不存在则返回 nil
        public static func product(for membershipType: MembershipType, period: SubscriptionPeriod) -> SubscriptionProduct? {
            return allCases.first { product in
                product.membershipType == membershipType && product.subscriptionPeriod == period
            }
        }
        
        /// 获取指定会员类型的所有产品
        /// - Parameter membershipType: 会员类型
        /// - Returns: 该会员类型的所有产品
        public static func products(for membershipType: MembershipType) -> [SubscriptionProduct] {
            return allCases.filter { $0.membershipType == membershipType }
        }
    }
    
    public enum StoreNotification {
        /// 订阅状态更新
        public static let subscriptionStatusUpdated = Notification.Name("BUDStoreManager.StoreNotification.subscriptionStatusUpdated")
        /// 购买成功
        public static let purchaseSucceeded = Notification.Name("BUDStoreManager.StoreNotification.purchaseSucceeded")
        /// 购买失败
        public static let purchaseFailed = Notification.Name("BUDStoreManager.StoreNotification.purchaseFailed")
        /// 恢复购买成功
        public static let restoreSucceeded = Notification.Name("BUDStoreManager.StoreNotification.restoreSucceeded")
        /// 恢复购买失败
        public static let restoreFailed = Notification.Name("BUDStoreManager.StoreNotification.restoreFailed")
        /// 交易更新
        public static let transactionUpdated = Notification.Name("BUDStoreManager.StoreNotification.transactionUpdated")
    }
    
    /// 单例实例
    public static let shared = StoreManager()
    
    /// 订阅管理器实例
    let subscriptionManager = BUDSubscriptionManager.shared
    
    /// 网络状态监听器
    private var networkMonitor: NWPathMonitor?
    
    /// 订阅状态发布者
    private let membershipTypeSubject = CurrentValueSubject<MembershipType, Never>(.free)
    public var membershipTypePublisher: AnyPublisher<MembershipType, Never> {
        membershipTypeSubject.eraseToAnyPublisher()
    }
    
    /// VIP状态发布者（兼容旧接口）
    public var isVIPPublisher: AnyPublisher<Bool, Never> {
        membershipTypePublisher
            .map { $0 != .free }
            .eraseToAnyPublisher()
    }
    
    /// 判断是否为首次启动
    private var isFirstLaunch: Bool {
        !Setting.hasLaunchedBefore
    }
    
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Life Cycle
    
    private init() {
        // 初始化订阅管理器
        subscriptionManager.initialize(with: SubscriptionProduct.allProductIDs)
        // 监听订阅状态的更新
        setupSubscriptionMonitoring()
        // 启动时立即检查订阅状态
        checkInitialSubscriptionStatus()
    }
    
    /// 析构函数
    /// 清理网络状态监听
    deinit {
        stopNetworkMonitoring()
    }
    
    // MARK: - Public Method
    
    /// 开始预加载产品
    public func startPreloading() {
        if isFirstLaunch {
            // 首次启动：等待网络可用后预加载
            startNetworkMonitoring()
        } else {
            // 非首次启动，直接预加载
            preloadProducts()
        }
    }
    
    /// 获取当前会员类型
    /// - Returns: 当前的会员类型
    public func getCurrentMembershipType() -> MembershipType {
        return determineMembershipType()
    }
    
    /// 检查是否是 VIP（兼容旧接口）
    /// - Returns: 是否是 VIP
    public func isVIP() -> Bool {
        return getCurrentMembershipType() != .free
    }
    
    /// 检查是否是 Pro 会员
    /// - Returns: 是否是 Pro 会员
    public func isProMember() -> Bool {
        let membershipType = getCurrentMembershipType()
        return membershipType == .pro || membershipType == .max
    }
    
    /// 检查是否是 Max 会员
    /// - Returns: 是否是 Max 会员
    public func isMaxMember() -> Bool {
        return getCurrentMembershipType() == .max
    }
    
    /// 检查是否至少是指定会员类型
    /// - Parameter membershipType: 要检查的会员类型
    /// - Returns: 是否至少是指定的会员类型
    public func hasAtLeast(_ membershipType: MembershipType) -> Bool {
        return getCurrentMembershipType().priority >= membershipType.priority
    }
    
    /// 获取指定会员类型的产品列表
    /// - Parameter membershipType: 会员类型
    /// - Returns: 对应的产品列表
    public func getProducts(for membershipType: MembershipType) -> [SubscriptionProduct] {
        return SubscriptionProduct.products(for: membershipType)
    }
    
    /// 购买指定会员类型和周期的订阅
    /// - Parameters:
    ///   - membershipType: 会员类型
    ///   - period: 订阅周期
    public func purchaseMembership(_ membershipType: MembershipType, period: SubscriptionPeriod) async throws {
        guard let product = SubscriptionProduct.product(for: membershipType, period: period) else {
            throw NSError(domain: "BUDStoreManager", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "找不到对应的产品"
            ])
        }
        try await purchase(product)
    }
    
    /// 购买订阅
    /// - Parameter product: 订阅产品类型
    public func purchase(_ product: SubscriptionProduct) async throws {
        var options: Set<Product.PurchaseOption> = []
        options.insert(Product.PurchaseOption.appAccountToken(StatisticManage.shared.appAccountToken()))
        try await subscriptionManager.purchase(product.productID, options: options)
    }
    
    /// 恢复购买
    public func restorePurchases() async throws {
        try await subscriptionManager.restorePurchases()
    }
    
    // MARK: - Private Method
    
    /// 检查初始订阅状态
    private func checkInitialSubscriptionStatus() {
        Task {
            do {
                _ = try await subscriptionManager.checkAllSubscriptionStatus(SubscriptionProduct.allProductIDs)
                await MainActor.run {
                    let membershipType = determineMembershipType()
                    membershipTypeSubject.send(membershipType)
                }
            } catch {
                BUDLog("Failed to check initial subscription status: \(error)")
            }
        }
    }
    
    /// 设置网络状态监听
    /// 监听网络状态变化，在网络可用时触发产品预加载
    private func startNetworkMonitoring() {
        networkMonitor = NWPathMonitor()
        networkMonitor?.pathUpdateHandler = { [weak self] path in
            guard let self = self else { return }
            
            if path.status == .satisfied {
                self.preloadProducts()
            }
        }
        
        let queue = DispatchQueue(label: "BUDStoreManager_NetworkMonitor")
        networkMonitor?.start(queue: queue)
    }
    
    /// 停止监控网络状态
    private func stopNetworkMonitoring() {
        networkMonitor?.cancel()
        networkMonitor = nil
    }
    
    /// 预加载产品信息
    /// 异步加载所有订阅产品的信息
    private func preloadProducts() {
        Task {
            do {
                try await subscriptionManager.preloadProducts(SubscriptionProduct.allProductIDs)
                stopNetworkMonitoring()
                BUDLog("Products preloaded successfully")
            } catch {
                BUDLog("Failed to preload products: \(error)")
            }
        }
    }
    
    /// 设置订阅状态监听
    private func setupSubscriptionMonitoring() {
        // 监听订阅状态更新
        subscriptionManager.subscriptionStatusPublisher
            .sink { [weak self] subscriptionInfo in
                self?.updateMembershipStatus(subscriptionInfo)
            }
            .store(in: &cancellables)
        
        // 订阅购买成功通知
        NotificationCenter.default.publisher(for: BUDStoreNotification.purchaseSucceeded)
            .sink { notification in
                NotificationCenter.default.post(name: StoreNotification.purchaseSucceeded,
                                                object: nil,
                                                userInfo: notification.userInfo)
            }
            .store(in: &cancellables)
        
        // 订阅购买失败通知
        NotificationCenter.default.publisher(for: BUDStoreNotification.purchaseFailed)
            .sink { notification in
                NotificationCenter.default.post(name: StoreNotification.purchaseFailed,
                                                object: nil,
                                                userInfo: notification.userInfo)
            }
            .store(in: &cancellables)
    }
    
    /// 更新会员状态
    /// - Parameter subscriptionInfo: 订阅信息
    private func updateMembershipStatus(_ subscriptionInfo: BUDSubscriptionInfo) {
        let membershipType = determineMembershipType()
        membershipTypeSubject.send(membershipType)
    }
    
    /// 确定当前会员类型
    /// - Returns: 当前的会员类型
    private func determineMembershipType() -> MembershipType {
        // 如果是达人包直接返回 Max 状态
        if Setting.appPackageType == .promotion {
            return .max
        }
        
        let subscribedProductIDs = subscriptionManager.subscribedProductIDs
        
        // 如果没有订阅，返回免费用户
        guard !subscribedProductIDs.isEmpty else {
            return .free
        }
        
        // 查找订阅的产品对应的会员类型，返回优先级最高的
        let membershipTypes = subscribedProductIDs.compactMap { productID in
            SubscriptionProduct.allCases.first { $0.productID == productID }?.membershipType
        }
        
        return membershipTypes.max { $0.priority < $1.priority } ?? .free
    }
    
} 

// MARK: - Extension for Current Active Subscription

extension StoreManager {
    
    /// 获取当前生效的订阅信息（按优先级遍历）
    /// - Returns: 当前生效的订阅信息（产品ID和原始交易ID）
    public func getCurrentActiveSubscription() async throws -> (productID: String, originalTransactionID: UInt64)? {
        BUDLog("🔍 [Store] 开始查找当前生效的订阅")
        
        let subscribedProductIDs = subscriptionManager.subscribedProductIDs
        
        // 如果没有订阅，直接返回
        guard !subscribedProductIDs.isEmpty else {
            BUDLog("ℹ️ [Store] 没有找到任何订阅")
            return nil
        }
        
        // 获取所有订阅的产品枚举
        let subscribedProducts = SubscriptionProduct.allCases.filter { product in
            subscribedProductIDs.contains(product.productID)
        }
        
        // 按优先级排序：
        // 1. 先按会员类型优先级（Max > Pro）
        // 2. 同类型内按订阅周期优先级（年订阅 > 周订阅，因为年订阅通常更稳定）
        let sortedProducts = subscribedProducts.sorted { product1, product2 in
            // 先比较会员类型优先级annotation
            if product1.membershipType.priority != product2.membershipType.priority {
                return product1.membershipType.priority > product2.membershipType.priority
            }
            
            // 同一会员类型，年订阅优先于周订阅
            let period1Priority = product1.subscriptionPeriod == .yearly ? 2 : 1
            let period2Priority = product2.subscriptionPeriod == .yearly ? 2 : 1
            return period1Priority > period2Priority
        }
        
        BUDLog("📊 [Store] 已订阅产品按优先级排序: \(sortedProducts.map { $0.productID })")
        
        // 从优先级最高的开始遍历
        for product in sortedProducts {
            let productID = product.productID
            BUDLog("🔄 [Store] 检查产品: \(productID) - \(product.membershipType.displayName) \(product.subscriptionPeriod.displayName)")
            
            do {
                // 检查该产品是否真的有效订阅
                let subscriptionInfo = try await subscriptionManager.getSubscriptionInfo(for: productID)
                
                if subscriptionInfo.isSubscribed && (subscriptionInfo.status == .subscribed || subscriptionInfo.status == .cancelled) {
                    BUDLog("✅ [Store] 找到有效订阅: \(productID)")
                    
                    // 获取该产品的原始交易ID
                    if let originalTransactionID = try await subscriptionManager.getCurrentOriginalTransactionID(for: productID) {
                        BUDLog("✅ [Store] 原始交易ID: \(originalTransactionID)")
                        return (productID: productID, originalTransactionID: originalTransactionID)
                    } else {
                        BUDLog("⚠️ [Store] 产品 \(productID) 没有找到有效交易")
                    }
                } else {
                    BUDLog("ℹ️ [Store] 产品 \(productID) 订阅状态: \(subscriptionInfo.status)")
                }
            } catch {
                BUDLog("❌ [Store] 检查产品 \(productID) 时出错: \(error)")
            }
        }
        
        BUDLog("⚠️ [Store] 没有找到任何有效的订阅")
        return nil
    }
    
    /// 获取当前生效订阅的原始交易ID（便捷方法）
    /// - Returns: 原始交易ID
    public func getCurrentActiveOriginalTransactionID() async throws -> UInt64? {
        let activeSubscription = try await getCurrentActiveSubscription()
        return activeSubscription?.originalTransactionID
    }
    
    /// 获取当前生效订阅的产品ID（便捷方法）
    /// - Returns: 产品ID
    public func getCurrentActiveProductID() async throws -> String? {
        let activeSubscription = try await getCurrentActiveSubscription()
        return activeSubscription?.productID
    }
    
    /// 获取当前生效订阅的产品枚举（便捷方法）
    /// - Returns: 订阅产品枚举
    public func getCurrentActiveProduct() async throws -> SubscriptionProduct? {
        guard let productID = try await getCurrentActiveProductID() else {
            return nil
        }
        return SubscriptionProduct(rawValue: productID)
    }
    
    /// 获取所有订阅的原始交易ID
    /// - Returns: 产品ID和原始交易ID的字典
    public func getAllOriginalTransactionIDs() async throws -> [String: UInt64] {
        var result: [String: UInt64] = [:]
        let subscribedProductIDs = subscriptionManager.subscribedProductIDs
        
        for productID in subscribedProductIDs {
            if let originalTransactionID = try await subscriptionManager.getCurrentOriginalTransactionID(for: productID) {
                result[productID] = originalTransactionID
            }
        }
        
        return result
    }
    
    /// 获取最新订阅信息
    public func getLatestSubscriptionInfo() async -> BUDSubscriptionInfo? {
        do {
            // 获取当前生效的交易
            if let productID = try await getCurrentActiveProductID() {
                let subscriptionInfo = try await subscriptionManager.getSubscriptionInfo(for: productID)
                return subscriptionInfo
            }
            
            // 如果没有就从最新的交易中获取
            for await result in Transaction.all {
                switch result {
                case .verified(let transaction):
                    do {
                        let subscriptionInfo = try await subscriptionManager.getSubscriptionInfo(for: transaction.productID)
                        return subscriptionInfo
                    } catch {
                        continue
                    }
                case .unverified:
                    continue
                }
            }
        } catch {
            BUDLog(error)
        }
        
        return nil
    }
    
    /// 是否曾经订阅过
    public func hasEverSubscribed() async -> Bool {
        guard await getLatestSubscriptionInfo() != nil else {
            return false
        }
        
        return true
    }
    
    /// 检查是否需要显示续费页面
    /// - Returns: 是否需要显示续费页面
    public func shouldShowRenewPage() async -> Bool {
        // 达人包不需要显示
        guard Setting.appPackageType == .normal else {
            return false
        }
        
        // 如果用户选择不再显示，则不显示
        guard Setting.canShowRenew else {
            return false
        }
        
        // 获取最新订阅信息, 表示用户是否曾经订阅过
        guard let subscriptionInfo = await getLatestSubscriptionInfo() else {
            return false
        }
        
        // 如果取消了自动续费则进行弹框
        return !subscriptionInfo.willAutoRenew
        
//        // 如果订阅已过期，需要显示续费页面
//        return (subscriptionInfo.status != .subscribed && subscriptionInfo.status != .cancelled)
    }
} 
