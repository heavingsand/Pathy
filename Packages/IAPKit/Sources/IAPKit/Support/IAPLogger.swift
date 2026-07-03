//
//  IAPLogger.swift
//  IAPKit
//
//  Created by liujie on 2026/7/2.
//

import Foundation
import os

/// 库内日志（无状态 → enum）。
internal enum IAPLogger {

    private static let logger = Logger(subsystem: "com.iapkit", category: "IAPKit")

    internal static func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
    }

    internal static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    internal static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }
}
