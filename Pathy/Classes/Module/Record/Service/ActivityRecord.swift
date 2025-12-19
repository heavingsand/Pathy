//
//  ActivityRecord.swift
//  Pathy
//
//  Created by Pan on 2025/12/18.
//

import Foundation
import RealmSwift
import CoreLocation
import UIKit

// MARK: - 活动记录模型

/// 活动记录 - 存储单次运动的数据
final class ActivityRecord: Object, ObjectKeyIdentifiable {
    
    // MARK: - Properties
    
    /// 唯一标识符
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    
    /// 活动标题
    @Persisted var title: String = ""
    
    /// 活动描述/备注
    @Persisted var notes: String = ""
    
    /// 创建时间
    @Persisted var createdAt: Date = Date()
    
    /// 活动日期（用于按日期查询）
    @Persisted(indexed: true) var activityDate: Date = Date()
    
    /// 运动时长（秒）
    @Persisted var duration: Double = 0
    
    /// 总距离（米）
    @Persisted var distance: Double = 0
    
    /// 平均速度（米/秒）
    @Persisted var averageSpeed: Double = 0
    
    /// 轨迹图片文件名
    @Persisted var trackImageName: String = ""
    
    /// 轨迹数据（JSON格式存储的坐标点）
    @Persisted var trackDataJSON: String = ""
    
    // MARK: - Computed Properties
    
    /// 获取轨迹图片的完整路径
    var trackImagePath: String? {
        guard !trackImageName.isEmpty else { return nil }
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        return documentsPath?.appendingPathComponent("TrackImages").appendingPathComponent(trackImageName).path
    }
    
    /// 获取轨迹图片
    var trackImage: UIImage? {
        guard let path = trackImagePath else { return nil }
        return UIImage(contentsOfFile: path)
    }
    
    /// 格式化的时长字符串
    var formattedDuration: String {
        let hours = Int(duration) / 3600
        let minutes = (Int(duration) % 3600) / 60
        let seconds = Int(duration) % 60
        
        if hours > 0 {
            return String(format: "%dh %dm %ds", hours, minutes, seconds)
        } else if minutes > 0 {
            return String(format: "%dm %ds", minutes, seconds)
        } else {
            return String(format: "%ds", seconds)
        }
    }
    
    /// 格式化的距离字符串（英里）
    var formattedDistanceMiles: String {
        let miles = distance / 1609.34
        return String(format: "%.2f mi", miles)
    }
    
    /// 格式化的距离字符串（公里）
    var formattedDistanceKm: String {
        let km = distance / 1000.0
        return String(format: "%.2f km", km)
    }
    
    /// 格式化的平均速度字符串（英里/小时）
    var formattedSpeedMph: String {
        guard averageSpeed > 0 else { return "-.- mph" }
        let mph = averageSpeed * 2.237
        return String(format: "%.1f mph", mph)
    }
    
    /// 格式化的平均速度字符串（公里/小时）
    var formattedSpeedKmh: String {
        guard averageSpeed > 0 else { return "-.- km/h" }
        let kmh = averageSpeed * 3.6
        return String(format: "%.1f km/h", kmh)
    }
    
    // MARK: - Initialization
    
    /// 便捷初始化方法
    convenience init(
        title: String,
        notes: String = "",
        duration: Double,
        distance: Double,
        averageSpeed: Double,
        trackImageName: String = "",
        trackSegments: [[CLLocationCoordinate2D]] = []
    ) {
        self.init()
        self.title = title
        self.notes = notes
        self.duration = duration
        self.distance = distance
        self.averageSpeed = averageSpeed
        self.trackImageName = trackImageName
        self.activityDate = Calendar.current.startOfDay(for: Date())
        
        // 将轨迹数据转为JSON
        if !trackSegments.isEmpty {
            self.trackDataJSON = encodeTrackSegments(trackSegments)
        }
    }
    
    // MARK: - Track Data Encoding/Decoding
    
    /// 编码轨迹数据为JSON字符串
    private func encodeTrackSegments(_ segments: [[CLLocationCoordinate2D]]) -> String {
        let data = segments.map { segment in
            segment.map { ["lat": $0.latitude, "lng": $0.longitude] }
        }
        
        guard let jsonData = try? JSONSerialization.data(withJSONObject: data),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return ""
        }
        return jsonString
    }
    
    /// 解码JSON字符串为轨迹数据
    func decodeTrackSegments() -> [[CLLocationCoordinate2D]] {
        guard !trackDataJSON.isEmpty,
              let data = trackDataJSON.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[[String: Double]]] else {
            return []
        }
        
        return array.map { segment in
            segment.compactMap { dict in
                guard let lat = dict["lat"], let lng = dict["lng"] else { return nil }
                return CLLocationCoordinate2D(latitude: lat, longitude: lng)
            }
        }
    }
}

// MARK: - ActivityRecord 管理扩展

extension ActivityRecord {
    
    /// 保存轨迹图片到文件系统
    /// - Parameter image: 要保存的图片
    /// - Returns: 保存的文件名
    static func saveTrackImage(_ image: UIImage) -> String? {
        // 创建存储目录
        guard let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        
        let imagesDirectory = documentsPath.appendingPathComponent("TrackImages")
        
        // 创建目录（如果不存在）
        if !FileManager.default.fileExists(atPath: imagesDirectory.path) {
            try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        }
        
        // 生成文件名
        let fileName = "track_\(UUID().uuidString).jpg"
        let filePath = imagesDirectory.appendingPathComponent(fileName)
        
        // 压缩并保存图片
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            return nil
        }
        
        do {
            try imageData.write(to: filePath)
            return fileName
        } catch {
            BUDLog("Failed to save track image: \(error)")
            return nil
        }
    }
    
    /// 删除轨迹图片
    func deleteTrackImage() {
        guard let path = trackImagePath else { return }
        try? FileManager.default.removeItem(atPath: path)
    }
}

// MARK: - ActivityRecordService

/// 活动记录服务 - 提供CRUD操作
final class ActivityRecordService {
    
    static let shared = ActivityRecordService()
    
    private init() {}
    
    // MARK: - Create
    
    /// 保存活动记录
    func save(_ record: ActivityRecord) throws {
        try RealmManager.shared.add(record, update: .modified)
    }
    
    // MARK: - Read
    
    /// 获取所有记录
    func getAllRecords() throws -> [ActivityRecord] {
        let results = try RealmManager.shared.objects(ActivityRecord.self)
        return Array(results.sorted(byKeyPath: "createdAt", ascending: false))
    }
    
    /// 获取指定日期的记录
    func getRecords(for date: Date) throws -> [ActivityRecord] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        guard let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else {
            return []
        }
        
        let predicate = NSPredicate(format: "activityDate >= %@ AND activityDate < %@", startOfDay as NSDate, endOfDay as NSDate)
        let results = try RealmManager.shared.objects(ActivityRecord.self, filter: predicate)
        return Array(results.sorted(byKeyPath: "createdAt", ascending: false))
    }
    
    /// 根据ID获取记录
    func getRecord(by id: String) throws -> ActivityRecord? {
        return try RealmManager.shared.object(ofType: ActivityRecord.self, forPrimaryKey: id)
    }
    
    // MARK: - Update
    
    /// 更新记录
    func update(_ record: ActivityRecord, title: String? = nil, notes: String? = nil) throws {
        try RealmManager.shared.update(record) { record in
            if let title = title {
                record.title = title
            }
            if let notes = notes {
                record.notes = notes
            }
        }
    }
    
    // MARK: - Delete
    
    /// 删除记录
    func delete(_ record: ActivityRecord) throws {
        // 先删除关联的图片文件
        record.deleteTrackImage()
        // 再删除数据库记录
        try RealmManager.shared.delete(record)
    }
    
    /// 根据ID删除记录
    func delete(by id: String) throws {
        guard let record = try getRecord(by: id) else { return }
        try delete(record)
    }
}

