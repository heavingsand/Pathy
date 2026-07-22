import UIKit

class NavigationController: UINavigationController,
                                   UIGestureRecognizerDelegate,
                                   UINavigationControllerDelegate {
    override func viewDidLoad() {
        super.viewDidLoad()

        configNavUI()
        interactivePopGestureRecognizer?.delegate = self
        if #available(iOS 26.0, *) {
            // iOS 26 新增内容区横滑返回手势，同样接管 delegate，
            // 让 isShieldGestureBack 等判断对两条手势一致生效
            interactiveContentPopGestureRecognizer?.delegate = self
        }
        delegate = self
    }

    // MARK: - UINavigationControllerDelegate

    func navigationController(_ navigationController: UINavigationController,
                              willShow viewController: UIViewController,
                              animated: Bool) {
        // 主 tab 内 push/pop 时联动加号按钮显隐（仅各 tab 一级页面显示）
        (tabBarController as? MainViewController)?
            .updateAddButtonVisibility(animated: animated)
    }

    func navigationController(_ navigationController: UINavigationController,
                              didShow viewController: UIViewController,
                              animated: Bool) {
        // 隐藏返回按钮（hidesBackButton / 自定义导航栏）会让系统禁用交互式返回手势，
        // 这里在每次转场后恢复 isEnabled；手势能否真正触发仍由
        // gestureRecognizerShouldBegin 决定（根控制器、isShieldGestureBack 等）。
        interactivePopGestureRecognizer?.isEnabled = true
        if #available(iOS 26.0, *) {
            interactiveContentPopGestureRecognizer?.isEnabled = true
        }
    }

    override var prefersStatusBarHidden: Bool {
        return self.topViewController?.prefersStatusBarHidden ?? false
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return self.topViewController?.supportedInterfaceOrientations ?? .portrait
    }

    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        return topViewController?.preferredInterfaceOrientationForPresentation ?? .portrait
    }

    // MARK: - UIGestureRecognizerDelegate

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        var isPopGesture = gestureRecognizer == interactivePopGestureRecognizer
        if #available(iOS 26.0, *) {
            isPopGesture = isPopGesture
                || gestureRecognizer == interactiveContentPopGestureRecognizer
        }
        if isPopGesture {
            if viewControllers.count < 2 || visibleViewController == viewControllers.first {
                return false
            }

            if visibleViewController?.isShieldGestureBack ?? false {
                return false
            }
        }

        return true
    }

    override func pushViewController(_ viewController: UIViewController, animated: Bool) {
        if viewControllers.count > 0 {
            viewController.hidesBottomBarWhenPushed = true
            if #available(iOS 18.0, *), UIDevice.current.userInterfaceIdiom == .pad {
                self.tabBarController?.isTabBarHidden = true
            }
        }
        super.pushViewController(viewController, animated: animated)
    }

    override func setViewControllers(_ viewControllers: [UIViewController], animated: Bool) {
        
        if viewControllers.count > 0 {
            viewControllers.last?.hidesBottomBarWhenPushed = true
            if #available(iOS 18.0, *), UIDevice.current.userInterfaceIdiom == .pad {
                self.tabBarController?.isTabBarHidden = true
            }
        }
        super.setViewControllers(viewControllers, animated: animated)
    }
    
    override func popToRootViewController(animated: Bool) -> [UIViewController]? {
        if #available(iOS 18.0, *), UIDevice.current.userInterfaceIdiom == .pad {
            self.tabBarController?.isTabBarHidden = false
        }
        return super.popToRootViewController(animated: animated)
    }
    
    override func popViewController(animated: Bool) -> UIViewController? {
        if self.viewControllers.count == 2 {
            if #available(iOS 18.0, *), UIDevice.current.userInterfaceIdiom == .pad {
                self.tabBarController?.isTabBarHidden = false
            }
        }
        return super.popViewController(animated: animated)
    }
    
    override func popToViewController(_ viewController: UIViewController, animated: Bool) -> [UIViewController]? {
        if self.viewControllers.count == 2 {
            if #available(iOS 18.0, *), UIDevice.current.userInterfaceIdiom == .pad {
                self.tabBarController?.isTabBarHidden = false
            }
        }
        return super.popToViewController(viewController, animated: animated)
    }
}

extension NavigationController {
    func configNavUI() {
			if #available(iOS 26.0, *) {
				
			} else {
					// 设置这个属性隐藏 navigationBar
					isNavigationBarHidden = true
					// 设置这个属性隐藏 false, 会导致nav 下的viewController 的所有view从navigationBar下开始计算
					navigationBar.isTranslucent = false
			}
    }
}

extension UINavigationController {
    
    /// 返回上层控制器
    /// - Parameter level: pop掉的层级
    /// - Returns: 显示的控制器
    @discardableResult
    func popToLevel(for level: UInt, isAnimation: Bool = true) -> UIViewController? {
        let topVcs: [UIViewController] = viewControllers
        guard level < topVcs.count else {
            return nil
        }

        let toVC: UIViewController = topVcs[topVcs.count - Int(level) - 1]
        popToViewController(toVC, animated: isAnimation)
        return toVC
    }
    
    /// push前先把堆栈中的控制器清除到指定控制器，即：push后返回上一层为 popTo 控制器。未找到则不移除
    /// - Parameters:
    ///   - popTo: 移除到首次显示此类型的控制器
    ///   - pushVc: 将要push的控制器
    ///   - animated: 是否添加动画，默认添加
    func budPush(popTo: UIViewController.Type,
                 pushVc: UIViewController,
                 animated: Bool = true) {
        var currentVcs = viewControllers

        if let index = currentVcs.firstIndex(where: { $0.isKind(of: popTo) }) {
            let popNum = currentVcs.count - index - 1
            currentVcs.removeLast(popNum)
        }
        currentVcs.append(pushVc)
        setViewControllers(currentVcs, animated: animated)
    }
    
    /// 跳转后清空之前的控制器
    /// - Parameters:
    ///   - viewController: 将要push的控制器
    ///   - animated: 是否添加动画，默认添加
    func pushAndClearStackAfterPush(_ viewController: UIViewController, animated: Bool = true) {
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            guard let rootVC = self.viewControllers.first else { return }
            self.setViewControllers([rootVC, viewController], animated: animated)
        }
        self.pushViewController(viewController, animated: animated)
        CATransaction.commit()
    }
    
}
protocol UIViewControllerReturnProtocol {
		var isShieldGestureBack: Bool { get set }
}

extension UIViewController: UIViewControllerReturnProtocol {
		static var budShieldGesturKey: UInt8 = 0

		/// Whether to mask the return gesture
		var isShieldGestureBack: Bool {
				get {
						return objc_getAssociatedObject(self, &UIViewController.budShieldGesturKey) as? Bool ?? false
				}
				set {
						objc_setAssociatedObject(self, &UIViewController.budShieldGesturKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
				}
		}
}
