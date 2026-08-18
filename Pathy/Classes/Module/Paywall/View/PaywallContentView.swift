//
//  PaywallContentView.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import UIKit
import QuickLayout
import IAPKit

/// 付费墙内容视图：按 PaywallDisplayModel 全量渲染，向控制器回抛事件，
/// 视图内不做路由与 IAP 调用。
@QuickLayout
final class PaywallContentView: UIView {

	// MARK: - Properties

	var onSelectPlan: ((PaywallPlan) -> Void)?
	var onPurchaseTap: (() -> Void)?
	var onTermsTap: (() -> Void)?
	var onPrivacyTap: (() -> Void)?

	private enum Display {
		/// 加载中骨架：除商品卡片与价格文案外全部展示
		case placeholder
		case retry
		case model(PaywallDisplayModel)
	}

	private var display: Display = .placeholder

	/// 中部展示试用时间线还是权益列表；商品未返回时默认权益列表（不做试用承诺）
	private var isTrialLayout: Bool {
		if case .model(let model) = display {
			return model.isTrialProductSelected
		}
		return false
	}

	private var showsProductCards: Bool {
		if case .model = display {
			return true
		}
		return false
	}

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 30)
		$0.textColor = UIColor(hexString: "#4F4F4F")
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	private lazy var timelineView = PaywallTimelineView()
	private lazy var benefitListView = PaywallBenefitListView()

	private lazy var weeklyCard = PaywallProductCardView().then {
		$0.onTap = { [weak self] in self?.onSelectPlan?(.weekly) }
	}

	private lazy var yearlyCard = PaywallProductCardView().then {
		$0.onTap = { [weak self] in self?.onSelectPlan?(.yearly) }
	}

	private lazy var hintIconView = UIImageView().then {
		$0.image = UIImage(named: "paywall-check-black")
		$0.contentMode = .scaleAspectFit
	}

	private lazy var hintLabel = UILabel().then {
		$0.font = .bud.heavy(size: 16)
		$0.textColor = UIColor(hexString: "#505050")
	}

	private lazy var purchaseButton = UIButton.bud.create(
		using: .prominentGlass()
			.normal { style in
				style.font = .bud.heavy(size: 18)
				style.textColor = .white
				style.cornerStyle = .capsule
			}
	).then {
		$0.bud.addAction(for: .touchDown) { $0.bud.makeImpactHapticEffect() }
		$0.bud.addAction { [weak self] _ in
			self?.onPurchaseTap?()
		}
	}

	private lazy var footnoteLabel = UILabel().then {
		$0.font = .bud.medium(size: 12)
		$0.textColor = UIColor(hexString: "#4F4F4F")
		$0.textAlignment = .center
	}

	private lazy var termsLabel = Self.makeLinkLabel("Terms of Use").then {
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTermsTap))
		$0.addGestureRecognizer(tap)
	}

	private lazy var privacyLabel = Self.makeLinkLabel("Privacy Policy").then {
		let tap = UITapGestureRecognizer(target: self, action: #selector(handlePrivacyTap))
		$0.addGestureRecognizer(tap)
	}

	// MARK: - Lifecycle

	var body: Layout {
		switch display {
		case .retry:
			VStack(spacing: 0) {
				titleLabel.fixedSize(axis: .vertical)
					.padding(.top, 43)
					.padding(.horizontal, 16)
				Spacer()
				purchaseButton.resizable()
					.frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
					.padding(.horizontal, 16)
				Spacer(48)
			}
		case .placeholder, .model:
			VStack(spacing: 0) {
				titleLabel.fixedSize(axis: .vertical)
					.padding(.top, 43)
					.padding(.horizontal, 16)
					.padding(.bottom, 30)
				if isTrialLayout {
					timelineView.padding(.horizontal, 24)
				} else {
					benefitListView.padding(.horizontal, 24)
				}
				Spacer()
				if showsProductCards {
					HStack(spacing: 21) {
						weeklyCard.resizable()
						yearlyCard.resizable()
					}
					.frame(height: 92)
					.padding(.horizontal, 16)
				} else {
					// 占住卡片行高度，商品返回后仅卡片淡入，页面不跳动
					Spacer(92)
				}
				Spacer(30)
				HStack(spacing: 4) {
					hintIconView.resizable().frame(width: 20, height: 20)
					hintLabel
						.fixedSize(axis: .vertical)
				}
				Spacer(9)
				purchaseButton.resizable()
					.frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
					.padding(.horizontal, 16)
				Spacer(2)
				footnoteLabel
					.resizable(axis: .vertical)
					.frame(height: 20)
				Spacer(4)
				HStack(spacing: 55) {
					termsLabel
					privacyLabel
				}
				Spacer(6)
			}
		}
	}

	// MARK: - Public

	/// 加载中：展示静态骨架（标题 / 权益列表 / 按钮区 / 协议行），
	/// 商品卡片与价格文案待商品返回后再出现（加载指示 HUD 由控制器负责）
	func showLoading() {
		display = .placeholder
		titleLabel.text = "Unlock Pathloop Pro\nto keep every drive"
		hintLabel.text = "No Commitment - Cancel Anytime"
		footnoteLabel.text = nil
		updateButtonTitle("Start My Journey")
		setNeedsLayout()
	}

	/// 加载失败：保留标题，购买按钮变为重试入口
	func showRetry() {
		display = .retry
		titleLabel.text = "Unlock Pathloop Pro\nto keep every drive"
		updateButtonTitle("Retry")
		setNeedsLayout()
	}

	func render(_ model: PaywallDisplayModel) {
		let previous = display
		display = .model(model)
		titleLabel.text = model.titleText
		weeklyCard.configure(name: "Weekly", price: model.weekly.displayPrice, showsBadge: false)
		yearlyCard.configure(name: "Yearly", price: model.yearly.displayPrice, showsBadge: model.isTrialEligible)
		weeklyCard.isSelected = model.selectedPlan == .weekly
		yearlyCard.isSelected = model.selectedPlan == .yearly
		timelineView.configure(billingDateText: model.billingDateText)
		hintLabel.text = model.hintText
		footnoteLabel.text = model.footnoteText
		updateButtonTitle(model.buttonTitle)
		// 骨架 → 商品到位（卡片出现），或选中套餐试用形态变化（时间线 ↔ 权益列表、
		// 标题与按钮区文案整体切换）时，交叉淡入淡出过渡
		let shouldAnimate: Bool
		switch previous {
		case .placeholder:
			shouldAnimate = true
		case .model(let old):
			shouldAnimate = old.isTrialProductSelected != model.isTrialProductSelected
		case .retry:
			shouldAnimate = false
		}
		if shouldAnimate {
			UIView.transition(
				with: self,
				duration: 0.25,
				options: [.transitionCrossDissolve, .allowUserInteraction]
			) {
				self.setNeedsLayout()
				self.layoutIfNeeded()
			}
		} else {
			setNeedsLayout()
		}
	}

	// MARK: - Private

	private func updateButtonTitle(_ title: String) {
		purchaseButton.bud.update { cfg in
			cfg.updateNormal { style in
				style.title = title
			}
		}
	}

	@objc private func handleTermsTap() {
		onTermsTap?()
	}

	@objc private func handlePrivacyTap() {
		onPrivacyTap?()
	}

	private static func makeLinkLabel(_ text: String) -> UILabel {
		UILabel().then {
			$0.font = .bud.medium(size: 12)
			$0.textColor = UIColor(hexString: "#505050")
			$0.text = text
			$0.isUserInteractionEnabled = true
		}
	}
}
