//
//  BUDNetworkFilePayload.swift
//  Selfie2pro
//
//  Created by Pan on 2025/11/19.
//

import UIKit
import AVFoundation

/// 上传文件的统一结构
struct BUDNetworkFilePayload {
    let data: Data
    let fileName: String
    let mimeType: String
}

extension BUDNetworkFilePayload {

    /// 图片（UIImage）
    static func image(_ image: UIImage, quality: CGFloat = 0.9) -> BUDNetworkFilePayload {
        let data = image.jpegData(compressionQuality: quality) ?? Data()
        return BUDNetworkFilePayload(
            data: data,
            fileName: "image_\(UUID().uuidString).jpg",
            mimeType: "image/jpeg"
        )
    }

    /// 本地文件 URL（图片 / 视频 / 其他文件）
    static func file(url: URL) throws -> BUDNetworkFilePayload {
        let data = try Data(contentsOf: url)

        let ext = url.pathExtension.lowercased()
        let mime = mimeType(for: ext)

        return BUDNetworkFilePayload(
            data: data,
            fileName: "file_\(UUID().uuidString).\(ext)",
            mimeType: mime
        )
    }

    /// Raw data（外部自己知道类型即可）
    static func raw(data: Data, fileName: String, mimeType: String) -> BUDNetworkFilePayload {
        BUDNetworkFilePayload(
            data: data,
            fileName: fileName,
            mimeType: mimeType
        )
    }

    /// 根据扩展名自动识别 mimeType
    private static func mimeType(for ext: String) -> String {
        switch ext {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "mp4": return "video/mp4"
        case "mov": return "video/quicktime"
        case "heic": return "image/heic"
        default: return "application/octet-stream"
        }
    }
}
