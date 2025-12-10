//
//  UIView+Extension.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import UIKit
@_exported import SnapKit

// MARK: - Cell extension

public protocol RegisterCellFromNib {}
public extension RegisterCellFromNib {
    
    /// 标识符
    static var identifier: String {
        return "\(self)"
    }
    
    static var xib: UINib {
        return UINib(nibName: "\(self)", bundle: nil)
    }
}

extension UIView {
    
    /// 添加圆角
    func addCorner(_ corner: UIRectCorner, radius: CGFloat) {
        let maskPath = UIBezierPath.init(roundedRect: self.bounds, byRoundingCorners: corner, cornerRadii: CGSizeMake(radius, radius))
        let maskLayer = CAShapeLayer()
        maskLayer.frame = self.bounds
        maskLayer.path = maskPath.cgPath
        self.layer.mask = maskLayer
    }
    
    /// 获取视图在指定视图中的 frame
    func frame(in view: UIView) -> CGRect {
        return self.convert(bounds, to: view)
    }
    
    /// 删除所有子视图
    func removeAllSubviews() {
        for subview in self.subviews {
            subview.removeFromSuperview()
        }
    }
    
    enum GradientDirection {
        case horizontal, vertical
    }
    
    /// 设置渐变色背景
    /// - Parameters:
    ///   - colors: 颜色数组
    ///   - direction: 方向
    ///   - locations: 位置数组
    ///   - cornerRadius: 圆角
    func setGradientBackground(colors: [UIColor],
                               direction: GradientDirection = .horizontal,
                               locations: [NSNumber]? = nil,
                               cornerRadius: CGFloat = 0) {
        let gradientLayer = CAGradientLayer()
        gradientLayer.frame = self.bounds
        gradientLayer.colors = colors.map { $0.cgColor }
        gradientLayer.locations = locations
        gradientLayer.startPoint = direction == .horizontal ? CGPoint(x: 0, y: 0.5) : CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = direction == .horizontal ? CGPoint(x: 1, y: 0.5) : CGPoint(x: 0.5, y: 1)
        gradientLayer.cornerRadius = cornerRadius

        // 防止重复添加多个 gradientLayer
        self.layer.sublayers?.removeAll(where: { $0 is CAGradientLayer })
        self.layer.insertSublayer(gradientLayer, at: 0)
    }
    
    /// 添加渐变框
    /// - Parameters:
    ///   - colors: 颜色
    ///   - lineWidth: 线条宽度
    ///   - cornerRadius: 圆角
    ///   - gradientDirection: 方向
    func addGradientBorder(colors: [UIColor],
                           lineWidth: CGFloat = 2,
                           direction: GradientDirection = .horizontal,
                           locations: [NSNumber]? = nil,
                           cornerRadius: CGFloat = 0) {
        let gradient = CAGradientLayer()
        gradient.frame = bounds
        gradient.colors = colors.map { $0.cgColor }
        gradient.locations = locations
        gradient.startPoint = direction == .horizontal ? CGPoint(x: 0, y: 0.5) : CGPoint(x: 0.5, y: 0)
        gradient.endPoint = direction == .horizontal ? CGPoint(x: 1, y: 0.5) : CGPoint(x: 0.5, y: 1)
        gradient.name = "gradientBorder"
        
        // 用 shape layer 做边框形状
        let shape = CAShapeLayer()
        shape.lineWidth = lineWidth
        shape.fillColor = UIColor.clear.cgColor
        shape.strokeColor = UIColor.black.cgColor  // 实际颜色不重要，因为只作为 mask
        shape.path = UIBezierPath(
            roundedRect: bounds.insetBy(dx: lineWidth / 2, dy: lineWidth / 2),
            cornerRadius: cornerRadius
        ).cgPath
        
        gradient.mask = shape
        
        // 清除旧的
        self.layer.sublayers?.removeAll(where: { $0.name == "gradientBorder" })
        self.layer.addSublayer(gradient)
    }
    
    /// 生成截图
    func generateSnapshot() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = UIScreen.main.scale
        
        let render = UIGraphicsImageRenderer(bounds: bounds, format: format)
        return render.image { renderContext in
            layer.render(in: renderContext.cgContext)
        }
    }
    
}
