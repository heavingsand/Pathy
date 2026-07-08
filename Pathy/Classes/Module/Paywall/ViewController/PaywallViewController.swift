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
				case .success:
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
