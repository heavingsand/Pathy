import Foundation
import Combine

open class BudWebViewModel {
    
    @Published public internal(set) var progress: Double = 0
    @Published public internal(set) var status: BudWebViewController.Status = .idle
    
    
    public init() {
    }

}
