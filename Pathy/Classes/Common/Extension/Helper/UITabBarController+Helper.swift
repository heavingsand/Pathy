//
//  UITabBarController+Helper.swift
//  Selfie2pro
//
//  Created by Pan on 2025/6/23.
//

import Foundation
import UIKit

extension UITabBarController {
    
    /// 给指定 tab index 添加自定义 label 角标
    func setBadgeLabel(at index: Int,
                       text: String,
                       font: UIFont = .mediumAvenir(size: 8),
                       textColor: UIColor = .white,
                       gradientColor: [UIColor] = [UIColor(hexString: "#869FF3"), UIColor(hexString: "#C4A4E8"),],
                       size: CGSize = CGSize(width: 28, height: 16),
                       offset: CGPoint = CGPoint(x: 5, y: 5),
                       cornerRadius: CGFloat? = nil) {
        
        let tag = 8888 + index
        let tabBarButtons = tabBar.subviews.filter { $0 is UIControl }.sorted { $0.frame.minX < $1.frame.minX }
        guard index < tabBarButtons.count else { return }

        // 移除旧的
        tabBar.viewWithTag(tag)?.removeFromSuperview()

        let targetView = tabBarButtons[index]
        let targetCenter = targetView.center
        
        let label = UILabel()
        label.text = text
        label.font = font
        label.textColor = textColor
        label.textAlignment = .center

        let width = label.sizeThatFits(CGSize(width: 0, height: size.height)).width + 10
        let backView = UIView(frame: CGRect(x: targetCenter.x + offset.x,
                                            y: targetView.frame.minY + offset.y,
                                            width: width,
                                            height: size.height))
        backView.tag = tag
        backView.clipsToBounds = true
        backView.layer.cornerRadius = cornerRadius ?? size.height / 2
        backView.setGradientBackground(colors: gradientColor)
        
        backView.addSubview(label)
        label.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        tabBar.addSubview(backView)
    }

    /// 移除 label 角标
    func removeBadgeLabel(at index: Int) {
        let tag = 8888 + index
//        let tabBarButtons = self.tabBar.subviews.filter { $0 is UIControl }
//        guard index < tabBarButtons.count else { return }
//        let targetView = tabBarButtons[index]
//        targetView.viewWithTag(tag)?.removeFromSuperview()
        
        tabBar.viewWithTag(tag)?.removeFromSuperview()
    }
    
    /// 给指定 tab index 添加图标角标
    func setBadgeIcon(at index: Int,
                      image: UIImage,
                      size: CGFloat = 12,
                      offset: CGPoint = CGPoint(x: 5, y: 5)) {

        let tag = 9999 + index
        let tabBarButtons = tabBar.subviews.filter { $0 is UIControl }.sorted { $0.frame.minX < $1.frame.minX }
        guard index < tabBarButtons.count else { return }

        // 移除旧的
        tabBar.viewWithTag(tag)?.removeFromSuperview()
        
        let targetView = tabBarButtons[index]
//        let targetCenter = targetView.center

        let badgeView = UIImageView(image: image)
        badgeView.tag = tag
        badgeView.tintColor = .systemRed
        badgeView.frame = CGRect(x: targetView.frame.width / 2 + offset.x,
                                 y: offset.y,
                                 width: size,
                                 height: size)
        badgeView.contentMode = .scaleAspectFit
        badgeView.clipsToBounds = true

        tabBar.addSubview(badgeView)
    }
    
    /// 移除icon角标
    func removeBadgeIcon(at index: Int) {
        let tag = 9999 + index
        tabBar.viewWithTag(tag)?.removeFromSuperview()
    }
    
}
