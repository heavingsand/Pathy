//
//  TrendsRoundedBarRenderer.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import DGCharts
import UIKit

/// 圆角柱状图渲染器（DGCharts 默认为直角矩形）
///
/// 默认画成两端圆角的胶囊形，可通过 `roundedCorners` 指定只圆顶部等位置。
/// 仅支持单数据集、非堆叠柱；高亮覆盖层不重绘（配合 `highlightAlpha = 0` 只显示 marker 气泡）
final class TrendsRoundedBarRenderer: BarChartRenderer {

	/// 需要圆角的角位置，默认四角全圆（胶囊）
	var roundedCorners: UIRectCorner = .allCorners

	override func drawDataSet(context: CGContext, dataSet: BarChartDataSetProtocol, index: Int) {
		guard let dataProvider, let barData = dataProvider.barData else { return }

		let trans = dataProvider.getTransformer(forAxis: dataSet.axisDependency)
		let phaseY = animator.phaseY
		let barWidthHalf = barData.barWidth / 2

		context.saveGState()
		defer { context.restoreGState() }

		let entryCount = Int(ceil(Double(dataSet.entryCount) * animator.phaseX))
		for i in 0..<entryCount {
			guard let entry = dataSet.entryForIndex(i) as? BarChartDataEntry,
				entry.y > 0
			else { continue }

			var barRect = CGRect(
				x: entry.x - barWidthHalf,
				y: 0,
				width: barData.barWidth,
				height: entry.y * phaseY
			)
			trans.rectValueToPixel(&barRect)

			guard viewPortHandler.isInBoundsLeft(barRect.maxX) else { continue }
			guard viewPortHandler.isInBoundsRight(barRect.minX) else { break }

			let radius = min(barRect.width / 2, barRect.height / 2)
			let path = UIBezierPath(
				roundedRect: barRect,
				byRoundingCorners: roundedCorners,
				cornerRadii: CGSize(width: radius, height: radius)
			)
			context.setFillColor(dataSet.color(atIndex: i).cgColor)
			context.addPath(path.cgPath)
			context.fillPath()
		}
	}
}
