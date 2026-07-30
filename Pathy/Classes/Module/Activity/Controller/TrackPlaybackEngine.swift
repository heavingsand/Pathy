//
//  TrackPlaybackEngine.swift
//  Pathy
//
//  Created by liujie on 2026/7/23.
//

import CoreLocation
import Foundation
import QuartzCore

/// 轨迹回放驱动器（纯逻辑，不含 Mapbox）。
///
/// 全程匀速：时钟以「已行距离（米）」为基准，每帧按 `playbackSpeed × 倍速` 推进，
/// 与录制时的真实速度剖面无关（堵车段不再被拉长）。`CADisplayLink` 逐帧推进，
/// 输出当前段索引、段内距离、进度与格式化的速度/海拔/距离，供地图/HUD/进度条消费。
/// HUD 的速度仍取记录点的真实速度，因此数字会跳而光标匀速，属预期。
final class TrackPlaybackEngine {

	// MARK: - Frame

	struct Frame {
		/// 当前所在分段
		let segmentIndex: Int
		/// 当前位置在该段起点后的距离（米）
		let distanceIntoSegment: Double
		/// 播放进度 0...1
		let progress: Double
		/// 显示单位的速度/海拔/距离（已格式化）
		let speed: String
		let elevation: String
		let distance: String
	}

	// MARK: - Callbacks

	var onFrame: ((Frame) -> Void)?
	var onFinished: (() -> Void)?

	// MARK: - State

	private(set) var isPlaying = false
	private(set) var isFinished = false

	// MARK: - Config（可调）

	/// 1x 下沿轨迹的固定推进速度（m/s）
	static let defaultPlaybackSpeed: Double = 150

	/// 当前推进速度（m/s）；DEBUG 步进控件可现场调整，改动下一帧生效
	var playbackSpeed: Double = TrackPlaybackEngine.defaultPlaybackSpeed

	private let speedFactor: Double
	private let elevationFactor: Double
	private let distanceFactor: Double

	// MARK: - Timeline

	private struct Node {
		let segmentIndex: Int
		/// 该段起点后的距离（米）
		let distanceIntoSegment: Double
		/// 速度（m/s，非负）
		let speed: Double
		/// 海拔（米）
		let altitude: Double
		/// 累计已行距离（米，仅段内累加，不含跨段跳变）；单调递增，即时间轴的查找键
		let cumulativeDistance: Double
	}

	private var nodes: [Node] = []
	/// 轨迹总长（米，跨段暂停不计）
	private var totalDistance: Double = 0

	/// 播放时钟：已行距离（米）
	private var travelled: Double = 0
	private var multiplier: Double = 1

	private var displayLink: CADisplayLink?
	private var lastTimestamp: CFTimeInterval = 0

	// MARK: - Initialization

	init(segments: [[CLLocation]], useMiles: Bool) {
		speedFactor = useMiles ? 2.237 : 3.6
		elevationFactor = useMiles ? 3.28084 : 1
		distanceFactor = useMiles ? 1 / 1609.34 : 1 / 1000
		buildTimeline(segments: segments)
	}

	deinit {
		displayLink?.invalidate()
	}

	// MARK: - Timeline Build

	/// 建立按累计距离索引的节点表；跨段暂停既不计距离也不耗播放时间
	private func buildTimeline(segments: [[CLLocation]]) {
		var built: [Node] = []
		var cumulativeDistance: Double = 0

		for (segmentIndex, segment) in segments.enumerated() {
			var distanceIntoSegment: Double = 0
			for (index, location) in segment.enumerated() {
				if index > 0 {
					let dd = location.distance(from: segment[index - 1])
					distanceIntoSegment += dd
					cumulativeDistance += dd
				}
				built.append(Node(
					segmentIndex: segmentIndex,
					distanceIntoSegment: distanceIntoSegment,
					speed: max(0, location.speed),
					altitude: location.altitude,
					cumulativeDistance: cumulativeDistance
				))
			}
		}

		nodes = built
		totalDistance = built.last?.cumulativeDistance ?? 0
	}

	// MARK: - Transport

	func play() {
		guard !nodes.isEmpty, !isPlaying else { return }
		if isFinished { return }
		isPlaying = true
		startDisplayLink()
	}

	func pause() {
		guard isPlaying else { return }
		isPlaying = false
		stopDisplayLink()
	}

	func togglePlayPause() {
		isPlaying ? pause() : play()
	}

	func replay() {
		stopDisplayLink()
		isFinished = false
		travelled = 0
		emitFrame()
		play()
	}

	/// 跳转到指定进度（0...1），实时刷新一帧。匀速下进度即距离占比
	func seek(toProgress progress: Double) {
		let clamped = min(1, max(0, progress))
		travelled = clamped * totalDistance
		isFinished = clamped >= 1
		emitFrame()
		if isFinished {
			pause()
			onFinished?()
		}
	}

	func setMultiplier(_ value: Int) {
		multiplier = Double(max(1, value))
	}

	// MARK: - Display Link

	private func startDisplayLink() {
		stopDisplayLink()
		lastTimestamp = 0
		let link = CADisplayLink(target: DisplayLinkProxy(self), selector: #selector(DisplayLinkProxy.tick(_:)))
		link.add(to: .main, forMode: .common)
		displayLink = link
	}

	private func stopDisplayLink() {
		displayLink?.invalidate()
		displayLink = nil
	}

	fileprivate func tick(_ link: CADisplayLink) {
		let now = link.timestamp
		let dt = lastTimestamp == 0 ? 0 : (now - lastTimestamp)
		lastTimestamp = now
		// 匀速推进：每帧前进 速度 × 倍速 × dt（米）
		travelled += dt * playbackSpeed * multiplier

		if travelled >= totalDistance {
			travelled = totalDistance
			emitFrame()
			stopDisplayLink()
			isPlaying = false
			isFinished = true
			onFinished?()
			return
		}
		emitFrame()
	}

	// MARK: - Frame

	private func emitFrame() {
		guard let frame = frame(atDistance: travelled) else { return }
		onFrame?(frame)
	}

	private func frame(atDistance distance: Double) -> Frame? {
		guard !nodes.isEmpty else { return nil }
		let progress = totalDistance > 0 ? distance / totalDistance : 1

		// 取最后一个累计距离 <= 当前距离的节点（相等时取靠后者，天然跳到下一段起点）
		var lo = 0
		var hi = nodes.count - 1
		var idx = 0
		while lo <= hi {
			let mid = (lo + hi) / 2
			if nodes[mid].cumulativeDistance <= distance {
				idx = mid
				lo = mid + 1
			} else {
				hi = mid - 1
			}
		}

		let a = nodes[idx]
		guard idx + 1 < nodes.count else {
			return frame(from: a, progress: progress)
		}
		let b = nodes[idx + 1]
		let span = b.cumulativeDistance - a.cumulativeDistance
		// 同段内线性插值；跨段边界（span<=0 或不同段）直接用 a（已是段内定位）
		guard span > 0, a.segmentIndex == b.segmentIndex else {
			return frame(from: a, progress: progress)
		}
		let f = (distance - a.cumulativeDistance) / span
		return Frame(
			segmentIndex: a.segmentIndex,
			distanceIntoSegment: a.distanceIntoSegment + f * (b.distanceIntoSegment - a.distanceIntoSegment),
			progress: progress,
			speed: formattedSpeed(a.speed + f * (b.speed - a.speed)),
			elevation: formattedElevation(a.altitude + f * (b.altitude - a.altitude)),
			distance: formattedDistance(a.cumulativeDistance + f * (b.cumulativeDistance - a.cumulativeDistance))
		)
	}

	private func frame(from node: Node, progress: Double) -> Frame {
		Frame(
			segmentIndex: node.segmentIndex,
			distanceIntoSegment: node.distanceIntoSegment,
			progress: progress,
			speed: formattedSpeed(node.speed),
			elevation: formattedElevation(node.altitude),
			distance: formattedDistance(node.cumulativeDistance)
		)
	}

	private func formattedSpeed(_ speed: Double) -> String {
		String(format: "%.0f", max(0, speed) * speedFactor)
	}

	private func formattedElevation(_ altitude: Double) -> String {
		String(format: "%.0f", altitude * elevationFactor)
	}

	private func formattedDistance(_ distance: Double) -> String {
		String(format: "%.1f", distance * distanceFactor)
	}
}

// MARK: - DisplayLinkProxy

/// 弱引用代理，避免 CADisplayLink 强持有 engine 造成循环引用
private final class DisplayLinkProxy {
	weak var target: TrackPlaybackEngine?

	init(_ target: TrackPlaybackEngine) {
		self.target = target
	}

	@objc func tick(_ link: CADisplayLink) {
		target?.tick(link)
	}
}
