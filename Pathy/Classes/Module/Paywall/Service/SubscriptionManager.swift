//
//  SubscriptionManager.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import Foundation
import IAPKit

/// 订阅管理器：封装 IAPKit，对外提供订阅状态、购买与恢复购买能力。
/// IAPStore 在 init 时已自动启动交易监听、补扫未完成交易、拉取商品并刷新权益，
/// 需在 App 启动早期触碰 shared，保证续期/退款/Ask-to-Buy 批准等离线交易冷启动即被处理。
@MainActor
final class SubscriptionManager {

	// MARK: - Properties

	static let shared = SubscriptionManager()

	/// 当前是否持有有效订阅权益（含宽限期）
	private(set) var isSubscribed = false

	/// 当前激活的订阅档位，未订阅为 nil
	private(set) var activeProductID: ProductID?

	private let store: IAPStore
	private var entitlementTask: Task<Void, Never>?

	// MARK: - Lifecycle

	private init() {
		store = IAPStore(
			configuration: IAPConfiguration(ids: ProductID.allCases)
		)
		observeEntitlements()
	}

	// MARK: - Products

	/// 已加载的商品列表，为空时发起拉取
	var products: [IAPProduct] {
		get async throws {
			if store.products.isEmpty {
				return try await store.fetchProducts()
			}
			return store.products
		}
	}

	/// 读取本地已加载的商品，未加载返回 nil
	func product(for id: ProductID) -> IAPProduct? {
		store.product(for: id.rawValue)
	}

	// MARK: - Purchase

	/// 购买指定档位。取消 / 待批准（Ask to Buy）是正常业务态，不抛错；
	/// 成功后权益变化经监听流广播 .subscriptionStatusDidChange，无需手动刷新状态。
	@discardableResult
	func purchase(_ productID: ProductID) async throws -> PurchaseOutcome {
		do {
			let outcome = try await store.purchase(productID: productID.rawValue)
			switch outcome {
			case .success(let transaction):
				Logger.info("[Paywall] Purchase succeeded: \(transaction.productID)")
			case .userCancelled:
				Logger.info("[Paywall] Purchase cancelled: \(productID.rawValue)")
			case .pending:
				Logger.info("[Paywall] Purchase pending approval: \(productID.rawValue)")
			}
			return outcome
		} catch {
			Logger.error("[Paywall] Purchase failed: \(productID.rawValue), error: \(error)")
			throw error
		}
	}

	// MARK: - Restore

	/// 恢复购买（AppStore.sync，可能弹出 App Store 登录框），仅供用户显式点击"恢复购买"时调用；
	/// 恢复到的权益经监听流广播 .subscriptionStatusDidChange。
	func restorePurchases() async throws {
		do {
			try await store.restorePurchases()
			Logger.info("[Paywall] Restore purchases finished, isSubscribed: \(isSubscribed)")
		} catch {
			Logger.error("[Paywall] Restore purchases failed: \(error)")
			throw error
		}
	}

	// MARK: - Private

	/// 监听权益快照流：订阅时立即收到当前快照完成初始状态填充，
	/// 之后购买/恢复/续期/退款/过期均会推送新快照
	private func observeEntitlements() {
		entitlementTask = Task { [weak self, store] in
			for await snapshot in store.entitlementUpdates() {
				guard let self else { break }
				self.apply(snapshot)
			}
		}
	}

	/// 由权益快照派生订阅状态，仅在实际变化时广播通知
	private func apply(_ snapshot: EntitlementSnapshot) {
		let active = ProductID.allCases.first {
			snapshot.activeProductIDs.contains($0.rawValue)
		}
		let subscribed = active != nil
		guard subscribed != isSubscribed || active != activeProductID else { return }
		isSubscribed = subscribed
		activeProductID = active
		if subscribed {
			Setting.hasEverSubscribed = true
		}
		Logger.info(
			"[Paywall] Subscription status changed, isSubscribed: \(subscribed), product: \(active?.rawValue ?? "none")"
		)
		NotificationCenter.default.post(
			name: .subscriptionStatusDidChange,
			object: self
		)
	}
}

// MARK: - Notification

extension Notification.Name {
	/// 订阅权益发生变化（购买/恢复/续期/退款/过期），object 为 SubscriptionManager
	static let subscriptionStatusDidChange = Notification.Name(
		"subscriptionStatusDidChange"
	)
}

// MARK: - IAPConfiguration Convenience

extension IAPConfiguration {
	init<ID>(
		ids: [ID],
		defaultAppAccountToken: UUID? = nil,
		finishesUnverifiedTransactions: Bool = false,
		loadsOnInit: Bool = true
	) where ID: RawRepresentable, ID.RawValue == String {
		self.init(
			productIdentifiers: ids.map(\.rawValue),
			defaultAppAccountToken: defaultAppAccountToken,
			finishesUnverifiedTransactions: finishesUnverifiedTransactions,
			loadsOnInit: loadsOnInit
		)
	}
}

// MARK: - ProductID

public enum ProductID: String, CaseIterable {
	case weekly = "pathy_weekly"
	case annual = "pathy_yearly"
	case annualTrial = "pathy_yearly_trial"
}
