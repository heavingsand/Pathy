# 服务端确认

"服务端确认通过后才 finish 交易"的完整链路。

## 时序保证

对每笔通过签名验证的交易，IAPKit 严格按以下顺序执行：

1. `confirmWithServer(transaction:)` —— 把 ``IAPTransaction/jwsRepresentation``
   发给你的服务端，服务端用 [App Store Server API](https://developer.apple.com/documentation/appstoreserverapi)
   校验并入账
2. `handleEntitlementGranted` / `deliverConsumable` —— 授予/发放
3. `transaction.finish()` —— 只有前两步全部成功才执行
4. 广播新的权益快照

**任何一步抛错，交易保持 unfinished**。StoreKit 会在稍后以及每次 App 启动时
经 `Transaction.updates` 重投未完成交易，IAPKit 自动重走管线 —— 服务端宕机、
断网、App 崩溃都不会丢单。

## 实现 delegate

```swift
actor PurchaseCoordinator: IAPStoreDelegate {

    func confirmWithServer(transaction: IAPTransaction) async throws {
        // 抛错 = 本次不 finish，等待重投重试
        try await api.post("/iap/confirm", body: [
            "jws": transaction.jwsRepresentation,
            "transaction_id": transaction.id,
        ])
    }

    func handleEntitlementGranted(transaction: IAPTransaction) async {
        analytics.track("purchase_granted", productID: transaction.productID)
    }

    func handleEntitlementRevoked(transaction: IAPTransaction) async {
        // 退款/家庭共享移除：回收本地权益并通知服务端
        try? await api.post("/iap/revoke", body: ["transaction_id": transaction.id])
    }

    func deliverConsumable(transaction: IAPTransaction) async throws {
        try await api.post("/iap/deliver", body: [
            "jws": transaction.jwsRepresentation,
            "quantity": transaction.quantity,
        ])
    }
}
```

- Note: delegate 经 init 构造注入且被 store 强持有；delegate 不要反向强持有 store。
  服务端接口应按 `transaction.id` 幂等 —— 重投会导致 `confirmWithServer` 重复调用。

## 关联用户

购买时通过 appAccountToken 把交易绑定到你的用户体系：

```swift
// 全局默认（IAPConfiguration.defaultAppAccountToken），或逐次覆盖：
try await store.purchase(
    productID: "com.yourapp.premium",
    options: PurchaseOptions(appAccountToken: user.iapToken)
)
```

token 会出现在 JWS 解码后的 `appAccountToken` 字段，服务端据此入账到对应用户。

## 沙盒验证清单

以下场景无法自动化，发布前用沙盒 Apple ID 人工验证：

- 真实 Ask to Buy 账户的批准/拒绝
- 退款后的 App Store Server Notification 与客户端撤销回调
- 宽限期内真实扣款失败的权益保持
- 家庭共享在真机上的授予与移除
