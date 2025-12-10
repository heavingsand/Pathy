//
//  Date+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/9.
//

import Foundation

public extension Date {
    /// 获取当前 秒级 时间戳 - 10位
    var timeStamp: String {
        let timeStamp = timeStampNumber
        return "\(timeStamp)"
    }

    /// 秒级
    var timeStampNumber: Int64 {
        let timeInterval: TimeInterval = timeIntervalSince1970
        return Int64(timeInterval)
    }

    /// 获取当前 毫秒级 时间戳 - 13位
    var milliStamp: String {
        let millisecond = milliStampNumber
        return "\(millisecond)"
    }

    var milliStampNumber: Int64 {
        let timeInterval: TimeInterval = timeIntervalSince1970
        return CLongLong(round(timeInterval * 1000))
    }
    
    /// 获取当前系统时区 格式 GMT+0800
    var timeZoneString: String {
        let offset = NSTimeZone.system.secondsFromGMT()
        let offsetHours = offset / 3600
        var zoneStr = ""
        if offsetHours < 0 {
            let absHour = abs(offsetHours)
            if offsetHours > -10 {
                zoneStr = "GMT-0\(absHour)00"
            } else {
                zoneStr = "GMT-\(absHour)00"
            }
        } else {
            if offsetHours < 10 {
                zoneStr = "GMT+0\(offsetHours)00"
            } else {
                zoneStr = "GMT+\(offsetHours)00"
            }
        }
        return zoneStr
    }
    
    /// 判断两日期是否为同一天（自动考虑时区）
    func isSameDay(as otherDate: Date) -> Bool {
        return Calendar.current.isDate(self, inSameDayAs: otherDate)
    }
    
}

public extension DateFormatter {
    convenience init(format: String, timeZone: TimeZone? = nil) {
        self.init()
        self.dateFormat = format
        if let timeZone = timeZone {
            self.timeZone = timeZone
        }
    }
}

public extension Date {
    static func dateFromString(dateString: String, format: String, timeZone: TimeZone? = nil) -> Date? {
        let formatter = DateFormatter.init(format: format, timeZone: timeZone)
        return formatter.date(from: dateString)
    }

    func dateString(format: String, timeZone: TimeZone? = nil) -> String {
        let formatter = DateFormatter.init(format: format, timeZone: timeZone)
        return formatter.string(from: self)
    }
}

extension TimeInterval {
    
    /// 时间戳格式化成字符串
    func formattedDateString(format: String = "MM/dd/yy") -> String {
        struct FormatterCache {
            static var cache = [String: DateFormatter]()
            static func formatter(for format: String) -> DateFormatter {
                if let cached = cache[format] {
                    return cached
                }
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US") // 固定英文格式
                formatter.dateFormat = format
                cache[format] = formatter
                return formatter
            }
        }

        let formatter = FormatterCache.formatter(for: format)
        return formatter.string(from: Date(timeIntervalSince1970: self))
    }
    
}
