//
//  HomeMenuView.swift
//  Pathy
//
//  Created by Pan on 2025/12/26.
//

import UIKit
import SwiftUI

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

struct SystemActionSheetView: View {

    let title: String?
    let message: String?
    let actions: [ActionSheetAction]

    @Environment(\.dismiss) private var dismiss
    
    @Environment(\.colorScheme) private var colorScheme

    private var actionColor: Color {
        if colorScheme == .dark {
            return Color.black.opacity(0.8)
        } else {
            return Color.white
        }
    }

    private var normalActions: [ActionSheetAction] {
        actions.filter { $0.style != .cancel }
    }

    private var cancelAction: ActionSheetAction? {
        actions.first { $0.style == .cancel }
    }

    var body: some View {
        VStack(spacing: 6) {

            VStack(spacing: 0) {
                if title != nil || message != nil {
                    header
                }

                ForEach(normalActions.indices, id: \.self) { index in
                    actionRow(
                        normalActions[index],
                        isLast: index == normalActions.count - 1
                    )
                }
            }
            .background(actionColor)
            .cornerRadius(14)

            if let cancel = cancelAction {
                actionRow(cancel, isLast: true)
                    .background(actionColor)
                    .cornerRadius(14)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 0)
    }

    private var header: some View {
        VStack(spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.secondary)
            }

            if let message {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }

    private func actionRow(_ action: ActionSheetAction, isLast: Bool) -> some View {
        Button {
            dismiss()
            action.handler?()
        } label: {
            VStack(spacing: 0) {
                Text(action.title)
                    .font(.avenirMedium(16))
                    .foregroundColor(textColor(for: action.style))
                    .frame(maxWidth: .infinity, minHeight: 56)

                if !isLast {
                    Divider().opacity(0.4)
                }
            }
        }
    }

    private func textColor(for style: ActionSheetAction.Style) -> Color {
        switch style {
        case .default: return Color(hex: "#007AFF")
        case .destructive: return Color(hex: "#FF383C")
        case .cancel: return Color(hex: "#007AFF")
        }
    }
}

final class ActionSheetHostingController: UIHostingController<SystemActionSheetView> {

    init(
        title: String?,
        message: String?,
        actions: [ActionSheetAction]
    ) {
        let view = SystemActionSheetView(
            title: title,
            message: message,
            actions: actions
        )

        super.init(rootView: view)

        modalPresentationStyle = .pageSheet
			let kBottomSafeInset = UIApplication.shared.connectedScenes
			.compactMap({ $0 as? UIWindowScene }).first?.keyWindow?
			.safeAreaInsets.bottom ?? 0
        if let sheet = sheetPresentationController {
            let header: CGFloat = (title == nil && message == nil) ? 0 : 60
            let height = CGFloat(actions.count) * 56 + header + kBottomSafeInset

            sheet.detents = [.custom { _ in height }]
            sheet.preferredCornerRadius = 16
            sheet.prefersGrabberVisible = false
        }
    }

    @MainActor
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
    }
}

public extension UIViewController {

    func presentHomeMenu(
        title: String? = nil,
        message: String? = nil,
        actions: [ActionSheetAction]
    ) {
        let vc = ActionSheetHostingController(
            title: title,
            message: message,
            actions: actions
        )
        vc.view.backgroundColor = .clear
        present(vc, animated: true)
    }
}
