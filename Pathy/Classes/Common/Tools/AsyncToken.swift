//
//  AsyncToken.swift
//  Voca
//
//  Created by liujie on 2026/1/15.
//

import Foundation

public class AsyncToken {
	private var task: Task<Void, Never>?
	public init() {}

	public func cancel() {
		task?.cancel()
		task = nil
	}

	public func perform(_ action: @escaping @Sendable () async throws -> Void) {
		task?.cancel()
		task = Task.detached(priority: .userInitiated) {
			do {
				try Task.checkCancellation()
				try await action()
			} catch {}
		}
	}

	public func performOnMain(
		_ action: @escaping @MainActor () async throws -> Void
	) {
		task?.cancel()
		task = Task { @MainActor in
			do {
				try Task.checkCancellation()
				try await action()
			} catch {
				Logger.debug("[AsyncToken] task was cancelled.")
			}
		}
	}

	deinit {
		task?.cancel()
		task = nil
	}
}
