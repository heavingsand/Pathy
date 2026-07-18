//
//  SpeedChartView.swift
//  Pathy
//
//  Created by liujie on 2026/7/18.
//

import UIKit

/// 分享卡片速度面积图：水平网格线 + 右侧刻度标签 + 紫色面积曲线。
/// Y 轴从 0 起均分 5 段，步长 = ceil(topSpeed / 5)；X 轴不展示刻度，曲线归一化铺满绘图区宽。
final class SpeedChartView: UIView {

	struct Configuration {
		/// 速度采样点（x=累计距离、y=速度，均为显示单位，x 递增）
		let samples: [CGPoint]
		/// 最高速度（显示单位），决定刻度步长
		let topSpeed: Double
		/// 刻度单位后缀（"km/h" / "mph"）
		let unit: String
	}

	// MARK: - Properties

	/// 设计尺寸常量（267 宽设计稿基准）
	private enum Metrics {
		static let plotWidth: CGFloat = 189.7
		/// 5 段 × 21
		static let plotHeight: CGFloat = 105
		/// 绘图区右缘到刻度标签的间距
		static let labelSpacing: CGFloat = 10
		static let labelWidth: CGFloat = 35
		/// 上下内边距：容纳与网格线垂直居中的首末标签
		static let verticalInset: CGFloat = 5
	}

	static let intrinsicSize = CGSize(
		width: Metrics.plotWidth + Metrics.labelSpacing + Metrics.labelWidth,
		height: Metrics.plotHeight + Metrics.verticalInset * 2
	)

	private var configuration: Configuration?

	private let gridColor = UIColor(hexString: "#4A4974")
	private let labelColor = UIColor(hexString: "#7F7F7F")
	/// 曲线颜色（与 TrackPathView.trackColor / 地图轨迹一致）
	private let curveColor = UIColor(red: 0.45, green: 0.51, blue: 0.98, alpha: 1)

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		isOpaque = false
		backgroundColor = .clear
		contentMode = .redraw
	}

	// MARK: - Public

	func configure(_ configuration: Configuration) {
		self.configuration = configuration
		setNeedsDisplay()
	}

	// MARK: - Drawing

	override func draw(_ rect: CGRect) {
		guard let configuration, configuration.samples.count >= 2 else { return }

		let plotRect = CGRect(
			x: 0,
			y: Metrics.verticalInset,
			width: Metrics.plotWidth,
			height: bounds.height - Metrics.verticalInset * 2
		)
		guard plotRect.width > 0, plotRect.height > 0 else { return }

		let step = max(1, ceil(configuration.topSpeed / 5))
		let maxY = step * 5

		drawGrid(in: plotRect)
		drawLabels(alongside: plotRect, step: step, unit: configuration.unit)
		drawCurve(samples: configuration.samples, maxY: maxY, in: plotRect)
	}

	/// 6 条水平网格线（含 0 基线），自下而上等距
	private func drawGrid(in plotRect: CGRect) {
		let path = UIBezierPath()
		path.lineWidth = 0.5
		for index in 0...5 {
			let y = plotRect.maxY - plotRect.height / 5 * CGFloat(index)
			path.move(to: CGPoint(x: plotRect.minX, y: y))
			path.addLine(to: CGPoint(x: plotRect.maxX, y: y))
		}
		gridColor.setStroke()
		path.stroke()
	}

	/// 右侧刻度标签（0 与 步长×1~5），垂直居中对齐各网格线
	private func drawLabels(alongside plotRect: CGRect, step: Double, unit: String) {
		let attributes: [NSAttributedString.Key: Any] = [
			.font: UIFont.bud.medium(size: 8),
			.foregroundColor: labelColor,
		]
		for index in 0...5 {
			let text = "\(Int(step) * index) \(unit)" as NSString
			let size = text.size(withAttributes: attributes)
			let lineY = plotRect.maxY - plotRect.height / 5 * CGFloat(index)
			text.draw(
				at: CGPoint(x: plotRect.maxX + Metrics.labelSpacing, y: lineY - size.height / 2),
				withAttributes: attributes
			)
		}
	}

	/// 紫色面积曲线：x 归一化铺满绘图区宽，面积向下渐变透明，顶部描边
	private func drawCurve(samples: [CGPoint], maxY: Double, in plotRect: CGRect) {
		guard let lastX = samples.last?.x, lastX > 0, maxY > 0,
			let context = UIGraphicsGetCurrentContext()
		else { return }

		func point(for sample: CGPoint) -> CGPoint {
			let ratioX = min(max(sample.x / lastX, 0), 1)
			let ratioY = min(max(sample.y / maxY, 0), 1)
			return CGPoint(
				x: plotRect.minX + ratioX * plotRect.width,
				y: plotRect.maxY - ratioY * plotRect.height
			)
		}

		let curvePath = UIBezierPath()
		curvePath.move(to: point(for: samples[0]))
		for sample in samples.dropFirst() {
			curvePath.addLine(to: point(for: sample))
		}

		// 面积填充：闭合到基线后裁切，自上而下渐变透明
		if let areaPath = curvePath.copy() as? UIBezierPath {
			areaPath.addLine(to: CGPoint(x: plotRect.maxX, y: plotRect.maxY))
			areaPath.addLine(to: CGPoint(x: plotRect.minX, y: plotRect.maxY))
			areaPath.close()
			context.saveGState()
			areaPath.addClip()
			if let gradient = CGGradient(
				colorsSpace: CGColorSpaceCreateDeviceRGB(),
				colors: [
					curveColor.withAlphaComponent(0.9).cgColor,
					curveColor.withAlphaComponent(0.45).cgColor,
				] as CFArray,
				locations: [0, 1]
			) {
				context.drawLinearGradient(
					gradient,
					start: CGPoint(x: plotRect.midX, y: plotRect.minY),
					end: CGPoint(x: plotRect.midX, y: plotRect.maxY),
					options: []
				)
			}
			context.restoreGState()
		}

		curvePath.lineWidth = 1.5
		curvePath.lineCapStyle = .round
		curvePath.lineJoinStyle = .round
		curveColor.setStroke()
		curvePath.stroke()
	}

	override var intrinsicContentSize: CGSize {
		Self.intrinsicSize
	}
}
