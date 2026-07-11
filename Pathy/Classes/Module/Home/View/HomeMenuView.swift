//
//  HomeMenuView.swift
//  Pathy
//
//  Created by Pan on 2025/12/26.
//

import UIKit

public struct ActionSheetAction {

    public enum Style {
        case `default`
        case destructive
        case cancel
    }

    public let title: String
    public let style: Style
    public let handler: (() -> Void)?

    public init(
        title: String,
        style: Style = .default,
        handler: (() -> Void)? = nil
    ) {
        self.title = title
        self.style = style
        self.handler = handler
    }
}

public extension UIViewController {

    /// 弹出系统原生 action sheet（UIKit `UIAlertController(.actionSheet)`）
    /// - Parameters:
    ///   - title: 标题
    ///   - message: 描述
    ///   - sourceView: iPad / Mac 上 popover 的锚点视图；为 nil 时兜底锚定到当前视图底部中心
    ///   - actions: 操作项列表
    func presentHomeMenu(
        title: String? = nil,
        message: String? = nil,
        sourceView: UIView? = nil,
        actions: [ActionSheetAction]
    ) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .actionSheet)

        for action in actions {
            let alertAction = UIAlertAction(title: action.title, style: action.style.alertStyle) { _ in
                action.handler?()
            }
            alert.addAction(alertAction)
        }

        // iPad / Mac 上 .actionSheet 以 popover 呈现，必须提供锚点，否则崩溃。
        // 传入了 sourceView 就锚定到它（如那条记录的「…」按钮），否则兜底锚定到当前视图底部中心。
			if #available(iOS 26.0, *) {
				if let popover = alert.popoverPresentationController {
						if let sourceView {
								popover.sourceView = sourceView
								popover.sourceRect = sourceView.bounds
						} else {
								popover.sourceView = view
								popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY, width: 0, height: 0)
								popover.permittedArrowDirections = []
						}
				}
			}
			present(alert, animated: true)
    }
}

private extension ActionSheetAction.Style {

    var alertStyle: UIAlertAction.Style {
        switch self {
        case .default:      return .default
        case .destructive:  return .destructive
        // 不用系统 .cancel 样式：iPad / Mac 的 popover 呈现会隐藏 .cancel 按钮，
        // 用 .default 保证 Cancel 在所有设备上都显示。
				case .cancel:       return .cancel
        }
    }
}
