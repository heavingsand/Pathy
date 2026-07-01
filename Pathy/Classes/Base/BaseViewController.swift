//
//  BUDBaseViewController.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/7.
//

import Combine
import UIKit

class BaseViewController: UIViewController {

	// MARK: - Lazyload

	var navBar: NavigationBar

	private(set) lazy var safeAreaLayoutGuide = UILayoutGuide()
	private lazy var navBarContainer = UIView()

	private var cancellables = Set<AnyCancellable>()
	private var keyboardHeight: CGFloat = 0
	private var safeAreaBottomConstraint: Constraint?
	/// iOS < 26 自定义导航栏高度约束，隐藏时归零以便内容上移
	private var navBarHeightConstraint: Constraint?

	override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
		if #available(iOS 26.0, *) {
			navBar = BaseNavigationBar_iOS26()
		} else {
			navBar = BaseNavigationBar()
		}
		super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)

	}
	required init?(coder: NSCoder) {

		if #available(iOS 26.0, *) {
			navBar = BaseNavigationBar_iOS26()
		} else {
			navBar = BaseNavigationBar()
		}
		super.init(coder: coder)
	}
	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()

		view.backgroundColor = .white
		setupNavBar()
		setupKeyboardObserver()
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		// iOS 26 系统导航栏在同一导航栈内共享，pop 回来时需重新按内容判定显隐
		updateNavBarVisibility()
		if #available(iOS 26.0, *) {
			// 系统导航栏由 navigationController 管理，天然在内容之上，无需处理
		} else {
			// 自定义导航栏在 view 内，子类常在 viewDidLoad 后添加全屏视图盖住它。
			// 必须改变 subview 顺序（而非 zPosition，后者只影响绘制、不影响命中测试）才能恢复点击。
			view.bringSubviewToFront(navBarContainer)
		}
	}

	override func viewSafeAreaInsetsDidChange() {
		super.viewSafeAreaInsetsDidChange()
		updateSafeAreaBottom(duration: 0, options: [])
	}

	deinit {
		BUDLog("\(self.classForCoder) deinit")
	}

	// MARK: - Method

	func setupNavBar() {
		// 自定义 safeArea 布局引导需先加入 view，否则与 view 的引导无共同祖先会崩溃
		view.addLayoutGuide(safeAreaLayoutGuide)
		if #available(iOS 26.0, *) {
			(navBar as? BaseNavigationBar_iOS26)?.navigationItem = self.navigationItem
			safeAreaLayoutGuide.snp.makeConstraints { make in
				make.top.equalTo(view.layoutMarginsGuide)
				make.left.right.equalTo(view.safeAreaLayoutGuide)
				safeAreaBottomConstraint =
					make.bottom.equalTo(view.safeAreaLayoutGuide).constraint
			}

		} else {
			view.addSubview(navBarContainer)
			navBarContainer.addSubview(navBar)
			navBarContainer.snp.makeConstraints { make in
				make.top.equalToSuperview()
				make.left.right.equalToSuperview()
			}
			navBar.snp.makeConstraints { make in
				make.top.equalTo(view.safeAreaLayoutGuide)
				make.leading.trailing.equalToSuperview()
				navBarHeightConstraint = make.height.equalTo(44).constraint
				make.bottom.equalToSuperview()
			}
			safeAreaLayoutGuide.snp.makeConstraints { make in
				make.top.equalTo(navBar.snp.bottom)
				make.left.right.equalTo(view.safeAreaLayoutGuide)
				safeAreaBottomConstraint =
					make.bottom.equalTo(view.safeAreaLayoutGuide).constraint
			}
		}
		// 内容变化时自动按「是否有返回/左右按钮/标题」显隐整个导航栏
		navBar.onContentChanged = { [weak self] in
			self?.updateNavBarVisibility()
		}
		navBar.setBackAction { [weak self] in
			self?.handleBack()
		}
		updateNavBarVisibility()
	}

	/// 根据导航栏是否有可见内容，自动显示/隐藏整个导航栏
	private func updateNavBarVisibility() {
		setNavBarHidden(!navBar.hasVisibleContent)
	}

	@objc func handleBack() {
		if let navigationController = self.navigationController,
			navigationController.viewControllers.count > 1
		{
			navigationController.popViewController(animated: true)
		} else {
			dismiss(animated: true, completion: nil)
		}
	}

	private func setupKeyboardObserver() {
		NotificationCenter.default
			.publisher(for: UIResponder.keyboardWillChangeFrameNotification)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] notification in
				guard let self else { return }
				// view 未上屏时忽略通知，避免启动期间脏 frame 把自定义 safeArea 算成负高度
				guard view.window != nil else { return }
				guard
					let endFrame =
						(notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey]
						as? NSValue)?.cgRectValue
				else { return }
				let frameInView = view.convert(endFrame, from: nil)
				let intersection = view.bounds.intersection(frameInView)
				keyboardHeight = intersection.isNull ? 0 : intersection.height
				let duration =
					(notification.userInfo?[
						UIResponder.keyboardAnimationDurationUserInfoKey
					] as? TimeInterval) ?? 0.25
				let curveValue =
					(notification.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey]
						as? UInt) ?? 0
				let options = UIView.AnimationOptions(rawValue: curveValue << 16)
				updateSafeAreaBottom(duration: duration, options: options)
			}
			.store(in: &cancellables)
	}

	private func updateSafeAreaBottom(
		duration: TimeInterval,
		options: UIView.AnimationOptions
	) {
		let offset =
			keyboardHeight > view.safeAreaInsets.bottom
			? view.safeAreaInsets.bottom - keyboardHeight
			: 0
		safeAreaBottomConstraint?.update(offset: offset)
		guard duration > 0 else { return }
		UIView.animate(withDuration: duration, delay: 0, options: options) {
			self.view.layoutIfNeeded()
		}
	}
}

extension BaseViewController {
	func setNavigationBackground(_ color: UIColor) {
		if #available(iOS 26.0, *) {
			return
		}
		navBarContainer.backgroundColor = color
	}

	/// 显示/隐藏整个导航栏（内容随之上移占满）。
	/// - Note: 通常无需手动调用——导航栏会根据是否有返回/左右按钮/标题自动显隐
	///   （见 `updateNavBarVisibility`）。此方法是底层机制，也可用于手动覆盖。
	///   iOS 26 隐藏的是系统导航栏，作用于当前 `navigationController`。
	func setNavBarHidden(_ hidden: Bool, animated: Bool = false) {
		if #available(iOS 26.0, *) {
			navigationController?.setNavigationBarHidden(hidden, animated: animated)
		} else {
			navBarContainer.isHidden = hidden
			// 高度归零让自定义 safeArea 顶到系统安全区，内容上移
			navBarHeightConstraint?.update(offset: hidden ? 0 : 44)
			// 未上屏时不强制布局——否则会逼迫 UITableView 等子视图在窗口外布局并触发警告；
			// 约束已标脏，进入窗口后系统会自然布局。
			guard view.window != nil else { return }
			guard animated else {
				view.layoutIfNeeded()
				return
			}
			UIView.animate(withDuration: 0.25) {
				self.view.layoutIfNeeded()
			}
		}
	}
}

protocol NavigationBar: UIView {
	func setTitle(_ title: String)

	// MARK: - 返回按钮

	/// 设置返回按钮点击回调；传 `nil` 时隐藏返回按钮
	func setBackAction(_ action: (() -> Void)?)
	func setBackImage(_ image: String, style: NavigationButton.Style)
	/// 动态显示/隐藏返回按钮（如追踪过程中临时隐藏）
	func setBackButtonHidden(_ hidden: Bool)

	// MARK: - 右侧主按钮

	func setRightItem(
		image: UIImage?,
		style: NavigationButton.Style,
		action: (
			() -> Void
		)?
	)
	/// 更新右侧主按钮的着色
	func setRightItemTintColor(_ color: UIColor?)
	/// 动态显示/隐藏右侧主按钮
	func setRightItemHidden(_ hidden: Bool)

	// MARK: - 自动显隐

	/// 当前是否有可见内容（返回按钮 / 左右按钮 / 标题），用于驱动整个导航栏的自动显隐
	var hasVisibleContent: Bool { get }
	/// 内容变化回调，外部据此自动显示/隐藏整个导航栏
	var onContentChanged: (() -> Void)? { get set }
}

extension NavigationBar {
	func setRightItem(
		image: String,
		style: NavigationButton.Style,
		action: (
			() -> Void
		)?
	) {
		setRightItem(image: UIImage(named: image), style: style, action: action)
	}
}

@available(iOS 26.0, *)
class BaseNavigationBar_iOS26: UIView, NavigationBar {
	weak var navigationItem: UINavigationItem? {
		didSet { applyBackButton() }
	}
	var onContentChanged: (() -> Void)?
	var hasVisibleContent: Bool {
		guard let navigationItem else { return false }
		let hasTitle = !(navigationItem.title ?? "").isEmpty
		let hasBack = !navigationItem.hidesBackButton
		let hasLeft = navigationItem.leftBarButtonItem != nil
		let hasRight = navigationItem.rightBarButtonItem.map { !$0.isHidden } ?? false
		return hasTitle || hasBack || hasLeft || hasRight
	}
	/// 自定义标题 label，让 iOS 26 系统导航栏标题字体与 iOS<26 自定义栏保持一致
	private lazy var titleLabel: UILabel = {
		let label = UILabel()
		label.font = .bud.heavyAvenir(size: 16)
		label.textColor = .black
		label.textAlignment = .center
		return label
	}()
	func setTitle(_ title: String) {
		titleLabel.text = title
		// 同时设置 title（语义/无障碍/hasVisibleContent）与 titleView（自定义字体）
		navigationItem?.title = title
		navigationItem?.titleView = title.isEmpty ? nil : titleLabel
		onContentChanged?()
	}
	private var onGoBack: (() -> Void)?
	private var onRightItemTapped: (() -> Void)?
	private var backButtonHidden = false
	func setBackAction(_ action: (() -> Void)?) {
		self.onGoBack = action
		// 传 nil 表示该页无返回按钮
		self.backButtonHidden = (action == nil)
		applyBackButton()
	}
	/// 统一维护 backAction 与 hidesBackButton：
	/// 非 nil 的 backAction 会让系统持续显示返回按钮，单设 hidesBackButton 无法隐藏，
	/// 因此隐藏时必须同时清空 backAction。
	private func applyBackButton() {
		guard let navigationItem else { return }
		if backButtonHidden || onGoBack == nil {
			navigationItem.backAction = nil
			navigationItem.hidesBackButton = true
		} else {
			// 系统会忽略 backBarButtonItem 的 target/action，需用 backAction 才能拦截返回
			navigationItem.backAction = UIAction { [weak self] _ in
				self?.onGoBack?()
			}
			navigationItem.hidesBackButton = false
		}
		onContentChanged?()
	}
	func setBackImage(_ image: String, style: NavigationButton.Style) {
//		if let item = navigationItem?.backBarButtonItem {
//			item.image = .init(named: image)
//			return
//		}
//		navigationItem?.backBarButtonItem = .init(
//			image: UIImage(named: image),
//			style: .prominent,
//			target: self,
//			action: #selector(handleGoBack)
//		)
	}
	func setBackButtonHidden(_ hidden: Bool) {
		self.backButtonHidden = hidden
		applyBackButton()
	}
	func setRightItem(
		image: UIImage?,
		style: NavigationButton.Style,
		action: (
			() -> Void
		)?
	) {
		self.onRightItemTapped = action
		self.navigationItem?.rightBarButtonItem = .init(
			image: image,
			style: style == .plain ? .plain : .prominent,
			target: self,
			action: #selector(rightItemAction)
		)
		onContentChanged?()
	}
	func setRightItemTintColor(_ color: UIColor?) {
		navigationItem?.rightBarButtonItem?.tintColor = color
	}
	func setRightItemHidden(_ hidden: Bool) {
		navigationItem?.rightBarButtonItem?.isHidden = hidden
		onContentChanged?()
	}
	@objc private func rightItemAction() {
		onRightItemTapped?()
	}

	@objc private func handleGoBack() {
		onGoBack?()
	}
}
