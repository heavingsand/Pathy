import UIKit

public struct PopupStyle {
    public var backgroundColor: UIColor
    public var animationDuration: TimeInterval = 0.4
    public init(backgroundColor: UIColor = .black.withAlphaComponent(0.6)) {
        self.backgroundColor = backgroundColor
    }
}
