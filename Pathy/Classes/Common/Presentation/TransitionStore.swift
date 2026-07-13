import UIKit

enum TransitionStore {
    // 不能用 VC 作 key（会被强引用），改用 ObjectIdentifier
    private static var bag = [Box: Any]()

    static func save(_ delegate: AnyObject, for vc: UIViewController) {
        bag[Box(pointee: vc)] = delegate
    }
    static func remove(for vc: UIViewController) {
        while let index = self.bag.firstIndex(where: { $0.key == vc }) {
            bag.remove(at: index)
        }
        
    }
    static func remove(value: AnyObject) {
        while let index = self.bag.firstIndex(where: { ($0.value as AnyObject) === value }) {
            bag.remove(at: index)
        }
    }
}

private struct Box{
    var pointee: AnyObject?
    let id = UUID()
    
    
}
extension Box: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

extension Box: Equatable {
    static func ==(lhs: Self, rhs: Self) -> Bool {
        if let lp = lhs.pointee, let rp = rhs.pointee {
            return lp === rp
        }
        return false
    }
    static func ==(lhs: Self, rhs: AnyObject) -> Bool {
        if let lp = lhs.pointee {
            return lp === rhs
        }
        return false
    }
}
