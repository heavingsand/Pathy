//
//  ActivityShareViewModel.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import CoreLocation
import Foundation
import UIKit

/// 分享卡片渲染所需数据（从 ActivityDetailViewModel 摘取，解耦详情页）
struct ShareCardData {
	/// 轨迹分段（分段间为暂停，绘制时不跨段连线）
	let segments: [[CLLocation]]
	let distance: String
	let duration: String
	let averageSpeed: String
	let topSpeed: String
	/// 最高速度数值（显示单位；速度图刻度步长 = ceil(topSpeedValue / 5)）
	let topSpeedValue: Double
	/// 速度单位（"mph" / "km/h"，速度图刻度标签用）
	let speedUnit: String
	/// 速度采样曲线（x=累计距离、y=速度，均为显示单位，x 递增）
	let speedCurve: [CGPoint]
}

/// 分享弹窗视图模型：持有卡片数据与地图快照的生成/缓存
@MainActor
final class ActivityShareViewModel {

	// MARK: - Properties

	let cardData: ShareCardData

	/// 地图快照生成器（由详情页注入，内部捕获 TrackingMapView）
	private let mapImageProvider: (CGSize, UIEdgeInsets, @escaping (UIImage?) -> Void) -> Void

	/// 地图快照缓存（弹窗打开即生成；地图卡与暗色地图卡边距不同，按样式各存一张）
	private var cachedMapImages: [ActivityShareCardStyle: UIImage] = [:]
	private var generatingStyles: Set<ActivityShareCardStyle> = []
	/// 快照到达前挂起的等待方（导出时快照未就绪则排队，按样式分桶）
	private var mapImageWaiters: [ActivityShareCardStyle: [(UIImage?) -> Void]] = [:]

	// MARK: - Initialization

	init(
		cardData: ShareCardData,
		mapImageProvider: @escaping (CGSize, UIEdgeInsets, @escaping (UIImage?) -> Void) -> Void
	) {
		self.cardData = cardData
		self.mapImageProvider = mapImageProvider
	}

	// MARK: - Map Snapshot

	/// 指定样式已缓存的快照（未生成返回 nil）
	func cachedMapImage(for style: ActivityShareCardStyle) -> UIImage? {
		cachedMapImages[style]
	}

	/// 生成指定样式的地图快照（幂等；同样式并发请求合并等待）
	/// - Parameters:
	///   - style: 需要地图底图的卡片样式（needsMapImage == true）
	///   - size: 卡片尺寸（点）
	///   - edgePadding: 轨迹边距（底部预留叠层空间，随样式不同）
	///   - completion: 快照结果（可能为 nil）
	func prepareMapImage(
		for style: ActivityShareCardStyle,
		size: CGSize,
		edgePadding: UIEdgeInsets,
		completion: ((UIImage?) -> Void)? = nil
	) {
		if let cached = cachedMapImages[style] {
			completion?(cached)
			return
		}
		if let completion {
			mapImageWaiters[style, default: []].append(completion)
		}
		guard !generatingStyles.contains(style) else { return }
		generatingStyles.insert(style)
		mapImageProvider(size, edgePadding) { [weak self] image in
			Task { @MainActor in
				guard let self else { return }
				self.generatingStyles.remove(style)
				self.cachedMapImages[style] = image
				let waiters = self.mapImageWaiters[style] ?? []
				self.mapImageWaiters[style] = nil
				waiters.forEach { $0(image) }
			}
		}
	}

	/// 等待指定样式快照就绪（已缓存立即返回；生成失败返回 nil）
	func awaitMapImage(
		for style: ActivityShareCardStyle,
		size: CGSize,
		edgePadding: UIEdgeInsets
	) async -> UIImage? {
		await withCheckedContinuation { continuation in
			prepareMapImage(for: style, size: size, edgePadding: edgePadding) { image in
				continuation.resume(returning: image)
			}
		}
	}
}
