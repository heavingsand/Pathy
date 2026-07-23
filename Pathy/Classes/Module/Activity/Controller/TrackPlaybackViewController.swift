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

	/// 轨迹动画驱动器（数据+地图就绪后创建）
	private var engine: TrackPlaybackEngine?
	/// 是否已启动过播放（避免 data / mapLoaded 双回调重复启动）
	private var playbackStarted = false
	/// 地图图层与播放相机是否已完成首次准备
	private var playbackPrepared = false
	/// 是否正在从结束镜头过渡到重播镜头
	private var isPreparingReplay = false
	/// 上一次应用的播放视口，避免重复布局时反复计算相机
	private var playbackViewport: TrackPlaybackMapView.PlaybackViewport?

	/// 当前倍速（1...5，默认 1x）
	private var speedMultiplier = 1
	/// HUD 副数据（速度/海拔/距离）是否显示，默认显示
	private var showStats = true
	/// 是否处于锁定视角（手势解除 → false，Recenter → true）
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
		$0.onSeek = { [weak self] progress in self?.handleSeek(progress) }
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

#if DEBUG
	private lazy var pitchDebugButton: UIButton = {
		var config = UIButton.Configuration.filled()
		config.image = UIImage(systemName: "slider.horizontal.3")
		config.title = "Pitch \(Int(mapView.debugPlaybackPitch))°"
		config.imagePadding = 6
		config.baseForegroundColor = .black
		config.background.backgroundColor = .white
		config.background.cornerRadius = 16
		config.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 12)
		let button = UIButton(configuration: config)
		button.addTarget(self, action: #selector(togglePitchDebugPanel), for: .touchUpInside)
		return button
	}()

	private lazy var pitchDebugPanel = UIView().then {
		$0.backgroundColor = .white
		$0.layer.cornerRadius = 12
		$0.layer.shadowColor = UIColor.black.cgColor
		$0.layer.shadowOpacity = 0.18
		$0.layer.shadowRadius = 8
		$0.layer.shadowOffset = CGSize(width: 0, height: 2)
		$0.isHidden = true
	}

	private lazy var pitchDebugLabel = UILabel().then {
		$0.text = "Playback Pitch: \(Int(mapView.debugPlaybackPitch))°"
		$0.font = .bud.medium(size: 14)
		$0.textColor = .black
	}

	private lazy var pitchDebugSlider = UISlider().then {
		$0.minimumValue = 60
		$0.maximumValue = 85
		$0.value = Float(mapView.debugPlaybackPitch)
		$0.isContinuous = true
		$0.addTarget(self, action: #selector(handlePitchDebugChanged(_:)), for: .valueChanged)
	}
#endif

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

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		updatePlaybackViewportIfNeeded()
	}

	override func viewWillTransition(
		to size: CGSize,
		with coordinator: any UIViewControllerTransitionCoordinator
	) {
		super.viewWillTransition(to: size, with: coordinator)
		coordinator.animate(alongsideTransition: nil) { [weak self] _ in
			guard let self else { return }
			view.layoutIfNeeded()
			updatePlaybackViewportIfNeeded()
		}
	}

	override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
		UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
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
#if DEBUG
		view.addSubview(pitchDebugPanel)
		pitchDebugPanel.addSubview(pitchDebugLabel)
		pitchDebugPanel.addSubview(pitchDebugSlider)
		view.addSubview(pitchDebugButton)
#endif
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
#if DEBUG
		pitchDebugButton.snp.makeConstraints { make in
			make.leading.equalTo(controlBar.snp.leading)
			make.bottom.equalTo(controlBar.snp.top).offset(-21)
		}
		pitchDebugPanel.snp.makeConstraints { make in
			make.leading.equalTo(pitchDebugButton)
			make.bottom.equalTo(pitchDebugButton.snp.top).offset(-8)
			make.width.equalTo(240)
			make.height.equalTo(78)
		}
		pitchDebugLabel.snp.makeConstraints { make in
			make.top.leading.trailing.equalToSuperview().inset(12)
		}
		pitchDebugSlider.snp.makeConstraints { make in
			make.leading.trailing.equalToSuperview().inset(12)
			make.top.equalTo(pitchDebugLabel.snp.bottom).offset(4)
			make.bottom.equalToSuperview().offset(-8)
		}
#endif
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
			self?.startPlaybackIfReady()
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
				startPlaybackIfReady()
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

	/// 数据 + 地图均就绪时：准备回放几何 → 进场抬相机 → 自动开始绘制
	private func startPlaybackIfReady() {
		guard let viewModel, mapView.isMapLoaded, !playbackStarted else { return }
		playbackStarted = true

		view.layoutIfNeeded()
		guard let viewport = makePlaybackViewport() else {
			playbackStarted = false
			return
		}
		mapView.preparePlayback(
			segments: viewModel.clSegments,
			viewport: viewport
		)
		playbackViewport = viewport
		playbackPrepared = true

		let engine = TrackPlaybackEngine(
			segments: viewModel.clSegments,
			realDuration: viewModel.activity.duration,
			useMiles: viewModel.useMiles
		)
		engine.setMultiplier(speedMultiplier)
		engine.onFrame = { [weak self] frame in
			guard let self else { return }
			mapView.renderPlayback(
				segmentIndex: frame.segmentIndex, distanceIntoSegment: frame.distanceIntoSegment)
			hudView.updateValues(speed: frame.speed, elevation: frame.elevation, distance: frame.distance)
			controlBar.setProgress(frame.progress)
		}
		engine.onFinished = { [weak self] in
			guard let self else { return }
			isFollowing = true
			recenterButton.isHidden = true
			mapView.showEndMarker()
			mapView.focusEntireTrack()
			controlBar.setState(.ended)
		}
		self.engine = engine

		mapView.playIntro { [weak self] in
			guard let self else { return }
			self.engine?.play()
			controlBar.setState(.playing)
		}
	}

	private func makePlaybackViewport() -> TrackPlaybackMapView.PlaybackViewport? {
		let startPoint = CGPoint(
			x: view.bounds.midX,
			y: controlBar.frame.minY - 120
		)
		let horizontalInset: CGFloat = 16
		let contentTop = hudView.frame.maxY
		let contentBottom = controlBar.frame.minY
		let focusPoint = CGPoint(
			x: view.bounds.midX,
			y: (contentTop + contentBottom) / 2
		)
		let contentFrame = CGRect(
			x: view.bounds.minX + horizontalInset,
			y: contentTop,
			width: view.bounds.width - horizontalInset * 2,
			height: contentBottom - contentTop
		)
		guard view.bounds.width > 0,
			view.bounds.height > 0,
			contentFrame.width > 0,
			contentFrame.height > 0,
			contentFrame.contains(startPoint),
			contentFrame.contains(focusPoint) else {
			return nil
		}
		return TrackPlaybackMapView.PlaybackViewport(
			size: view.bounds.size,
			startPoint: startPoint,
			focusPoint: focusPoint,
			contentFrame: contentFrame
		)
	}

	private func updatePlaybackViewportIfNeeded() {
		guard playbackPrepared,
			let viewport = makePlaybackViewport(),
			viewport != playbackViewport else {
			return
		}
		playbackViewport = viewport
		mapView.updatePlaybackViewport(viewport, shouldApplyCamera: isFollowing)
	}

	// MARK: - Actions

#if DEBUG
	@objc private func togglePitchDebugPanel() {
		pitchDebugPanel.isHidden.toggle()
	}

	@objc private func handlePitchDebugChanged(_ slider: UISlider) {
		let pitch = CGFloat(round(slider.value))
		slider.value = Float(pitch)
		updatePitchDebugText(pitch)
		guard pitch != mapView.debugPlaybackPitch, let playbackViewport else { return }
		isFollowing = true
		recenterButton.isHidden = true
		mapView.updateDebugPlaybackPitch(
			pitch,
			viewport: playbackViewport,
			shouldApplyCamera: true
		)
	}

	private func updatePitchDebugText(_ pitch: CGFloat) {
		pitchDebugLabel.text = "Playback Pitch: \(Int(pitch))°"
		var config = pitchDebugButton.configuration
		config?.title = "Pitch \(Int(pitch))°"
		pitchDebugButton.configuration = config
	}
#endif

	/// 左侧图标：结束态→重播，播放中→暂停，暂停中→继续
	private func handleTransportTapped() {
		guard let engine, !isPreparingReplay else { return }
		if engine.isFinished {
			isFollowing = true
			recenterButton.isHidden = true
			isPreparingReplay = true
			controlBar.setProgress(0)
			mapView.resetForReplay { [weak self] in
				guard let self else { return }
				isPreparingReplay = false
				self.engine?.replay()
				controlBar.setState(.playing)
			}
		} else if engine.isPlaying {
			engine.pause()
			controlBar.setState(.paused)
		} else {
			engine.play()
			controlBar.setState(.playing)
		}
	}

	/// 拖动进度条：实时跳转，地图/圆点/HUD/已走线随之更新
	private func handleSeek(_ progress: Double) {
		guard let engine else { return }
		engine.seek(toProgress: progress)
		if engine.isFinished {
			controlBar.setState(.ended)
		} else if !engine.isPlaying {
			controlBar.setState(.paused)
		}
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
			engine?.setMultiplier(value)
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
