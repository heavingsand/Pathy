//
//  WebViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/3.
//

import BUDWebKit
import UIKit

class WebViewController: BaseViewController {
		// MARK: - Views

		// MARK: - Private
		private let contentViewController: BudWebViewController
	private let _title: String
	init(title: String, url: String) {
		self._title = title
		var cfg = BudWebViewController.Configuration()
		cfg.title = title
		contentViewController = .init(
			url: URL(string: url) ?? URL(string: "about:blank")!,
			config: cfg
		)
		super.init(nibName: nil, bundle: nil)
	}
	
	required init?(coder: NSCoder) {
		fatalError()
	}
	
		// MARK: - Life cycles
	 override func viewDidLoad() {
		 super.viewDidLoad()
		 commonInit()
	 }
	 // MARK: - Private
	 private func commonInit() {
		 addSubviews()
		 layoutSubviews()
		 configure()
	 }
	 private func addSubviews() {
		 contentViewController.willMove(toParent: self)
		 addChild(contentViewController)
		 contentViewController.view.backgroundColor = .white
		 view.addSubview(contentViewController.view)
		 contentViewController.view.snp.makeConstraints { make in
			 make.left.right.top.equalTo(safeAreaLayoutGuide)
			 make.bottom.equalToSuperview()
		 }
		 contentViewController.didMove(toParent: self)
	 }
	 private func layoutSubviews() {

	 }
	 private func configure() {
		 view.backgroundColor = .white
		 navBar.setBackButtonHidden(false)
		 navBar.setTitle(_title)
	 }
}
