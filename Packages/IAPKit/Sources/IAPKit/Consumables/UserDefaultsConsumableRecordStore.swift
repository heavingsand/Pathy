//
//  UserDefaultsConsumableRecordStore.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation

/// `ConsumableRecordStore` 的默认实现：JSON 编码存 UserDefaults，actor 保证串行读写。
public actor UserDefaultsConsumableRecordStore: ConsumableRecordStore {

    private let userDefaults: UserDefaults
    private let key: String

    public init(
        userDefaults: UserDefaults = .standard,
        key: String = "com.iapkit.consumableRecords"
    ) {
        self.userDefaults = userDefaults
        self.key = key
    }

    public func checkRecorded(transactionID: UInt64) async -> Bool {
        loadRecords().contains { $0.transactionID == transactionID }
    }

    public func save(_ record: ConsumableRecord) async throws {
        var records = loadRecords()
        guard !records.contains(where: { $0.transactionID == record.transactionID }) else { return }
        records.append(record)
        let data = try JSONEncoder().encode(records)
        userDefaults.set(data, forKey: key)
    }

    public func allRecords() async -> [ConsumableRecord] {
        loadRecords()
    }

    public func deleteAllRecords() async {
        userDefaults.removeObject(forKey: key)
    }

    // MARK: - Private

    private func loadRecords() -> [ConsumableRecord] {
        guard let data = userDefaults.data(forKey: key) else { return [] }
        do {
            return try JSONDecoder().decode([ConsumableRecord].self, from: data)
        } catch {
            IAPLogger.error("Failed to decode consumable records: \(error)")
            return []
        }
    }
}
