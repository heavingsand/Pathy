//
//  BetterCodable+Helper.swift
//  Selfie2pro
//
//  Created by Pan on 2025/5/21.
//

import Foundation
import BetterCodable

/// 空字符串解析策略
public typealias DefaultEmptyString = DefaultCodable<DefaultEmptyStringStrategy>
public struct DefaultEmptyStringStrategy: DefaultCodableStrategy {
    public static var defaultValue: String { return "" }
}

/// 空 Int 解析策略
public typealias DefaultZero = DefaultCodable<DefaultZeroStrategy>
public enum DefaultZeroStrategy: DefaultCodableStrategy {
    public static var defaultValue: Int { 0 }
}

/// 从字典、数组转换为自定义模型的快捷方法
extension Decodable {
    
    /// 从 NSDictionary 转换为指定的 Decodable 类型
    static func fromDictionary(_ dictionary: NSDictionary) -> Self? {
        do {
            let data = try JSONSerialization.data(withJSONObject: dictionary, options: [])
            return try JSONDecoder().decode(Self.self, from: data)
        } catch {
            BUDLog("\(self) fromDictionary failed: \(error)")
            return nil
        }
    }
    
    /// 从 NSArray 转换为指定的 Decodable 类型数组
    static func fromArray(_ array: NSArray) -> [Self]? {
        do {
            let data = try JSONSerialization.data(withJSONObject: array, options: [])
            return try JSONDecoder().decode([Self].self, from: data)
        } catch {
            BUDLog("\(self) fromArray failed: \(error)")
            return nil
        }
    }
}

/// 自定义模型格式化输出
protocol JSONCustomStringConvertible: Encodable, CustomStringConvertible {}
extension JSONCustomStringConvertible {
    var description: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        if let data = try? encoder.encode(self),
           let jsonString = String(data: data, encoding: .utf8) {
            return jsonString
        }
        return "{}"
    }
}

// MARK: - 枚举默认值策略

/*
 使用方法：
 1. 定义你的枚举类型
 enum MyEnum: String, Codable, Equatable, Hashable {
     case optionA
     case optionB
 }
 
 2. 创建默认值提供者
 enum DefaultMyEnumProvider: DefaultEnumValueProvider {
     static var defaultEnumValue: MyEnum { .optionA }
 }
 
 3. 在模型中使用
 struct MyModel: Codable {
     @DefaultEnum<DefaultMyEnumProvider> var myEnum: MyEnum
 }
 */

/// 通用枚举默认值策略协议
public protocol DefaultEnumValueProvider {
    associatedtype EnumType: RawRepresentable & Codable where EnumType.RawValue: Codable
    static var defaultEnumValue: EnumType { get }
}

/// 通用枚举默认值策略
public struct DefaultEnumStrategy<Provider: DefaultEnumValueProvider>: DefaultCodableStrategy where Provider.EnumType: Equatable {
    public static var defaultValue: Provider.EnumType {
        return Provider.defaultEnumValue
    }
}

/// 通用枚举默认值类型别名
public typealias DefaultEnum<Provider: DefaultEnumValueProvider> = DefaultCodable<DefaultEnumStrategy<Provider>> where Provider.EnumType: Equatable


