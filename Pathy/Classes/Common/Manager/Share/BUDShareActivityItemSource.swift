//
//  BUDShareActivityItemSource.swift
//  Selfie2pro
//
//  Created by PointOne雷千 on 2025/5/16.
//

import Foundation
import LinkPresentation

// 用于创建自定义系统分享弹窗的中间层工具
class BUDShareActivityItemSource: NSObject, UIActivityItemSource {
    let image: UIImage
    let title: String
    let previewImage: UIImage?
    
    init(image: UIImage, title: String, previewImage: UIImage? = nil) {
        self.image = image
        self.title = title
        self.previewImage = previewImage
    }
    
    // 占位符
    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        return image
    }
    
    // 真实资源
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        return image
    }
    
    // 邮件标题或短信内容
//    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String {
//        return title
//    }
    
    // 预览图
    func activityViewController(_ activityViewController: UIActivityViewController, thumbnailImageForActivityType activityType: UIActivity.ActivityType?, suggestedSize size: CGSize) -> UIImage? {
        return previewImage
    }
    
    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        metadata.iconProvider = NSItemProvider(object: image)
        let imageDataSize = image.imageDataSize(savedAs: .jpeg)
        var imageDataSizeString = ""
        if imageDataSize.1 == .KB {
            imageDataSizeString = String(format: "%d KB", imageDataSize.0)
        } else {
            imageDataSizeString = String(format: "%.1f MB", imageDataSize.0)
        }
        let imageDescription = "JPEG图像 · \(imageDataSizeString)"
        metadata.originalURL = URL(fileURLWithPath: imageDescription)
        return metadata
    }
}
