//
//  OnboardingImageStepViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import SnapKit

/// 图片型步骤页（1/2/5/6/7/8）：顶部满宽底图（贴屏幕上/左/右缘，按图片比例自适应高度）+
/// 贴近底部按钮的标题与副标题
final class OnboardingImageStepViewController: OnboardingStepViewController {

	// MARK: - Properties

	private var subtitleBottomConstraint: Constraint?

	private lazy var imageView = UIImageView().then {
		$0.image = step.image
		$0.contentMode = .scaleAspectFill
		$0.clipsToBounds = true
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	private func commonInit() {
		addSubviews()
		layoutSubviews()
	}

	// MARK: - Setup

	private func addSubviews() {
		view.addSubview(imageView)
		view.addSubview(titleLabel)
		view.addSubview(subtitleLabel)
	}

	private func layoutSubviews() {
		imageView.snp.makeConstraints { make in
			make.top.leading.trailing.equalToSuperview()
			if let image = step.image, image.size.width > 0 {
				make.height.equalTo(imageView.snp.width)
					.multipliedBy(image.size.height / image.size.width)
			}
		}
		subtitleLabel.snp.makeConstraints { make in
			make.centerX.equalTo(view.safeAreaLayoutGuide)
			subtitleBottomConstraint = make.bottom.equalToSuperview()
				.offset(-(bottomOverlayHeight + 40)).constraint
		}
		titleLabel.snp.makeConstraints { make in
			make.centerX.equalToSuperview()
			make.bottom.equalTo(subtitleLabel.snp.top).offset(-10)
		}
	}

	override func bottomOverlayHeightDidChange() {
		subtitleBottomConstraint?.update(offset: -(bottomOverlayHeight + 40))
	}
}
