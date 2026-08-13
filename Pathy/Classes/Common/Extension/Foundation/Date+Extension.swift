//
//  Date+Extension.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import Foundation

extension Date {
    /// 用户所在时区、当天 0 点对应的 unix 秒。v2 接口服务端按 timeZone 请求头
    /// 把日期参数归一化为日历日（传当日任意时刻均可），本地 0 点值天然落在正确的天；
    /// 客户端各处按天缓存 key 也统一用该属性计算。
    var activityDayUnixSeconds: Int {
        Int(Calendar.current.startOfDay(for: self).timeIntervalSince1970)
    }
}

// MARK: - Formatters

extension DateFormatter {
    /// "Jun 21, 2026"（POSIX locale 固定英文输出）
    static let budMonthDayYear = DateFormatter().then {
        $0.locale = Locale(identifier: "en_US_POSIX")
        $0.dateFormat = "MMM d, yyyy"
    }

    /// "3:30 PM"（POSIX locale 保证 24 小时制系统下仍输出 12 小时制 AM/PM）
    static let budHourMinuteMeridiem = DateFormatter().then {
        $0.locale = Locale(identifier: "en_US_POSIX")
        $0.dateFormat = "h:mm a"
    }
}
