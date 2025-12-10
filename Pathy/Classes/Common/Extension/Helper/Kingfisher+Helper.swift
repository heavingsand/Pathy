//
//  Kingfisher+Helper.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/25.
//

import Kingfisher
import UIKit
import KingfisherWebP

extension UIImageView {
    
    /// 加载网络图片
    /// - Parameters:
    ///   - url: 路径
    ///   - isLocal: 是否是本地路径
    ///   - completion: 完成回调
    func setWebImage(url: String, isLocal: Bool = false, completion: ((UIImage?) -> ())? = nil) {
        let options: KingfisherOptionsInfo = [
//            .processor(RoundCornerImageProcessor(cornerRadius: 22)), // 图片圆角
            .processor(WebPProcessor.default),          // 支持 webp
            .transition(.fade(0.2)),                    // 可选：淡入效果
            .cacheOriginalImage,                        // 缓存原图
            .cacheSerializer(WebPSerializer.default),   // 支持 webp
            .progressiveJPEG(.init())                   // 开启渐进式加载, 只有 jpeg 格式生效
            
        ]
        let url = isLocal ? URL(fileURLWithPath: url) : URL(string: url)
        
        kf.setImage(with: url, options: options) { result in
            let image = try? result.get().image
            completion?(image)
        }
    }
    
}
