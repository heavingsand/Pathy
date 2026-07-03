# ``IAPKit``

基于 StoreKit 2 的现代内购库：全 async/await、Swift 6 严格并发、可纯单测。

## Overview

IAPKit 把 StoreKit 2 的正确用法固化为一条不可绕过的处理管线：

```
verify → confirmWithServer → grant/deliver → finish → broadcast
```

- ``IAPStore`` 是唯一入口：init 即监听 `Transaction.updates`，自动处理
  Ask to Buy 批准、家庭共享、退款撤销、跨设备购买与上次未 finish 的交易。
- 所有交易先经 App Store 签名验证；unverified 一律不授予权益。
- 委托 ``IAPStoreDelegate`` 提供"服务端确认通过后才 finish"的钩子：
  确认失败不 finish，交易由 StoreKit 重投自动重试，崩溃/断网不丢单。
- 消耗型发放通过 ``ConsumableRecordStore`` 幂等账本实现 exactly-once。
- 权益以 ``EntitlementSnapshot`` 同步快照 + `AsyncStream` 变化流双形态暴露。

StoreKit 交互被隔离在 ``StoreKitClient`` 协议之后；`IAPKitTesting` 模块提供
全可编程的 `MockStoreKitClient`，宿主 App 的购买逻辑同样可以纯单元测试。

## Topics

### Essentials

- <doc:GettingStarted>
- ``IAPStore``
- ``IAPConfiguration``
- ``IAPStoreDelegate``

### Server Integration

- <doc:ServerConfirmation>
- ``IAPTransaction``

### Consumables

- <doc:HandlingConsumables>
- ``ConsumableRecordStore``
- ``ConsumableRecord``
- ``UserDefaultsConsumableRecordStore``

### Models

- ``IAPProduct``
- ``Entitlement``
- ``EntitlementSnapshot``
- ``PurchaseOptions``
- ``PurchaseOutcome``
- ``SubscriptionStatusSnapshot``
- ``SubscriptionState``
- ``IAPError``

### StoreKit Abstraction

- ``StoreKitClient``
- ``LiveStoreKitClient``
- ``TransactionUpdate``
- ``RawPurchaseResult``
