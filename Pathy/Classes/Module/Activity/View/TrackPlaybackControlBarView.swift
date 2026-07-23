//
//  TrackPlaybackControlBarView.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import QuickLayout
import UIKit

/// 轨迹回放底部进度条：播放/暂停/重播图标 + 可拖拽进度条 + 倍速按钮。
/// 极简样式（不显示时间、无速度色带）。本期拖拽仅更新自身视觉，seek 不驱动播放。
@QuickLayout
final class TrackPlaybackControlBarView: UIView {

	// MARK: - State

	enum TransportState {
		case paused
		case playing
		case ended
	}

	// MARK: - Callbacks

	/// 点击左侧图标（播放/暂停/重播）
	var onTransport: (() -> Void)?
	/// 拖拽进度条（0...1，实时；本期未接播放）
	var onSeek: ((Double) -> Void)?
	/// 点击倍速按钮
	var onSpeedTapped: (() -> Void)?

	// MARK: - Subviews

	private var state: TransportState = .paused

	private lazy var transportButton = UIButton(type: .custom).then {
		$0.setImage(UIImage(named: "activity-track-play"), for: .normal)
		$0.addTarget(self, action: #selector(handleTransportTapped), for: .touchUpInside)
	}

	private lazy var trackControl = PlaybackTrackControl().then {
		$0.onSeek = { [weak self] progress in
			self?.onSeek?(progress)
		}
	}

	private lazy var speedButton = UIButton(type: .custom).then {
		$0.setTitle("1x", for: .normal)
		$0.setTitleColor(.black, for: .normal)
		$0.titleLabel?.font = .bud.medium(size: 14)
		$0.addTarget(self, action: #selector(handleSpeedTapped), for: .touchUpInside)
	}

	// MARK: - Lifecycle

	override init(frame: CGRect) {
		super.init(frame: frame)
		backgroundColor = .white
		layer.cornerRadius = 10
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		HStack(spacing: 10) {
			transportButton.frame(width: 22, height: 22)
			trackControl.resizable().frame(maxWidth: .infinity, minHeight: 22, maxHeight: 22)
			speedButton.frame(width: 28, height: 22)
		}
		.padding(.leading, 14)
		.padding(.trailing, 19)
		.frame(maxWidth: .infinity, minHeight: 41, maxHeight: 41)
	}

	override var intrinsicContentSize: CGSize {
		CGSize(width: UIView.noIntrinsicMetric, height: 41)
	}

	// MARK: - Public

	func setState(_ state: TransportState) {
		self.state = state
		let imageName: String
		switch state {
		case .paused: imageName = "activity-track-play"
		case .playing: imageName = "activity-track-pause"
		case .ended: imageName = "activity-track-replay"
		}
		transportButton.setImage(UIImage(named: imageName), for: .normal)
	}

	func setProgress(_ progress: Double) {
		trackControl.progress = progress
	}

	func setSpeedTitle(_ title: String) {
		speedButton.setTitle(title, for: .normal)
	}

	// MARK: - Actions

	@objc private func handleTransportTapped() {
		onTransport?()
	}

	@objc private func handleSpeedTapped() {
		onSpeedTapped?()
	}
}

// MARK: - PlaybackTrackControl

/// 可拖拽进度轨道：底轨(2pt) + 前景条(2pt) + 圆形 knob(10pt)。
private final class PlaybackTrackControl: UIView {

	/// 拖拽进度回调（0...1，实时）
	var onSeek: ((Double) -> Void)?

	/// 当前进度（0...1）
	var progress: Double = 0 {
		didSet {
			progress = min(1, max(0, progress))
			setNeedsLayout()
		}
	}

	private static let trackHeight: CGFloat = 2
	private static let knobSize: CGFloat = 10

	private lazy var backgroundTrack = UIView().then {
		$0.backgroundColor = UIColor(red: 0.76, green: 0.76, blue: 0.73, alpha: 1)
		$0.layer.cornerRadius = Self.trackHeight / 2
	}

	private lazy var foregroundTrack = UIView().then {
		$0.backgroundColor = .black
		$0.layer.cornerRadius = Self.trackHeight / 2
	}

	private lazy var knob = UIView().then {
		$0.backgroundColor = .black
		$0.layer.cornerRadius = Self.knobSize / 2
	}

	override init(frame: CGRect) {
		super.init(frame: frame)
		addSubview(backgroundTrack)
		addSubview(foregroundTrack)
		addSubview(knob)
		let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
		addGestureRecognizer(pan)
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
		addGestureRecognizer(tap)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		let midY = bounds.height / 2
		backgroundTrack.frame = CGRect(
			x: 0, y: midY - Self.trackHeight / 2,
			width: bounds.width, height: Self.trackHeight
		)
		let fillWidth = bounds.width * CGFloat(progress)
		foregroundTrack.frame = CGRect(
			x: 0, y: midY - Self.trackHeight / 2,
			width: fillWidth, height: Self.trackHeight
		)
		knob.frame = CGRect(
			x: fillWidth - Self.knobSize / 2, y: midY - Self.knobSize / 2,
			width: Self.knobSize, height: Self.knobSize
		)
	}

	@objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
		updateProgress(at: gesture.location(in: self).x)
	}

	@objc private func handleTap(_ gesture: UITapGestureRecognizer) {
		updateProgress(at: gesture.location(in: self).x)
	}

	private func updateProgress(at x: CGFloat) {
		guard bounds.width > 0 else { return }
		progress = Double(min(bounds.width, max(0, x)) / bounds.width)
		onSeek?(progress)
	}
}
