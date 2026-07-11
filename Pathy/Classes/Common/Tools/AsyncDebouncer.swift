//
//  AsyncDebouncer.swift
//  Voca
//
//  Created by liujie on 2026/2/2.
//

import Foundation

final class AsyncDebouncer {
	private let delayNanos: UInt64
	private var task: Task<Void, Never>?

	init(delay: TimeInterval) {
		self.delayNanos = UInt64(delay * 1_000_000_000)
	}

	deinit {
		task?.cancel()
		task = nil 
	}
	func call(_ block: @escaping @Sendable () async -> Void) {
		task?.cancel()
		task = Task { [delayNanos] in
			do {
				try await Task.sleep(nanoseconds: delayNanos)
			} catch {
				return  // 被取消就直接退出
			}
			await block()
		}
	}
	func callOnMain(_ block: @escaping @MainActor () async -> Void) {
		task?.cancel()
		task = Task { @MainActor [delayNanos] in
			do {
				try await Task.sleep(nanoseconds: delayNanos)
			} catch {
				return  // 被取消就直接退出
			}
			await block()
		}
	}

	func cancel() {
		task?.cancel()
		task = nil
	}
}
