//
//  TrendsChartMarker.swift
//  Pathy
//
//  Created by liujie on 2026/7/14.
//

import DGCharts
import UIKit

/// 趋势页柱状图点击气泡：圆角紫底 + 底部小三角，白字文案；
/// 文案由 textProvider 按柱值生成（距离 "12.1 mi" / 天数 "18 days" 等）
final class TrendsChartMarker: MarkerImage {

	static let bubbleHeight: CGFloat = 24
	private static let arrowSize = CGSize(width: 10, height: 7)
	private static let textPadding: CGFloat = 8

	private static let textAttributes: [NSAttributedString.Key: Any] = [
		.font: UIFont.bud.heavy(size: 8),
		.foregroundColor: UIColor.white,
	]

	private let textProvider: (Double) -> String
	private var text = ""

	init(textProvider: @escaping (Double) -> String) {
		self.textProvider = textProvider
		super.init()
	}

	override func refreshContent(entry: ChartDataEntry, highlight: Highlight) {
		text = textProvider(entry.y)
	}

	override func draw(context: CGContext, point: CGPoint) {
		guard let chartView else { return }

		let textWidth = (text as NSString).size(withAttributes: Self.textAttributes).width
		let bubbleWidth = textWidth + Self.textPadding * 2
		// 气泡悬于柱顶上方，靠近两端时钳制在图表内避免裁切
		let bubbleX = min(
			max(point.x - bubbleWidth / 2, 0),
			chartView.bounds.width - bubbleWidth
		)
		let arrowBottomY = point.y - 10
		let bubbleRect = CGRect(
			x: bubbleX,
			y: arrowBottomY - Self.arrowSize.height - Self.bubbleHeight,
			width: bubbleWidth,
			height: Self.bubbleHeight
		)

		UIGraphicsPushContext(context)

		let fillColor = UIColor(red: 0.4, green: 0.4, blue: 0.95, alpha: 0.8)
		let bubblePath = UIBezierPath(roundedRect: bubbleRect, cornerRadius: 6)
		fillColor.setFill()
		bubblePath.fill()

		// 底部小三角（跟随柱子中心，钳制在气泡圆角内）
		let arrowCenterX = min(
			max(point.x, bubbleRect.minX + 8),
			bubbleRect.maxX - 8
		)
		let arrowPath = UIBezierPath()
		arrowPath.move(to: CGPoint(
			x: arrowCenterX - Self.arrowSize.width / 2, y: bubbleRect.maxY
		))
		arrowPath.addLine(to: CGPoint(
			x: arrowCenterX + Self.arrowSize.width / 2, y: bubbleRect.maxY
		))
		arrowPath.addLine(to: CGPoint(x: arrowCenterX, y: arrowBottomY))
		arrowPath.close()
		arrowPath.fill()

		(text as NSString).draw(
			at: CGPoint(
				x: bubbleRect.minX + Self.textPadding,
				y: bubbleRect.minY + (Self.bubbleHeight - 10) / 2
			),
			withAttributes: Self.textAttributes
		)

		UIGraphicsPopContext()
	}
}
