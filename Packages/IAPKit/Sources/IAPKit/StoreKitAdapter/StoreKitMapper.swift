//
//  StoreKitMapper.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import StoreKit

/// StoreKit 类型 → IAPKit 模型的纯映射（无状态 → enum）。
internal enum StoreKitMapper {

    // MARK: - Product

    internal static func mapProduct(_ product: Product) -> IAPProduct {
        let currencyCode: String?
        if #available(iOS 16.0, *) {
            currencyCode = product.priceFormatStyle.currencyCode
        } else {
            currencyCode = nil
        }
        return IAPProduct(
            id: product.id,
            type: mapProductType(product.type),
            displayName: product.displayName,
            productDescription: product.description,
            price: product.price,
            displayPrice: product.displayPrice,
            currencyCode: currencyCode,
            subscription: product.subscription.map(mapSubscriptionMetadata),
            underlying: product
        )
    }

    // MARK: - Transaction

    internal static func mapTransaction(_ result: VerificationResult<Transaction>) -> TransactionUpdate {
        switch result {
        case .verified(let transaction):
            return .verified(mapVerifiedTransaction(transaction, jws: result.jwsRepresentation))
        case .unverified(let transaction, let error):
            return .unverified(transactionID: transaction.id, message: String(describing: error))
        }
    }

    // MARK: - Subscription Status

    internal static func mapSubscriptionStatus(
        _ status: Product.SubscriptionInfo.Status,
        groupID: String
    ) -> SubscriptionStatusSnapshot {
        let renewalInfo = try? status.renewalInfo.payloadValue
        let transaction = try? status.transaction.payloadValue

        return SubscriptionStatusSnapshot(
            groupID: groupID,
            state: mapRenewalState(status.state),
            productID: transaction?.productID ?? renewalInfo?.currentProductID,
            willAutoRenew: renewalInfo?.willAutoRenew ?? false,
            autoRenewPreferenceProductID: renewalInfo?.autoRenewPreference,
            expirationReason: renewalInfo?.expirationReason.map(mapExpirationReason),
            gracePeriodExpirationDate: renewalInfo?.gracePeriodExpirationDate,
            renewalDate: transaction?.expirationDate
        )
    }

    // MARK: - Private

    private static func mapVerifiedTransaction(_ transaction: Transaction, jws: String) -> IAPTransaction {
        let environment: String
        if #available(iOS 16.0, macOS 13.0, *) {
            environment = transaction.environment.rawValue
        } else {
            environment = transaction.environmentStringRepresentation
        }

        return IAPTransaction(
            id: transaction.id,
            originalID: transaction.originalID,
            productID: transaction.productID,
            productType: mapProductType(transaction.productType),
            purchaseDate: transaction.purchaseDate,
            expirationDate: transaction.expirationDate,
            revocationDate: transaction.revocationDate,
            revocationReason: transaction.revocationReason.map(mapRevocationReason),
            appAccountToken: transaction.appAccountToken,
            quantity: transaction.purchasedQuantity,
            subscriptionGroupID: transaction.subscriptionGroupID,
            isUpgraded: transaction.isUpgraded,
            ownershipType: transaction.ownershipType == .familyShared ? .familyShared : .purchased,
            offerType: mapOfferType(transaction),
            jwsRepresentation: jws,
            environment: environment
        )
    }

    /// 提取交易实际应用的优惠类型。以成交结果为准，未应用任何优惠返回 nil。
    private static func mapOfferType(_ transaction: Transaction) -> TransactionOfferType? {
        let rawType: Transaction.OfferType?
        if #available(iOS 17.2, macOS 14.2, *) {
            rawType = transaction.offer?.type
        } else {
            rawType = transaction.offerType
        }
        guard let rawType else { return nil }
        if rawType == .introductory {
            return .introductory
        } else if rawType == .promotional {
            return .promotional
        } else if rawType == .code {
            return .code
        } else {
            // 未知优惠类型（如后续新增的 winBack）按无优惠处理
            return nil
        }
    }

    private static func mapProductType(_ type: Product.ProductType) -> IAPProductType {
        if type == .consumable {
            return .consumable
        } else if type == .nonConsumable {
            return .nonConsumable
        } else if type == .autoRenewable {
            return .autoRenewable
        } else {
            return .nonRenewing
        }
    }

    private static func mapSubscriptionMetadata(_ info: Product.SubscriptionInfo) -> SubscriptionMetadata {
        SubscriptionMetadata(
            groupID: info.subscriptionGroupID,
            periodUnit: mapPeriodUnit(info.subscriptionPeriod.unit),
            periodValue: info.subscriptionPeriod.value,
            introductoryOffer: info.introductoryOffer.map(mapOffer)
        )
    }

    private static func mapOffer(_ offer: Product.SubscriptionOffer) -> OfferSummary {
        OfferSummary(
            paymentMode: mapPaymentMode(offer.paymentMode),
            price: offer.price,
            displayPrice: offer.displayPrice,
            periodUnit: mapPeriodUnit(offer.period.unit),
            periodValue: offer.period.value,
            periodCount: offer.periodCount
        )
    }

    private static func mapPeriodUnit(_ unit: Product.SubscriptionPeriod.Unit) -> PeriodUnit {
        switch unit {
        case .day: return .day
        case .week: return .week
        case .month: return .month
        case .year: return .year
        @unknown default: return .day
        }
    }

    private static func mapPaymentMode(_ mode: Product.SubscriptionOffer.PaymentMode) -> PaymentMode {
        if mode == .payAsYouGo {
            return .payAsYouGo
        } else if mode == .payUpFront {
            return .payUpFront
        } else if mode == .freeTrial {
            return .freeTrial
        } else {
            return .unknown
        }
    }

    private static func mapRevocationReason(_ reason: Transaction.RevocationReason) -> RevocationReason {
        reason == .developerIssue ? .developerIssue : .other
    }

    private static func mapRenewalState(_ state: Product.SubscriptionInfo.RenewalState) -> SubscriptionState {
        if state == .subscribed {
            return .subscribed
        } else if state == .expired {
            return .expired
        } else if state == .inGracePeriod {
            return .inGracePeriod
        } else if state == .inBillingRetryPeriod {
            return .inBillingRetryPeriod
        } else if state == .revoked {
            return .revoked
        } else {
            return .unknown
        }
    }

    private static func mapExpirationReason(
        _ reason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason
    ) -> SubscriptionExpirationReason {
        if reason == .autoRenewDisabled {
            return .autoRenewDisabled
        } else if reason == .billingError {
            return .billingError
        } else if reason == .didNotConsentToPriceIncrease {
            return .didNotConsentToPriceIncrease
        } else if reason == .productUnavailable {
            return .productUnavailable
        } else {
            return .unknown
        }
    }
}
