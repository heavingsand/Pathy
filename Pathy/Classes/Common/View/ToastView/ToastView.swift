//
//  BUDToastView.swift
//  ZYLight
//
//  Created by Pan on 2022/11/15.
//

import UIKit

/// toast视图标记
fileprivate let toastTag: Int = 9858

/// 过渡动画时长
fileprivate let animateDuration = 0.2

/// toast视图键
fileprivate var toastKey = "BUDToastViewKey"

/// 关闭回调Key
fileprivate var BUDToastViewHandlerKey = "BUDToastViewHandlerKey"

/// 关闭回调
public typealias BUDToastViewHandler = (() -> Void)

public class ToastView: UIView, ToastProtocol {
    
    // MARK: - Property
    
    /// 配置信息
    public var configuration: ToastConfiguration = ToastConfiguration()
    
    /// toast子视图
    private(set) var toastSubviews: Array<ToastProtocol> = []
    
	class var keyWindow: UIWindow? {
		UIApplication.shared.connectedScenes
			.compactMap({ $0 as? UIWindowScene }).first?.keyWindow
	}
    // MARK: - Public Method
    
    /// 通用初始化
    /// - Parameters:
    ///   - title: 标题
    ///   - duration: 展示时间, 常亮设置为.greatestFiniteMagnitude
    ///   - view: 来源视图
    ///   - showHandler: 视图显示回调
    ///   - closeHandler: 视图关闭回调
    public class func show(with title: String,
                           duration: Double = 1.5,
                           from view: UIView? = nil,
                           showHandler: ((ToastView?) -> ())? = nil,
                           closeHandler: BUDToastViewHandler? = nil) {
        DispatchQueue.main.async {
            keyWindow?.endEditing(true)
            
            var mainView: UIView
            if let view = view {
                mainView = view
            } else {
                guard let view = keyWindow else { return }
                mainView = view
            }
            
            // 清除之前的toastView
            if let toastView = mainView.viewWithTag(toastTag) {
                toastView.removeFromSuperview()
                objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: toastKey.hashValue)!, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                if let closeHandler = objc_getAssociatedObject(self, UnsafeRawPointer(bitPattern: BUDToastViewHandlerKey.hashValue)!) as? BUDToastViewHandler {
                    closeHandler()
                    objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: BUDToastViewHandlerKey.hashValue)!, nil, .OBJC_ASSOCIATION_COPY_NONATOMIC)
                }
                cancelPreviousPerformRequests(withTarget: self, selector: #selector(hidden), object: nil)
            }
            
            let toastView = ToastView()
            toastView.maxWidth = 300
            toastView.position = .bottom
            
            let titleView = BUDToastTitleSubView()
            titleView.titleText = title
            titleView.topMargin = 6
            titleView.bottomMargin = 6
            titleView.leftMargin = 40
            titleView.rightMargin = 40
            titleView.maxWidth = toastView.maxWidth
            titleView.titleFont = titleView.titleFont
            toastView.addToastSubview(titleView)
            
            let fullView = UIView(frame: CGRect(x: 0, y: 0, width: mainView.frame.size.width, height: mainView.frame.size.height))
            fullView.tag = toastTag
            fullView.addSubview(toastView)
            mainView.addSubview(fullView)
            
            showAnimate(duration: duration, fullView: fullView, toastView: toastView, closeHandler: closeHandler)
            
            showHandler?(toastView)
        }
    }
    
    /// 显示加载动图
    /// - Parameters:
    ///   - duration: 展示时间, 常亮设置为.greatestFiniteMagnitude
    ///   - view: 来源视图
    /// - Returns: 加载视图
    public class func showActivity(duration: Double = .greatestFiniteMagnitude,
                                   from view: UIView? = nil,
                                   showHandler: ((ToastView?) -> ())? = nil,
                                   closeHandler: BUDToastViewHandler? = nil) {
        DispatchQueue.main.async {
            keyWindow?.endEditing(true)
            
            var mainView: UIView
            if let view = view {
                mainView = view
            } else {
                guard let view = keyWindow else { return }
                mainView = view
            }
            
            // 清除之前的toastView
            if let toastView = mainView.viewWithTag(toastTag) {
                toastView.removeFromSuperview()
                objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: toastKey.hashValue)!, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                if let closeHandler = objc_getAssociatedObject(self, UnsafeRawPointer(bitPattern: BUDToastViewHandlerKey.hashValue)!) as? BUDToastViewHandler {
                    closeHandler()
                    objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: BUDToastViewHandlerKey.hashValue)!, nil, .OBJC_ASSOCIATION_COPY_NONATOMIC)
                }
                cancelPreviousPerformRequests(withTarget: self, selector: #selector(hidden), object: nil)
            }
            
            let toastView = ToastView()
            toastView.maxWidth = 100
            toastView.leftMargin = 0
            toastView.rightMargin = 0
            toastView.backgroundColor = UIColor.white.withAlphaComponent(0.8)
            
            let loadingView = BUDToastSystemLoadingSubView()
            loadingView.topMargin = 20
            loadingView.bottomMargin = 20
            loadingView.leftMargin = 20
            loadingView.rightMargin = 20
            loadingView.maxWidth = toastView.maxWidth - 40
            toastView.addToastSubview(loadingView)
            
            let fullView = UIView(frame: CGRect(x: 0, y: 0, width: mainView.frame.size.width, height: mainView.frame.size.height))
            fullView.backgroundColor = UIColor.black.withAlphaComponent(0.5)
            fullView.tag = toastTag
            fullView.addSubview(toastView)
            mainView.addSubview(fullView)
            
            showAnimate(duration: duration, fullView: fullView, toastView: toastView, closeHandler: closeHandler)
            
            showHandler?(toastView)
        }
    }
    
    /// 自定义视图初始化
    /// - Parameters:
    ///   - customView: 自定义视图
    ///   - duration: 展示时间, 常亮设置为.greatestFiniteMagnitude
    ///   - view: 来源视图
    ///   - showHandler: 视图显示回调
    ///   - closeHandler: 视图关闭回调
    /// - Returns: 加载视图
    public class func show(customView: ToastProtocol,
                           duration: Double = .greatestFiniteMagnitude,
                           from view: UIView? = nil,
                           showHandler: ((ToastView?) -> ())? = nil,
                           closeHandler: BUDToastViewHandler? = nil) {
        DispatchQueue.main.async {
            keyWindow?.endEditing(true)
            
            var mainView: UIView
            if let view = view {
                mainView = view
            } else {
                guard let view = keyWindow else { return }
                mainView = view
            }
            
            // 清除之前的toastView
            if let toastView = mainView.viewWithTag(toastTag) {
                toastView.removeFromSuperview()
                objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: toastKey.hashValue)!, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                if let closeHandler = objc_getAssociatedObject(self, UnsafeRawPointer(bitPattern: BUDToastViewHandlerKey.hashValue)!) as? BUDToastViewHandler {
                    closeHandler()
                    objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: BUDToastViewHandlerKey.hashValue)!, nil, .OBJC_ASSOCIATION_COPY_NONATOMIC)
                }
                cancelPreviousPerformRequests(withTarget: self, selector: #selector(hidden), object: nil)
            }
            
            let toastView = ToastView()
            toastView.backgroundColor = nil
            toastView.layer.cornerRadius = 0
            
            customView.maxWidth = toastView.maxWidth - toastView.leftMargin - toastView.rightMargin
            
            toastView.addToastSubview(customView)

            let fullView = UIView(frame: CGRect(x: 0, y: 0, width: mainView.frame.size.width, height: mainView.frame.size.height))
            fullView.tag = toastTag
            fullView.addSubview(toastView)
            mainView.addSubview(fullView)

            showAnimate(duration: duration, fullView: fullView, toastView: toastView, closeHandler: closeHandler)
            
            showHandler?(toastView)
        }
    }
    
    /// 关闭toast
    @objc public class func hidden() {
        hiddenToast(complete: {})
    }
    
    public class func hiddenWaitFinish(complete: @escaping (() -> Void)) {
        hiddenToast(complete: complete)
    }
    
    // MARK: - Life Cycle
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        
        backgroundColor = backColor
        layer.cornerRadius = radius
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        BUDLog("BUDToastView销毁了")
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        
        // 计算宽度
        var maxWidth: Double = 0
        for subview in toastSubviews {
            if let calculateWidth = subview.calculateWidth, calculateWidth + subview.leftMargin + subview.rightMargin > maxWidth {
                maxWidth = calculateWidth + subview.leftMargin + subview.rightMargin
            }
            
            if subview.leftMargin + subview.rightMargin > maxWidth {
                maxWidth = subview.leftMargin + subview.rightMargin
            }
        }
        maxWidth = min(maxWidth, self.maxWidth)
			
        // 父视图布局
        
        switch position {
        case .bottom:
            snp.remakeConstraints { make in
                make.centerX.equalToSuperview()
                make.width.equalTo(maxWidth)
								make.bottom.equalTo(-(self.window?.safeAreaInsets.bottom ?? 0) - 123)
            }
        default:
            snp.remakeConstraints { make in
                make.center.equalToSuperview()
                make.centerX.equalToSuperview()
                make.width.equalTo(maxWidth)
            }
        }
        
        // 子视图布局
        var lastView: ToastProtocol?
        for alertSubview in toastSubviews {
            alertSubview.snp.remakeConstraints { make in
                make.left.equalTo(alertSubview.leftMargin)
                make.right.equalTo(-alertSubview.rightMargin)
                
                if alertSubview.isEqual(toastSubviews.first) {
                    make.top.equalTo(alertSubview.topMargin)
                }
                
                if alertSubview.isEqual(toastSubviews.last) {
                    make.bottom.equalTo(-alertSubview.bottomMargin)
                }
                
                if let lastView = lastView {
                    make.top.equalTo(lastView.snp.bottom).offset(alertSubview.topMargin)
                }
            }
            
            lastView = alertSubview
        }
    }
    
    // MARK: - Private Method
    
    /// 添加子视图
    /// - Parameter subview: toast子视图
    private func addToastSubview(_ subview: ToastProtocol) {
        toastSubviews.append(subview)
        addSubview(subview)
    }
    
    /// 显示动画
    private class func showAnimate(duration: Double,
                                   fullView: UIView,
                                   toastView: UIView,
                                   closeHandler: BUDToastViewHandler? = nil) {
        objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: toastKey.hashValue)!, fullView, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        UIView.animate(withDuration: animateDuration, delay: 0.0, options: .curveEaseOut) {
            toastView.alpha = 1.0
        } completion: { finished in
            if let closeHandler = closeHandler {
                objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: BUDToastViewHandlerKey.hashValue)!, closeHandler, .OBJC_ASSOCIATION_COPY_NONATOMIC)
            }
        }
        
        if duration != .greatestFiniteMagnitude {
            perform(#selector(hidden), with: nil, afterDelay: duration + animateDuration)
        }
    }
    
    /// 隐藏Toast
    private class func hiddenToast(complete: @escaping (() -> Void)) {
        DispatchQueue.main.async {
            guard let toastView = objc_getAssociatedObject(self, UnsafeRawPointer(bitPattern: toastKey.hashValue)!) as? UIView else {
                complete()
                return
            }
            objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: toastKey.hashValue)!, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            
            cancelPreviousPerformRequests(withTarget: self, selector: #selector(hidden), object: nil)
            
            UIView.animate(withDuration: animateDuration, delay: 0.0, options: [.curveEaseIn, .beginFromCurrentState]) {
                toastView.alpha = 0.0
            } completion: { finished in
                toastView.removeFromSuperview()
                
                if let closeHandler = objc_getAssociatedObject(self, UnsafeRawPointer(bitPattern: BUDToastViewHandlerKey.hashValue)!) as? BUDToastViewHandler {
                    closeHandler()
                    objc_setAssociatedObject(self, UnsafeRawPointer(bitPattern: BUDToastViewHandlerKey.hashValue)!, nil, .OBJC_ASSOCIATION_COPY_NONATOMIC)
                }
                complete()
            }
        }
    }
}
