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
	/// 播放结束后延迟切换到整轨迹镜头，可在重播或 seek 时取消
	private var endCameraFocusTask: Task<Void, Never>?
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
	/// 播放中的沉浸状态；暂停、结束和初次进场时始终为 false
	private var controlsHidden = false
	private static let controlsAnimationDuration: TimeInterval = 0.25
	private static let endCameraFocusDelay: Duration = .seconds(1)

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

	private lazy var immersiveTapGesture: UITapGestureRecognizer = {
		let gesture = UITapGestureRecognizer(target: self, action: #selector(handleImmersiveTap))
		gesture.cancelsTouchesInView = false
		gesture.delegate = self
		return gesture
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

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		setControlsHidden(controlsHidden, animated: false)
	}

	override func viewWillDisappear(_ animated: Bool) {
		super.viewWillDisappear(animated)
		// iOS 26 使用共享系统导航栏，离开页面前恢复，避免透明度影响其他控制器
		setNavigationChromeHidden(false)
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
		view.addGestureRecognizer(immersiveTapGesture)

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
			dismissSpeedMenu()
			mapView.showEndMarker()
			controlBar.setState(.ended)
			setControlsHidden(false, animated: true)
			scheduleEndCameraFocus()
		}
		self.engine = engine

		mapView.playIntro { [weak self] in
			guard let self else { return }
			self.engine?.play()
			controlBar.setState(.playing)
			setControlsHidden(true, animated: true)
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

	/// 左侧图标：结束态→重播，播放中→暂停，暂停中→继续
	private func handleTransportTapped() {
		guard let engine, !isPreparingReplay else { return }
		if engine.isFinished {
			cancelEndCameraFocus()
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
			setControlsHidden(false, animated: true)
		} else {
			engine.play()
			controlBar.setState(.playing)
		}
	}

	/// 拖动进度条：实时跳转，地图/圆点/HUD/已走线随之更新
	private func handleSeek(_ progress: Double) {
		guard let engine else { return }
		cancelEndCameraFocus()
		engine.seek(toProgress: progress)
		if engine.isFinished {
			controlBar.setState(.ended)
			setControlsHidden(false, animated: true)
		} else if !engine.isPlaying {
			controlBar.setState(.paused)
			setControlsHidden(false, animated: true)
		}
	}

	@objc private func handleImmersiveTap() {
		guard engine?.isPlaying == true, !isPreparingReplay else { return }
		setControlsHidden(!controlsHidden, animated: true)
	}

	private func handleRecenterTapped() {
		recenterButton.isHidden = true
		mapView.recenter { [weak self] didRecenter in
			guard let self else { return }
			isFollowing = didRecenter
			recenterButton.isHidden = didRecenter
		}
	}

	private func scheduleEndCameraFocus() {
		cancelEndCameraFocus()
		endCameraFocusTask = Task { @MainActor [weak self] in
			do {
				try await Task.sleep(for: Self.endCameraFocusDelay)
			} catch {
				return
			}
			guard let self else { return }
			endCameraFocusTask = nil
			guard engine?.isFinished == true, !isPreparingReplay else { return }
			mapView.focusEntireTrack { [weak self] didFocus in
				guard let self, !isPreparingReplay else { return }
				isFollowing = didFocus
				recenterButton.isHidden = didFocus
			}
		}
	}

	private func cancelEndCameraFocus() {
		endCameraFocusTask?.cancel()
		endCameraFocusTask = nil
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

	// MARK: - Immersive Mode

	private var navigationChromeView: UIView? {
		if #available(iOS 26.0, *), let navigationBar = navigationController?.navigationBar {
			return navigationBar
		}
		return navBar
	}

	private var hideableControlViews: [UIView] {
		[controlBar, recenterButton]
	}

	private func setControlsHidden(_ hidden: Bool, animated: Bool) {
		controlsHidden = hidden
		if hidden {
			dismissSpeedMenu()
		}

		controlBar.isUserInteractionEnabled = !hidden
		recenterButton.isUserInteractionEnabled = !hidden
		hideableControlViews.forEach { $0.accessibilityElementsHidden = hidden }

		let animations = { [weak self] in
			guard let self else { return }
			let alpha: CGFloat = hidden ? 0 : 1
			hideableControlViews.forEach { $0.alpha = alpha }
			setNavigationChromeHidden(hidden)
		}
		guard animated else {
			animations()
			return
		}
		UIView.animate(
			withDuration: Self.controlsAnimationDuration,
			delay: 0,
			options: [.beginFromCurrentState, .curveEaseInOut],
			animations: animations
		)
	}

	private func setNavigationChromeHidden(_ hidden: Bool) {
		navigationChromeView?.alpha = hidden ? 0 : 1
		navigationChromeView?.isUserInteractionEnabled = !hidden
		navigationChromeView?.accessibilityElementsHidden = hidden
	}
}

// MARK: - UIGestureRecognizerDelegate

extension TrackPlaybackViewController: UIGestureRecognizerDelegate {
	func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
		guard gestureRecognizer === immersiveTapGesture,
			engine?.isPlaying == true,
			!isPreparingReplay,
			let touchedView = touch.view else {
			return false
		}
		let interactiveViews = [
			controlBar,
			recenterButton,
			navBar,
			speedMenu,
			speedMenuBackdrop,
		].compactMap { $0 }
		return !interactiveViews.contains { touchedView.isDescendant(of: $0) }
	}

	func gestureRecognizer(
		_ gestureRecognizer: UIGestureRecognizer,
		shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
	) -> Bool {
		gestureRecognizer === immersiveTapGesture || otherGestureRecognizer === immersiveTapGesture
	}
}
