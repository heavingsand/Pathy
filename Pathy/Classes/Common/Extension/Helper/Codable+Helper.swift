//
//  Codable+Helper.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/25.
//

import Foundation

// MARK: - Int-Bool属性包装器

@propertyWrapper
struct IntToBool: Codable, Hashable {
    var wrappedValue: Bool
    
    init(wrappedValue: Bool) {
        self.wrappedValue = wrappedValue
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let intValue = try container.decode(Int.self)
        self.wrappedValue = intValue != 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(wrappedValue ? 1 : 0)
    }
}

// MARK: - 字典解析

extension Encodable {
    func toDictionary() -> [String: Any]? {
        do {
            let data = try JSONEncoder().encode(self)
            let object = try JSONSerialization.jsonObject(with: data, options: [])
            return object as? [String: Any]
        } catch {
            BUDLog("❌ 转换失败: \(error)")
            return nil
        }
    }

    func printDictionary(prefix: String = "") {
        if let dict = self.toDictionary() {
            BUDLog("\(prefix)\(dict)")
        } else {
            BUDLog("⚠️ 无法转换为字典")
        }
    }
}
