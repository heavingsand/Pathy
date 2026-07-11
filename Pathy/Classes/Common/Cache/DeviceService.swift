//
//  DeviceService.swift
//  Pathy
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import Security

/// 设备标识服务：基于 Keychain 持久化一个 UUID，用于匿名登录的 deviceId
enum DeviceService {

    private static let service = "com.pathy.device"
    private static let account = "com.pathy.deviceId"

    /// 持久化设备唯一标识（Keychain 存储，App 卸载重装后依然保留同一个值）
    static var deviceId: String {
        if let existing = readFromKeychain() {
            return existing
        }
        let generated = UUID().uuidString
        saveToKeychain(generated)
        return generated
    }

    // MARK: - Private

    private static func readFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func saveToKeychain(_ value: String) {
        guard let data = value.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(attributes as CFDictionary, nil)
    }
}
