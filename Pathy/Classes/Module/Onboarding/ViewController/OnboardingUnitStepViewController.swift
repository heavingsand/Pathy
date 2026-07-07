//
//  OnboardingUnitStepViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import SnapKit

/// 步骤 4：选择速度单位（默认 mph），切换时仪表盘数值换算显示；
/// 内容在顶部安全区到按钮上方区域垂直居中
final class OnboardingUnitStepViewController: OnboardingStepViewController {

	// MARK: - Properties

	private let selection: OnboardingSelection
	private let contentGuide = UILayoutGuide()
	private var guideBottomConstraint: Constraint?

	private enum Metrics {
		static let gaugeSize = CGSize(width: 300, height: 300)
		static let segmentedSize = CGSize(width: 240, height: 56)
	}

	private lazy var containerView = UIView()

	private lazy var gaugeView = OnboardingGaugeView()

	private lazy var segmentedControl = CapsuleSegmentedControl(
		items: [SpeedUnit.kmh.rawValue, SpeedUnit.mph.rawValue]
	).then {
		$0.addTarget(self, action: #selector(handleUnitChanged), for: .valueChanged)
	}

	// MARK: - Lifecycle

	init(selection: OnboardingSelection) {
		self.selection = selection
		super.init(step: .unit)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
	}

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	// MARK: - Setup

	private func addSubviews() {
		view.addLayoutGuide(contentGuide)
		view.addSubview(containerView)
		containerView.addSubview(gaugeView)
		containerView.addSubview(titleLabel)
		containerView.addSubview(subtitleLabel)
		containerView.addSubview(segmentedControl)
	}

	private func layoutSubviews() {
		contentGuide.snp.makeConstraints { make in
			make.leading.trailing.equalTo(view.safeAreaLayoutGuide)
			make.top.equalTo(view.safeAreaLayoutGuide)
			guideBottomConstraint = make.bottom.equalToSuperview()
				.offset(-bottomOverlayHeight).constraint
		}
		containerView.snp.makeConstraints { make in
			make.leading.trailing.equalToSuperview()
			make.centerY.equalTo(contentGuide)
		}
		gaugeView.snp.makeConstraints { make in
			make.size.equalTo(Metrics.gaugeSize)
			make.top.equalToSuperview()
			make.centerX.equalToSuperview()
		}
		titleLabel.snp.makeConstraints { make in
			make.top.equalTo(gaugeView.snp.bottom).offset(55)
			make.centerX.equalToSuperview()
		}
		subtitleLabel.snp.makeConstraints { make in
			make.top.equalTo(titleLabel.snp.bottom).offset(10)
			make.centerX.equalToSuperview()
		}
		segmentedControl.snp.makeConstraints { make in
			make.size.equalTo(Metrics.segmentedSize)
			make.top.equalTo(subtitleLabel.snp.bottom).offset(20)
			make.centerX.equalToSuperview()
			make.bottom.equalToSuperview()
		}
	}

	private func configure() {
		segmentedControl.selectedSegmentIndex = selection.speedUnit == .kmh ? 0 : 1
		gaugeView.update(unit: selection.speedUnit)
	}

	override func bottomOverlayHeightDidChange() {
		guideBottomConstraint?.update(offset: -bottomOverlayHeight)
	}

	// MARK: - Actions

	@objc private func handleUnitChanged() {
		let unit: SpeedUnit = segmentedControl.selectedSegmentIndex == 0 ? .kmh : .mph
		guard selection.speedUnit != unit else { return }
		selection.speedUnit = unit
		gaugeView.update(unit: unit, animated: true)
	}
}
