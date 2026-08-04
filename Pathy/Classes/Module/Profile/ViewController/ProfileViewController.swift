//
//  ProfileViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import Combine
import Defaults
import UIKit

class ProfileViewController: BUDViewController {
	// MARK: - Views

	// MARK: - Private

	private lazy var subscriptionView = ProfileSubscriptionView()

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
				ProfileItemCell.self,
				forCellWithReuseIdentifier: ProfileItemCell.identifier
			)
		collectionView
			.register(
				ProfileLifetimeCell.self,
				forCellWithReuseIdentifier: ProfileLifetimeCell.identifier
			)
		collectionView
			.register(
				ProfileSectionHeaderCell.self,
				forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
				withReuseIdentifier: ProfileSectionHeaderCell.identifier
			)
		return collectionView
	}()

	// MARK: - Public

	// MARK: - Properties

	// MARK: - Private
	private typealias DataSource = UICollectionViewDiffableDataSource<
		ProfileItemGroup, ProfileItem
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

	/// 生涯累计统计（nil 时三宫格显示 0）
	private var lifetimeStats: LifetimeStats?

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
		setNavigationBackground(.white)
		navBar.setTitle("Profile")
		navBar.setBackButtonHidden(true)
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
		fetchLifetimeStats()

		NotificationCenter.default.publisher(for: .subscriptionStatusDidChange)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.updateSubscriptionUI()
			}
			.store(in: &cancellables)

		// 行程增删后累计统计变化，重新拉取
		NotificationCenter.default.publisher(for: .activityRecordsDidChange)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.fetchLifetimeStats()
			}
			.store(in: &cancellables)

		// 单位变更：Units 行文案与里程换算都要刷新
		NotificationCenter.default.publisher(for: .speedUnitDidChange)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] _ in
				self?.applySnapshot()
				self?.refreshLifetimeCell()
			}
			.store(in: &cancellables)
	}

	/// 拉取生涯累计统计（网络失败降级缓存；均失败保持 nil 显示 0）
	private func fetchLifetimeStats() {
		Task { [weak self] in
			// 非关键展示数据，失败静默（无缓存时三宫格显示 0）
			guard let res = try? await UserService.fetchUserInfo() else { return }
			guard let self else { return }
			lifetimeStats = LifetimeStats(
				distanceMeters: res.totalDistance ?? 0,
				timeSeconds: res.totalTime ?? 0,
				trips: res.totalTrips ?? 0
			)
			refreshLifetimeCell()
		}
	}

	/// 数据就绪后重配 Lifetime cell（item 标识未变，需显式 reconfigure）
	private func refreshLifetimeCell() {
		var snapshot = dataSource.snapshot()
		guard snapshot.sectionIdentifiers.contains(.lifetime) else { return }
		snapshot.reconfigureItems(snapshot.itemIdentifiers(inSection: .lifetime))
		dataSource.apply(snapshot, animatingDifferences: false)
	}

	/// 弹出单位选择弹窗（样式与首页日历选择器一致），点选即生效并关闭
	private func presentUnitsPicker() {
		let current: SpeedUnit = Defaults[.user]?.speedUnit != .kmh ? .mph : .kmh
		let picker = UnitsPickerSheetController(current: current)
		picker.onSelect = { unit in
			guard unit != current else { return }
			Task { await UserService.updateSpeedUnit(unit) }
		}

		// 呈现前按控制器自适应高度设置好 sheet detent
		if let sheet = picker.sheetPresentationController {
			let height = picker.view.systemLayoutSizeFitting(
				CGSize(
					width: view.bounds.width,
					height: UIView.layoutFittingCompressedSize.height
				),
				withHorizontalFittingPriority: .required,
				verticalFittingPriority: .fittingSizeLevel
			).height
			sheet.detents = [.custom { _ in height }]
			sheet.preferredCornerRadius = 20
			sheet.prefersGrabberVisible = false
		}

		present(picker, animated: true)
	}

	/// 按订阅态刷新横幅与列表顶部留白（未订阅 12 / 订阅态 0）
	private func updateSubscriptionUI() {
		let info = SubscriptionManager.shared.subscriptionInfo
		subscriptionView.update(info: info)
		collectionView.contentInset.top = info == .notSubscribed ? 12 : 0
	}

	private func applySnapshot() {

		var snapshot = NSDiffableDataSourceSnapshot<ProfileItemGroup, ProfileItem>.init()

		snapshot.appendSections([
			.lifetime,
			.appearance,
			.supportAndFeedback,
			.legal,
		])

		snapshot.appendItems(ProfileItem.lifetime, toSection: .lifetime)
		snapshot.appendItems(ProfileItem.appearance, toSection: .appearance)
		snapshot
			.appendItems(ProfileItem.supportAndFeedback, toSection: .supportAndFeedback)
		snapshot.appendItems(
			ProfileItem.legal,
			toSection: .legal
		)

		//== == == == DEBUG == == == == ==
		#if DEBUG
			snapshot.appendSections([.debug])
			snapshot.appendItems(ProfileItem.debug, toSection: .debug)
		#endif
		//== == == == DEBUG == == == == ==
		sectionCount = snapshot.sectionIdentifiers.count
		dataSource.apply(snapshot, animatingDifferences: false)
	}
}

extension ProfileViewController {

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
			[weak self]
			collectionView,
			indexPath,
			itemIdentifier in
			if itemIdentifier.type == .lifetime {
				let cell =
					collectionView.dequeueReusableCell(
						withReuseIdentifier: ProfileLifetimeCell.identifier,
						for: indexPath
					) as? ProfileLifetimeCell ?? .init()
				cell.configure(
					stats: self?.lifetimeStats,
					useMiles: Defaults[.user]?.speedUnit != .kmh
				)
				return cell
			}
			let cell =
				collectionView.dequeueReusableCell(
					withReuseIdentifier: ProfileItemCell.identifier,
					for: indexPath
				) as? ProfileItemCell ?? .init()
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
						withReuseIdentifier: ProfileSectionHeaderCell.identifier,
						for: indexPath
					) as? ProfileSectionHeaderCell) ?? .init()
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
 extension ProfileViewController: UICollectionViewDelegate {

	 func collectionView(
		 _ collectionView: UICollectionView,
		 didSelectItemAt indexPath: IndexPath
	 ) {
		 guard let itemType = dataSource.itemIdentifier(for: indexPath)?.type else {
			 return
		 }
		 switch itemType {
		 case .lifetime:
			 break
		 case .units:
			 presentUnitsPicker()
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
		 case .copyTDDeviceID:
			 #if DEBUG
			 copyTDDeviceID()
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
		 case .debugMockHeatmapTracks:
			 #if DEBUG
			 toggleMockHeatmapTracks()
			 #else
			 break
			 #endif
		 case .debugAnalysisService:
			 #if DEBUG
			 toggleAnalysisServiceDebug()
			 #else
			 break
			 #endif
		 // == DEBUG ==
		 }
	 }
 }

// MARK: - Debug

#if DEBUG
extension ProfileViewController {

	/// 复制当前用户 id 到剪贴板
	private func copyUID() {
		guard let uid = Defaults[.user]?.id, !uid.isEmpty else {
			HUD.showMessage("未登录，无用户 id")
			return
		}
		UIPasteboard.general.string = uid
		HUD.showMessage("已复制：\(uid)")
	}

	/// 复制数数 SDK 设备 ID（#device_id）到剪贴板
	private func copyTDDeviceID() {
		let deviceID = TDService.shared.sdkDeviceID
		guard !deviceID.isEmpty else {
			HUD.showMessage("设备 id 为空")
			return
		}
		UIPasteboard.general.string = deviceID
		HUD.showMessage("已复制：\(deviceID)")
	}

	/// 切换保存 Activity 时是否使用 mock 轨迹（轨迹/时长/距离全部 mock）
	private func toggleMockActivitySave() {
		Defaults[.debugMockActivitySave].toggle()
		HUD.showMessage(
			Defaults[.debugMockActivitySave] ? "Mock 保存轨迹：开" : "Mock 保存轨迹：关"
		)
		applySnapshot()
	}

	/// 切换 Map 页热力图是否用 mock 的 100 条轨迹（重开 Map 页生效）
	private func toggleMockHeatmapTracks() {
		Defaults[.debugMockHeatmapTracks].toggle()
		HUD.showMessage(
			Defaults[.debugMockHeatmapTracks] ? "Mock 热力轨迹：开" : "Mock 热力轨迹：关"
		)
		applySnapshot()
	}

	/// 切换数数埋点 DEBUG 模式（SDK 启动时读取，重启 App 生效）
	private func toggleAnalysisServiceDebug() {
		Defaults[.analysisServiceDebug].toggle()
		HUD.showMessage(
			Defaults[.analysisServiceDebug]
				? "数数埋点 DEBUG：开（重启生效）" : "数数埋点 DEBUG：关（重启生效）"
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
