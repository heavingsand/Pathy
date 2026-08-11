//
//  TripVideoSharing.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import Foundation
import UIKit

/// 成片分享：拷贝到 tmp 并以标题命名后拉起系统分享面板（播放器与 History 共用）
enum TripVideoSharing {

	@MainActor
	static func presentShareSheet(
		for record: TripVideoRecord,
		from presenter: UIViewController,
		sourceView: UIView
	) {
		let shareURL = FileManager.default.temporaryDirectory
			.appendingPathComponent("\(record.title).mp4")
		do {
			try? FileManager.default.removeItem(at: shareURL)
			try FileManager.default.copyItem(at: VideoTaskStore.videoURL(for: record), to: shareURL)
		} catch {
			BUDLog("Failed to prepare share video: \(error)")
			return
		}
		let activityController = UIActivityViewController(
			activityItems: [shareURL], applicationActivities: nil
		)
		activityController.popoverPresentationController?.sourceView = sourceView
		// 系统分享面板不走 presentation 命名空间（其仅针对自定义 Sheet/Popup）
		presenter.present(activityController, animated: true)
	}
}
