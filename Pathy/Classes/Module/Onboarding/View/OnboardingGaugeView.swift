//
//  OnboardingGaugeView.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit
import SnapKit

/// 速度仪表盘（300×300，代码绘制）：浅紫圆盘 + 背景弧/渐变进度弧 + 弧端白色圆点，
/// 中央大数字与单位随所选速度单位换算显示（76 mph ↔ 122 km/h）
final class OnboardingGaugeView: UIView {

	// MARK: - Metrics

	private enum Metrics {
		static let arcRadius: CGFloat = 105
		static let arcLineWidth: CGFloat = 14
		static let knobSize: CGFloat = 22
		/// 弧线起点（左下）
		static let startAngle: CGFloat = .pi * 135 / 180
		/// 背景弧终点（右下，顺时针扫过 270°）
		static let trackEndAngle: CGFloat = .pi * 45 / 180
		/// 进度弧终点（右上方，约 74%）
		static let progressEndAngle: CGFloat = -.pi * 25 / 180
	}

	// MARK: - Layers

	private let trackLayer = CAShapeLayer().then {
		$0.fillColor = UIColor.clear.cgColor
		$0.strokeColor = UIColor(hexString: "E2E5F5").cgColor
		$0.lineWidth = Metrics.arcLineWidth
		$0.lineCap = .round
	}

	/// 进度弧形状，作为渐变层的 mask
	private let progressLayer = CAShapeLayer().then {
		$0.fillColor = UIColor.clear.cgColor
		$0.strokeColor = UIColor.black.cgColor
		$0.lineWidth = Metrics.arcLineWidth
		$0.lineCap = .round
	}

	private let gradientLayer = CAGradientLayer().then {
		$0.colors = [
			UIColor(hexString: "778EFE").cgColor,
			UIColor(hexString: "6665F1").cgColor,
		]
		$0.startPoint = CGPoint(x: 0, y: 0.5)
		$0.endPoint = CGPoint(x: 1, y: 0.5)
	}

	// MARK: - Subviews

	private lazy var knobView = UIView().then {
		$0.backgroundColor = .white
		$0.layer.cornerRadius = Metrics.knobSize / 2
		$0.layer.shadowColor = UIColor.black.cgColor
		$0.layer.shadowOpacity = 0.15
		$0.layer.shadowRadius = 4
		$0.layer.shadowOffset = CGSize(width: 0, height: 2)
	}

	private lazy var numberLabel = UILabel().then {
		$0.font = .bud.heavy(size: 56)
		$0.textColor = .textPrimary
		$0.textAlignment = .center
	}

	private lazy var unitLabel = UILabel().then {
		$0.font = .bud.roman(size: 16)
		$0.textColor = UIColor(hexString: "6E6E73")
		$0.textAlignment = .center
	}

	// MARK: - Lifecycle

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		backgroundColor = UIColor(hexString: "F0F2FB")
		layer.addSublayer(trackLayer)
		gradientLayer.mask = progressLayer
		layer.addSublayer(gradientLayer)
		addSubview(knobView)
		addSubview(numberLabel)
		addSubview(unitLabel)

		numberLabel.snp.makeConstraints { make in
			make.centerX.equalToSuperview()
			make.centerY.equalToSuperview().offset(-14)
		}
		unitLabel.snp.makeConstraints { make in
			make.centerX.equalToSuperview()
			make.top.equalTo(numberLabel.snp.bottom).offset(5)
		}
		// 弧端圆点：相对圆心的极坐标偏移为常量
		knobView.snp.makeConstraints { make in
			make.size.equalTo(Metrics.knobSize)
			make.centerX.equalToSuperview().offset(Metrics.arcRadius * cos(Metrics.progressEndAngle))
			make.centerY.equalToSuperview().offset(Metrics.arcRadius * sin(Metrics.progressEndAngle))
		}
	}

	// MARK: - Public

	func update(unit: SpeedUnit, animated: Bool = false) {
		let apply = {
			switch unit {
			case .mph: self.numberLabel.text = "76"
			case .kmh: self.numberLabel.text = "122"
			}
			self.unitLabel.text = unit.rawValue
		}
		guard animated else {
			apply()
			return
		}
		// 数值换算交叉淡入淡出（弧形静态不变，快照交叉无感）
		UIView.transition(
			with: self,
			duration: 0.25,
			options: [.transitionCrossDissolve, .allowUserInteraction],
			animations: apply
		)
	}

	// MARK: - Layout

	override func layoutSubviews() {
		super.layoutSubviews()
		layer.cornerRadius = min(bounds.width, bounds.height) / 2

		let center = CGPoint(x: bounds.midX, y: bounds.midY)
		trackLayer.frame = bounds
		trackLayer.path = UIBezierPath(
			arcCenter: center,
			radius: Metrics.arcRadius,
			startAngle: Metrics.startAngle,
			endAngle: Metrics.trackEndAngle,
			clockwise: true
		).cgPath

		gradientLayer.frame = bounds
		progressLayer.frame = bounds
		progressLayer.path = UIBezierPath(
			arcCenter: center,
			radius: Metrics.arcRadius,
			startAngle: Metrics.startAngle,
			endAngle: Metrics.progressEndAngle,
			clockwise: true
		).cgPath
	}
}
