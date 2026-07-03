# 消耗型商品

exactly-once 发放机制。

## 问题

StoreKit 2 中消耗型交易一旦 finish，既不出现在 `Transaction.currentEntitlements`，
也默认不出现在 `Transaction.all` —— 账本是"已发放"的唯一凭据。同时，
若 App 在发放后、finish 前崩溃，交易会被重投，天然是 at-least-once 语义。

## IAPKit 的方案

1. **at-least-once**：只有 `deliverConsumable` 正常返回才 finish。
   崩溃/失败后 StoreKit 重投，发放自动重试。
2. **升级为 exactly-once**：处理管线在发放前先查 ``ConsumableRecordStore``
   （幂等键 = `transaction.id`）；已记录则跳过发放直接 finish。

```swift
let store = IAPStore(
    configuration: configuration,
    delegate: coordinator,
    consumableRecordStore: UserDefaultsConsumableRecordStore()  // 默认值
)

let outcome = try await store.purchase(
    productID: "com.yourapp.coins100",
    options: PurchaseOptions(quantity: 2)
)
```

## 自定义账本

需要更强持久化（如数据库）时实现协议并注入：

```swift
actor DatabaseConsumableRecordStore: ConsumableRecordStore {
    func checkRecorded(transactionID: UInt64) async -> Bool { ... }
    func save(_ record: ConsumableRecord) async throws { ... }
    func allRecords() async -> [ConsumableRecord] { ... }
    func deleteAllRecords() async { ... }
}
```

- Important: 注入 `nil` 表示放弃库内去重，此时 `deliverConsumable`
  的实现方**必须**自行按 `transaction.id` 幂等。

## 对账

``ConsumableRecord`` 是 `Codable`，可导出与服务端订单对账：

```swift
let records = await recordStore.allRecords()
let json = try JSONEncoder().encode(records)
```
