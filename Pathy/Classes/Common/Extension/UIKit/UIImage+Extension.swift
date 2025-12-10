//
//  UIImage+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/11.
//

import UIKit
import AVFoundation

extension UIImage {
    
    /// 修正图片方向，返回方向为 `.up` 的新图
    func fixedOrientation() -> UIImage {
        if imageOrientation == .up {
            return self
        }

        UIGraphicsBeginImageContextWithOptions(size, false, scale)
        draw(in: CGRect(origin: .zero, size: size))
        let normalizedImage = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()
        return normalizedImage
    }
    
    /// 压缩图片到不超过指定字节数（默认10MB），必要时会缩小尺寸
    func compressed(to maxSizeInBytes: Int = 10 * 1024 * 1024, minQuality: CGFloat = 0.1) -> Data? {
        var compression: CGFloat = 1.0
        guard var imageData = self.jpegData(compressionQuality: compression) else { return nil }

        // 如果已在允许范围内，直接返回
        if imageData.count <= maxSizeInBytes {
            return imageData
        }

        // 降低压缩质量
        while imageData.count > maxSizeInBytes && compression > minQuality {
            compression -= 0.1
            if let data = self.jpegData(compressionQuality: compression) {
                imageData = data
            }
        }

        // 如果压缩质量到下限还太大，则尝试缩小尺寸
        if imageData.count > maxSizeInBytes {
            var newSize = CGSize(width: self.size.width * 0.9, height: self.size.height * 0.9)

            while imageData.count > maxSizeInBytes && newSize.width > 100 {
                if let resized = self.resizeImage(to: newSize),
                   let data = resized.jpegData(compressionQuality: compression) {
                    imageData = data
                    newSize = CGSize(width: newSize.width * 0.9, height: newSize.height * 0.9)
                } else {
                    break
                }
            }
        }

        return imageData.count <= maxSizeInBytes ? imageData : nil
    }
    
    /// 异步压缩图片
    func compressedAsync(to maxSizeInBytes: Int, minQuality: CGFloat) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                if let data = self.compressed(to: maxSizeInBytes, minQuality: minQuality) {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: BUDNetworkError.noData)
                }
            }
        }
    }
    
    /// 异步批量压缩
    static func compressedGroupAsync(_ images: [UIImage],
                                     maxSize: Int = 10 * 1024 * 1024,
                                     minQuality: CGFloat = 0.1) async throws -> [Data] {
        return try await withThrowingTaskGroup(of: (Int, Data).self) { group in
            for (index, image) in images.enumerated() {
                group.addTask {
                    let data = try await image.compressedAsync(to: maxSize, minQuality: minQuality)
                    return (index, data)
                }
            }

            var result: [(Int, Data)] = []
            for try await item in group {
                result.append(item)
            }

            return result.sorted { $0.0 < $1.0 }.map { $0.1 }
        }
    }

    /// 按目标尺寸缩放图片（保持 scale）
    func resizeImage(to targetSize: CGSize) -> UIImage? {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = self.scale
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            self.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
    
    /// 改变图片大小
    /// - Parameter scale: 比例
    /// - Returns: 新图片
    func resizeImage(scale: CGFloat) -> UIImage {
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        self.draw(in: CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale))
        let resultImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        if let resultImage = resultImage {
            return resultImage
        }
        return self
    }
    
    /// 改变图片大小
    /// - Parameter newWidth: 新宽度
    /// - Returns: 新图片
    func resizeImage(newWidth: CGFloat) -> UIImage {
        let scale = newWidth / size.width
        let newHeight = size.height * scale
        
        UIGraphicsBeginImageContextWithOptions(CGSize(width: newWidth, height: newHeight), false, 0)
        self.draw(in: CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
        let resultImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        if let resultImage = resultImage {
            return resultImage
        }
        return self
    }
    
    enum WatermarkPosition {
        case topLeft, topRight, bottomLeft, bottomRight, center, bottomCenter
    }
    
    /// 给图片添加图片水印
    /// - Parameters:
    ///   - watermark: 水印图片
    ///   - position: 水印位置（默认右下角）
    ///   - scale: 水印宽度相对于原图宽度的比例（默认 0.5）
    ///   - marginRatio: 相对于宽度的边距比例（默认  0.05）
    ///   - alpha: 水印透明度（默认 1.0）
    /// - Returns: 添加水印后的新图片
    func addWatermark(image watermark: UIImage,
                      position: WatermarkPosition = .bottomCenter,
                      scale: CGFloat = 0.4,
                      marginRatio: CGFloat = 0.025,
                      alpha: CGFloat = 1.0) -> UIImage {
        
        let renderer = UIGraphicsImageRenderer(size: self.size)
        
        return renderer.image { _ in
            // 画原图
            self.draw(at: .zero)
            
            // 计算水印大小
            let watermarkWidth = self.size.width * scale
            let watermarkHeight = watermark.size.height * (watermarkWidth / watermark.size.width)
            let watermarkSize = CGSize(width: watermarkWidth, height: watermarkHeight)
            
            // 计算水印位置
            var origin = CGPoint.zero
            // 统一边距按宽度计算
            let margin = self.size.width * marginRatio
            
            switch position {
            case .topLeft:
                origin = CGPoint(x: margin, y: margin)
            case .topRight:
                origin = CGPoint(x: self.size.width - watermarkSize.width - margin, y: margin)
            case .bottomLeft:
                origin = CGPoint(x: margin, y: self.size.height - watermarkSize.height - margin)
            case .bottomRight:
                origin = CGPoint(x: self.size.width - watermarkSize.width - margin,
                                 y: self.size.height - watermarkSize.height - margin)
            case .center:
                origin = CGPoint(x: (self.size.width - watermarkSize.width) / 2,
                                 y: (self.size.height - watermarkSize.height) / 2)
            case .bottomCenter:
                origin = CGPoint(x: (self.size.width - watermarkSize.width) / 2,
                                 y: self.size.height - watermarkSize.height - margin)
            }
            
            let watermarkRect = CGRect(origin: origin, size: watermarkSize)
            watermark.draw(in: watermarkRect, blendMode: .normal, alpha: alpha)
        }
    }
    
    func addTextWatermark(text: String,
                          position: WatermarkPosition = .bottomRight,
                          font: UIFont? = nil,
                          fontScale: CGFloat = 0.05,
                          marginRatio: CGFloat = 0.05,
                          color: UIColor = .white,
                          alpha: CGFloat = 1.0) -> UIImage {
        
        let renderer = UIGraphicsImageRenderer(size: self.size)
        return renderer.image { _ in
            self.draw(at: .zero)
            
            let margin = self.size.width * marginRatio
            let fontSize = self.size.width * fontScale
            
            let resolvedFont: UIFont = {
                if let baseFont = font {
                    // 用相同字体名称创建目标尺寸字体
                    return UIFont(name: baseFont.fontName, size: fontSize) ?? UIFont.systemFont(ofSize: fontSize)
                } else {
                    return UIFont.systemFont(ofSize: fontSize)
                }
            }()
            
            let attributes: [NSAttributedString.Key: Any] = [
                .font: resolvedFont,
                .foregroundColor: color.withAlphaComponent(alpha)
            ]
            
            let textSize = (text as NSString).size(withAttributes: attributes)
            
            var origin = CGPoint.zero
            switch position {
            case .topLeft:
                origin = CGPoint(x: margin, y: margin)
            case .topRight:
                origin = CGPoint(x: self.size.width - textSize.width - margin, y: margin)
            case .bottomLeft:
                origin = CGPoint(x: margin, y: self.size.height - textSize.height - margin)
            case .bottomRight:
                origin = CGPoint(x: self.size.width - textSize.width - margin,
                                 y: self.size.height - textSize.height - margin)
            case .center:
                origin = CGPoint(x: (self.size.width - textSize.width) / 2,
                                 y: (self.size.height - textSize.height) / 2)
            case .bottomCenter:
                origin = CGPoint(x: (self.size.width - textSize.width) / 2,
                                 y: self.size.height - textSize.height - margin)
            }
            
            (text as NSString).draw(at: origin, withAttributes: attributes)
        }
    }
    
    enum ImageFormat {
        case png
        case jpeg
    }
    
    enum ImageDataUnits: String {
        case MB
        case KB
    }
    
    /// 图片占用磁盘空间大小，小于1000时返回KB，大于1000时返回MB
    func imageDataSize(savedAs type: ImageFormat) -> (Double, ImageDataUnits){
        if let imageData = type == .jpeg ? self.jpegData(compressionQuality: 1.0) : self.pngData() {
            let sizeInKB = Double(imageData.count) / 1024.0
            let sizeInMB = sizeInKB / 1024.0
            if sizeInKB < 1000 {
                return (sizeInKB, .KB)
            } else {
                return (sizeInMB, .MB)
            }
        }
        return (0 , .KB)
    }
    
    /// 获取视频第一帧
    static func getFirstFrame(from asset: AVAsset, completion: @escaping (UIImage?) -> Void) {
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true // 保持正确方向

        let time = CMTime(seconds: 0.1, preferredTimescale: 600)
        
        DispatchQueue.global().async {
            do {
                let cgImage = try imageGenerator.copyCGImage(at: time, actualTime: nil)
                let image = UIImage(cgImage: cgImage)
                DispatchQueue.main.async {
                    completion(image)
                }
            } catch {
                BUDLog("获取第一帧失败: \(error)")
                DispatchQueue.main.async {
                    completion(nil)
                }
            }
        }
    }
    
    /// 通过颜色生成图片
    static func imageWithColor(color: UIColor) -> UIImage? {
        let rect = CGRect.init(x:0, y:0, width: 1, height: 1)
        UIGraphicsBeginImageContext(rect.size)
        let context = UIGraphicsGetCurrentContext()!
        context.setFillColor(color.cgColor)
        context.fill(rect)
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return image
    }
    
}
