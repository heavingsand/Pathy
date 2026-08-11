//
//  TripVideoTimeline.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import CoreLocation
import Foundation
import MapboxMaps

// MARK: - TripRenderTrack

/// 单条行程的渲染输入（轨迹已按 sanitizedTrackSegments 清洗）
struct TripRenderTrack {
	let activityId: String
	/// 该段文案，nil/空串不显示气泡
	let caption: String?
	let startPlace: String
	let endPlace: String
	let segments: [[CLLocationCoordinate2D]]
	/// 轨迹总长（米），逐点大地距离累加口径（跨段暂停不计），与回放 engine 一致
	let totalMeters: Double

	init(
		activityId: String,
		caption: String?,
		startPlace: String,
		endPlace: String,
		segments: [[CLLocationCoordinate2D]]
	) {
		self.activityId = activityId
		self.caption = caption
		self.startPlace = startPlace
		self.endPlace = endPlace
		self.segments = segments
		totalMeters = Self.totalMeters(of: segments)
	}

	var startCoordinate: CLLocationCoordinate2D? { segments.first?.first }
	var endCoordinate: CLLocationCoordinate2D? { segments.last?.last }
	var allCoordinates: [CLLocationCoordinate2D] { segments.flatMap { $0 } }

	static func totalMeters(of segments: [[CLLocationCoordinate2D]]) -> Double {
		segments.reduce(0) { total, segment in
			guard segment.count > 1 else { return total }
			return total + zip(segment, segment.dropFirst()).reduce(0) { partial, pair in
				partial + CLLocation(latitude: pair.0.latitude, longitude: pair.0.longitude)
					.distance(from: CLLocation(latitude: pair.1.latitude, longitude: pair.1.longitude))
			}
		}
	}
}

// MARK: - TripVideoTimeline

/// 视频时间轴（纯函数）：把整条视频切成确定性的帧序列。
/// 每条行程一个 chunk：`[transition(非首段)] + [overview + rise(仅首段)] + drive + tail`
/// （tail = 末段收尾定格 / 非末段段间停顿）；
/// 所有阶段只由帧号决定，断点续渲时任意 chunk 均可独立重放
enum TripVideoTimeline {

	// MARK: - Config（时长与回放页对齐）

	/// 24fps：地图动画观感接近 30fps，总帧数（≈生成时长）直接省 20%
	static let fps = 24
	/// 沿轨迹的固定推进速度（m/s）：回放页基准（TrackPlaybackEngine 150 m/s）× 2 倍速
	static let playbackSpeed: Double = 150 * 3
	/// overview 停留 1.0s（同回放 holdDuration，标签在其中淡入）
	static let overviewFrames = fps
	/// overview 推到起点跟随镜头 1.0s（同回放 introDuration）
	static let riseFrames = fps
	/// 段间镜头平移 1.2s（同回放 endFocusDuration）
	static let transitionFrames = Int(1.2 * Double(fps))
	/// 标签淡入 0.4s
	static let labelFadeFrames = Int(0.4 * Double(fps))
	/// 末段行驶结束后的收尾停格（0.5s）
	static let tailFrames = fps / 2
	/// 段间停顿：非末段抵达终点后定格 1s，再平移去下一段起点
	static let interTripRestFrames = fps

	// MARK: - Phase

	/// 帧所处的阶段；t 为该阶段内 0...1 的线性进度（缓动由消费方施加）
	enum FramePhase {
		/// 从上一段结束的跟随镜头直接平移到本段起点跟随镜头（本段标签淡入发生在这里）
		case transition(t: Double)
		/// 开场（仅首段）：框住本段整体范围（标签淡入发生在这里）
		case overview(t: Double)
		/// 开场（仅首段）：从 overview 推到起点跟随镜头
		case rise(t: Double)
		/// 行驶中，travelled 为沿轨迹已行米数
		case drive(travelled: Double)
		/// 末段停格
		case tail
	}

	// MARK: - ChunkPlan

	/// 单个 chunk（一条行程）的帧结构：
	/// 首段 = 开场（overview + rise）+ 行驶；后续段 = 段间平移（直达起点跟随镜头）+ 行驶
	struct ChunkPlan {
		let trackIndex: Int
		let hasTransition: Bool
		/// 开场动画（overview 停留 + rise 推进），仅首段
		let hasIntro: Bool
		/// 行驶结束后的定格帧数：非末段为段间停顿 1s，末段为收尾 0.5s
		let tailFrames: Int
		let driveFrames: Int

		var transitionFrames: Int { hasTransition ? TripVideoTimeline.transitionFrames : 0 }
		var introOverviewFrames: Int { hasIntro ? TripVideoTimeline.overviewFrames : 0 }
		var introRiseFrames: Int { hasIntro ? TripVideoTimeline.riseFrames : 0 }

		var totalFrames: Int {
			transitionFrames + introOverviewFrames + introRiseFrames + driveFrames + tailFrames
		}

		/// 帧号 → 阶段（帧号取值 0..<totalFrames）
		func phase(at frame: Int) -> FramePhase {
			var cursor = frame
			if hasTransition {
				if cursor < TripVideoTimeline.transitionFrames {
					return .transition(t: Self.unitProgress(cursor, of: TripVideoTimeline.transitionFrames))
				}
				cursor -= TripVideoTimeline.transitionFrames
			}
			if cursor < introOverviewFrames {
				return .overview(t: Self.unitProgress(cursor, of: introOverviewFrames))
			}
			cursor -= introOverviewFrames
			if cursor < introRiseFrames {
				return .rise(t: Self.unitProgress(cursor, of: introRiseFrames))
			}
			cursor -= introRiseFrames
			if cursor < driveFrames {
				// 末帧强制落到 1，保证线头/光标精确停在终点
				let t = Self.unitProgress(cursor, of: driveFrames)
				return .drive(travelled: t)
			}
			return .tail
		}

		/// 阶段内进度：用 (frame + 1) / count，使末帧恰好为 1
		private static func unitProgress(_ frame: Int, of count: Int) -> Double {
			guard count > 0 else { return 1 }
			return Double(frame + 1) / Double(count)
		}
	}

	/// 行驶帧数：总米数 / 150 m/s × fps，至少 1 帧
	static func driveFrames(totalMeters: Double) -> Int {
		max(1, Int(ceil(totalMeters / playbackSpeed * Double(fps))))
	}

	static func chunkPlan(trackIndex: Int, track: TripRenderTrack, isLast: Bool) -> ChunkPlan {
		ChunkPlan(
			trackIndex: trackIndex,
			hasTransition: trackIndex > 0,
			hasIntro: trackIndex == 0,
			tailFrames: isLast ? tailFrames : interTripRestFrames,
			driveFrames: driveFrames(totalMeters: track.totalMeters)
		)
	}

	// MARK: - Easing & Camera Interpolation

	static func easeInOut(_ t: Double) -> Double {
		let clamped = min(1, max(0, t))
		return clamped < 0.5
			? 2 * clamped * clamped
			: 1 - pow(-2 * clamped + 2, 2) / 2
	}

	/// 两个完整相机之间的插值：中心走 Web Mercator 投影米（保角），
	/// 方位走最短弧，zoom 在两地相距较远时叠加抛物线拉远（观感接近飞行动画）
	static func interpolateCamera(
		from: CameraOptions,
		to: CameraOptions,
		t: Double
	) -> CameraOptions {
		let eased = easeInOut(t)
		guard let fromCenter = from.center, let toCenter = to.center else {
			return t < 0.5 ? from : to
		}
		let fromMeters = Projection.projectedMeters(for: fromCenter)
		let toMeters = Projection.projectedMeters(for: toCenter)
		let center = Projection.coordinate(
			for: ProjectedMeters(
				northing: fromMeters.northing + (toMeters.northing - fromMeters.northing) * eased,
				easting: fromMeters.easting + (toMeters.easting - fromMeters.easting) * eased
			)
		)

		let fromZoom = from.zoom ?? 14
		let toZoom = to.zoom ?? 14
		var zoom = fromZoom + (toZoom - fromZoom) * eased
		// 距离越远中途拉得越高：以两点投影距离相对目标视野的倍数取对数做拉远量，上限 4 级
		let travel = hypot(toMeters.easting - fromMeters.easting, toMeters.northing - fromMeters.northing)
		if travel > 0 {
			let metersPerPointAtTarget = Projection.metersPerPoint(
				for: (fromCenter.latitude + toCenter.latitude) / 2,
				zoom: min(fromZoom, toZoom)
			)
			let spanPoints = travel / max(0.001, metersPerPointAtTarget)
			// 移动超过约一屏（~600pt）才开始拉远
			let dip = min(4, max(0, log2(spanPoints / 600)))
			zoom -= dip * sin(.pi * eased)
		}

		let fromBearing = from.bearing ?? 0
		let toBearing = to.bearing ?? 0
		var bearingDelta = (toBearing - fromBearing).truncatingRemainder(dividingBy: 360)
		if bearingDelta > 180 { bearingDelta -= 360 }
		if bearingDelta < -180 { bearingDelta += 360 }
		let bearing = fromBearing + bearingDelta * eased

		let fromPitch = from.pitch ?? 0
		let toPitch = to.pitch ?? 0
		let pitch = fromPitch + (toPitch - fromPitch) * CGFloat(eased)

		let fromPadding = from.padding ?? .zero
		let toPadding = to.padding ?? .zero
		let padding = UIEdgeInsets(
			top: fromPadding.top + (toPadding.top - fromPadding.top) * CGFloat(eased),
			left: fromPadding.left + (toPadding.left - fromPadding.left) * CGFloat(eased),
			bottom: fromPadding.bottom + (toPadding.bottom - fromPadding.bottom) * CGFloat(eased),
			right: fromPadding.right + (toPadding.right - fromPadding.right) * CGFloat(eased)
		)

		return CameraOptions(
			center: center,
			padding: padding,
			zoom: zoom,
			bearing: bearing,
			pitch: pitch
		)
	}

	/// 标签淡入透明度：overview 阶段前 labelFadeFrames 帧内 0→1
	static func labelAlpha(overviewT: Double) -> CGFloat {
		let fadeSpan = Double(labelFadeFrames) / Double(overviewFrames)
		guard fadeSpan > 0 else { return 1 }
		return CGFloat(min(1, max(0, overviewT / fadeSpan)))
	}
}
