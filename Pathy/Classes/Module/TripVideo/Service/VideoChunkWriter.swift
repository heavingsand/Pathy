//
//  VideoChunkWriter.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import AVFoundation
import CoreVideo
import UIKit

/// 单个视频分段的写入器：把逐帧图像按固定帧率编码为 H.264 mp4。
/// 声明为 actor——像素缓冲转换与编码写入都在自有执行器上进行，不占主线程；
/// 帧的 PTS 由帧号推导（frameIndex / fps），与渲染耗时无关
actor VideoChunkWriter {

	enum WriterError: Error {
		case invalidImage
		case pixelBufferPoolUnavailable
		case pixelBufferCreationFailed
		case writerFailed(Error?)
		/// 编码器长时间不就绪且不报错（会话被回收等）：不能无限轮询把帧循环挂死
		case notReadyTimeout
	}

	/// 等待编码器就绪的上限。正常几毫秒即可就绪；久等不就绪又不置错误状态，
	/// 说明编码会话已经僵死，必须收敛成一次失败交给上层重试——
	/// 无上限的轮询会让帧循环卡在 append 里，进度永远不动且任何入口都救不回来
	private static let readinessTimeout: TimeInterval = 15
	private static let readinessPollInterval: TimeInterval = 0.005

	private let writer: AVAssetWriter
	private let input: AVAssetWriterInput
	private let adaptor: AVAssetWriterInputPixelBufferAdaptor
	private let size: CGSize
	private let fps: Int
	private var frameIndex = 0

	// MARK: - Lifecycle

	/// - Parameters:
	///   - outputURL: 输出文件路径（已存在会被删除）
	///   - size: 输出像素尺寸（如 720×1280）
	init(outputURL: URL, size: CGSize, fps: Int) throws {
		try? FileManager.default.removeItem(at: outputURL)
		self.size = size
		self.fps = fps
		writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
		let settings: [String: Any] = [
			AVVideoCodecKey: AVVideoCodecType.h264,
			AVVideoWidthKey: Int(size.width),
			AVVideoHeightKey: Int(size.height),
		]
		input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
		input.expectsMediaDataInRealTime = false
		adaptor = AVAssetWriterInputPixelBufferAdaptor(
			assetWriterInput: input,
			sourcePixelBufferAttributes: [
				kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
				kCVPixelBufferWidthKey as String: Int(size.width),
				kCVPixelBufferHeightKey as String: Int(size.height),
			]
		)
		writer.add(input)
		writer.startWriting()
		writer.startSession(atSourceTime: .zero)
	}

	// MARK: - Append

	/// 追加一帧；内部等待编码器就绪（非实时写入的标准节流方式）
	func append(image: UIImage) async throws {
		guard let cgImage = image.cgImage else { throw WriterError.invalidImage }
		var waited: TimeInterval = 0
		while !input.isReadyForMoreMediaData {
			guard writer.status == .writing else {
				throw WriterError.writerFailed(writer.error)
			}
			guard waited < Self.readinessTimeout else {
				throw WriterError.notReadyTimeout
			}
			try await Task.sleep(for: .seconds(Self.readinessPollInterval))
			waited += Self.readinessPollInterval
		}
		guard writer.status == .writing else {
			throw WriterError.writerFailed(writer.error)
		}
		let buffer = try makePixelBuffer(from: cgImage)
		let time = CMTime(value: CMTimeValue(frameIndex), timescale: CMTimeScale(fps))
		guard adaptor.append(buffer, withPresentationTime: time) else {
			throw WriterError.writerFailed(writer.error)
		}
		frameIndex += 1
	}

	// MARK: - Finish / Cancel

	func finish() async throws {
		input.markAsFinished()
		await writer.finishWriting()
		guard writer.status == .completed else {
			throw WriterError.writerFailed(writer.error)
		}
	}

	func cancel() {
		guard writer.status == .writing else { return }
		writer.cancelWriting()
	}

	// MARK: - Private

	private func makePixelBuffer(from cgImage: CGImage) throws -> CVPixelBuffer {
		guard let pool = adaptor.pixelBufferPool else {
			throw WriterError.pixelBufferPoolUnavailable
		}
		var buffer: CVPixelBuffer?
		CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
		guard let buffer else { throw WriterError.pixelBufferCreationFailed }

		CVPixelBufferLockBaseAddress(buffer, [])
		defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
		guard let context = CGContext(
			data: CVPixelBufferGetBaseAddress(buffer),
			width: Int(size.width),
			height: Int(size.height),
			bitsPerComponent: 8,
			bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
			space: CGColorSpaceCreateDeviceRGB(),
			bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
				| CGBitmapInfo.byteOrder32Little.rawValue
		) else {
			throw WriterError.pixelBufferCreationFailed
		}
		context.draw(cgImage, in: CGRect(origin: .zero, size: size))
		return buffer
	}
}
