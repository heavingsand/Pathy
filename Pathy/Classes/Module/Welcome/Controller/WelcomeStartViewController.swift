//
//  BUDWelcomeStartViewController.swift
//  PicSlide
//
//  Created by Pan on 2025/8/29.
//

import UIKit
import Combine
import SwiftUI

class WelcomeStartViewController: BaseViewController {
    
    // MARK: - Property
    
    /// 继续事件发布者
    let continuePublisher = PassthroughSubject<Void, Never>()
    
    /// 视图控制器
    private var hostingController: UIHostingController<WelcomeStartView>?
    
    // MARK: - Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }
    
    // MARK: - Setup UI
    
    private func setupUI() {
        let swiftUIView = WelcomeStartView(
            onContinue: { [weak self] in
                self?.continuePublisher.send(())
            },
            onPrivacyPolicyTapped: {
                WebAide.showPrivacyPolicy()
            },
            onTermsOfServiceTapped: {
                WebAide.showTermOfService()
            }
        )
        
        let hostingController = UIHostingController(rootView: swiftUIView)
        hostingController.view.backgroundColor = .clear
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        self.hostingController = hostingController
    }

}
