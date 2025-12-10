//
//  BUDAlertController.swift
//  PanSwift
//
//  Created by Pan on 2022/10/9.
//

import UIKit
import SnapKit

/// 蒙板样式
public enum BUDAlertMaskStyle: Int {
    case black = 0  //  默认黑色.透明度0.8
    case clear = 1  //  透明
}

/// 弹框呈现样式
public enum BUDAlertControllerStyle: Int {
    case alert = 0
    case actionSheet = 1
    case dropDown = 2
}

public class BUDAlertController: UIViewController {
    
    // MARK: - Public Property
    
    /// 弹框样式
    /// 默认alert样式
    private(set) public var style: BUDAlertControllerStyle = .alert
    
    /// 背景蒙板
    public var backgroundView: UIView!
    
    /// 蒙板样式
    public var maskMode: BUDAlertMaskStyle = .black
    
    /// alert视图
    public var alertView: BUDAlertView!
    
    /// 点击空白处是否关闭视图
    public var isClickClose: Bool = false
    
    /// 关闭回调
    public var closeHandler: (() -> Void)?
    
    // MARK: - Private Property
    
    /// alertY轴
    private var alertBottom: Double!
    
    /// 键盘是否弹起
    private var isShowKeyboard: Bool = false
    
    /// 记录键盘弹起时alert的布局
    private var alertRectWhenShowKeyboard: CGRect?
    
    // MARK: - 初始化
    
    /// 便捷初始化方法
    /// - Parameters:
    ///   - title: 标题
    ///   - message: 内容
    ///   - config: 配置
    ///   - style: 弹框样式
    /// - Returns: 弹框控制器
    public class func alert(title: String?, message: String?, config: BUDAlertConfiguration? = nil, style: BUDAlertControllerStyle) -> BUDAlertController {
        // 弹框视图
        let alertView = BUDAlertView()
        if style == .actionSheet {
            alertView.alertCorners = [.topLeft, .topRight]
            alertView.alertCornerRadius = 20
            alertView.alertWidth = UIScreen.main.bounds.size.width
        }
        if let config = config {
            alertView.configuration = config
        } else {
            alertView.configuration.titleLineHeight = 22
        }
        alertView.titleText = title ?? ""
        alertView.contentText = message ?? ""
        
        // 内容视图
        let contentView = BUDAlertContentSubView()
        contentView.titleText = alertView.titleText
        contentView.titleLineHeight = alertView.titleLineHeight
        contentView.contentText = alertView.contentText
        contentView.contentLineHeight = alertView.contentLineHeight
        contentView.alertWidth = alertView.alertWidth
        contentView.topMargin = 32
        
        // 按钮视图
        let actionView = BUDAlertActionSubView()
        actionView.alertWidth = alertView.alertWidth
        actionView.topMargin = 32
        actionView.leftMargin = 0
        actionView.rightMargin = 0
        
        alertView.addAlertSubview(contentView)
        alertView.addAlertSubview(actionView)
        
        // 弹框控制器
        let vc = BUDAlertController()
        vc.alertView = alertView
        vc.style = style
        if style == .alert {
            vc.isClickClose = false
        } else {
            vc.isClickClose = true
        }
        return vc
    }
    
    /// 便捷初始化方法
    /// - Parameters:
    ///   - view: 自定义弹框视图
    ///   - style: 弹框样式
    /// - Returns: 弹框控制器
    public class func alert(view: BUDAlertView, style: BUDAlertControllerStyle, maskMode: BUDAlertMaskStyle = .black) -> BUDAlertController {
        let vc = BUDAlertController()
        vc.alertView = view
        vc.style = style
        vc.setMaskMode(maskMode)
        switch style {
        case .alert:
            vc.isClickClose = false
        case .actionSheet:
            vc.alertView.alertCorners = [.topLeft, .topRight]
            vc.alertView.alertCornerRadius = 20
            vc.alertView.alertWidth = UIScreen.main.bounds.size.width
            
            for subview in vc.alertView.alertSubviews {
                subview.alertWidth = UIScreen.main.bounds.size.width
            }
            vc.isClickClose = true
        case .dropDown:
            vc.alertView.alertCorners = [.bottomLeft, .bottomRight]
            vc.alertView.alertCornerRadius = 20
            vc.alertView.alertWidth = UIScreen.main.bounds.size.width
            
            for subview in vc.alertView.alertSubviews {
                subview.alertWidth = UIScreen.main.bounds.size.width
            }
            vc.isClickClose = true
        }
        
        return vc
    }
    
    // MARK: - Public Method
    
    /// 关闭视图
    @objc public func closeView(animated: Bool = true, completion: @escaping (() -> Void)) {
        
        switch style {
        case .actionSheet:
            var actionSheetRect = alertView.frame
            actionSheetRect.origin.y += UIScreen.main.bounds.size.height
            UIView.animate(withDuration: 0.35) {
                self.alertView.frame = actionSheetRect
            }
        case .dropDown:
            var actionSheetRect = alertView.frame
            actionSheetRect.origin.y -= actionSheetRect.height
            UIView.animate(withDuration: 0.35) {
                self.alertView.frame = actionSheetRect
            }
        default: break
        }
        
        self.dismiss(animated: animated, completion: completion)
    }
    
    /// 添加按钮事件
    public func add(action: BUDAlertButtonAction) {
        
        for alertSubView in alertView.subviews {
            if alertSubView.isKind(of: BUDAlertActionSubView.self) {
                let actionView = alertSubView as! BUDAlertActionSubView
                actionView.add(action: action)
                
                // 关闭视图逻辑
                for index in 0..<actionView.actions.count {
                    guard action.actionButton.isEqual(actionView.actions[index].actionButton), action.isClickClose else {
                        break
                    }
                    
                    actionView.actions[index].closeHandler = { [weak self] object in
                        guard let strongSelf = self else { return }
                        
                        strongSelf.closeView {
                            if let handler = actionView.actions[index].handler {
                                handler(nil)
                            }
                        }
                    }
                }
                
                break
            }
        }
        
    }
    
    /// 批量添加按钮事件
    /// - Parameter actions: 按钮事件
    public func add(actions: Array<BUDAlertButtonAction>) {
        
        for alertSubView in alertView.subviews {
            if alertSubView.isKind(of: BUDAlertActionSubView.self) {
                let actionView = alertSubView as! BUDAlertActionSubView
                actionView.add(actions: actions)
                
                // 关闭视图逻辑
                for index in 0..<actionView.actions.count {
                    guard actionView.actions[index].isClickClose else {
                        break
                    }
                    
                    actionView.actions[index].closeHandler = { [weak self] object in
                        guard let strongSelf = self else { return }
                        
                        strongSelf.closeView {
                            if let handler = actionView.actions[index].handler {
                                handler(nil)
                            }
                        }
                    }
                }
                
                break
            }
        }

    }
    
    // MARK: - Life Cycle
    
    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super .init(nibName: nil, bundle: nil)
        
        modalPresentationStyle = .custom
        modalTransitionStyle = .crossDissolve
        
        backgroundView = UIView()
        backgroundView.translatesAutoresizingMaskIntoConstraints = false
        setMaskMode(.black)
        
        // 添加通知
        addNotification()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
        BUDLog("BUDAlertController销毁")
    }
    
    public override func viewDidLoad()  {
        super.viewDidLoad()
        // 背景透明
        view.backgroundColor = .clear
        
        // 添加手势
        let tapGestureRecognizer = UITapGestureRecognizer()
        tapGestureRecognizer.delegate = self
        tapGestureRecognizer.addTarget(self, action: #selector(tapGesture(_:)))
        view.addGestureRecognizer(tapGestureRecognizer)
        
        view.addSubview(backgroundView)
        view.addSubview(alertView)
        
        alertView.closeHanlder = { [weak self] complete in
            self?.closeView(completion: {
                complete?()
            })
        }
    }
    
    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        switch style {
        case .alert:
            alertView.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
            UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: .curveLinear) {
                self.alertView.transform = CGAffineTransform(scaleX: 1.0, y: 1.0)
            } completion: { finish in
                if finish {
                    self.alertView.transform = CGAffineTransformIdentity
                }
            }
        case .actionSheet, .dropDown:
//            alertView.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
//            UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: .curveLinear) {
//                self.alertView.transform = CGAffineTransform(scaleX: 1.0, y: 1.0)
//            }
            BUDLog("actionSheet出现了")
        }
    }
    
    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        backgroundView.snp.remakeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        switch style {
        case .alert:
            alertView.snp.remakeConstraints({ make in
                make.centerX.equalToSuperview()
                make.centerY.equalToSuperview().priority(.low)
                if isShowKeyboard {
                    make.bottom.equalTo(-alertBottom)
                }
//                make.height.lessThanOrEqualTo(UIScreen.main.bounds.size.height * 0.75)
                make.width.equalTo(alertView.alertWidth)
            })
        case .actionSheet:
            alertView.snp.remakeConstraints({ make in
                make.centerX.equalToSuperview()
                make.width.equalTo(alertView.alertWidth)
                make.height.lessThanOrEqualTo(UIScreen.main.bounds.size.height * 0.75)
                make.bottom.equalToSuperview()
            })
            
            if alertView.frame.size.width > 0 || alertView.frame.size.height > 0 {
                _ = setupInitialLayout
            }
            
        case .dropDown:
            alertView.snp.remakeConstraints({ make in
                make.centerX.equalToSuperview()
                make.width.equalTo(alertView.alertWidth)
                make.height.lessThanOrEqualTo(UIScreen.main.bounds.size.height * 0.85)
                make.top.equalToSuperview()
            })
            
            if alertView.frame.size.width > 0 || alertView.frame.size.height > 0 {
                _ = setupInitialDropDownLayout
            }
        }
    }
    
    public override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        UIView.animate(withDuration: coordinator.transitionDuration) {
            self.alertView.setNeedsLayout()
        }
    }
    
    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for subview in view.subviews {
            if !subview.isKind(of: UITextField.self) && !subview.isKind(of: UITextView.self) {
                view.endEditing(true)
            }
        }
    }
    
    /// 初始化布局
    lazy var setupInitialLayout: Void = {
        var actionSheetRect = alertView.frame
        var actionSheetRectNew = actionSheetRect;
        actionSheetRectNew.origin.y = actionSheetRectNew.origin.y + UIScreen.main.bounds.size.height
        alertView.frame = actionSheetRectNew
        
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: .curveLinear) {
            self.alertView.frame = actionSheetRect
        }
    }()
    
    lazy var setupInitialDropDownLayout: Void = {
        var actionSheetRect = alertView.frame
        var actionSheetRectNew = actionSheetRect;
        actionSheetRectNew.origin.y = -actionSheetRectNew.height
        alertView.frame = actionSheetRectNew
        
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0, options: .curveLinear) {
            self.alertView.frame = actionSheetRect
        }
    }()
    
}

// MARK: - Private Method

extension BUDAlertController {
    
    ///获取当前页面
    private func currentTopViewController() -> UIViewController? {
        guard let rootViewController = keyWindow?.rootViewController else {
            return nil
        }
        return currentTopViewController(rootViewController: rootViewController)
    }
    
    private func currentTopViewController(rootViewController: UIViewController) -> UIViewController {
        if rootViewController.isKind(of: UITabBarController.self) {
            let tabBarController = rootViewController as! UITabBarController
            return currentTopViewController(rootViewController: tabBarController.selectedViewController!)
        }
        
        if rootViewController.isKind(of: UINavigationController.self) {
            let navigationController = rootViewController as! UINavigationController
            return currentTopViewController(rootViewController: navigationController.visibleViewController!)
        }
        
        if rootViewController.presentedViewController != nil {
            return currentTopViewController(rootViewController: rootViewController.presentedViewController!)
        }
        
        return rootViewController
    }
    
    /// 添加通知
    private func addNotification() {
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide), name: UIResponder.keyboardWillHideNotification, object: nil)
    }
    
    // MARK: - Event Response
    
    /// 点击手势事件
    @objc private func tapGesture(_ sender: UITapGestureRecognizer) {
        closeView(completion: { [weak self] in
            guard let strongSelf = self else { return }
            strongSelf.closeHandler?()
        })
    }
    
    /// 键盘将要弹出
    @objc private func keyboardWillShow(_ notification: NSNotification) {
        let userInfo = notification.userInfo
        
        // 获取键盘frame
        let value = userInfo?[UIResponder.keyboardFrameEndUserInfoKey]
        guard let keyboardRect = (value as AnyObject).cgRectValue else { return }
        let newKeyboardRect = view.convert(keyboardRect, from: view.window)
        let keyboardTop = newKeyboardRect.origin.y
        
        // 获取键盘弹出时间
        let animationDurationValue = userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey]
        guard let animationDuration = (animationDurationValue as AnyObject).doubleValue else { return }
        
        // 如果遮挡输入框则撑高
        if (keyboardTop <= alertView.frame.origin.y + alertView.frame.size.height + 16) || isShowKeyboard {
            // 记录当前frame
            if alertRectWhenShowKeyboard == nil {
                alertRectWhenShowKeyboard = alertView.frame
            }
            alertBottom = view.frame.size.height - keyboardTop + 16.0
            
            // 计算位移
            let alertViewRect = alertView.frame
            var alertViewRectNew = alertViewRect;
            alertViewRectNew.origin.y = keyboardTop - 16 - alertViewRectNew.size.height
            
            UIView.animate(withDuration: animationDuration) {
                self.alertView.frame = alertViewRectNew
                self.isShowKeyboard = true
            }
        }
        
    }
    
    /// 键盘将要收起
    @objc private func keyboardWillHide(_ notification: NSNotification) {
        let userInfo = notification.userInfo
        
        // 获取键盘收起时间
        let animationDurationValue = userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey]
        guard let animationDuration = (animationDurationValue as AnyObject).doubleValue else { return }
        
        // 还原输入框高度
        if isShowKeyboard {
            UIView.animate(withDuration: animationDuration) {
                if let rect = self.alertRectWhenShowKeyboard {
                    self.alertView.frame = rect
                    self.alertRectWhenShowKeyboard = nil
                }
                self.isShowKeyboard = false
            }
        }
    }
    
    // 蒙版颜色配置
    private func setMaskMode(_ maskMode: BUDAlertMaskStyle) {
        self.maskMode = maskMode
        if maskMode == .black {
            backgroundView.backgroundColor = .black
            backgroundView.alpha = 0.8
        } else {
            backgroundView.backgroundColor = .clear
        }
    }
    
}

// MARK: - System Protocol (UIGestureRecognizerDelegate)

extension BUDAlertController: UIGestureRecognizerDelegate {
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    
        if let isDescendant = touch.view?.isDescendant(of: alertView), isDescendant || !isClickClose {
            return false
        }
        
        return true
    }
}
