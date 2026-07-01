//
//  Router+Presenter.swift
//  Voca
//
//  Created by liujie on 2026/6/16.
//

import BUDRouterKit
import Foundation
import UIKit
import SVProgressHUD

// MARK: - Loading

extension Router: BUDRouteLoadingPresenting {
	/// 在来源页所在 window 上展示 loading。来源页为 nil（如首次 root 导航）时不展示。
	func showLoading(for route: any BUDRoute, from source: UIViewController?) async {
		SVProgressHUD.show()
	}

	func hideLoading(for route: any BUDRoute, from source: UIViewController?) async {
		await SVProgressHUD.dismiss()
	}
}

// MARK: - Error

extension Router: BUDRouteErrorPresenting {
	/// resolver / builder 抛出的错误统一以 toast 呈现（文案取 `localizedDescription`）。
	///
	/// 以下错误视为「非业务错误」，仅静默处理：
	/// - `BUDRouteError`：桥接路由返回 nil / 缺参等良性失败，历史行为即静默；
	/// - `CancellationError` / `NSURLErrorCancelled`：用户或上层主动取消，不应打扰。
	func present(
		_ error: Error,
		style: BUDRouteErrorStyle,
		for route: (any BUDRoute)?,
		from source: UIViewController?
	) async {
		if error is BUDRouteError { return }
		if error is CancellationError { return }
		let nsError = error as NSError
		if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled {
			return
		}
		SVProgressHUD.showError(withStatus: error.localizedDescription)
	}
}
