import UIKit

extension BudWebViewController {
    public struct Configuration: Equatable {
        public var progressBarFillColor: UIColor = .tintColor
        public var progressBarTrackColor: UIColor = .secondarySystemFill
        public var isScrollEnabled = true
        public var allowsBackForward = true
        public var bounces = true
        public var title: String? = nil
        /// 浏览器的navigator.userAgent字段
        public var userAgent: String? = nil
        public var timeout: TimeInterval = 60
        public init() {}
    }
}
