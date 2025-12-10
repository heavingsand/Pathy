import Foundation
import UIKit
import Alamofire
import DeviceKit

/// 网络环境类型
enum BUDNetworkEnvironment {
    case development    // 开发环境
    case staging        // 测试环境
    case production     // 生产环境
    case local          // 本地环境
    
    var baseURL: String {
        switch self {
        case .development:
            return "https://ai-portria-api-test.budcreate.xyz"
        case .staging:
            return "https://ai-portria-api-test.budcreate.xyz"
        case .production:
            return "https://ai-portria-api.budcreate.xyz"
        case .local:
            return "http://10.10.0.206:8000"
        }
    }
}

/// 网络配置类
struct BUDNetworkConfig {
    
    // MARK: - Properties
    
    /// 当前环境
    static var environment: BUDNetworkEnvironment = {
        #if DEBUG
        return .development
        #else
        return .staging
        #endif
    }()
    
    /// 基础URL
    static var baseURL: String {
        return environment.baseURL
    }
    
    /// 默认请求头
    static var defaultHeaders: HTTPHeaders {
        let device = Device.current
        let info = Bundle.main.infoDictionary
        
        var headers: HTTPHeaders = [
            "Content-Type": "application/json",
            "Accept": "application/json",
            "X-Environment": String(describing: environment),
            "user-type": Setting.appPackageType.headerDescription,
            "systemVersion": device.systemVersion ?? "",
            "systemName": device.systemName ?? "",
            "deviceName": device.name ?? "",
            "phoneName": device.description,
            "uuid": KeychainHelper.getPersistentUUID(),
            "api-version": "5",
            "account-id": StatisticManage.shared.appAccountToken().uuidString,
            "bundle-id": Bundle.main.bundleIdentifier ?? "",
            "app-version": info?["CFBundleShortVersionString"] as? String ?? "",
            "build-version": info?["CFBundleVersion"] as? String ?? "",
            "app-name": info?["CFBundleDisplayName"] as? String ?? "portra"
        ]
        
        // 添加认证token
        if let token = UserDefaults.standard.string(forKey: "auth_token") {
            headers["Authorization"] = "Bearer \(token)"
        }
        
        return headers
    }
    
    /// 默认参数
    static var defaultParameters: Parameters {
        return [
            "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
            "platform": "iOS",
            "device_id": UIDevice.current.identifierForVendor?.uuidString ?? ""
        ]
    }
    
    // MARK: - Methods
    
    /// 切换环境
    /// - Parameter environment: 目标环境
    static func switchEnvironment(_ environment: BUDNetworkEnvironment) {
        self.environment = environment
        // 可以在这里添加环境切换时的其他操作，比如清除缓存等
        NotificationCenter.default.post(name: .networkEnvironmentDidChange, object: nil)
    }
}

// MARK: - Notification Names

extension Notification.Name {
    /// 环境切换通知
    static let networkEnvironmentDidChange = Notification.Name("BUDNetworkEnvironmentDidChange")
} 
