//
//  BUDWelcomeViewController.swift
//  PicSlide
//
//  Created by Pan on 2025/8/28.
//

import UIKit
import Combine

class WelcomeViewController: BaseViewController {
    
    // MARK: - Property
    
    private var cancellables = Set<AnyCancellable>()
    private let viewModel = WelcomeViewModel()
    
    // MARK: - Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()
        // 配置UI
        setupUI()
        // 标记已启动
        Setting.hasLaunchedBefore = true
        StatisticManage.shared.logEvent(eventName: .welcomePageShow)
    }
    
    // MARK: - UI Setup
    
    private func setupUI() {
        view.backgroundColor = .black
        // 禁用侧滑返回
        navigationController?.interactivePopGestureRecognizer?.isEnabled = false
        // 显示起始页控制器
        let initialVC = createViewController(at: 0)
        navigationController?.pushViewController(initialVC, animated: false)
    }
    
    // MARK: - View Controller Management
    
    private func createViewController(at index: Int) -> UIViewController {
        let datas = viewModel.datas
        guard index >= 0 && index < datas.count else {
            BUDLog("索引超出范围")
            return UIViewController()
        }
        
        switch datas[index] {
        case .start:
            let vc = WelcomeStartViewController()
            vc.continuePublisher
                .sink { [weak self] _ in
                    self?.pushToNextPage()
                }
                .store(in: &cancellables)
            return vc
        }
    }
    
    /// 推送到下一页
    private func pushToNextPage() {
        // 获取当前页面索引
        let currentIndex = getCurrentIndex()
        let nextIndex = currentIndex + 1
        
        // 检查是否还有下一页
        if nextIndex < viewModel.datas.count {
            let nextVC = createViewController(at: nextIndex)
            navigationController?.pushViewController(nextVC, animated: true)
        } else {
            // 跳转处理
            jumpHandler()
        }
    }
    
    /// 获取当前页面的索引
    private func getCurrentIndex() -> Int {
        // 获取当前导航堆栈的数量作为索引
        return (navigationController?.viewControllers.count ?? 1) - 2
    }
    
    // MARK: - Method
    
    /// 页面跳转处理
    func jumpHandler() {
        // 如果是非 VIP 则先跳转到订阅页面
//        guard StoreManager.shared.isVIP() else {
//            gotoSubscription { [weak self] in
//                guard let strongSelf = self else { return }
//                strongSelf.gotoHomePage()
//            }
//            return
//        }
        
        // 跳转到首页
        gotoHomePage()
    }
    
    /// 前往首页
    func gotoHomePage() {
        // 标记已经完成引导
        viewModel.setHasGuideBefore()
        
        let mainTabBarController = BaseNavigationController(rootViewController: HomeViewController())
			let keyWindow = self.view.window
        keyWindow?.rootViewController = mainTabBarController
        keyWindow?.makeKeyAndVisible()
    }
    
    /// 前往订阅页
    func gotoSubscription(dismissHandler: @escaping (() -> Void)) {
        
    }

}
