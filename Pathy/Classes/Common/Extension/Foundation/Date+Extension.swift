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
