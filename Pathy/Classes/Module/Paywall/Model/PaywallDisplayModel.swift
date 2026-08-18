//
//  PaywallDisplayModel.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import Foundation
import IAPKit

// MARK: - PaywallPlan

/// 付费墙可选档位（周 / 年），年档位实际商品由试用资格决定
enum PaywallPlan {
	case weekly
	case yearly
}

// MARK: - PaywallDisplayModel

/// 付费墙展示模型：集中全部文案 / 价格 / 日期派生逻辑，视图只做渲染
struct PaywallDisplayModel {

	let isTrialEligible: Bool
	let weekly: IAPProduct
	/// 有试用资格时为 pathy_yearly_trial，否则为 pathy_yearly
	let yearly: IAPProduct
	var selectedPlan: PaywallPlan

	init(products: PaywallProducts, selectedPlan: PaywallPlan = .yearly) {
		self.isTrialEligible = products.isTrialEligible
		self.weekly = products.weekly
		self.yearly = products.yearly
		self.selectedPlan = selectedPlan
	}

	var selectedProductID: ProductID {
		switch selectedPlan {
		case .weekly:
			return .weekly
		case .yearly:
			return isTrialEligible ? .annualTrial : .annual
		}
	}

	/// 当前选中的是否为带试用的套餐（决定标题 / 中部内容 / 按钮区形态）
	var isTrialProductSelected: Bool {
		isTrialEligible && selectedPlan == .yearly
	}

	var titleText: String {
		isTrialProductSelected
			? "Start your 3-day FREE\ntrial to continue"
			: "Unlock Pathloop Pro\nto keep every drive"
	}

	var hintText: String {
		isTrialProductSelected
			? "No Payment Due Now"
			: "No Commitment - Cancel Anytime"
	}

	var buttonTitle: String {
		isTrialProductSelected ? "Start Free Trial" : "Start My Journey"
	}

	var footnoteText: String {
		switch selectedPlan {
		case .weekly:
			return "Just \(weekly.displayPrice) per week"
		case .yearly:
			let base = "\(yearly.displayPrice) per year (\(yearly.weeklyEquivalentPriceText)/week)"
			return isTrialProductSelected ? "3 days free, then \(base)" : "Just \(base)"
		}
	}

	/// 扣费日期：今天 + 2 天，如 "June 14, 2025"
	var billingDateText: String {
		let date = Calendar.current.date(byAdding: .day, value: 2, to: .now) ?? .now
		return Self.billingDateFormatter.string(from: date)
	}

	private static let billingDateFormatter: DateFormatter = {
		let formatter = DateFormatter()
		formatter.dateFormat = "MMMM d, yyyy"
		formatter.locale = Locale(identifier: "en_US_POSIX")
		return formatter
	}()
}

// MARK: - IAPProduct + WeeklyEquivalent

extension IAPProduct {

	/// 年价折算周均价：price / 52，向上取两位小数；
	/// 货币格式由 IAPKit 按商品所属店面渲染（窄符号），与 displayPrice 同源
	var weeklyEquivalentPriceText: String {
		let value = NSDecimalNumber(decimal: price)
			.dividing(by: NSDecimalNumber(value: 52), withBehavior: Self.ceilingHandler)
			.decimalValue
		return formattedPrice(value)
	}

	/// 一步除法 + 向上取整到 2 位小数，避免先除后舍入的二次误差
	private static let ceilingHandler = NSDecimalNumberHandler(
		roundingMode: .up,
		scale: 2,
		raiseOnExactness: false,
		raiseOnOverflow: false,
		raiseOnUnderflow: false,
		raiseOnDivideByZero: false
	)
}
