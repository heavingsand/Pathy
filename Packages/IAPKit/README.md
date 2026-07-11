# IAPKit

基于 StoreKit 2 的现代 Swift 内购库。全 async/await、Swift 6 严格并发、纯逻辑无 UI、可纯单元测试。

- **平台**：iOS 15+ / macOS 12+　**工具链**：Swift 6.0+
- **商品类型**：消耗型 / 非消耗型 / 自动续期订阅（组状态、升降级、宽限期、账单重试）/ 非续期订阅
- **服务端对接**：appAccountToken 绑定用户；"服务端确认通过后才 finish"的委托钩子，重投自动重试不丢单
- **消耗型 exactly-once**：`transaction.id` 幂等账本，崩溃后重投不重复发放
- **可测试**：StoreKit 交互隔离在 `StoreKitClient` 协议后；`IAPKitTesting` 模块提供全可编程 mock 供宿主复用

## 安装

```swift
dependencies: [
    .package(path: "../IAPKit"),
],
targets: [
    .target(name: "App", dependencies: ["IAPKit"]),
    .testTarget(name: "AppTests", dependencies: [.product(name: "IAPKitTesting", package: "IAPKit")]),
]
```

## 快速上手

```swift
import IAPKit

// 1. 配置
let configuration = IAPConfiguration(
    productIdentifiers: ["com.yourapp.coins100", "com.yourapp.premium", "com.yourapp.pro.monthly"],
    defaultAppAccountToken: currentUser.iapToken
)

// 2. 创建（App 启动时，单实例；init 即启动交易监听 + 补扫 + 拉商品 + 刷权益）
let store = IAPStore(configuration: configuration, delegate: PurchaseCoordinator())

// 3. 购买
switch try await store.purchase(productID: "com.yourapp.premium") {
case .success(let transaction): print("已购买 \(transaction.productID)")
case .userCancelled:            break
case .pending:                  showAskToBuyHint()
}

// 4. 权益：同步快照 + 变化流
if store.checkEntitled(to: "com.yourapp.premium") { unlockPremium() }

for await snapshot in store.entitlementUpdates() {
    premiumUnlocked = snapshot.checkActive(productID: "com.yourapp.premium")
}
```

服务端对接（确认失败不 finish，StoreKit 重投自动重试）：

```swift
actor PurchaseCoordinator: IAPStoreDelegate {
    func confirmWithServer(transaction: IAPTransaction) async throws {
        try await api.post("/iap/confirm", jws: transaction.jwsRepresentation)
    }
    func deliverConsumable(transaction: IAPTransaction) async throws {
        try await api.post("/iap/deliver", jws: transaction.jwsRepresentation)
    }
    func handleEntitlementRevoked(transaction: IAPTransaction) async {
        revokeLocally(transaction.productID)  // 退款/家庭共享移除
    }
}
```

详见 DocC：`GettingStarted` / `ServerConfirmation` / `HandlingConsumables`。

## 核心设计

```
IAPStore (@MainActor 门面)
   └── TransactionProcessor —— 管线：verify → confirmWithServer → grant/deliver → finish → broadcast
          └── StoreKitClient (协议 = mock 边界)
                 ├── LiveStoreKitClient (真实 StoreKit 2, actor)
                 └── MockStoreKitClient (IAPKitTesting, actor)
```

- 所有交易经 `VerificationResult` 验证，unverified 一律不授予
- `Transaction.updates` 在 init 即监听：Ask to Buy 批准、家庭共享、退款、跨设备购买、崩溃重投全部汇入同一管线
- finish 永远最后：授予/记账完成前崩溃由重投兜底
- 权益从 `Transaction.currentEntitlements` 全量重算，天然对齐升级/家庭共享边界

## 测试

```bash
# 单元测试（纯逻辑，经 MockStoreKitClient，无 StoreKit 运行时依赖）
swift test

# 集成测试（SKTestSession + IAPKitTest.storekit，需模拟器；TEST_RUNNER_ 前缀把变量传给测试进程）
TEST_RUNNER_IAPKIT_INTEGRATION=1 xcodebuild test -scheme IAPKit-Package \
  -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:IAPKitIntegrationTests
```

购买/退款/订阅链路的集成用例要求测试运行在**宿主 App 进程**中（StoreKit 购买模拟的系统限制，
无宿主会抛 `StoreKitError.unknown`）：把集成测试加入宿主 App 的测试 target 后，
额外设置 `IAPKIT_INTEGRATION_HOST=1` 开启。无宿主环境只运行商品加载/映射用例。

宿主 App 测自己的购买逻辑：引入 `IAPKitTesting`，用 `MockStoreKitClient` 打桩购买结果、
注入交易事件（`emitTransactionUpdate` 模拟续期/退款/Ask to Buy 批准），用 `TransactionFixtures` 造交易。
