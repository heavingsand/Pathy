//
//  VideoPlayerViewController.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import AVFoundation
import Photos
import UIKit
import SnapKit

/// 足迹视频播放器页：视频 + 回放同款进度条（播放/拖动/倍速）+ 底部 Save/Share
final class VideoPlayerViewController: BUDViewController {

	// MARK: - Properties

	private let record: TripVideoRecord
	private var videoURL: URL { VideoTaskStore.videoURL(for: record) }

	private let player: AVPlayer
	private var timeObserver: Any?
	private var endObserver: NSObjectProtocol?
	/// 当前倍速（暂停恢复播放时沿用）
	private var playbackRate: Float = 1
	private var photoAccessPopupController: UIViewController?

	// MARK: - Subviews

	/// "Your video" 白字黑描边（导航栏协议只收纯文本，标题叠加在导航栏上自绘）
	private lazy var strokedTitleLabel = UILabel().then {
		$0.attributedText = NSAttributedString(
			string: "Your video",
			attributes: [
				.font: UIFont.bud.heavy(size: 16),
				.foregroundColor: UIColor.white,
				.strokeColor: UIColor.black,
				// 负值 = 描边 + 填充
				.strokeWidth: -3.0,
			]
		)
	}

	private lazy var playerView = PlayerLayerView().then {
		$0.backgroundColor = .black
		// 铺满视图裁掉超出部分，避免比例不合时出现黑边
		$0.playerLayer.videoGravity = .resizeAspectFill
		$0.clipsToBounds = true
	}

	private lazy var controlBar = TrackPlaybackControlBarView().then { bar in
		bar.onTransport = { [weak self] in self?.handleTransportTapped() }
		bar.onSeek = { [weak self] progress in self?.handleSeek(progress) }
		bar.onSpeedTapped = { [weak self] in self?.handleSpeedTapped() }
	}

	private lazy var bottomBar = UIView().then {
		$0.backgroundColor = .white
	}

	private lazy var saveButton = UIButton.bud.create(
		using: .glass().normal({ style in
			style.title = "Save video"
			style.image = UIImage(named: "map-video-save")
			style.font = .bud.regular(size: 14)
			style.textColor = .black
			style.backgroundColor = UIColor(hexString: "#E6E6E6")
			style.cornerStyle = .capsule
			style.spacing = 6
		})
	).then {
		$0.bud.addAction { [weak self] _ in self?.handleSave() }
	}

	private lazy var shareButton = UIButton.bud.create(
		using: .prominentGlass().normal({ style in
			style.title = "Share video"
			style.image = UIImage(named: "map-video-share")
			style.font = .bud.regular(size: 14)
			style.textColor = .white
			style.cornerStyle = .capsule
			style.spacing = 6
		})
	).then {
		$0.bud.addAction { [weak self] _ in self?.handleShare() }
	}

	// MARK: - Lifecycle

	init(record: TripVideoRecord) {
		self.record = record
		player = AVPlayer(url: VideoTaskStore.videoURL(for: record))
		super.init(nibName: nil, bundle: nil)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	deinit {
		if let timeObserver {
			player.removeTimeObserver(timeObserver)
		}
		if let endObserver {
			NotificationCenter.default.removeObserver(endObserver)
		}
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	override func viewWillDisappear(_ animated: Bool) {
		super.viewWillDisappear(animated)
		player.pause()
		controlBar.setState(.paused)
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	private func addSubviews() {
		view.addSubview(playerView)
		view.addSubview(bottomBar)
		view.addSubview(controlBar)
		bottomBar.addSubview(saveButton)
		bottomBar.addSubview(shareButton)
		if #available(iOS 26.0, *) {
			// 系统导航栏：navBar 视图不在层级里（BUDViewController 不 add），
			// 自绘标题改挂 navigationItem.titleView
			navigationItem.titleView = strokedTitleLabel
		} else {
			navBar.addSubview(strokedTitleLabel)
		}
	}

	private func layoutSubviews() {
		// 视频：顶部填充、左右安全边距、底到底部控件
		playerView.snp.makeConstraints { make in
			make.top.equalToSuperview()
			make.left.right.equalTo(view.safeAreaLayoutGuide)
			make.bottom.equalTo(bottomBar.snp.top)
		}
		bottomBar.snp.makeConstraints { make in
			make.left.right.bottom.equalToSuperview()
			make.top.equalTo(saveButton).offset(-14)
		}
		saveButton.snp.makeConstraints { make in
			make.left.equalTo(view.safeAreaLayoutGuide).offset(24)
			make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-10)
			make.height.equalTo(36)
		}
		shareButton.snp.makeConstraints { make in
			make.left.equalTo(saveButton.snp.right).offset(15)
			make.right.equalTo(view.safeAreaLayoutGuide).offset(-24)
			make.width.equalTo(saveButton)
			make.bottom.height.equalTo(saveButton)
		}
		// 进度条：距底部控件背景 18、左右安全边距 16
		controlBar.snp.makeConstraints { make in
			make.left.right.equalTo(view.safeAreaLayoutGuide).inset(16)
			make.bottom.equalTo(bottomBar.snp.top).offset(-18)
		}
		// iOS 26 走 titleView，由系统导航栏布局，无需约束
		if let bar = navBar as? NavigationBar {
			strokedTitleLabel.snp.makeConstraints { make in
				make.centerX.equalToSuperview()
				// 自定义导航栏的标题/返回按钮贴栏底而非全栏垂直居中（栏高含状态栏区域），
				// 自绘标题须与返回按钮对齐同一 centerY，否则偏高
				make.centerY.equalTo(bar.backButton)
			}
		}
	}

	private func configure() {
		view.backgroundColor = .white
		// 导航栏浮在视频上：背景透明 + 描边返回按钮 + 自绘描边标题
		setNavigationBackground(.clear)
		if #unavailable(iOS 26.0) {
			navBar.setBackImage("nav_back_bordered", style: .bordered)
		}

		playerView.playerLayer.player = player

		// 进度驱动（拖动中也以 seek 后的实际时间为准，无需另行互斥）
		let interval = CMTime(value: 1, timescale: 30)
		timeObserver = player.addPeriodicTimeObserver(
			forInterval: interval, queue: .main
		) { [weak self] time in
			guard let self, let duration = player.currentItem?.duration,
				duration.isNumeric, duration.seconds > 0 else { return }
			controlBar.setProgress(time.seconds / duration.seconds)
		}
		endObserver = NotificationCenter.default.addObserver(
			forName: .AVPlayerItemDidPlayToEndTime,
			object: player.currentItem,
			queue: .main
		) { [weak self] _ in
			MainActor.assumeIsolated {
				self?.controlBar.setState(.ended)
			}
		}

		// 进入即播放
		player.playImmediately(atRate: playbackRate)
		controlBar.setState(.playing)
	}

	// MARK: - Transport

	private func handleTransportTapped() {
		guard let duration = player.currentItem?.duration, duration.isNumeric else { return }
		let isEnded = player.currentTime() >= duration
		if isEnded {
			player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
			player.playImmediately(atRate: playbackRate)
			controlBar.setState(.playing)
		} else if player.rate > 0 {
			player.pause()
			controlBar.setState(.paused)
		} else {
			player.playImmediately(atRate: playbackRate)
			controlBar.setState(.playing)
		}
	}

	private func handleSeek(_ progress: Double) {
		guard let duration = player.currentItem?.duration,
			duration.isNumeric, duration.seconds > 0 else { return }
		let target = CMTime(
			seconds: min(max(0, progress), 1) * duration.seconds,
			preferredTimescale: 600
		)
		player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
		if progress < 1, player.rate == 0 {
			controlBar.setState(.paused)
		}
	}

	// MARK: - Speed

	private func handleSpeedTapped() {
		player.pause()
		controlBar.setState(.paused)

		let backdrop = UIButton(type: .custom)
		backdrop.backgroundColor = .clear
		view.addSubview(backdrop)
		backdrop.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}

		let menu = TrackPlaybackSpeedMenuView(current: Int(playbackRate))
		view.addSubview(menu)
		menu.snp.makeConstraints { make in
			make.right.equalTo(controlBar)
			make.bottom.equalTo(controlBar.snp.top).offset(-8)
		}

		let dismiss = { [weak backdrop, weak menu] in
			backdrop?.removeFromSuperview()
			menu?.removeFromSuperview()
		}
		menu.onSelect = { [weak self] value in
			dismiss()
			guard let self else { return }
			playbackRate = Float(value)
			controlBar.setSpeedTitle("\(value)x")
			player.playImmediately(atRate: playbackRate)
			controlBar.setState(.playing)
		}
		backdrop.bud.addAction { _ in dismiss() }
	}

	// MARK: - Save / Share

	/// 保存到相册（.addOnly 权限；被拒引导去设置，口径同分享卡保存）
	private func handleSave() {
		Task { [weak self] in
			guard let self else { return }
			let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
			guard status == .authorized || status == .limited else {
				presentPhotoAccessPopup()
				return
			}
			let url = videoURL
			do {
				try await PHPhotoLibrary.shared().performChanges {
					let request = PHAssetCreationRequest.forAsset()
					request.addResource(with: .video, fileURL: url, options: nil)
				}
				HUD.showMessage("Saved to Photos")
			} catch {
				BUDLog("Failed to save video: \(error)")
				HUD.showError("Couldn't save. Try again.")
			}
		}
	}

	/// 系统分享面板；临时文件用视频标题命名
	private func handleShare() {
		TripVideoSharing.presentShareSheet(for: record, from: self, sourceView: shareButton)
	}

	private func presentPhotoAccessPopup() {
		guard photoAccessPopupController == nil else { return }
		let popupView = PhotoAccessPopupView(
			message: "Pathra needs access to your photos to save this video. You can turn it on in Settings."
		)
		let popupController = presentation.presentPopup(popupView)
		popupView.onLater = { [weak self, weak popupController] in
			popupController?.dismiss(animated: true)
			self?.photoAccessPopupController = nil
		}
		popupView.onGoToSettings = { [weak self, weak popupController] in
			popupController?.dismiss(animated: true)
			self?.photoAccessPopupController = nil
			guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
			UIApplication.shared.open(url)
		}
		photoAccessPopupController = popupController
	}
}

// MARK: - PlayerLayerView

/// 以 AVPlayerLayer 为根层的承载视图（随 Auto Layout 自动铺满）
private final class PlayerLayerView: UIView {

	override class var layerClass: AnyClass {
		AVPlayerLayer.self
	}

	/// layerClass 已重写为 AVPlayerLayer，强转必定成功
	var playerLayer: AVPlayerLayer {
		layer as! AVPlayerLayer
	}
}
