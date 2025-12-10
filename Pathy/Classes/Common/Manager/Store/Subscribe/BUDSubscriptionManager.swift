import StoreKit
import Combine

/// 订阅管理器
public class BUDSubscriptionManager {
    /// 单例实例
    public static let shared = BUDSubscriptionManager()
    
    private let transactionManager = BUDStoreTransactionManager.shared
    private let validator = BUDStoreTransactionValidator.shared
    private var cachedProducts: [String: BUDStoreProduct] = [:]
    
    /// 已订阅的产品ID数组
    private(set) var subscribedProductIDs: [String] = []
    
    /// 订阅状态发布者
    private let subscriptionStatusSubject = PassthroughSubject<BUDSubscriptionInfo, Never>()
    public var subscriptionStatusPublisher: AnyPublisher<BUDSubscriptionInfo, Never> {
        subscriptionStatusSubject.eraseToAnyPublisher()
    }
    
    private var cancellables = Set<AnyCancellable>()
    
    private init() {
        BUDLog("🔄 [Subscription] Initializing subscription manager")
        setupTransactionMonitoring()
    }
    
    /// 设置交易监听
    private func setupTransactionMonitoring() {
        BUDLog("🔄 [Subscription] Setting up transaction monitoring")
        // 监听交易更新
        NotificationCenter.default.publisher(for: BUDStoreNotification.transactionUpdated)
            .compactMap { notification -> BUDStoreTransaction? in
                return notification.userInfo?[BUDStoreNotification.UserInfoKey.transaction] as? BUDStoreTransaction
            }
            .sink { [weak self] transaction in
                BUDLog("📥 [Subscription] Received transaction update - ID: \(transaction.id), ProductID: \(transaction.productID)")
                Task { [weak self] in
                    await self?.handleTransactionUpdate(transaction)
                }
            }
            .store(in: &cancellables)
        
        // 监听恢复购买成功
        NotificationCenter.default.publisher(for: BUDStoreNotification.restoreSucceeded)
            .sink { [weak self] _ in
                BUDLog("🔄 [Subscription] Received restore succeeded notification")
                Task { [weak self] in
                    await self?.checkAllSubscriptions()
                }
            }
            .store(in: &cancellables)
    }
    
    /// 检查所有订阅状态
    @MainActor
    private func checkAllSubscriptions() {
        Task {
            do {
                let isVIP = try await checkAllSubscriptionStatus(Array(cachedProducts.keys))
                if isVIP {
                    // 如果发现有效订阅，更新订阅状态
                    for productID in cachedProducts.keys {
                        let subscriptionInfo = try await getSubscriptionInfo(for: productID)
                        updateSubscribedProducts(subscriptionInfo)
                        subscriptionStatusSubject.send(subscriptionInfo)
                    }
                }
            } catch {
                BUDLog("Failed to check all subscriptions: \(error)")
            }
        }
    }
    
    /// 初始化订阅管理器
    /// - Parameter productIDs: 需要管理的订阅产品ID数组
    public func initialize(with productIDs: [String]) {
        BUDLog("🔄 [Subscription] Initializing with product IDs: \(productIDs.joined(separator: ", "))")
        // Start observing transactions before checking initial status
        transactionManager.startObservingTransactions()
        checkInitialSubscriptionStatus(productIDs)
    }
    
    /// 检查初始订阅状态
    /// - Parameter productIDs: 需要检查的订阅产品ID数组
    private func checkInitialSubscriptionStatus(_ productIDs: [String]) {
        BUDLog("🔄 [Subscription] Checking initial subscription status")
        Task {
            do {
                // 检查所有订阅产品的状态
                for productID in productIDs {
                    BUDLog("🔄 [Subscription] Checking status for product: \(productID)")
                    let subscriptionInfo = try await getSubscriptionInfo(for: productID)
                    await updateSubscribedProducts(subscriptionInfo)
                    subscriptionStatusSubject.send(subscriptionInfo)
                    BUDLog("📊 [Subscription] Product \(productID) status: \(subscriptionInfo.status)")
                }
            } catch {
                BUDLog("❌ [Subscription] Failed to check initial subscription status: \(error)")
            }
        }
    }
    
    /// 更新已订阅产品数组
    /// - Parameter subscriptionInfo: 订阅信息
    @MainActor
    private func updateSubscribedProducts(_ subscriptionInfo: BUDSubscriptionInfo) {
        BUDLog("🔄 [Subscription] Updating subscribed products for: \(subscriptionInfo.productID)")
        if subscriptionInfo.isSubscribed {
            if !subscribedProductIDs.contains(subscriptionInfo.productID) {
                subscribedProductIDs.append(subscriptionInfo.productID)
                BUDLog("✅ [Subscription] Added product to subscribed list: \(subscriptionInfo.productID)")
            }
        } else {
            subscribedProductIDs.removeAll { $0 == subscriptionInfo.productID }
            BUDLog("ℹ️ [Subscription] Removed product from subscribed list: \(subscriptionInfo.productID)")
        }
    }
    
    /// 检查所有订阅产品的状态
    /// - Parameter productIDs: 需要检查的订阅产品ID数组
    /// - Returns: 是否至少有一个有效的订阅
    public func checkAllSubscriptionStatus(_ productIDs: [String]) async throws -> Bool {
        for productID in productIDs {
            let subscriptionInfo = try await getSubscriptionInfo(for: productID)
            if subscriptionInfo.isSubscribed {
                return true
            }
        }
        return false
    }
    
    /// 预加载产品信息
    /// - Parameter productIDs: 产品ID数组
    public func preloadProducts(_ productIDs: [String]) async throws {
        let products = try await Product.products(for: productIDs)
        for product in products {
            cachedProducts[product.id] = BUDStoreProduct(product: product)
        }
    }
    
    /// 获取产品信息
    /// - Parameter productIDs: 产品ID数组
    /// - Returns: 产品数组
    public func fetchProducts(_ productIDs: [String]) async throws -> [BUDStoreProduct] {
        // 检查缓存中是否已有所有请求的产品
        let missingProductIDs = productIDs.filter { cachedProducts[$0] == nil }
        
        if !missingProductIDs.isEmpty {
            // 只获取缓存中缺失的产品
            let products = try await Product.products(for: missingProductIDs)
            for product in products {
                cachedProducts[product.id] = BUDStoreProduct(product: product)
            }
        }
        
        // 返回所有请求的产品（包括缓存中的）
        return productIDs.compactMap { cachedProducts[$0] }
    }
    
    /// 购买产品
    /// - Parameter productID: 产品ID
    public func purchase(_ productID: String, options: Set<Product.PurchaseOption> = []) async throws {
        // 首先尝试从缓存获取产品
        if let cachedProduct = cachedProducts[productID] {
            try await purchaseProduct(cachedProduct, options: options)
            return
        }
        
        // 如果缓存中没有，则获取产品信息
        let products = try await Product.products(for: [productID])
        guard let product = products.first else {
            throw BUDStoreError.productNotFound
        }
        
        let storeProduct = BUDStoreProduct(product: product)
        cachedProducts[productID] = storeProduct
        try await purchaseProduct(storeProduct, options: options)
    }
    
    private func purchaseProduct(_ storeProduct: BUDStoreProduct, options: Set<Product.PurchaseOption> = []) async throws {
        BUDLog("🔄 [Subscription] Starting purchase for product: \(storeProduct.id)")
        do {
            let result = try await storeProduct.product.purchase(options: options)
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    BUDLog("✅ [Subscription] Purchase verified - Transaction ID: \(transaction.id)")
                    let storeTransaction = BUDStoreTransaction(transaction: transaction)
                    await transaction.finish()
                    BUDLog("✅ [Subscription] Transaction finished - ID: \(transaction.id)")
                    
                    // 立即处理交易更新
                    BUDLog("🔄 [Subscription] Handling transaction update")
                    await handleTransactionUpdate(storeTransaction)
                    
                    // 确保在主线程上发送通知
                    await MainActor.run {
                        BUDLog("📢 [Subscription] Posting purchase succeeded notification")
                        NotificationCenter.default.post(
                            name: BUDStoreNotification.purchaseSucceeded,
                            object: nil,
                            userInfo: [
                                BUDStoreNotification.UserInfoKey.product: storeProduct,
                                BUDStoreNotification.UserInfoKey.transaction: storeTransaction
                            ]
                        )
                    }
                case .unverified:
                    BUDLog("❌ [Subscription] Purchase verification failed")
                    throw BUDStoreError.verificationFailed(NSError())
                }
                
            case .pending:
                BUDLog("⏳ [Subscription] Purchase pending")
                throw BUDStoreError.purchaseFailed(NSError(domain: "StoreKit", code: -1, userInfo: [NSLocalizedDescriptionKey: "购买待处理"]))
                
            case .userCancelled:
                BUDLog("ℹ️ [Subscription] Purchase cancelled by user")
                throw BUDStoreError.purchaseFailed(NSError(domain: "StoreKit", code: -2, userInfo: [NSLocalizedDescriptionKey: "用户取消购买"]))
                
            @unknown default:
                BUDLog("❌ [Subscription] Unknown purchase result")
                throw BUDStoreError.unknown(NSError())
            }
        } catch {
            BUDLog("❌ [Subscription] Purchase failed: \(error)")
            throw BUDStoreError.purchaseFailed(error)
        }
    }
    
    /// 恢复购买
    public func restorePurchases() async throws {
        do {
            try await AppStore.sync()
            NotificationCenter.default.post(
                name: BUDStoreNotification.restoreSucceeded,
                object: nil
            )
        } catch {
            throw BUDStoreError.restoreFailed(error)
        }
    }
    
    /// 获取订阅信息
    /// - Parameter productID: 产品ID
    /// - Returns: 订阅信息
    public func getSubscriptionInfo(for productID: String) async throws -> BUDSubscriptionInfo {
        let isSubscribed = try await validator.validateSubscriptionStatus(for: productID)
        let transaction = try await transactionManager.getLatestTransaction(for: productID)
        
        // 使用 Transaction.subscriptionStatus 获取最新的订阅状态
        var willAutoRenew: Bool
        if let transaction = transaction {
            willAutoRenew = await checkWillAutoRenew(for: transaction)
        } else {
            willAutoRenew = false
        }
        
        let status: BUDSubscriptionInfo.SubscriptionStatus
        if let transaction = transaction {
            if transaction.isRefunded {
                status = .refunded
            } else if isSubscribed {
                // 订阅中，需要判断是否已取消
                if willAutoRenew {
                    status = .subscribed
                } else {
                    status = .cancelled
                }
            } else {
                status = .expired
            }
        } else {
            status = .notSubscribed
        }
        
        return BUDSubscriptionInfo(
            productID: productID,
            isSubscribed: isSubscribed,
            startDate: transaction?.purchaseDate,
            expireDate: transaction?.expiresDate,
            willAutoRenew: willAutoRenew,
            status: status
        )
    }
    
    /// 检查是否会自动续费
    /// - Parameter productID: 产品ID
    /// - Returns: 是否会自动续费
    private func checkWillAutoRenew(for transaction: BUDStoreTransaction) async -> Bool {
        switch transaction.verificationResult {
        case .unverified:
            return false
        case .verified(let signedType):
            let renewalInfo = await signedType.subscriptionStatus?.renewalInfo
            switch renewalInfo {
            case .verified(let signedType):
                let willAutoRenew = signedType.willAutoRenew
//                BUDLog("transaction: \(transaction), willAutoRenew: \(willAutoRenew)")
                return willAutoRenew
            default:
                return false
            }
        }
    }
    
    /// 处理交易更新
    /// - Parameter transaction: 交易
    private func handleTransactionUpdate(_ transaction: BUDStoreTransaction) async {
        BUDLog("🔄 [Subscription] Handling transaction update - ID: \(transaction.id)")
        do {
            let subscriptionInfo = try await getSubscriptionInfo(for: transaction.productID)
            await updateSubscribedProducts(subscriptionInfo)
            subscriptionStatusSubject.send(subscriptionInfo)
            BUDLog("✅ [Subscription] Transaction update handled - Status: \(subscriptionInfo.status)")
        } catch {
            BUDLog("❌ [Subscription] Failed to handle transaction update: \(error)")
        }
    }
    
    /// 获取当前订阅的原始交易ID
    /// - Parameter productID: 产品ID
    /// - Returns: 原始交易ID
    public func getCurrentOriginalTransactionID(for productID: String) async throws -> UInt64? {
        // 检查是否有效订阅
        let subscriptionInfo = try await getSubscriptionInfo(for: productID)
        guard subscriptionInfo.isSubscribed else {
            BUDLog("[Subscription] \(productID) not subscription")
            return nil
        }
        
        // 获取最新交易
        guard let latestTransaction = try await BUDStoreTransactionManager.shared.getLatestTransaction(for: productID) else {
            BUDLog("[Subscription] not find \(productID) transaction records")
            return nil
        }
        
        return latestTransaction.originalTransactionID
    }
    
}
