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
}

/// 分享弹窗视图模型：持有卡片数据与地图快照的生成/缓存
@MainActor
final class ActivityShareViewModel {

	// MARK: - Properties

	let cardData: ShareCardData

	/// 地图快照生成器（由详情页注入，内部捕获 TrackingMapView）
	private let mapImageProvider: (CGSize, UIEdgeInsets, @escaping (UIImage?) -> Void) -> Void

	/// 样式五地图快照缓存（弹窗打开即生成）
	private(set) var cachedMapImage: UIImage?
	private var isGeneratingMapImage = false
	/// 快照到达前挂起的等待方（导出时快照未就绪则排队）
	private var mapImageWaiters: [(UIImage?) -> Void] = []

	// MARK: - Initialization

	init(
		cardData: ShareCardData,
		mapImageProvider: @escaping (CGSize, UIEdgeInsets, @escaping (UIImage?) -> Void) -> Void
	) {
		self.cardData = cardData
		self.mapImageProvider = mapImageProvider
	}

	// MARK: - Map Snapshot

	/// 生成地图快照（幂等；完成后回调所有等待方）
	/// - Parameters:
	///   - size: 卡片尺寸（点）
	///   - edgePadding: 轨迹边距（底部预留 footer/统计叠层空间）
	///   - completion: 快照结果（可能为 nil）
	func prepareMapImage(
		size: CGSize,
		edgePadding: UIEdgeInsets,
		completion: ((UIImage?) -> Void)? = nil
	) {
		if let cachedMapImage {
			completion?(cachedMapImage)
			return
		}
		if let completion {
			mapImageWaiters.append(completion)
		}
		guard !isGeneratingMapImage else { return }
		isGeneratingMapImage = true
		mapImageProvider(size, edgePadding) { [weak self] image in
			Task { @MainActor in
				guard let self else { return }
				self.isGeneratingMapImage = false
				self.cachedMapImage = image
				let waiters = self.mapImageWaiters
				self.mapImageWaiters = []
				waiters.forEach { $0(image) }
			}
		}
	}

	/// 等待快照就绪（已缓存立即返回；生成失败返回 nil）
	func awaitMapImage(size: CGSize, edgePadding: UIEdgeInsets) async -> UIImage? {
		await withCheckedContinuation { continuation in
			prepareMapImage(size: size, edgePadding: edgePadding) { image in
				continuation.resume(returning: image)
			}
		}
	}
}
