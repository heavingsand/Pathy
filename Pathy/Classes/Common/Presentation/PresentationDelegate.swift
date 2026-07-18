import UIKit

@objc public protocol PresentationDelegate: NSObjectProtocol {
    @objc optional func didTapBackground(_ presentationController: UIPresentationController)
    @objc optional func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool
}
