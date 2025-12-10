//
//  BUDBaseGradientViewController.swift
//  PicSlide
//
//  Created by Pan on 2025/8/28.
//

import UIKit

class BaseGradientViewController: BaseViewController {
    
    // MARK: - Life Cycle

    override func viewDidLoad() {
        super.viewDidLoad()

        view.addSubview(gradientView)
        gradientView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        view.layoutIfNeeded()
    }
    
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        
        gradientView.setGradientBackground(colors: Array(Define.gradientColors.reversed()), direction: .vertical)
    }
    
    // MARK: - Lazyload
    
    lazy var gradientView = UIView()

}
