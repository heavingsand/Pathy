//
//  IAPStore.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// 内购中心，库的唯一入口。App 生命周期内保持单实例。
///
/// init 即启动 `Transaction.updates` 监听，处理 Ask to Buy 批准、家庭共享、
/// 退款撤销、跨设备购买与上次未 finish 的交易。
///
/// - Important: 所有购买必须经由本类，不要直接调用 `Product.purchase`。
@MainActor
public final class IAPStore {

    // MARK: - Properties

    /// 已加载的商品（fetchProducts 成功后填充，按 configuration 中声明顺序排序）。
    public private(set) var products: [IAPProduct] = []

    /// 当前权益快照（非消耗型 + 有效订阅；已撤销/已升级取代的自动剔除）。UI 可同步读取。
    public private(set) var entitlements: EntitlementSnapshot = .empty

    private let configuration: IAPConfiguration
    private let client: any StoreKitClient
    private let processor: TransactionProcessor

    private var listenerTask: Task<Void, Never>?
    private var bootstrapTask: Task<Void, Never>?

    private var entitlementContinuations: [UUID: AsyncStream<EntitlementSnapshot>.Continuation] = [:]
    private var statusContinuations: [String: [UUID: AsyncStream<[SubscriptionStatusSnapshot]>.Continuation]] = [:]

    // MARK: - Init

    /// - Parameters:
    ///   - configuration: 商品 ID 与行为配置。
    ///   - delegate: 服务端确认/权益/消耗型钩子；nil 表示无服务端、本地即时授予。
    ///     强持有，delegate 不应反向强持有 store。
    ///   - client: StoreKit 抽象层，默认真实实现；测试注入 MockStoreKitClient。
    ///   - consumableRecordStore: 消耗型幂等账本，默认 UserDefaults 实现；
    ///     传 nil 则去重责任归 delegate。
    /// - Note: init 内立即启动交易监听；`loadsOnInit` 时补扫未完成交易、拉取商品并刷新权益。
    public init(
        configuration: IAPConfiguration,
        delegate: (any IAPStoreDelegate)? = nil,
        client: any StoreKitClient = LiveStoreKitClient(),
        consumableRecordStore: (any ConsumableRecordStore)? = UserDefaultsConsumableRecordStore()
    ) {
        self.configuration = configuration
        self.client = client
        self.processor = TransactionProcessor(
            configuration: configuration,
            client: client,
            delegate: delegate,
            recordStore: consumableRecordStore
        )

        processor.onEntitlementsRefreshed = { [weak self] snapshot in
            self?.applySnapshot(snapshot)
        }
        processor.onTransactionProcessed = { [weak self] transaction in
            self?.handleProcessedTransaction(transaction)
        }

        listenerTask = Task { [weak self, client] in
            for await update in client.transactionUpdates() {
                guard let self else { break }
                await self.processor.process(update)
            }
        }

        if configuration.loadsOnInit {
            bootstrapTask = Task { [weak self] in
                await self?.bootstrap()
            }
        }
    }

    deinit {
        listenerTask?.cancel()
        bootstrapTask?.cancel()
    }

    // MARK: - Products

    /// 从 App Store 拉取 `configuration.productIdentifiers` 声明的全部商品。
    /// - Returns: 成功加载的商品；缺失的 ID 记录日志（不视为错误）。
    /// - Throws: ``IAPError/productsFetchFailed(underlying:)``
    @discardableResult
    public func fetchProducts() async throws -> [IAPProduct] {
        do {
            let fetched = try await client.fetchProducts(for: configuration.productIdentifiers)

            let order = Dictionary(
                configuration.productIdentifiers.enumerated().map { ($1, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let sorted = fetched.sorted { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }

            let missing = Set(configuration.productIdentifiers).subtracting(fetched.map(\.id))
            if !missing.isEmpty {
                IAPLogger.info("Products missing from App Store response: \(missing.sorted().joined(separator: ", "))")
            }

            self.products = sorted
            return sorted
        } catch let error as IAPError {
            throw error
        } catch {
            throw IAPError.productsFetchFailed(underlying: error)
        }
    }

    /// 按 ID 查已加载商品（本地缓存，非网络）。
    public func product(for productID: String) -> IAPProduct? {
        products.first { $0.id == productID }
    }

    // MARK: - Purchase

    /// 发起购买。内部完成：验证 → 服务端确认（delegate）→ 授予/发放 → finish → 广播。
    ///
    /// - Parameters:
    ///   - productID: 商品 ID。商品尚未加载时会先兜底补拉一次。
    ///   - options: appAccountToken（覆盖配置默认值）与数量（仅消耗型）。
    /// - Returns: ``PurchaseOutcome`` —— 取消与 Ask to Buy 待审批是正常业务态。
    /// - Throws: ``IAPError``（purchaseFailed / verificationFailed /
    ///   serverConfirmationFailed / consumableDeliveryFailed / productNotFound）。
    public func purchase(
        productID: String,
        options: PurchaseOptions = PurchaseOptions()
    ) async throws -> PurchaseOutcome {
        if product(for: productID) == nil {
            _ = try? await fetchProducts()
        }

        var effectiveOptions = options
        if effectiveOptions.appAccountToken == nil {
            effectiveOptions.appAccountToken = configuration.defaultAppAccountToken
        }

        let raw: RawPurchaseResult
        do {
            raw = try await client.purchase(productID: productID, options: effectiveOptions)
        } catch let error as IAPError {
            throw error
        } catch {
            throw IAPError.purchaseFailed(underlying: error)
        }

        switch raw {
        case .userCancelled:
            return .userCancelled
        case .pending:
            return .pending
        case .success(let update):
            let transaction = try await processor.processThrowing(update)
            return .success(transaction)
        }
    }

    // MARK: - Entitlements

    /// 检查某商品当前是否拥有有效权益（同步、读快照）。
    public func checkEntitled(to productID: String) -> Bool {
        entitlements.checkActive(productID: productID)
    }

    /// 权益变化流。每次调用返回独立新流；订阅时先 yield 当前快照，之后每次变化推送。
    ///
    /// ```swift
    /// for await snapshot in store.entitlementUpdates() {
    ///     updateUI(with: snapshot.activeProductIDs)
    /// }
    /// ```
    public func entitlementUpdates() -> AsyncStream<EntitlementSnapshot> {
        AsyncStream { continuation in
            let id = UUID()
            entitlementContinuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor in
                    self?.entitlementContinuations[id] = nil
                }
            }
            continuation.yield(entitlements)
        }
    }

    /// 从 `Transaction.currentEntitlements` 重算快照并广播（静默，不触发 App Store 登录）。
    public func refreshEntitlements() async {
        await processor.refreshEntitlements()
    }

    // MARK: - Restore

    /// 恢复购买：`AppStore.sync()`（可能弹出 App Store 登录）+ 重算权益。
    /// 仅在用户显式点击"恢复购买"时调用；日常权益核对用 ``refreshEntitlements()``。
    /// - Throws: ``IAPError/restoreFailed(underlying:)``（含用户取消登录）
    public func restorePurchases() async throws {
        do {
            try await client.syncAppStore()
        } catch {
            throw IAPError.restoreFailed(underlying: error)
        }
        await processor.refreshEntitlements()
    }

    // MARK: - Subscription Status

    /// 拉取订阅组当前状态（含宽限期/账单重试/已撤销等全状态）。
    /// - Note: `inGracePeriod` / `inBillingRetryPeriod` 应保持权益并提示用户更新付款方式。
    /// - Throws: ``IAPError/subscriptionStatusFetchFailed(underlying:)``
    public func fetchSubscriptionStatuses(groupID: String) async throws -> [SubscriptionStatusSnapshot] {
        do {
            return try await client.fetchSubscriptionStatuses(for: groupID)
        } catch let error as IAPError {
            throw error
        } catch {
            throw IAPError.subscriptionStatusFetchFailed(underlying: error)
        }
    }

    /// 订阅组状态流：订阅时 yield 当前值，此后该组任何交易事件（购买/续期/退款/升降级）
    /// 触发重查并推送。
    public func subscriptionStatusUpdates(groupID: String) -> AsyncStream<[SubscriptionStatusSnapshot]> {
        AsyncStream { continuation in
            let id = UUID()
            statusContinuations[groupID, default: [:]][id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor in
                    self?.statusContinuations[groupID]?[id] = nil
                }
            }
            Task { [weak self] in
                guard let self else { return }
                if let statuses = try? await self.client.fetchSubscriptionStatuses(for: groupID) {
                    continuation.yield(statuses)
                }
            }
        }
    }

    // MARK: - Lifecycle

    /// 停止监听并结束全部观察流（deinit 亦会自动取消监听任务；显式调用用于确定性关停）。
    public func shutdown() {
        listenerTask?.cancel()
        listenerTask = nil
        bootstrapTask?.cancel()
        bootstrapTask = nil

        for continuation in entitlementContinuations.values {
            continuation.finish()
        }
        entitlementContinuations.removeAll()

        for bucket in statusContinuations.values {
            for continuation in bucket.values {
                continuation.finish()
            }
        }
        statusContinuations.removeAll()
    }

    // MARK: - Private

    private func bootstrap() async {
        let unfinished = await client.fetchUnfinishedTransactions()
        for update in unfinished {
            await processor.process(update)
        }
        do {
            try await fetchProducts()
        } catch {
            IAPLogger.error("Initial product fetch failed: \(error.localizedDescription)")
        }
        await processor.refreshEntitlements()
    }

    private func applySnapshot(_ snapshot: EntitlementSnapshot) {
        entitlements = snapshot
        for continuation in entitlementContinuations.values {
            continuation.yield(snapshot)
        }
    }

    private func handleProcessedTransaction(_ transaction: IAPTransaction) {
        guard let groupID = transaction.subscriptionGroupID,
              let bucket = statusContinuations[groupID], !bucket.isEmpty else { return }
        Task { [weak self] in
            guard let self else { return }
            guard let statuses = try? await self.client.fetchSubscriptionStatuses(for: groupID) else { return }
            self.broadcastStatuses(statuses, groupID: groupID)
        }
    }

    private func broadcastStatuses(_ statuses: [SubscriptionStatusSnapshot], groupID: String) {
        guard let bucket = statusContinuations[groupID] else { return }
        for continuation in bucket.values {
            continuation.yield(statuses)
        }
    }
}
