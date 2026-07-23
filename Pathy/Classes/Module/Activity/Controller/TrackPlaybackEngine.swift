//
//  TrackPlaybackEngine.swift
//  Pathy
//
//  Created by liujie on 2026/7/23.
//

import CoreLocation
import Foundation
import QuartzCore

/// 轨迹回放时间轴驱动器（纯逻辑，不含 Mapbox）。
///
/// 把每段相邻点的播放时长设为 `距离 / max(速度, 下限)`（∝ 真实停留、带下限防冻结），
/// 归一化到总时长 `T`（真实时长映射 6~25s）。`CADisplayLink` 逐帧推进播放时钟，
/// 输出当前段索引、段内距离、进度与格式化的速度/海拔/距离，供地图/HUD/进度条消费。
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

	/// 速度下限（m/s），防止停车/慢速段时长发散、画笔冻结
	private static let vFloor: Double = 0.5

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
		/// 累计已行距离（米，仅段内累加，不含跨段跳变）
		let cumulativeDistance: Double
		/// 该节点对应的播放时刻（0...T 秒）
		let time: Double
	}

	private var nodes: [Node] = []
	/// 1x 总时长 T（秒）
	private let totalDuration: Double

	private var clock: Double = 0
	private var multiplier: Double = 1

	private var displayLink: CADisplayLink?
	private var lastTimestamp: CFTimeInterval = 0

	// MARK: - Initialization

	init(segments: [[CLLocation]], realDuration: TimeInterval, useMiles: Bool) {
		speedFactor = useMiles ? 2.237 : 3.6
		elevationFactor = useMiles ? 3.28084 : 1
		distanceFactor = useMiles ? 1 / 1609.34 : 1 / 1000
		totalDuration = Self.mapDuration(realDuration)
		buildTimeline(segments: segments)
	}

	deinit {
		displayLink?.invalidate()
	}

	// MARK: - Timeline Build

	/// 1x 总时长映射：真实越长越接近 25s，越短越接近 6s（12s≈6s）。曲线可调
	private static func mapDuration(_ realDuration: TimeInterval) -> Double {
		let m = max(0, realDuration - 12)
		let t = 6 + 19 * (m / (m + 600))
		return min(25, max(6, t))
	}

	private func buildTimeline(segments: [[CLLocation]]) {
		var raw: [Node] = []
		var rawTime: Double = 0
		var cumulativeDistance: Double = 0

		for (segmentIndex, segment) in segments.enumerated() {
			var distanceIntoSegment: Double = 0
			for (index, location) in segment.enumerated() {
				if index > 0 {
					let previous = segment[index - 1]
					let dd = location.distance(from: previous)
					let v = max((max(0, previous.speed) + max(0, location.speed)) / 2, Self.vFloor)
					rawTime += dd / v
					distanceIntoSegment += dd
					cumulativeDistance += dd
				}
				raw.append(Node(
					segmentIndex: segmentIndex,
					distanceIntoSegment: distanceIntoSegment,
					speed: max(0, location.speed),
					altitude: location.altitude,
					cumulativeDistance: cumulativeDistance,
					time: rawTime
				))
			}
		}

		// 归一化播放时刻到 [0, T]
		let scale = rawTime > 0 ? totalDuration / rawTime : 0
		nodes = raw.map {
			Node(
				segmentIndex: $0.segmentIndex,
				distanceIntoSegment: $0.distanceIntoSegment,
				speed: $0.speed,
				altitude: $0.altitude,
				cumulativeDistance: $0.cumulativeDistance,
				time: $0.time * scale
			)
		}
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
		clock = 0
		emitFrame()
		play()
	}

	/// 跳转到指定进度（0...1），实时刷新一帧
	func seek(toProgress progress: Double) {
		let clamped = min(1, max(0, progress))
		clock = clamped * totalDuration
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
		clock += dt * multiplier

		if clock >= totalDuration {
			clock = totalDuration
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
		guard let frame = frame(at: clock) else { return }
		onFrame?(frame)
	}

	private func frame(at time: Double) -> Frame? {
		guard !nodes.isEmpty else { return nil }
		let progress = totalDuration > 0 ? time / totalDuration : 1

		// 取最后一个 time <= 当前时刻的节点（相等时刻取靠后者，天然跳到下一段起点）
		var lo = 0
		var hi = nodes.count - 1
		var idx = 0
		while lo <= hi {
			let mid = (lo + hi) / 2
			if nodes[mid].time <= time {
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
		let span = b.time - a.time
		// 同段内线性插值；跨段边界（span<=0 或不同段）直接用 a（已是段内定位）
		guard span > 0, a.segmentIndex == b.segmentIndex else {
			return frame(from: a, progress: progress)
		}
		let f = (time - a.time) / span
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
