//
//  TestSupport.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import IAPKit
import IAPKitTesting

struct TestError: Error, Equatable {
    let code: Int

    init(code: Int = 1) {
        self.code = code
    }
}

/// 轮询等待条件成立（监听路径的异步断言用；购买直返路径全程 await，无需轮询）。
/// 通过 `#isolation` 继承调用方隔离，闭包无需 Sendable。
func eventually(
    timeout: TimeInterval = 2,
    isolation: isolated (any Actor)? = #isolation,
    _ condition: () async -> Bool
) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if await condition() {
            return true
        }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return await condition()
}

/// 等待 store 的监听任务完成对 mock 更新流的订阅，避免 emit 早于订阅注册。
func waitForListener(_ mock: MockStoreKitClient) async {
    _ = await eventually { await mock.updateSubscriberCount > 0 }
}

// MARK: - SpyDelegate

/// 记录委托调用序列的测试替身。
actor SpyDelegate: IAPStoreDelegate {

    enum Event: Equatable, Sendable {
        case confirm(UInt64)
        case granted(UInt64)
        case revoked(UInt64)
        case delivered(UInt64)
        case verificationFailure(UInt64?)
    }

    private(set) var events: [Event] = []
    /// handleEntitlementGranted 被调用时 mock 已 finish 的交易数（断言 grant 先于 finish）。
    private(set) var finishedCountAtGrant: Int?
    private(set) var deliverAttempts = 0

    private var confirmError: (any Error)?
    private var deliverError: (any Error)?
    private var finishedCountProvider: (@Sendable () async -> Int)?

    func setConfirmError(_ error: (any Error)?) {
        confirmError = error
    }

    func setDeliverError(_ error: (any Error)?) {
        deliverError = error
    }

    func setFinishedCountProvider(_ provider: @escaping @Sendable () async -> Int) {
        finishedCountProvider = provider
    }

    func count(of event: Event) -> Int {
        events.filter { $0 == event }.count
    }

    // MARK: IAPStoreDelegate

    func confirmWithServer(transaction: IAPTransaction) async throws {
        events.append(.confirm(transaction.id))
        if let confirmError {
            throw confirmError
        }
    }

    func handleEntitlementGranted(transaction: IAPTransaction) async {
        finishedCountAtGrant = await finishedCountProvider?()
        events.append(.granted(transaction.id))
    }

    func handleEntitlementRevoked(transaction: IAPTransaction) async {
        events.append(.revoked(transaction.id))
    }

    func deliverConsumable(transaction: IAPTransaction) async throws {
        deliverAttempts += 1
        if let deliverError {
            throw deliverError
        }
        events.append(.delivered(transaction.id))
    }

    func handleVerificationFailure(transactionID: UInt64?, message: String) async {
        events.append(.verificationFailure(transactionID))
    }
}

// MARK: - InMemoryConsumableRecordStore

/// 测试用内存账本。
actor InMemoryConsumableRecordStore: ConsumableRecordStore {

    private(set) var records: [ConsumableRecord] = []

    func checkRecorded(transactionID: UInt64) async -> Bool {
        records.contains { $0.transactionID == transactionID }
    }

    func save(_ record: ConsumableRecord) async throws {
        guard !records.contains(where: { $0.transactionID == record.transactionID }) else { return }
        records.append(record)
    }

    func allRecords() async -> [ConsumableRecord] {
        records
    }

    func deleteAllRecords() async {
        records.removeAll()
    }
}

// MARK: - Store Factory

@MainActor
func makeStore(
    productIdentifiers: [String] = ["com.test.premium", "com.test.coins100", "com.test.pro.monthly"],
    defaultAppAccountToken: UUID? = nil,
    finishesUnverifiedTransactions: Bool = false,
    loadsOnInit: Bool = false,
    delegate: (any IAPStoreDelegate)? = nil,
    client: MockStoreKitClient,
    recordStore: (any ConsumableRecordStore)? = nil
) -> IAPStore {
    IAPStore(
        configuration: IAPConfiguration(
            productIdentifiers: productIdentifiers,
            defaultAppAccountToken: defaultAppAccountToken,
            finishesUnverifiedTransactions: finishesUnverifiedTransactions,
            loadsOnInit: loadsOnInit
        ),
        delegate: delegate,
        client: client,
        consumableRecordStore: recordStore
    )
}
