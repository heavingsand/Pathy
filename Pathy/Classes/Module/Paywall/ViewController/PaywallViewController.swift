//
//  PaywallViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import UIKit
import IAPKit
import SnapKit

class PaywallViewController: BUDViewController {

	// MARK: - Properties

	private enum State {
		case idle
		case loading
		case loaded(PaywallDisplayModel)
		case failed
	}

	private let closable: Bool

	private var state: State = .idle {
		didSet { renderState() }
	}

	/// HUD 不拦截触摸，购买 / 恢复需自行防重入
	private var isPurchasing = false
	private var isRestoring = false

	/// 条款 / 隐私跳走再返回会重复触发 viewDidAppear，曝光只报一次
	private var hasTrackedExposure = false

	private let navToken = AsyncToken()

	private lazy var contentView = PaywallContentView()

	/// 传入onClose的话，自己处理关闭事件，否则控制器自己消失
	var onClose: (() -> Void)? {
		didSet {
			if onClose != nil {
				navBar.setBackAction { [weak self] in
					self?.onClose?()
				}
				return 
			}
			navBar.setBackAction(nil)
		}
	}
	// MARK: - Lifecycle

	init(closable: Bool) {
		self.closable = closable
		super.init(nibName: nil, bundle: nil)
	}

	required init?(coder: NSCoder) {
		closable = false
		super.init(coder: coder)
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
		loadProducts()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		guard !hasTrackedExposure else { return }
		hasTrackedExposure = true
		AnalyticService.shared.track(event: .paywallView)
	}

	// MARK: - Setup

	private func commonInit() {
		setupNavigationBar()
		addSubviews()
		layoutSubviews()
		configure()
	}

	private func setupNavigationBar() {
		navBar.setTitle("Get Pro")
		navBar
			.setRightItem(
				title: "Restore",
				font: .bud.medium(size: 14),
				color: UIColor(red: 0.31, green: 0.31, blue: 0.31, alpha: 1),
				style: .plain) { [weak self] in
					self?.restore()
				}
		if closable {
			navBar.setBackButtonHidden(false)
			if onClose != nil {
				navBar.setBackAction { [weak self] in
					self?.onClose?()
				}
				
			}
			navBar.setBackImage("icon-nav-close", style: .plain)
		} else {
			navBar.setBackButtonHidden(true)
		}
	}

	private func addSubviews() {
		view.addSubview(contentView)
	}

	private func layoutSubviews() {
		contentView.snp.makeConstraints { make in
			make.top.left.right.equalTo(safeAreaLayoutGuide)
			make.bottom.equalTo(view.safeAreaLayoutGuide)
		}
	}

	private func configure() {
		contentView.onSelectPlan = { [weak self] plan in
			self?.selectPlan(plan)
		}
		contentView.onPurchaseTap = { [weak self] in
			self?.handlePurchaseTap()
		}
		contentView.onTermsTap = { [weak self] in
			self?.openRoute(.termOfService)
		}
		contentView.onPrivacyTap = { [weak self] in
			self?.openRoute(.privacyPolicy)
		}
	}

	// MARK: - Actions

	private func selectPlan(_ plan: PaywallPlan) {
		guard case .loaded(var model) = state, model.selectedPlan != plan else { return }
		model.selectedPlan = plan
		state = .loaded(model)
	}

	private func handlePurchaseTap() {
		switch state {
		case .loaded(let model):
			purchase(model)
		case .failed:
			loadProducts()
		case .idle, .loading:
			break
		}
	}

	private func openRoute(_ route: Route) {
		navToken.performOnMain { [weak self] in
			guard let self else { return }
			await view.window?.bud.router?.open(route: route)
		}
	}

	// MARK: - Private

	private func loadProducts() {
		if case .loading = state { return }
		state = .loading
		HUD.show()
		Task { @MainActor [weak self] in
			do {
				let products = try await SubscriptionManager.shared.paywallProducts()
				await HUD.dismiss()
				self?.state = .loaded(PaywallDisplayModel(products: products))
			} catch {
				await HUD.dismiss()
				HUD.showError(error.localizedDescription)
				self?.state = .failed
			}
		}
	}

	private func renderState() {
		switch state {
		case .idle, .loading:
			contentView.showLoading()
		case .loaded(let model):
			contentView.render(model)
		case .failed:
			contentView.showRetry()
		}
	}

	/// 购买期间持有 self，保证支付面板返回后流程能完整收尾
	private func purchase(_ model: PaywallDisplayModel) {
		guard !isPurchasing else { return }
		isPurchasing = true
		Task { @MainActor in
			HUD.show()
			do {
				let outcome = try await SubscriptionManager.shared.purchase(model.selectedProductID)
				await HUD.dismiss()
				switch outcome {
				case .success(let transaction):
					trackTopUpSuccess(model: model, transaction: transaction)
					if model.isTrialProductSelected {
						await TrialReminderScheduler.scheduleDay2Reminder()
					}
					dismissSelf()
				case .userCancelled:
					break
				case .pending:
					HUD.showMessage("Purchase pending approval")
				}
			} catch {
				await HUD.dismiss()
				HUD.showError(error.localizedDescription)
			}
			isPurchasing = false
		}
	}

	// MARK: - Analytics

	/// 订阅成功上报。恢复购买 / 自动续期不属于新订阅，不在此上报
	private func trackTopUpSuccess(model: PaywallDisplayModel, transaction: IAPTransaction) {
		AnalyticService.shared.track(
			event: .topUpSuccess,
			parameters: [
				"istrial": model.isTrialProductSelected,
				"plan": model.selectedPlan == .weekly ? "week" : "year",
				"price": Self.analyticsPrice(for: model.selectedProductID),
				// 覆盖公共参数：AnalysisEnvironment 在 DEBUG / TestFlight 一律算 sandbox，
				// 这笔交易的真实来源以 StoreKit 回传的 environment 为准
				"environment": transaction.environment == "Production" ? "production" : "sandbox",
			]
		)
	}

	/// 上报口径固定按美区定价，与用户所在店面的本地化价格无关；
	/// - Important: App Store Connect 调价后必须同步修改，否则上报值会静默失真
	private static func analyticsPrice(for productID: ProductID) -> Double {
		switch productID {
		case .weekly: return 5.99
		case .annual: return 29.99
		case .annualTrial: return 0
		}
	}

	private func restore() {
		guard !isRestoring else { return }
		isRestoring = true
		Task { @MainActor in
			HUD.show()
			do {
				try await SubscriptionManager.shared.restorePurchases()
				await HUD.dismiss()
				if SubscriptionManager.shared.isSubscribed {
					HUD.showMessage("Purchases restored")
					dismissSelf()
				} else {
					HUD.showError("No active subscription found")
				}
			} catch {
				await HUD.dismiss()
				HUD.showError(error.localizedDescription)
			}
			isRestoring = false
		}
	}
	private func dismissSelf() {
		if let onClose {
			onClose()
			return
		}
		handleBack()
	}
}
