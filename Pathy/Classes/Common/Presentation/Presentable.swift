import UIKit

public protocol Presentable {}

extension Presentable {
    public var presentation: PresentableInstance<Self> {
        PresentableInstance(self)
    }
    public static var presentation: PresentableNamespace<Self> {
        PresentableNamespace<Self>()
    }
}

public final class PresentableInstance<Base> {
    let base: Base
    init(_ base: Base) {
        self.base = base
    }
	deinit {}
}
public final class PresentableNamespace<Base> {
    let base: Base.Type
    init() {
        self.base = Base.self
    }
	deinit {}
}

extension UIViewController: Presentable {}

extension Notification.Name {
    /// 任意 Popup/Sheet 转场结束（已关闭）。供等待「干净根」时机的逻辑补触发。
    public static let presentationDidDismiss = Notification.Name("presentationDidDismiss")
}
