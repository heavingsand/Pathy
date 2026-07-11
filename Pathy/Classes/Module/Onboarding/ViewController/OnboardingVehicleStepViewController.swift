//
//  OnboardingVehicleStepViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import SnapKit

/// 步骤 3：选择骑行方式（默认 Car），内容在顶部安全区到按钮上方区域垂直居中
final class OnboardingVehicleStepViewController: OnboardingStepViewController {

	// MARK: - Properties

	private let selection: OnboardingSelection
	private let contentGuide = UILayoutGuide()
	private var guideBottomConstraint: Constraint?

	private enum Metrics {
		static let cardSize = CGSize(width: 150, height: 200)
		static let cardSpacing: CGFloat = 16
	}

	private lazy var containerView = UIView()

	private lazy var carCard = OnboardingVehicleCardView(
		title: "Car",
		image: UIImage(resource: .onboardingCar),
		imageSize: CGSize(width: 100, height: 100),
		imageTopInset: 40
	).then { card in
		card.isSelected = true
		card.onTap = { [weak self] in self?.select(.car) }
	}

	private lazy var motorbikeCard = OnboardingVehicleCardView(
		title: "Motorbike",
		image: UIImage(resource: .onboardingMotorbike),
		imageSize: CGSize(width: 110, height: 70),
		imageTopInset: 46
	).then { card in
		card.onTap = { [weak self] in self?.select(.motorbike) }
	}

	// MARK: - Lifecycle

	init(selection: OnboardingSelection) {
		self.selection = selection
		super.init(step: .vehicle)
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
	}

	// MARK: - Setup

	private func addSubviews() {
		view.addLayoutGuide(contentGuide)
		view.addSubview(containerView)
		containerView.addSubview(titleLabel)
		containerView.addSubview(subtitleLabel)
		containerView.addSubview(carCard)
		containerView.addSubview(motorbikeCard)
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
		titleLabel.snp.makeConstraints { make in
			make.top.equalToSuperview()
			make.centerX.equalToSuperview()
		}
		subtitleLabel.snp.makeConstraints { make in
			make.top.equalTo(titleLabel.snp.bottom).offset(10)
			make.centerX.equalToSuperview()
		}
		carCard.snp.makeConstraints { make in
			make.size.equalTo(Metrics.cardSize)
			make.trailing.equalTo(containerView.snp.centerX).offset(-Metrics.cardSpacing / 2)
			make.top.equalTo(subtitleLabel.snp.bottom).offset(60)
			make.bottom.equalToSuperview()
		}
		motorbikeCard.snp.makeConstraints { make in
			make.size.equalTo(Metrics.cardSize)
			make.leading.equalTo(containerView.snp.centerX).offset(Metrics.cardSpacing / 2)
			make.top.equalTo(carCard)
		}
	}

	override func bottomOverlayHeightDidChange() {
		guideBottomConstraint?.update(offset: -bottomOverlayHeight)
	}

	// MARK: - Actions

	private func select(_ type: VehicleType) {
		guard selection.vehicleType != type else { return }
		selection.vehicleType = type
		carCard.isSelected = type == .car
		motorbikeCard.isSelected = type == .motorbike
	}
}
