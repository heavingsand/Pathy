//
//  TripVideoComposer.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import AVFoundation
import Foundation

/// 把按序渲染的分段 mp4 无损拼接为最终成片（passthrough，不重编码）
enum TripVideoComposer {

	enum ComposerError: Error {
		case emptyChunks
		case missingVideoTrack
		case durationMismatch(expected: Double, actual: Double)
		case exportSessionUnavailable
		case exportFailed(Error?)
	}

	/// - Parameter expectedDuration: 期望总时长（秒）；分片总和偏差超过约一帧时抛错，
	///   兜住"孤儿/重复分片被静默拼进成片"的通道
	static func compose(
		chunkURLs: [URL],
		outputURL: URL,
		expectedDuration: Double? = nil
	) async throws {
		guard !chunkURLs.isEmpty else { throw ComposerError.emptyChunks }

		let composition = AVMutableComposition()
		guard let track = composition.addMutableTrack(
			withMediaType: .video,
			preferredTrackID: kCMPersistentTrackID_Invalid
		) else {
			throw ComposerError.missingVideoTrack
		}

		var cursor = CMTime.zero
		for url in chunkURLs {
			let asset = AVURLAsset(url: url)
			guard let source = try await asset.loadTracks(withMediaType: .video).first else {
				throw ComposerError.missingVideoTrack
			}
			let duration = try await asset.load(.duration)
			try track.insertTimeRange(
				CMTimeRange(start: .zero, duration: duration),
				of: source,
				at: cursor
			)
			cursor = CMTimeAdd(cursor, duration)
		}

		if let expectedDuration {
			let actual = cursor.seconds
			// 容差 ~1.5 帧：吸收各分片时长的取整误差
			if abs(actual - expectedDuration) > 1.5 / Double(TripVideoTimeline.fps) {
				throw ComposerError.durationMismatch(expected: expectedDuration, actual: actual)
			}
		}

		try? FileManager.default.removeItem(at: outputURL)
		guard let export = AVAssetExportSession(
			asset: composition,
			presetName: AVAssetExportPresetPassthrough
		) else {
			throw ComposerError.exportSessionUnavailable
		}
		if #available(iOS 18.0, *) {
			do {
				try await export.export(to: outputURL, as: .mp4)
			} catch {
				throw ComposerError.exportFailed(error)
			}
		} else {
			export.outputURL = outputURL
			export.outputFileType = .mp4
			await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
				export.exportAsynchronously {
					cont.resume()
				}
			}
			guard export.status == .completed else {
				throw ComposerError.exportFailed(export.error)
			}
		}
	}
}
