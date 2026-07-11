# 快速上手

三步接入：配置 → 创建 Store → 观察权益。

## 1. 配置商品

商品 ID 与 App Store Connect（或 .storekit 测试配置）保持一致：

```swift
let configuration = IAPConfiguration(
    productIdentifiers: [
        "com.yourapp.coins100",     // 消耗型
        "com.yourapp.premium",      // 非消耗型
        "com.yourapp.pro.monthly",  // 自动续期订阅
    ],
    defaultAppAccountToken: currentUser.iapToken  // 可选：服务端关联用户
)
```

## 2. 创建 Store（App 启动时，保持单实例）

```swift
@MainActor
final class AppDependencies {
    let store: IAPStore

    init() {
        store = IAPStore(
            configuration: configuration,
            delegate: PurchaseCoordinator()  // 无服务端可传 nil
        )
        // init 已自动：启动交易监听 → 补扫未完成交易 → 拉取商品 → 刷新权益
    }
}
```

## 3. 购买与观察

```swift
// 购买
let outcome = try await store.purchase(productID: "com.yourapp.premium")
switch outcome {
case .success(let transaction):
    print("已购买 \(transaction.productID)")
case .userCancelled:
    break  // 用户取消，不是错误
case .pending:
    showAskToBuyHint()  // 家长批准后会经监听管线自动完成
}

// 同步读当前权益（可直接用于 UI）
if store.checkEntitled(to: "com.yourapp.premium") { unlockPremium() }

// 持续观察权益变化（订阅时立即收到当前快照）
Task {
    for await snapshot in store.entitlementUpdates() {
        premiumUnlocked = snapshot.checkActive(productID: "com.yourapp.premium")
    }
}
```

## 恢复购买

App Store 审核要求提供"恢复购买"入口（可能弹出登录框，只绑用户按钮）：

```swift
Button("恢复购买") {
    Task { try await store.restorePurchases() }
}
```

日常静默核对权益用 ``IAPStore/refreshEntitlements()``，不要用 restore。

## 订阅状态

```swift
for await statuses in store.subscriptionStatusUpdates(groupID: "pro") {
    guard let status = statuses.first else { continue }
    switch status.state {
    case .subscribed:            showProContent()
    case .inGracePeriod,
         .inBillingRetryPeriod:  showProContent(); promptUpdatePayment()  // 保持权益！
    case .expired:               showResubscribeOffer()
    case .revoked:               removeAccess()
    case .unknown:               break
    }
}
```
