import Foundation

extension BudWebViewController {
    public enum Status {
        case idle
        case start
        case loading(URL)
        case finish
        case failed(Error)
    }
}
