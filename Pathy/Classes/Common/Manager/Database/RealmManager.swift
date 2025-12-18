//
//  RealmManager.swift
//  Pathy
//
//  Created by Pan on 2025/12/18.
//

import Foundation
import RealmSwift
import Combine

// MARK: - Realm 错误类型

/// Realm 操作错误枚举
enum RealmError: LocalizedError {
    case initializationFailed(Error)
    case objectNotFound
    case writeFailed(Error)
    case deleteFailed(Error)
    case invalidThread
    case migrationFailed(Error)
    
    var errorDescription: String? {
        switch self {
        case .initializationFailed(let error):
            return "Realm 初始化失败: \(error.localizedDescription)"
        case .objectNotFound:
            return "未找到对象"
        case .writeFailed(let error):
            return "写入失败: \(error.localizedDescription)"
        case .deleteFailed(let error):
            return "删除失败: \(error.localizedDescription)"
        case .invalidThread:
            return "无效的线程访问"
        case .migrationFailed(let error):
            return "数据迁移失败: \(error.localizedDescription)"
        }
    }
}

// MARK: - Realm 管理器

/// Realm 数据库管理器
/// 负责管理 Realm 数据库的所有操作，包括：
/// 1. 数据库配置和初始化
/// 2. 增删改查操作
/// 3. 事务管理
/// 4. 数据库迁移
/// 5. 线程安全
final class RealmManager {
    
    // MARK: - Singleton
    
    static let shared = RealmManager()
    
    // MARK: - Properties
    
    /// 当前数据库版本号（每次 Schema 变更时需要递增）
    private let schemaVersion: UInt64 = 1
    
    /// 数据库文件名
    private let realmFileName = "Pathy.realm"
    
    /// Realm 配置
    private var realmConfiguration: Realm.Configuration {
        var config = Realm.Configuration.defaultConfiguration
        config.schemaVersion = schemaVersion
        config.fileURL = realmFileURL
        config.migrationBlock = migrationBlock
        // 设置是否在首次打开时压缩数据库文件（可选）
        config.shouldCompactOnLaunch = { totalBytes, usedBytes in
            // 当文件大于 100MB 且使用率低于 50% 时压缩
            let oneHundredMB = 100 * 1024 * 1024
            return (totalBytes > oneHundredMB) && (Double(usedBytes) / Double(totalBytes)) < 0.5
        }
        return config
    }
    
    /// 数据库文件路径
    private var realmFileURL: URL? {
        let documentDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        return documentDirectory?.appendingPathComponent(realmFileName)
    }
    
    /// 数据库迁移闭包
    private var migrationBlock: MigrationBlock {
        return { migration, oldSchemaVersion in
            // 示例迁移逻辑
            if oldSchemaVersion < 1 {
                // 版本 0 -> 1 的迁移逻辑
                // migration.enumerateObjects(ofType: YourObject.className()) { oldObject, newObject in
                //     // 迁移处理
                // }
            }
            
            // 如需更多版本迁移，继续添加
            // if oldSchemaVersion < 2 { ... }
        }
    }
    
    // MARK: - Initialization
    
    private init() {
        setupRealm()
    }
    
    // MARK: - Setup
    
    /// 初始化 Realm 配置
    private func setupRealm() {
        Realm.Configuration.defaultConfiguration = realmConfiguration
        
        // 打印数据库路径（调试用）
        #if DEBUG
        if let fileURL = realmFileURL {
            BUDLog("📦 Realm 数据库路径: \(fileURL.path)")
        }
        #endif
    }
    
    // MARK: - Public Methods - 获取 Realm 实例
    
    /// 获取当前线程的 Realm 实例
    /// - Returns: Realm 实例
    /// - Throws: RealmError
    func getRealm() throws -> Realm {
        do {
            return try Realm(configuration: realmConfiguration)
        } catch {
            throw RealmError.initializationFailed(error)
        }
    }
    
    /// 在主线程获取 Realm 实例
    @MainActor
    func getMainRealm() throws -> Realm {
        return try getRealm()
    }
    
    // MARK: - Public Methods - 创建/更新
    
    /// 添加单个对象
    /// - Parameters:
    ///   - object: 要添加的对象
    ///   - update: 如果对象已存在是否更新（需要对象有主键）
    func add<T: Object>(_ object: T, update: Realm.UpdatePolicy = .modified) throws {
        let realm = try getRealm()
        try realm.write {
            realm.add(object, update: update)
        }
    }
    
    /// 添加多个对象
    /// - Parameters:
    ///   - objects: 要添加的对象数组
    ///   - update: 如果对象已存在是否更新（需要对象有主键）
    func add<T: Object>(_ objects: [T], update: Realm.UpdatePolicy = .modified) throws {
        let realm = try getRealm()
        try realm.write {
            realm.add(objects, update: update)
        }
    }
    
    /// 异步添加对象
    /// - Parameters:
    ///   - object: 要添加的对象
    ///   - update: 如果对象已存在是否更新
    func addAsync(_ object: Object, update: Realm.UpdatePolicy = .modified) async throws {
        let realm = try self.getRealm()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            realm.writeAsync {
                realm.add(object, update: update)
            } onComplete: { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    
    /// 在事务中执行写操作
    /// - Parameter block: 写操作闭包
    func write(_ block: @escaping (Realm) -> Void) throws {
        let realm = try getRealm()
        try realm.write {
            block(realm)
        }
    }
    
    /// 异步写操作
    /// - Parameters:
    ///   - block: 写操作闭包
    func writeAsync(_ block: @escaping (Realm) -> Void) async throws {
        let realm = try self.getRealm()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            realm.writeAsync {
                block(realm)
            } onComplete: { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    
    // MARK: - Public Methods - 查询
    
    /// 获取所有指定类型的对象
    /// - Parameter type: 对象类型
    /// - Returns: Results 集合
    func objects<T: Object>(_ type: T.Type) throws -> Results<T> {
        let realm = try getRealm()
        return realm.objects(type)
    }
    
    /// 根据主键获取对象
    /// - Parameters:
    ///   - type: 对象类型
    ///   - primaryKey: 主键值
    /// - Returns: 对象（如果存在）
    func object<T: Object, K>(ofType type: T.Type, forPrimaryKey primaryKey: K) throws -> T? {
        let realm = try getRealm()
        return realm.object(ofType: type, forPrimaryKey: primaryKey)
    }
    
    /// 根据条件查询对象
    /// - Parameters:
    ///   - type: 对象类型
    ///   - predicate: 查询条件
    /// - Returns: 符合条件的 Results 集合
    func objects<T: Object>(_ type: T.Type, filter predicate: NSPredicate) throws -> Results<T> {
        let realm = try getRealm()
        return realm.objects(type).filter(predicate)
    }
    
    /// 根据条件字符串查询对象
    /// - Parameters:
    ///   - type: 对象类型
    ///   - format: 查询条件格式字符串
    ///   - args: 参数
    /// - Returns: 符合条件的 Results 集合
    func objects<T: Object>(_ type: T.Type, filter format: String, _ args: Any...) throws -> Results<T> {
        let realm = try getRealm()
        return realm.objects(type).filter(format, args)
    }
    
    /// 获取对象数量
    /// - Parameter type: 对象类型
    /// - Returns: 对象数量
    func count<T: Object>(_ type: T.Type) throws -> Int {
        let realm = try getRealm()
        return realm.objects(type).count
    }
    
    /// 查询是否存在指定对象
    /// - Parameters:
    ///   - type: 对象类型
    ///   - primaryKey: 主键值
    /// - Returns: 是否存在
    func exists<T: Object, K>(ofType type: T.Type, forPrimaryKey primaryKey: K) throws -> Bool {
        return try object(ofType: type, forPrimaryKey: primaryKey) != nil
    }
    
    // MARK: - Public Methods - 删除
    
    /// 删除单个对象
    /// - Parameter object: 要删除的对象
    func delete<T: Object>(_ object: T) throws {
        let realm = try getRealm()
        try realm.write {
            realm.delete(object)
        }
    }
    
    /// 删除多个对象
    /// - Parameter objects: 要删除的对象数组
    func delete<T: Object>(_ objects: [T]) throws {
        let realm = try getRealm()
        try realm.write {
            realm.delete(objects)
        }
    }
    
    /// 删除 Results 中的所有对象
    /// - Parameter results: 要删除的 Results 集合
    func delete<T: Object>(_ results: Results<T>) throws {
        let realm = try getRealm()
        try realm.write {
            realm.delete(results)
        }
    }
    
    /// 根据主键删除对象
    /// - Parameters:
    ///   - type: 对象类型
    ///   - primaryKey: 主键值
    /// - Returns: 是否删除成功
    @discardableResult
    func delete<T: Object, K>(ofType type: T.Type, forPrimaryKey primaryKey: K) throws -> Bool {
        guard let object = try object(ofType: type, forPrimaryKey: primaryKey) else {
            return false
        }
        try delete(object)
        return true
    }
    
    /// 删除指定类型的所有对象
    /// - Parameter type: 对象类型
    func deleteAll<T: Object>(_ type: T.Type) throws {
        let realm = try getRealm()
        let objects = realm.objects(type)
        try realm.write {
            realm.delete(objects)
        }
    }
    
    /// 删除数据库中的所有数据
    func deleteAllData() throws {
        let realm = try getRealm()
        try realm.write {
            realm.deleteAll()
        }
    }
    
    // MARK: - Public Methods - 更新
    
    /// 更新对象属性
    /// - Parameters:
    ///   - object: 要更新的对象
    ///   - block: 更新闭包
    func update<T: Object>(_ object: T, with block: @escaping (T) -> Void) throws {
        let realm = try getRealm()
        try realm.write {
            block(object)
        }
    }
    
    /// 根据主键更新或创建对象
    /// - Parameters:
    ///   - type: 对象类型
    ///   - value: 属性字典（必须包含主键）
    func createOrUpdate<T: Object>(_ type: T.Type, value: [String: Any]) throws {
        let realm = try getRealm()
        try realm.write {
            realm.create(type, value: value, update: .modified)
        }
    }
    
    // MARK: - Public Methods - 观察
    
    /// 观察 Results 变化
    /// - Parameters:
    ///   - type: 对象类型
    ///   - block: 变化回调
    /// - Returns: 观察令牌（需要持有以保持观察）
    func observe<T: Object>(_ type: T.Type, onChange block: @escaping (RealmCollectionChange<Results<T>>) -> Void) throws -> NotificationToken {
        let realm = try getRealm()
        let results = realm.objects(type)
        return results.observe(block)
    }
    
    /// 观察单个对象变化
    /// - Parameters:
    ///   - object: 要观察的对象
    ///   - block: 变化回调
    /// - Returns: 观察令牌
    func observe<T: Object>(_ object: T, onChange block: @escaping (ObjectChange<T>) -> Void) -> NotificationToken {
        return object.observe(block)
    }
    
    // MARK: - Public Methods - 工具方法
    
    /// 刷新当前 Realm
    func refresh() throws {
        let realm = try getRealm()
        realm.refresh()
    }
    
    /// 获取数据库文件大小（字节）
    func getDatabaseSize() -> Int64? {
        guard let fileURL = realmFileURL else { return nil }
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            return attributes[.size] as? Int64
        } catch {
            return nil
        }
    }
    
    /// 压缩数据库
    func compactDatabase() throws {
        guard let fileURL = realmFileURL else { return }
        
        let config = realmConfiguration
        
        // 创建临时文件路径
        let tempFileURL = fileURL.deletingLastPathComponent().appendingPathComponent("temp.realm")
        
        // 复制到临时文件
        let realm = try getRealm()
        try realm.writeCopy(toFile: tempFileURL, encryptionKey: config.encryptionKey)
        
        // 关闭所有 Realm 实例（这里无法直接关闭，需要确保没有其他引用）
        // 替换文件
        try FileManager.default.removeItem(at: fileURL)
        try FileManager.default.moveItem(at: tempFileURL, to: fileURL)
    }
    
    /// 删除数据库文件
    func deleteDatabaseFile() throws {
        guard let fileURL = realmFileURL else { return }
        
        let realmURLs = [
            fileURL,
            fileURL.appendingPathExtension("lock"),
            fileURL.appendingPathExtension("note"),
            fileURL.appendingPathExtension("management")
        ]
        
        for url in realmURLs {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        }
    }
}

// MARK: - Combine 支持

extension RealmManager {
    
    /// 获取对象集合的 Publisher
    /// - Parameter type: 对象类型
    /// - Returns: AnyPublisher
    func objectsPublisher<T: Object>(_ type: T.Type) throws -> AnyPublisher<Results<T>, Error> {
        let realm = try getRealm()
        let results = realm.objects(type)
        
        return results.collectionPublisher
            .freeze()
            .eraseToAnyPublisher()
    }
    
    /// 获取单个对象的 Publisher
    /// - Parameter object: 要观察的对象
    /// - Returns: AnyPublisher
    func objectPublisher<T: Object>(_ object: T) -> AnyPublisher<T, Error> {
        return object.objectWillChange
            .map { _ in object }
            .setFailureType(to: Error.self)
            .eraseToAnyPublisher()
    }
}

// MARK: - 便捷扩展

extension Object {
    
    /// 保存当前对象到数据库
    /// - Parameter update: 更新策略
    func save(update: Realm.UpdatePolicy = .modified) throws {
        try RealmManager.shared.add(self, update: update)
    }
    
    /// 异步保存当前对象
    /// - Parameters:
    ///   - update: 更新策略
    ///   - completion: 完成回调
    func saveAsync(update: Realm.UpdatePolicy = .modified, completion: @escaping (Result<Void, Error>) -> Void) async throws {
        try await RealmManager.shared.addAsync(self, update: update)
    }
    
    /// 从数据库删除当前对象
    func remove() throws {
        try RealmManager.shared.delete(self)
    }
}

// MARK: - 线程安全引用

/// 线程安全的 Realm 对象引用
struct ThreadSafeReference<T: Object> {
    private let reference: RealmSwift.ThreadSafeReference<T>
    
    init(_ object: T) {
        self.reference = RealmSwift.ThreadSafeReference(to: object)
    }
    
    /// 在当前线程解析对象
    /// - Returns: 解析后的对象（如果有效）
    func resolve() throws -> T? {
        let realm = try RealmManager.shared.getRealm()
        return realm.resolve(reference)
    }
}

