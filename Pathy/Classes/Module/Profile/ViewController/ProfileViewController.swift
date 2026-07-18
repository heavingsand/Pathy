//
//  SettingsViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import Combine
import Defaults
import UIKit

class SettingsViewController: BUDViewController {
	// MARK: - Views

	// MARK: - Private

	private lazy var subscriptionView = SettingSubscriptionView()

	private lazy var collectionView: UICollectionView = {
		let collectionView = UICollectionView(
			frame: .zero,
			collectionViewLayout: createLayout()
		)
		collectionView.backgroundColor = .clear
		collectionView.showsVerticalScrollIndicator = false

		collectionView.delegate = self

		collectionView
			.register(
				SettingItemCell.self,
				forCellWithReuseIdentifier: SettingItemCell.identifier
			)
		collectionView
			.register(
				SettingSectionHeaderCell.self,
				forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
				withReuseIdentifier: SettingSectionHeaderCell.identifier
			)
		return collectionView
	}()

	// MARK: - Public

	// MARK: - Properties

	// MARK: - Private
	private typealias DataSource = UICollectionViewDiffableDataSource<
		SettingItemGroup, SettingItem
	>

	private lazy var dataSource = makeDataSource()

	private lazy var cancellables = Set<AnyCancellable>()
	private var sectionCount = 0
	private nonisolated enum Section: Hashable, Sendable {
		case main
	}

	private lazy var navToken = AsyncToken()
	private lazy var paywallToken = AsyncToken()
	private lazy var deleteAccountToken = AsyncToken()
	private lazy var logoutToken = AsyncToken()

	// MARK: - Public

	// MARK: - Life cycles
	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		// 退订发生在 App 外（App Store 订阅设置）且无交易事件，回到页面时主动刷新
		Task { await SubscriptionManager.shared.refreshSubscriptionInfo() }
	}

	// MARK: - Private
	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}
	private func addSubviews() {
		view.addSubview(subscriptionView)
		view.addSubview(collectionView)
	}
	private func layoutSubviews() {
		subscriptionView.snp.makeConstraints { make in
			make.top.equalTo(safeAreaLayoutGuide).offset(10)
			make.left.right.equalTo(safeAreaLayoutGuide)
		}
		collectionView.snp.makeConstraints { make in
			make.top.equalTo(subscriptionView.snp.bottom).offset(5)
			make.left.right.equalTo(safeAreaLayoutGuide)
			make.bottom.equalToSuperview()
		}
	}
	private func configure() {
		navBar.setBackImage("icon-nav-close", style: .plain)
		setNavigationBackground(.white)
		navBar.setTitle("Settings")
		applySnapshot()
		if #available(iOS 26.0, *) {
			collectionView.topEdgeEffect.style = .hard
			collectionView.bottomEdgeEffect.style = .soft
		}
		subscriptionView.onTap = { [weak self] in
			guard let self else { return }
			paywallToken.performOnMain { [weak self] in
				guard let self else { return }
				await view.window?.bud.router?.open(route: .paywall)
			}
		}
		updateSubscriptionUI()

		NotificationCenter.default.publisher(for: .subscriptionStatusDidChange)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.updateSubscriptionUI()
			}
			.store(in: &cancellables)
	}

	/// 按订阅态刷新横幅与列表顶部留白（未订阅 12 / 订阅态 0）
	private func updateSubscriptionUI() {
		let info = SubscriptionManager.shared.subscriptionInfo
		subscriptionView.update(info: info)
		collectionView.contentInset.top = info == .notSubscribed ? 12 : 0
	}

	private func applySnapshot() {

		var snapshot = NSDiffableDataSourceSnapshot<SettingItemGroup, SettingItem>.init()
	
		snapshot.appendSections([
			.supportAndFeedback,
			.legal,
		])
		
		snapshot
			.appendItems(SettingItem.supportAndFeedback, toSection: .supportAndFeedback)
		snapshot.appendItems(
			SettingItem.legal,
			toSection: .legal
		)

		//== == == == DEBUG == == == == ==
		#if DEBUG
			snapshot.appendSections([.debug])
			snapshot.appendItems(SettingItem.debug, toSection: .debug)
		#endif
		//== == == == DEBUG == == == == ==
		sectionCount = snapshot.sectionIdentifiers.count
		dataSource.apply(snapshot, animatingDifferences: false)
	}
}

extension SettingsViewController {

	private func createLayout() -> UICollectionViewLayout {
		let layout = UICollectionViewCompositionalLayout {
			sectionIndex,
			layoutEnvironment
				-> NSCollectionLayoutSection? in

			//
			// 为每个 item 创建不同高度的 layout item
			// 由于 compositional layout 会为每个 item 创建一个 group，我们需要根据 item 的索引来确定高度
			let itemHeight: CGFloat = 54
			let itemSize = NSCollectionLayoutSize(
				widthDimension: .fractionalWidth(1.0),
				heightDimension: .estimated(itemHeight)
			)
			let item = NSCollectionLayoutItem(layoutSize: itemSize)

			// 创建组大小
			let groupSize = NSCollectionLayoutSize(
				widthDimension: .fractionalWidth(1.0),
				heightDimension: .estimated(itemHeight)
			)

			let group = NSCollectionLayoutGroup.horizontal(
				layoutSize: groupSize,
				subitems: [item]
			)

			// 创建段落
			let section = NSCollectionLayoutSection(group: group)
			section.interGroupSpacing = 0.6  // 组之间的细线
			section.contentInsets = NSDirectionalEdgeInsets(
				top: 0,
				leading: 15,
				bottom: 0,
				trailing: 15
			)

			// 获取当前 section 的类型
			// 为所有 section 添加标题 header
			// 当 section 为 subscriptionWinback 时，header 高度为 0
			let headerSize = NSCollectionLayoutSize(
				widthDimension: .fractionalWidth(1.0),
				heightDimension: .estimated(44)
			)
			let header = NSCollectionLayoutBoundarySupplementaryItem(
				layoutSize: headerSize,
				elementKind: UICollectionView.elementKindSectionHeader,
				alignment: .top
			)
			section.boundarySupplementaryItems = [header]
			return section
		}

		return layout
	}

	private func makeDataSource() -> DataSource {
		let ds = DataSource(
			collectionView: collectionView
		) {
			collectionView,
			indexPath,
			itemIdentifier in
			let cell =
				collectionView.dequeueReusableCell(
					withReuseIdentifier: SettingItemCell.identifier,
					for: indexPath
				) as? SettingItemCell ?? .init()
			cell.configure(
				with: itemIdentifier
			)
			return cell
		}
		ds.supplementaryViewProvider = {
			[weak self]
			collectionView,
			elementKind,
			indexPath in
			guard let self else { return UICollectionReusableView() }
			switch elementKind {
			case UICollectionView.elementKindSectionHeader:
				let header =
					(collectionView.dequeueReusableSupplementaryView(
						ofKind: elementKind,
						withReuseIdentifier: SettingSectionHeaderCell.identifier,
						for: indexPath
					) as? SettingSectionHeaderCell) ?? .init()
				if indexPath.section
					< self.dataSource.snapshot().sectionIdentifiers.count
				{
					let section = self.dataSource.snapshot().sectionIdentifiers[
						indexPath.section
					]
					header.configure(with: section.title)
				}
				return header
			default:
				return UICollectionReusableView()
			}
		}

		return ds
	}

}

	// MARK: - UICollectionViewDelegate
 extension SettingsViewController: UICollectionViewDelegate {

	 func collectionView(
		 _ collectionView: UICollectionView,
		 didSelectItemAt indexPath: IndexPath
	 ) {
		 guard let itemType = dataSource.itemIdentifier(for: indexPath)?.type else {
			 return
		 }
		 switch itemType {
		 case .supportEmail:
			 navToken.performOnMain { [weak self] in
				 guard let self else { return }
				 await view.window?.bud.router?.open(route: .supportEmail)
			 }
		 case .termOfService:
			 navToken.performOnMain { [weak self] in
				 guard let self else { return }
				 await view.window?.bud.router?.open(route: .termOfService)
			 }
		 case .privacyPolicy:
			 navToken.performOnMain { [weak self] in
				 guard let self else { return }
				 await view.window?.bud.router?.open(route: .privacyPolicy)
			 }
		 case .joinDiscord:
			 navToken.performOnMain { [weak self] in
				 guard let self else { return }
				 if let url = URL(string: "https://discord.gg/yFmM9e8Gus") {
					 await view.window?.bud.router?.open(url: url)
				 }
			 }
			 
				 // == DEBUG ==
		 case .copyUID:
			 #if DEBUG
			 copyUID()
			 #else
			 break
			 #endif
		 case .debugActivityType:
			 #if DEBUG
			 presentDebugActivityTypePicker()
			 #else
			 break
			 #endif
		 case .debugMockActivitySave:
			 #if DEBUG
			 toggleMockActivitySave()
			 #else
			 break
			 #endif
		 // == DEBUG ==
		 }
	 }
 }

// MARK: - Debug

#if DEBUG
extension SettingsViewController {

	/// 复制当前用户 id 到剪贴板
	private func copyUID() {
		guard let uid = Defaults[.user]?.id, !uid.isEmpty else {
			HUD.showMessage("未登录，无用户 id")
			return
		}
		UIPasteboard.general.string = uid
		HUD.showMessage("已复制：\(uid)")
	}

	/// 切换保存 Activity 时是否使用 mock 轨迹（轨迹/时长/距离全部 mock）
	private func toggleMockActivitySave() {
		Defaults[.debugMockActivitySave].toggle()
		HUD.showMessage(
			Defaults[.debugMockActivitySave] ? "Mock 保存轨迹：开" : "Mock 保存轨迹：关"
		)
		applySnapshot()
	}

	/// 选择录制活动类型覆盖（nil = 跟随用户设置的载具类型映射）
	private func presentDebugActivityTypePicker() {
		let current = Defaults[.debugActivityTypeOverride]
		let alert = UIAlertController(
			title: "定位活动类型",
			message: "覆盖录制时的 ActivityType；跟随用户设置时按载具映射（Car/Motorbike → Driving）",
			preferredStyle: .actionSheet
		)
		alert.addAction(
			UIAlertAction(
				title: (current == nil ? "✓ " : "") + "跟随用户设置",
				style: .default
			) { [weak self] _ in
				Defaults[.debugActivityTypeOverride] = nil
				self?.applySnapshot()
			}
		)
		let types: [ActivityType] = [.walking, .running, .cycling, .driving, .other]
		for type in types {
			alert.addAction(
				UIAlertAction(
					title: (current == type.rawValue ? "✓ " : "") + type.displayName,
					style: .default
				) { [weak self] _ in
					Defaults[.debugActivityTypeOverride] = type.rawValue
					self?.applySnapshot()
				}
			)
		}
		alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
		alert.popoverPresentationController?.sourceView = view
		present(alert, animated: true)
	}
}
#endif
