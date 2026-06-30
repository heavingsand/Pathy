//
//  BUDBaseViewController.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/7.
//

import UIKit

class BaseViewController: UIViewController {
    
    // MARK: - Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = .white
    }
    
    deinit {
        BUDLog("\(self.classForCoder) deinit")
    }
    
    // MARK: - Method
    
    func setupNavBar() {
        view.addSubview(navBarContainer)
			navBarContainer.addSubview(navBar)
			navBarContainer.snp.makeConstraints { make in
				make.top.equalToSuperview()
				make.left.right.equalToSuperview()
			}
        navBar.snp.makeConstraints { make in
					make.top.equalTo(view.safeAreaLayoutGuide)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(44)
					make.bottom.equalToSuperview()
        }
        
        navBar.backButton.addTarget(self, action: #selector(handleBack), for: .touchUpInside)
    }

    @objc func handleBack() {
        if let navigationController = self.navigationController, navigationController.viewControllers.count > 1 {
            navigationController.popViewController(animated: true)
        } else {
            dismiss(animated: true, completion: nil)
        }
    }
    
    // MARK: - Lazyload
    
    lazy var navBar = BaseNavigationBar()
		private lazy var navBarContainer = UIView()
}
