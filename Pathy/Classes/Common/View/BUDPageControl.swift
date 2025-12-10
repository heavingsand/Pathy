//
//  BUDPageControl.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/25.
//

import UIKit

class BUDPageControl: UIView {
    
    private let maxSize = CGSize(width: 17, height: 8)
    private let minSize = CGSize(width: 8, height: 8)
    
    private let normalColor = UIColor(hexString: "#8F8F8F")
    private let selectedColor = UIColor.black
    
    /// 手指滑动方向，
    enum SwipeDirection {
        case left(CGFloat)
        case right(CGFloat)
    }
    
    private lazy var stackView: UIStackView = {
        let stackView = UIStackView()
        stackView.axis = .horizontal
        stackView.spacing = 6
        stackView.semanticContentAttribute = .forceLeftToRight
        
        return stackView
    }()
    
    private lazy var contentView = UIView()
    var pageCount: Int = 0 {
        didSet {
            stackView.removeAllSubviews()
            
            for _ in 0..<pageCount {
                let item = BUDPageItem()
                pageItems.append(item)
                stackView.addArrangedSubview(item)
                item.snp.makeConstraints { make in
                    make.size.equalTo(minSize)
                }
            }
        }
    }
    
    /// 用于快速读取
    private lazy var pageItems: [BUDPageItem] = []
    
    init(pageCount: Int) {
        super.init(frame: .zero)
        self.pageCount = pageCount
        
        addSubview(stackView)
        stackView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.edges.greaterThanOrEqualToSuperview()
        }
        
        for _ in 0..<pageCount {
            let item = BUDPageItem()
            pageItems.append(item)
            stackView.addArrangedSubview(item)
            item.snp.makeConstraints { make in
                make.size.equalTo(minSize)
            }
        }
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    /// 根据index滚动到某个位置
    func select(_ index: Int, animated: Bool = false) {
        updateSizeAndColor(with: index)
        if animated {
            UIView.animate(withDuration: 0.5) {
                self.stackView.layoutIfNeeded()
            }
        }
    }
    
    /// 根据偏移量变换
    func transform(_ pagerView: UIScrollView, width: CGFloat = kScreenWidth) {
        // 计算相对偏移量
        let offsetX = pagerView.contentOffset.x / width
        let translationX = pagerView.panGestureRecognizer.translation(in: pagerView).x
        let newOffsetX = translationX > 0 ? abs(offsetX - ceil(offsetX)) : abs(offsetX - floor(offsetX))
        
        // 当前已展开的index，下一个即将展开的index
        var currentIndex: Int = -1, nextIndex: Int = -1
        if translationX <= 0 {
            currentIndex = Int(floor(offsetX))
            nextIndex = Int(ceil(offsetX))
        } else {
            currentIndex = Int(ceil(offsetX))
            nextIndex = Int(floor(offsetX))
        }
        
        // 更新选中状态(滑动结束后)
        if currentIndex == nextIndex {
            updateSizeAndColor(with: currentIndex)
            return
        }
        
        // 边界处理
        if nextIndex >= pageCount { nextIndex = 0 }
        if currentIndex >= pageCount {
            currentIndex = 0
            nextIndex = pageCount - 1
        }
        
        
        if let currentItem = pageItems[safe: currentIndex],
           let nextItem = pageItems[safe: nextIndex] {
            
            // 更新颜色
            currentItem.backgroundColor = .interpolateColor(from: normalColor, to: selectedColor, with: newOffsetX)
            nextItem.backgroundColor = .interpolateColor(from: selectedColor, to: normalColor, with: newOffsetX)
            
            // 更新尺寸
            let maxWidth = maxSize.width, minWidth = minSize.width
            let offsetW = (maxWidth - minWidth) * newOffsetX
            let currentW = maxWidth - offsetW
            let nextW = minWidth + offsetW
            
            currentItem.removeConstraints(currentItem.constraints)
            currentItem.snp.makeConstraints { make in
                make.size.equalTo(CGSize(width: currentW, height: maxSize.height))
            }
            
            nextItem.removeConstraints(nextItem.constraints)
            nextItem.snp.makeConstraints { make in
                make.size.equalTo(CGSize(width: nextW, height: maxSize.height))
            }
        }
    }
    
    private func updateSizeAndColor(with c: Int) {
        for (idx, item) in pageItems.enumerated() {
            item.removeConstraints(item.constraints)
            if idx == c {
                item.isSelected = true
                item.backgroundColor = selectedColor
                item.snp.makeConstraints { make in
                    make.size.equalTo(maxSize)
                }
            } else {
                item.isSelected = false
                item.backgroundColor = normalColor
                item.snp.makeConstraints { make in
                    make.size.equalTo(minSize)
                }
            }
        }
    }
}

fileprivate class BUDPageItem: UIView {
    
    var isSelected: Bool = false {
        didSet {
            backgroundColor = .white
        }
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        backgroundColor = .white
        layer.cornerRadius = 4
        layer.masksToBounds = true
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
