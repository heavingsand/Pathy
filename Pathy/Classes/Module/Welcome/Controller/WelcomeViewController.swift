//
//  BUDWelcomeViewController.swift
//  PicSlide
//
//  Created by Pan on 2025/8/28.
//

import UIKit
import Combine
//
//class WelcomeViewController: BaseViewController {
//    
//    // MARK: - Property
//    
//    private var cancellables = Set<AnyCancellable>()
//    private let viewModel = WelcomeViewModel()
//    
//    // MARK: - Life Cycle
//
//    override func viewDidLoad() {
//        super.viewDidLoad()
//        // 配置UI
//        setupUI()
//        // 标记已启动
//        Setting.hasLaunchedBefore = true
//    }
//    
//    // MARK: - UI Setup
//    
//    private func setupUI() {
//        view.backgroundColor = .black
//        // 禁用侧滑返回
//			navBar.setBackButtonHidden(true)
//    }
//    
//    /// 获取当前页面的索引
//    private func getCurrentIndex() -> Int {
//        // 获取当前导航堆栈的数量作为索引
//        return (navigationController?.viewControllers.count ?? 1) - 2
//    }
//    
//    // MARK: - Method
//    
//    /// 页面跳转处理
//    func jumpHandler() {
//        // 如果是非 VIP 则先跳转到订阅页面
////        guard StoreManager.shared.isVIP() else {
////            gotoSubscription { [weak self] in
////                guard let strongSelf = self else { return }
////                strongSelf.gotoHomePage()
////            }
////            return
////        }
//        
//        // 跳转到首页
//        gotoHomePage()
//    }
//    
//    /// 前往首页
//    func gotoHomePage() {
//        // 标记已经完成引导
//        viewModel.setHasGuideBefore()
//        
////			if #available(iOS 17.0, *) {
////				let router = traitCollection.router
////				Task { [weak router] in
////					await router?.open(url: Route.home.url)
////				}
////				return
////			}
//			let router = view.window?.bud.router
//			Task { [weak router] in
//				await router?.open(url: Route.home.url)
//			}
//			
//    }
//    
//    /// 前往订阅页
//    func gotoSubscription(dismissHandler: @escaping (() -> Void)) {
//        
//    }
//
//}
