//
//  TrialReminderScheduler.swift
//  Pathy
//
//  Created by liujie on 2026/7/6.
//

import Foundation
import UserNotifications

/// 试用期第 2 天本地推送：试用套餐购买成功后调用，
/// 仅在推送权限已授权时安排（本期不负责请求授权）。
enum TrialReminderScheduler {

	static let identifier = "paywall.trial.day2Reminder"

	/// 订阅时间 + 48h 触发；验证时可临时改短
	private static let interval: TimeInterval = 48 * 3600

	static func scheduleDay2Reminder() async {
		let center = UNUserNotificationCenter.current()
		let status = await center.notificationSettings().authorizationStatus
		guard status == .authorized || status == .provisional || status == .ephemeral else {
			Logger.info("[Paywall] Notifications not authorized (\(status.rawValue)), skip day-2 reminder")
			return
		}
		// 固定 identifier，重复购买（沙盒续期等）覆盖旧请求，保持幂等
		center.removePendingNotificationRequests(withIdentifiers: [identifier])
		let content = UNMutableNotificationContent()
		content.title = "Pathloop"
		content.body = "It's Day 2 — keep tracking your drives and mapping every route, and make the most of your access!"
		content.sound = .default
		let request = UNNotificationRequest(
			identifier: identifier,
			content: content,
			trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
		)
		do {
			try await center.add(request)
			Logger.info("[Paywall] Day-2 trial reminder scheduled in \(Int(interval))s")
		} catch {
			// 推送是尽力而为，失败不影响购买流程
			Logger.error("[Paywall] Failed to schedule day-2 reminder: \(error)")
		}
	}
}
