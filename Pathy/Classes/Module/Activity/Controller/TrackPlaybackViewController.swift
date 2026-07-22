//
//  TrackPlaybackViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import SnapKit
import UIKit

/// 轨迹回放页：全屏卫星地图静态展示轨迹 + 顶部渐变蒙层 + App 名 + 数据 HUD +
/// 底部进度条（含倍速气泡）+ Recenter 按钮。播放动画本身占位，本期只搭 UI 与非播放交互。
final class TrackPlaybackViewController: BUDViewController {

	// MARK: - Properties

	private let activityId: String
	/// 详情页透传的活动数据（含已解码的 clSegments）；deeplink 无 ctx 时为 nil，按 id 兜底拉取
	private var viewModel: ActivityDetailViewModel?

	/// 当前倍速（1...5，默认 1x）；对播放总时长的映射随播放实现
	private var speedMultiplier = 1
	/// HUD 副数据（速度/海拔/距离）是否显示，默认显示
	private var showStats = true
	/// 是否自动跟随（手势解除 → false，Recenter → true）
	private var isFollowing = true

	// 倍速气泡浮层（展示时非 nil）
	private var speedMenu: TrackPlaybackSpeedMenuView?
	private var speedMenuBackdrop: UIView?

	// MARK: - Subviews

	private lazy var mapView = TrackPlaybackMapView()

	private lazy var gradientOverlay = GradientView(
		colors: [UIColor.black.withAlphaComponent(0.8), .clear],
		direction: .vertical,
		locations: [0.25, 1.0]
	).then {
		$0.isUserInteractionEnabled = false
	}

	private lazy var appNameLabel = UILabel().then {
		$0.text = "Pathy"
		$0.font = .bud.dmSansBold(size: 24)
		$0.textColor = .white
		$0.textAlignment = .center
	}

	private lazy var hudView = TrackPlaybackHUDView()

	private lazy var controlBar = TrackPlaybackControlBarView().then {
		$0.onTransport = { [weak self] in self?.handleTransportTapped() }
		$0.onSpeedTapped = { [weak self] in self?.handleSpeedTapped() }
		// onSeek 本期不接播放
	}

	private lazy var recenterButton: UIButton = {
		var config = UIButton.Configuration.plain()
		config.image = UIImage(named: "activity-track-recenter")
		config.title = "Recenter"
		config.imagePadding = 4
		config.baseForegroundColor = .black
		config.background.backgroundColor = .white
		config.background.cornerRadius = 18
		config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 14)
		config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
			var outgoing = incoming
			outgoing.font = .bud.medium(size: 14)
			return outgoing
		}
		let button = UIButton(configuration: config)
		button.layer.shadowColor = UIColor.black.cgColor
		button.layer.shadowOpacity = 0.15
		button.layer.shadowRadius = 8
		button.layer.shadowOffset = CGSize(width: 0, height: 2)
		button.isHidden = true
		button.addAction(UIAction { [weak self] _ in self?.handleRecenterTapped() }, for: .touchUpInside)
		return button
	}()

	// MARK: - Initialization

	init(activityId: String, viewModel: ActivityDetailViewModel?) {
		self.activityId = activityId
		self.viewModel = viewModel
		super.init(nibName: nil, bundle: nil)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
		loadTrackIfNeeded()
	}

	/// 左上关闭：返回详情页
	override func handleBack() {
		navigationController?.popViewController(animated: true)
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	private func addSubviews() {
		// 地图垫底；其余浮层依次叠加；navBar 由基类保持在最上层
		view.insertSubview(mapView, at: 0)
		view.addSubview(gradientOverlay)
		view.addSubview(appNameLabel)
		view.addSubview(hudView)
		view.addSubview(controlBar)
		view.addSubview(recenterButton)
	}

	private func layoutSubviews() {
		mapView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		appNameLabel.snp.makeConstraints { make in
			make.top.equalTo(safeAreaLayoutGuide).offset(10)
			make.centerX.equalToSuperview()
		}
		hudView.snp.makeConstraints { make in
			make.top.equalTo(appNameLabel.snp.bottom).offset(10)
			make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(16)
		}
		// 蒙层：顶/左/右贴屏幕边，底部在 HUD 底部下方 70
		gradientOverlay.snp.makeConstraints { make in
			make.top.leading.trailing.equalToSuperview()
			make.bottom.equalTo(hudView.snp.bottom).offset(70)
		}
		controlBar.snp.makeConstraints { make in
			make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(16)
			make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-10)
		}
		recenterButton.snp.makeConstraints { make in
			make.trailing.equalTo(controlBar.snp.trailing)
			make.bottom.equalTo(controlBar.snp.top).offset(-21)
		}
	}

	private func configure() {
		view.backgroundColor = .black

		navBar.setBackImage("icon-nav-close", style: .bordered)
		navBar.setRightItems([
			NavBarItem(image: "activity-share", style: .bordered) { [weak self] in
				self?.showShareSheet()
			},
			NavBarItem(image: "activity-more", style: .bordered) { [weak self] in
				self?.presentStatsSheet()
			},
		])

		mapView.onMapLoaded = { [weak self] in
			self?.applyTrackToMap()
		}
		mapView.onFollowingInterrupted = { [weak self] in
			guard let self else { return }
			isFollowing = false
			recenterButton.isHidden = false
		}

		applyViewModel()
	}

	// MARK: - Data

	/// viewModel 已透传则直接用；缺失（deeplink 无 ctx）则按 id 拉取兜底
	private func loadTrackIfNeeded() {
		guard viewModel == nil else { return }
		Task { [weak self] in
			guard let self else { return }
			do {
				let viewModel = try await ActivityDetailViewModel.fetch(activityId: activityId)
				self.viewModel = viewModel
				applyViewModel()
				applyTrackToMap()
			} catch {
				BUDLog("Failed to fetch activity for playback: \(error)")
				HUD.showError("Failed to load. Please try again.")
				navigationController?.popViewController(animated: true)
			}
		}
	}

	/// 配置 HUD（标题 + 单位；数值本期占位）
	private func applyViewModel() {
		guard let viewModel else { return }
		hudView.configure(
			title: viewModel.title,
			speedUnit: viewModel.speedUnit,
			elevationUnit: viewModel.elevationUnit,
			distanceUnit: viewModel.distanceUnit
		)
		hudView.setStatsHidden(!showStats)
	}

	/// 地图加载完成且有数据时灌轨迹并取景
	private func applyTrackToMap() {
		guard let viewModel, mapView.isMapLoaded else { return }
		mapView.updateTrack(viewModel.clSegments)
		mapView.fitTrack(animated: false)
	}

	// MARK: - Actions

	private func handleTransportTapped() {
		// 播放推进本期占位，仅切换图标演示状态
		controlBar.setState(.playing)
	}

	private func handleRecenterTapped() {
		isFollowing = true
		recenterButton.isHidden = true
		mapView.recenter()
	}

	/// 分享：复用详情页分享弹窗，地图图由本页 Snapshotter 出图
	private func showShareSheet() {
		guard let viewModel else { return }
		let shareViewModel = ActivityShareViewModel(
			cardData: ShareCardData(
				segments: viewModel.clSegments,
				distance: viewModel.formattedDistance,
				duration: viewModel.formattedDuration,
				averageSpeed: viewModel.formattedAverageSpeed,
				topSpeed: viewModel.formattedTopSpeed,
				topSpeedValue: viewModel.topSpeedValue,
				speedUnit: viewModel.speedUnit,
				speedCurve: viewModel.speedSamples.map { CGPoint(x: $0.x, y: $0.y) }
			),
			mapImageProvider: { [weak self] size, edgePadding, completion in
				guard let self else {
					completion(nil)
					return
				}
				mapView.exportShareImage(size: size, edgePadding: edgePadding, completion: completion)
			}
		)
		present(ActivityShareViewController(viewModel: shareViewModel), animated: true)
	}

	/// 更多 → Show Stats 底部弹窗
	private func presentStatsSheet() {
		let controller = StatsSettingsSheetController(isOn: showStats)
		controller.onToggle = { [weak self] isOn in
			self?.showStats = isOn
			self?.hudView.setStatsHidden(!isOn)
		}
		present(controller, animated: false)
	}

	// MARK: - Speed Menu

	private func handleSpeedTapped() {
		if speedMenu != nil {
			dismissSpeedMenu()
			return
		}
		let backdrop = UIView().then {
			let tap = UITapGestureRecognizer(target: self, action: #selector(dismissSpeedMenu))
			$0.addGestureRecognizer(tap)
		}
		let menu = TrackPlaybackSpeedMenuView(current: speedMultiplier)
		menu.onSelect = { [weak self] value in
			guard let self else { return }
			speedMultiplier = value
			controlBar.setSpeedTitle("\(value)x")
			dismissSpeedMenu()
		}
		view.addSubview(backdrop)
		view.addSubview(menu)
		backdrop.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		menu.snp.makeConstraints { make in
			make.trailing.equalTo(controlBar.snp.trailing).offset(-8)
			make.bottom.equalTo(controlBar.snp.top).offset(-8)
		}
		speedMenu = menu
		speedMenuBackdrop = backdrop
	}

	@objc private func dismissSpeedMenu() {
		speedMenu?.removeFromSuperview()
		speedMenuBackdrop?.removeFromSuperview()
		speedMenu = nil
		speedMenuBackdrop = nil
	}
}
