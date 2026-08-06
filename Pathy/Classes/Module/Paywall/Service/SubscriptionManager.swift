//
//  SubscriptionManager.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import Foundation
import StoreKit
import IAPKit
import Defaults

/// 订阅管理器：封装 IAPKit，对外提供订阅状态、购买与恢复购买能力。
/// IAPStore 在 init 时已自动启动交易监听、补扫未完成交易、拉取商品并刷新权益，
/// 需在 App 启动早期触碰 shared，保证续期/退款/Ask-to-Buy 批准等离线交易冷启动即被处理。
@MainActor
final class SubscriptionManager {

	// MARK: - Properties

	/// 达人包始终拥有会员权益，不展示订阅营销与付费墙
	/// - Note: 埋点公共参数在非主线程上下文读取，故声明为 nonisolated
	nonisolated static var isExpert: Bool {
		false
	}

	static let shared = SubscriptionManager()

	/// 当前是否持有有效订阅权益（含宽限期）
	private(set) var isSubscribed: Bool

	/// 当前激活的订阅档位，未订阅为 nil
	private(set) var activeProductID: ProductID?

	/// 订阅展示信息（未订阅 / 订阅中 / 已退订仍有效），供设置页横幅等 UI 使用
	private(set) var subscriptionInfo: SubscriptionInfo

	private let store: IAPStore
	private var entitlementTask: Task<Void, Never>?

	// MARK: - Lifecycle

	private init() {
		isSubscribed = Self.isExpert
		subscriptionInfo = Self.isExpert
			? .subscribed(since: Date(timeIntervalSince1970: 0))
			: .notSubscribed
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
			let outcome = try await store.purchase(
				productID: productID.rawValue,
				options: PurchaseOptions(appAccountToken: Self.appAccountToken)
			)
			switch outcome {
			case .success(let transaction):
				Logger.info(
					"[Paywall] Purchase succeeded: \(transaction.productID), appAccountToken: \(transaction.appAccountToken?.uuidString ?? "none")"
				)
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

	/// 用户 uid 作为 appAccountToken 绑定到交易，服务端凭 JWS 里的该字段把订单入账到对应用户。
	/// 按次读取而非用 IAPConfiguration.defaultAppAccountToken：IAPStore 在冷启动即创建，
	/// 那时可能还没登录，配置里的默认值会永久为 nil。
	private static var appAccountToken: UUID? {
		guard let uid = Defaults[.user]?.id else { return nil }
		guard let token = UUID(uuidString: uid) else {
			Logger.error("[Paywall] uid is not a valid UUID, appAccountToken omitted: \(uid)")
			return nil
		}
		return token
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

	// MARK: - Status

	/// 主动重算订阅展示信息。退订发生在 App 外（App Store 订阅设置）且不产生交易事件，
	/// 相关页面出现时调用以捕捉变化；有变化时经 .subscriptionStatusDidChange 广播。
	func refreshSubscriptionInfo() async {
		guard !Self.isExpert else { return }
		await apply(store.entitlements)
	}

	/// 刷新并返回当前订阅状态：等待 StoreKit 本地 entitlement 快照重建完成后再读，
	/// 冷启动 bootstrap 未完成时调用也能拿到准确值
	/// - Note: Transaction.currentEntitlements 为本地缓存，可离线
	func refreshSubscriptionStatus() async -> Bool {
		guard !Self.isExpert else { return true }
		await store.refreshEntitlements()
		await refreshSubscriptionInfo()
		return isSubscribed
	}

	// MARK: - Private

	/// 监听权益快照流：订阅时立即收到当前快照完成初始状态填充，
	/// 之后购买/恢复/续期/退款/过期均会推送新快照
	private func observeEntitlements() {
		entitlementTask = Task { [weak self, store] in
			for await snapshot in store.entitlementUpdates() {
				guard let self else { break }
				await self.apply(snapshot)
			}
		}
	}

	/// 由权益快照派生订阅状态，仅在实际变化时广播通知
	private func apply(_ snapshot: EntitlementSnapshot) async {
		let entitlement = ProductID.allCases.lazy
			.compactMap { id in
				snapshot.entitlements.first { $0.productID == id.rawValue }
			}
			.first
		var active = entitlement.flatMap { ProductID(rawValue: $0.productID) }
		var subscribed = Self.isExpert || entitlement != nil
		var info: SubscriptionInfo
		if Self.isExpert {
			info = .subscribed(since: Date(timeIntervalSince1970: 0))
		} else {
			info = await deriveInfo(entitlement: entitlement)
		}
		// currentEntitlements 在续期 / 方案变更（如年改周下期生效）边界可能出现
		// 短暂空档（lapse），曾订阅过的用户以订阅组状态兜底，避免误判未订阅
		if !subscribed, Defaults[.hasSubscribed],
			let status = await fetchEntitledGroupStatus() {
			subscribed = true
			active = status.productID.flatMap(ProductID.init(rawValue:))
			info = status.willAutoRenew
				? .subscribed(since: nil)
				: .cancelled(until: status.renewalDate)
		}
		guard subscribed != isSubscribed
			|| active != activeProductID
			|| info != subscriptionInfo
		else { return }
		isSubscribed = subscribed
		activeProductID = active
		subscriptionInfo = info
		if entitlement != nil {
			Defaults[.hasSubscribed] = true
		}
		Logger.info(
			"[Paywall] Subscription status changed, isSubscribed: \(subscribed), product: \(active?.rawValue ?? "none"), info: \(info)"
		)
		NotificationCenter.default.post(
			name: .subscriptionStatusDidChange,
			object: self
		)
	}

	/// 查订阅组状态，返回当前仍享有权益的条目（订阅中 / 宽限期；账单重试期不含权益）。
	/// groupID 从已加载商品元数据获取，商品未加载时跳过兜底
	private func fetchEntitledGroupStatus() async -> SubscriptionStatusSnapshot? {
		guard let groupID = store.products
			.compactMap(\.subscription?.groupID)
			.first
		else { return nil }
		guard let statuses = try? await store.fetchSubscriptionStatuses(groupID: groupID) else {
			return nil
		}
		return statuses.first { $0.state == .subscribed || $0.state == .inGracePeriod }
	}

	/// 由活跃权益派生展示信息：查订阅组状态取自动续期开关；
	/// 查询失败时默认续期开启（宁可展示订阅中，避免误报已退订）
	private func deriveInfo(entitlement: Entitlement?) async -> SubscriptionInfo {
		guard let entitlement else { return .notSubscribed }
		var willAutoRenew = true
		if let groupID = entitlement.subscriptionGroupID,
			let statuses = try? await store.fetchSubscriptionStatuses(groupID: groupID) {
			let status = statuses.first { $0.productID == entitlement.productID }
				?? statuses.first
			if let status {
				willAutoRenew = status.willAutoRenew
			}
		}
		return willAutoRenew
			? .subscribed(since: entitlement.purchaseDate)
			: .cancelled(until: entitlement.expirationDate)
	}
}

// MARK: - SubscriptionInfo

/// 订阅展示信息，按设置页横幅的三种形态建模
enum SubscriptionInfo: Equatable {
	case notSubscribed
	/// 订阅中且自动续期开启，since 为最新一次交易的购买时间（当前周期开始）
	case subscribed(since: Date?)
	/// 已退订（自动续期关闭）但仍在有效期内，until 为到期日
	case cancelled(until: Date?)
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

// MARK: - Paywall Products

/// 付费墙商品组合：yearly 按试用资格取带试用或普通年订阅
struct PaywallProducts {
	let weekly: IAPProduct
	let yearly: IAPProduct
	let isTrialEligible: Bool
}

extension SubscriptionManager {

	/// 拉取付费墙商品并判定试用资格。
	/// 资格需同时满足：试用商品存在且带介绍性优惠 + StoreKit 按订阅组判定可用
	/// （用过试用 / 订阅过组内任一档位即无资格）；
	/// 任一条件不满足（含 Mock 场景 underlying 缺失）都按无资格降级展示普通年订阅，
	/// 避免向无资格用户虚假承诺免费试用，也不因试用商品缺失阻塞付费墙。
	func paywallProducts() async throws -> PaywallProducts {
		let products = try await products
		func product(_ id: ProductID) throws -> IAPProduct {
			guard let found = products.first(where: { $0.id == id.rawValue }) else {
				throw NSError(
					domain: "SubscriptionManager",
					code: -1,
					userInfo: [NSLocalizedDescriptionKey: "Product unavailable: \(id.rawValue)"]
				)
			}
			return found
		}
		let trial = products.first { $0.id == ProductID.annualTrial.rawValue }
		var isTrialEligible = false
		if let trial, trial.subscription?.introductoryOffer != nil {
			if let subscription = trial.underlying?.subscription {
				isTrialEligible = await subscription.isEligibleForIntroOffer
			} else {
				Logger.error("[Paywall] Missing underlying product, trial eligibility falls back to false")
			}
		} else {
			Logger.error("[Paywall] Trial product missing or has no introductory offer, falls back to non-trial")
		}
		let yearly: IAPProduct
		if isTrialEligible, let trial {
			yearly = trial
		} else {
			yearly = try product(.annual)
		}
		return PaywallProducts(
			weekly: try product(.weekly),
			yearly: yearly,
			isTrialEligible: isTrialEligible
		)
	}
}
