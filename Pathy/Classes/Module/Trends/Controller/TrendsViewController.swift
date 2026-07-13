//
//  TrendsViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import SnapKit
import UIKit

class TrendsViewController: BUDViewController {

	// MARK: - Lazyload

	/// 占位标题
	private lazy var titleLabel: UILabel = {
		let label = UILabel()
		label.text = "Trends"
		label.font = .bud.dmSansBold(size: 24)
		label.textColor = .black
		return label
	}()

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()

		setupUI()
	}

	// MARK: - Setup UI

	private func setupUI() {
		view.backgroundColor = .white
		navBar.setBackButtonHidden(true)

		view.addSubview(titleLabel)
		titleLabel.snp.makeConstraints { make in
			make.center.equalToSuperview()
		}
	}

}
