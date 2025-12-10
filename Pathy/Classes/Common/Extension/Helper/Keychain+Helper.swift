//
//  Keychain+Helper.swift
//  Selfie2pro
//
//  Created by Pan on 2025/5/16.
//

import Foundation
import Security

struct KeychainHelper {
    
    /// 获取本机的持久化 uuid
    static func getPersistentUUID() -> String {
        let key = "com.pointone.portria"

        if let uuid = KeychainHelper.loadString(key: key) {
            return uuid
        }

        let newUUID = UUID().uuidString
        KeychainHelper.save(key: key, string: newUUID)
        return newUUID
    }

    /// 保存数据到 Keychain
    @discardableResult
    static func save(key: String, data: Data) -> Bool {
        // 先删除旧的项（避免重复）
        let query: [String: Any] = [
            kSecClass as String       : kSecClassGenericPassword,
            kSecAttrAccount as String : key
        ]
        SecItemDelete(query as CFDictionary)

        // 添加新的数据
        let attributes: [String: Any] = [
            kSecClass as String       : kSecClassGenericPassword,
            kSecAttrAccount as String : key,
            kSecValueData as String   : data
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        return status == errSecSuccess
    }

    /// 从 Keychain 读取数据
    static func load(key: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String       : kSecClassGenericPassword,
            kSecAttrAccount as String : key,
            kSecReturnData as String  : kCFBooleanTrue as Any,
            kSecMatchLimit as String  : kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess {
            return result as? Data
        }
        return nil
    }

    /// 从 Keychain 删除数据
    @discardableResult
    static func delete(key: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String       : kSecClassGenericPassword,
            kSecAttrAccount as String : key
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess
    }

    /// 保存字符串到 Keychain（快捷方法）
    @discardableResult
    static func save(key: String, string: String) -> Bool {
        guard let data = string.data(using: .utf8) else { return false }
        return save(key: key, data: data)
    }

    /// 从 Keychain 加载字符串（快捷方法）
    static func loadString(key: String) -> String? {
        guard let data = load(key: key) else { return nil }
        return String(data: data, encoding: .utf8)
    }
    
}
