//
//  SelectTripsViewModel.swift
//  Pathy
//
//  Created by liujie on 2026/8/7.
//

import Foundation

/// Select trips 页状态：游标分页拉取有效行程 + 勾选（上限 10 条）
@MainActor
final class SelectTripsViewModel {

	// MARK: - Properties

	/// 最多可勾选的行程数
	static let maxSelection = 10

	private(set) var items: [PagedActivity] = []
	/// 已勾选的活动 id，保持勾选顺序
	private(set) var selectedIDs: [String] = []
	/// 续页信号以服务端 hasMore 为准（而非本页条数）
	private(set) var hasMore = true
	private(set) var isLoading = false

	/// 一页加载结束（成功含追加 0 条的情况；失败传 false，供 footer 复位）
	var onPageLoaded: ((_ succeeded: Bool) -> Void)?

	private var nextCursor: String?

	// MARK: - Paging

	/// 拉取下一页并追加。契约：hasMore=true 时单页可能不足 10 条甚至 0 条，
	/// 空页在内部自动续翻，直到取到内容或翻完
	func loadNextPage() async {
		guard hasMore, !isLoading else { return }
		isLoading = true
		defer { isLoading = false }
		do {
			while hasMore {
				let res = try await ActivityService.fetchActivityPage(cursor: nextCursor)
				let newItems = res.activities ?? []
				items.append(contentsOf: newItems)
				// 空串游标表示没有下一页
				let cursor = res.nextCursor ?? ""
				nextCursor = cursor.isEmpty ? nil : cursor
				hasMore = (res.hasMore ?? false) && nextCursor != nil
				if !newItems.isEmpty { break }
			}
			onPageLoaded?(true)
		} catch {
			Logger.error("[TripVideo] Failed to load activity page: \(error)")
			onPageLoaded?(false)
		}
	}

	// MARK: - Selection

	/// 切换勾选状态。未勾选且已满 10 条时拒绝，返回是否发生变化
	@discardableResult
	func toggleSelection(id: String) -> Bool {
		if let index = selectedIDs.firstIndex(of: id) {
			selectedIDs.remove(at: index)
			return true
		}
		guard selectedIDs.count < Self.maxSelection else { return false }
		selectedIDs.append(id)
		return true
	}

	func isSelected(id: String) -> Bool {
		selectedIDs.contains(id)
	}

	/// 取消勾选（幂等），供 Edit content 页删除行程后同步
	func deselect(id: String) {
		selectedIDs.removeAll { $0 == id }
	}

	/// 已勾选的活动模型（按勾选顺序），供 Edit content 页使用
	var selectedActivities: [PagedActivity] {
		selectedIDs.compactMap { id in items.first { $0.id == id } }
	}
}
