//
//  UILabel+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/22.
//

import UIKit

extension UILabel {
    
    /// 设置渐变色文本
    func setGradientText(fullText: String,
                         gradientText: String,
                         gradientColors: [UIColor],
                         normalColor: UIColor = .white,
                         gradientStartPoint: CGPoint = CGPoint(x: 0, y: 0.5),
                         gradientEndPoint: CGPoint = CGPoint(x: 1, y: 0.5),
                         normalAttributes: [NSAttributedString.Key: Any],
                         gradientAttributes: [NSAttributedString.Key: Any]) {
        // 设置 label 的富文本内容
        let fullAttr = NSMutableAttributedString(string: fullText, attributes: normalAttributes)
        let nsFullText = fullText as NSString
        let range = nsFullText.range(of: gradientText)
        guard range.location != NSNotFound else { return }

        fullAttr.addAttributes(gradientAttributes, range: range)
        self.attributedText = fullAttr
        // 不调用 sizeToFit()，保持约束定义的大小
        self.layoutIfNeeded()

        // 获取 gradient 字体
        guard ((gradientAttributes[.font] as? UIFont) ?? self.font) != nil else { return }
        
        // 使用 UIGraphicsImageRenderer 创建文本图片作为 mask
        let renderer = UIGraphicsImageRenderer(size: self.bounds.size)
        let textImage = renderer.image { context in
            // 清空背景
            UIColor.clear.setFill()
            context.fill(CGRect(origin: .zero, size: self.bounds.size))
            
            // 为mask创建白色文本属性（mask只使用alpha通道）
            var maskAttributes = gradientAttributes
            maskAttributes[.foregroundColor] = UIColor.white
            
            let attrString = NSAttributedString(string: gradientText, attributes: maskAttributes)
            let textSize = attrString.size()
            
            // 根据对齐方式计算绘制位置
            var drawPoint: CGPoint = .zero
            switch self.textAlignment {
            case .center:
                drawPoint.x = (self.bounds.width - textSize.width) / 2
            case .right:
                drawPoint.x = self.bounds.width - textSize.width
            case .left, .natural, .justified:
                drawPoint.x = 0
            @unknown default:
                drawPoint.x = 0
            }
            drawPoint.y = (self.bounds.height - textSize.height) / 2
            
            // 绘制文本
            attrString.draw(at: drawPoint)
        }
        
        // 创建图片层作为 mask
        let maskLayer = CALayer()
        maskLayer.frame = self.bounds
        maskLayer.contents = textImage.cgImage

        // 创建渐变层
        let gradientLayer = CAGradientLayer()
        gradientLayer.colors = gradientColors.map { $0.cgColor }
        gradientLayer.startPoint = gradientStartPoint
        gradientLayer.endPoint = gradientEndPoint
        gradientLayer.frame = self.bounds
        gradientLayer.mask = maskLayer

        // 创建容器层并添加
        let container = CALayer()
        container.frame = self.bounds
        container.addSublayer(gradientLayer)

        // 清除旧图层
        self.layer.sublayers?.removeAll(where: { $0.name == "GradientTextLayer" })

        container.name = "GradientTextLayer"
        self.layer.addSublayer(container)
    }
    
    /// 移除渐变文字图层
    func removeGradientText() {
        self.layer.sublayers?.removeAll(where: { $0.name == "GradientTextLayer" })
    }
    
    /// 设置文本中指定范围的字体和颜色（颜色可选，默认使用 label 的 textColor）
    /// - Parameters:
    ///   - text: 整体文字
    ///   - styles: [(range, font, color?)] 需要设置的范围、字体和颜色（颜色可省略）
    func setAttributedText(
        _ text: String,
        styles: [(NSRange, UIFont, UIColor?)]
    ) {
        let attributedString = NSMutableAttributedString(string: text)
        
        for (range, font, color) in styles {
            attributedString.addAttribute(.font, value: font, range: range)
            attributedString.addAttribute(
                .foregroundColor,
                value: color ?? self.textColor ?? .black,
                range: range
            )
        }
        
        self.attributedText = attributedString
    }
    
}
