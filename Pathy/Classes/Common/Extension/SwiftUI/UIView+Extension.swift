import UIKit

extension UIView {
    /// 渐变方向
    enum GradientDirection {
        case horizontal, vertical
    }
}

extension BUDWrapper where Base: UIView {

    /// 添加圆角
    func addCorner(_ corner: UIRectCorner, radius: CGFloat) {
        let maskPath = UIBezierPath.init(roundedRect: base.bounds, byRoundingCorners: corner, cornerRadii: CGSizeMake(radius, radius))
        let maskLayer = CAShapeLayer()
        maskLayer.frame = base.bounds
        maskLayer.path = maskPath.cgPath
        base.layer.mask = maskLayer
    }

    /// 获取视图在指定视图中的 frame
    func frame(in view: UIView) -> CGRect {
        return base.convert(base.bounds, to: view)
    }

    /// 删除所有子视图
    func removeAllSubviews() {
        for subview in base.subviews {
            subview.removeFromSuperview()
        }
    }

    /// 设置渐变色背景
    /// - Parameters:
    ///   - colors: 颜色数组
    ///   - direction: 方向
    ///   - locations: 位置数组
    ///   - cornerRadius: 圆角
    func setGradientBackground(colors: [UIColor],
                               direction: UIView.GradientDirection = .horizontal,
                               locations: [NSNumber]? = nil,
                               cornerRadius: CGFloat = 0) {
        let gradientLayer = CAGradientLayer()
        gradientLayer.frame = base.bounds
        gradientLayer.colors = colors.map { $0.cgColor }
        gradientLayer.locations = locations
        gradientLayer.startPoint = direction == .horizontal ? CGPoint(x: 0, y: 0.5) : CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = direction == .horizontal ? CGPoint(x: 1, y: 0.5) : CGPoint(x: 0.5, y: 1)
        gradientLayer.cornerRadius = cornerRadius

        // 防止重复添加多个 gradientLayer
        base.layer.sublayers?.removeAll(where: { $0 is CAGradientLayer })
        base.layer.insertSublayer(gradientLayer, at: 0)
    }

    /// 添加渐变框
    /// - Parameters:
    ///   - colors: 颜色
    ///   - lineWidth: 线条宽度
    ///   - cornerRadius: 圆角
    ///   - gradientDirection: 方向
    func addGradientBorder(colors: [UIColor],
                           lineWidth: CGFloat = 2,
                           direction: UIView.GradientDirection = .horizontal,
                           locations: [NSNumber]? = nil,
                           cornerRadius: CGFloat = 0) {
        let gradient = CAGradientLayer()
        gradient.frame = base.bounds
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
            roundedRect: base.bounds.insetBy(dx: lineWidth / 2, dy: lineWidth / 2),
            cornerRadius: cornerRadius
        ).cgPath

        gradient.mask = shape

        // 清除旧的
        base.layer.sublayers?.removeAll(where: { $0.name == "gradientBorder" })
        base.layer.addSublayer(gradient)
    }

    /// 生成截图
    func generateSnapshot() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = UIScreen.main.scale

        let render = UIGraphicsImageRenderer(bounds: base.bounds, format: format)
        return render.image { renderContext in
            base.layer.render(in: renderContext.cgContext)
        }
    }

}
