//
//  Date+Extension.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import Foundation

extension Date {
    /// 用户所在时区、当天 0 点对应的 unix 秒；创建活动与按天查询必须用同一属性计算，
    /// 否则与后端"精确匹配"的约定对不上。
    var activityDayUnixSeconds: Int {
        Int(Calendar.current.startOfDay(for: self).timeIntervalSince1970)
    }
}
