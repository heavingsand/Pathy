//
//  UIButton+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/10.
//

import UIKit

public extension UIButton {
    
    /// 按钮图片和文字位置设置
    /// - Parameters:
    ///   - imagePosition: 图片位置
    ///   - spacing: 图片文字间距
    ///   - contentEdge: 内容边距
    func config(imagePosition: UIView.ContentMode, spacing: CGFloat, contentEdge: UIEdgeInsets = .zero) {
        let imageWidth = currentImage?.size.width ?? 0.0
        let imageHeight = currentImage?.size.height ?? 0.0
        
        var labelWidth: CGFloat
        var labelHeight: CGFloat
        
        if #available(iOS 8.0, *) {
            labelWidth = titleLabel?.intrinsicContentSize.width ?? 0.0
            labelHeight = titleLabel?.intrinsicContentSize.height ?? 0.0
        } else {
            labelWidth = titleLabel?.frame.size.width ?? 0.0
            labelHeight = titleLabel?.frame.size.height ?? 0.0
        }
        
        // image中心移动的x距离
        let imageOffsetX = (imageWidth + labelWidth) / 2 - imageWidth / 2
        // image中心移动的y距离
        let imageOffsetY = imageHeight / 2 + spacing / 2
        // label中心移动的x距离
        let labelOffsetX = (imageWidth + labelWidth / 2) - (imageWidth + labelWidth) / 2
        // label中心移动的y距离
        let labelOffsetY = labelHeight / 2 + spacing / 2
        
        let tempWidth = max(labelWidth, imageWidth);
        let changedWidth = labelWidth + imageWidth - tempWidth;
        let tempHeight = max(labelHeight, imageHeight);
        let changedHeight = labelHeight + imageHeight + spacing - tempHeight;
        
        var imageEdgeInsets: UIEdgeInsets = .zero
        var titleEdgeInsets: UIEdgeInsets = .zero
        var contentEdgeInsets: UIEdgeInsets = .zero
        
        switch imagePosition {
        case .left:
            imageEdgeInsets = UIEdgeInsets(top: 0, left: -spacing / 2, bottom: 0, right: spacing / 2)
            titleEdgeInsets = UIEdgeInsets(top: 0, left: spacing / 2, bottom: 0, right: -spacing / 2)
            contentEdgeInsets = UIEdgeInsets(top: 0, left: spacing / 2, bottom: 0, right: spacing / 2)
        case .right:
            imageEdgeInsets = UIEdgeInsets(top: 0, left: labelWidth + spacing / 2, bottom: 0, right: -(labelWidth + spacing / 2))
            titleEdgeInsets = UIEdgeInsets(top: 0, left: -(imageWidth + spacing / 2), bottom: 0, right: imageWidth + spacing / 2)
            contentEdgeInsets = UIEdgeInsets(top: 0, left: spacing / 2, bottom: 0, right: spacing / 2)
        case .top:
            imageEdgeInsets = UIEdgeInsets(top: -imageOffsetY, left: imageOffsetX, bottom: imageOffsetY, right: -imageOffsetX)
            titleEdgeInsets = UIEdgeInsets(top: labelOffsetY, left: -labelOffsetX, bottom: -labelOffsetY, right: labelOffsetX)
            contentEdgeInsets = UIEdgeInsets(top: imageOffsetY, left: -changedWidth / 2, bottom: changedHeight - imageOffsetY, right: -changedWidth / 2)
        case .bottom:
            imageEdgeInsets = UIEdgeInsets(top: imageOffsetY, left: imageOffsetX, bottom: -imageOffsetY, right: -imageOffsetX)
            titleEdgeInsets = UIEdgeInsets(top: -labelOffsetY, left: -labelOffsetX, bottom: labelOffsetY, right: labelOffsetX)
            contentEdgeInsets = UIEdgeInsets(top: changedHeight-imageOffsetY, left: -changedWidth / 2, bottom: imageOffsetY, right: -changedWidth / 2)
        default:
            break
        }
        
        contentEdgeInsets = UIEdgeInsets(top: contentEdge.top + contentEdgeInsets.top,
                                       left: contentEdge.left + contentEdgeInsets.left,
                                       bottom: contentEdge.bottom + contentEdgeInsets.bottom,
                                       right: contentEdge.right + contentEdgeInsets.right)
        
        self.imageEdgeInsets = imageEdgeInsets
        self.titleEdgeInsets = titleEdgeInsets
        self.contentEdgeInsets = contentEdgeInsets
        
    }
    
}
