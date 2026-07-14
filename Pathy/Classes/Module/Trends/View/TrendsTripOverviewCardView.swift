//
//  TrendsTripOverviewCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import DGCharts
import QuickLayout
import Then
import UIKit

// MARK: - TrendsTripOverviewCardView

/// Trip Overview 卡片：柱状趋势图（点击柱子弹数据气泡）+ 图下汇总（Distance / Time Spent）
@QuickLayout
final class TrendsTripOverviewCardView: UIView {

	// MARK: - Types

	enum ChartMode {
		/// X 轴 Mon–Sun
		case week
		/// X 轴 1–N 天，刻度 1/5/10/15/20/25
		case month(dayCount: Int)
		/// X 轴 1–12 月
		case year
	}

	struct Stat {
		let value: String
		let label: String
	}

	// MARK: - Subviews

	private let titleLabel = UILabel().then {
		$0.text = "Trip Overview"
		$0.font = .bud.heavy(size: 18)
		$0.textColor = .black
	}

	private let chartView = BarChartView()

	private var statItems: [TrendsOverviewStatItemView] = []

	// MARK: - Properties

	/// 柱子气泡自动消失计时（点击 5 秒后清除高亮）
	private var markerDismissTask: Task<Void, Never>?

	private lazy var monthXAxisRenderer = TrendsMonthXAxisRenderer(
		viewPortHandler: chartView.viewPortHandler,
		axis: chartView.xAxis,
		transformer: chartView.getTransformer(forAxis: .left)
	)

	/// week/year：竖直网格线画在槽位边界（等分绘图区），标签居中于槽位
	private lazy var slotXAxisRenderer = TrendsSlotXAxisRenderer(
		viewPortHandler: chartView.viewPortHandler,
		axis: chartView.xAxis,
		transformer: chartView.getTransformer(forAxis: .left)
	)

	// MARK: - Layout

	var body: Layout {
		VStack(alignment: .leading, spacing: 0) {
			titleLabel
				.padding(.top, 25)
				.padding(.leading, 17)
			chartView
				.resizable()
				.frame(height: 240)
				.padding(.top, 13)
				.padding(.horizontal, 12)
			HStack(alignment: .top, spacing: 0) {
				for item in statItems {
					item.frame(maxWidth: .infinity, alignment: .leading)
				}
			}
			.padding(.top, 16)
			.padding(.leading, 50)
			.padding(.trailing, 17)
			.padding(.bottom, 25)
		}
	}

	override var intrinsicContentSize: CGSize {
		let size = sizeThatFits(UIView.layoutFittingExpandedSize)
		return CGSize(width: UIView.noIntrinsicMetric, height: size.height)
	}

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
		setupAppearance()
		setupChart()
	}

	// MARK: - Public

	/// - Parameters:
	///   - mode: 周期模式（决定 X 轴刻度）
	///   - values: 每根柱子的值（已换算为 mi/km，缺失桶补零）
	///   - unit: 距离单位（"mi" / "km"），用于气泡与 Y 轴 0 刻度
	///   - stats: 图下汇总
	func configure(mode: ChartMode, values: [Double], unit: String, stats: [Stat]) {
		statItems = stats.map { stat in
			TrendsOverviewStatItemView().then {
				$0.configure(value: stat.value, label: stat.label)
			}
		}
		applyChartData(mode: mode, values: values, unit: unit)
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}

	// MARK: - Private

	private func setupAppearance() {
		backgroundColor = .white
		layer.cornerRadius = 8
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOpacity = 0.05
		layer.shadowOffset = .zero
		layer.shadowRadius = 2
	}

	private func setupChart() {
		chartView.delegate = self
		chartView.dragEnabled = false
		chartView.setScaleEnabled(false)
		chartView.pinchZoomEnabled = false
		chartView.doubleTapToZoomEnabled = false
		chartView.highlightPerTapEnabled = true
		chartView.highlightPerDragEnabled = false
		chartView.legend.enabled = false
		chartView.rightAxis.enabled = false
		// 图表区四周描边，形成设计稿中的网格盒
		chartView.drawBordersEnabled = true
		chartView.borderColor = UIColor(hexString: "#E6E6E6")
		chartView.borderLineWidth = 1
		// 顶部留出点击气泡的空间
		chartView.extraTopOffset = TrendsBarMarker.bubbleHeight + 8
		chartView.renderer = TrendsRoundedBarRenderer(
			dataProvider: chartView,
			animator: chartView.chartAnimator,
			viewPortHandler: chartView.viewPortHandler
		)

		let xAxis = chartView.xAxis
		xAxis.labelPosition = .bottom
		xAxis.labelFont = .bud.roman(size: 10)
		xAxis.labelTextColor = UIColor(hexString: "#8A8A8A")
		xAxis.gridColor = UIColor(hexString: "#E6E6E6")
		xAxis.drawAxisLineEnabled = false
		xAxis.granularity = 1

		let leftAxis = chartView.leftAxis
		leftAxis.labelFont = .bud.roman(size: 10)
		leftAxis.labelTextColor = UIColor(hexString: "#8A8A8A")
		leftAxis.gridColor = UIColor(hexString: "#E6E6E6")
		leftAxis.drawAxisLineEnabled = false
		leftAxis.axisMinimum = 0
		leftAxis.drawTopYLabelEntryEnabled = false
	}

	private func applyChartData(mode: ChartMode, values: [Double], unit: String) {
		let xAxis = chartView.xAxis
		xAxis.axisMinimum = -0.5
		xAxis.axisMaximum = Double(values.count) - 0.5

		switch mode {
		case .week:
			chartView.xAxisRenderer = slotXAxisRenderer
			xAxis.centerAxisLabelsEnabled = true
			xAxis.valueFormatter = IndexAxisValueFormatter(
				values: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
			)
		case .month:
			// 自定义刻度位置：1/5/10/15/20/25/30（不足 30 天为当月最大天）
			chartView.xAxisRenderer = monthXAxisRenderer
			xAxis.centerAxisLabelsEnabled = false
			xAxis.valueFormatter = TrendsMonthDayAxisFormatter()
		case .year:
			chartView.xAxisRenderer = slotXAxisRenderer
			xAxis.centerAxisLabelsEnabled = true
			xAxis.valueFormatter = IndexAxisValueFormatter(
				values: (1...12).map(String.init)
			)
		}

		let maxY = values.max() ?? 0
		let leftAxis = chartView.leftAxis
		leftAxis.axisMaximum = maxY > 0 ? maxY * 1.15 : 1
		leftAxis.valueFormatter = TrendsUnitAtZeroAxisFormatter(
			unit: unit == "mi" ? "mile" : "km"
		)

		let entries = values.enumerated().map { index, value in
			BarChartDataEntry(x: Double(index), y: value)
		}
		let dataSet = BarChartDataSet(entries: entries, label: "").then {
			$0.setColor(UIColor(hexString: "#778EFE"))
			$0.drawValuesEnabled = false
			$0.highlightEnabled = true
			// 不绘制高亮覆盖层，只显示 marker 气泡
			$0.highlightAlpha = 0
		}
		let data = BarChartData(dataSet: dataSet)
		data.barWidth = 0.55
		chartView.data = data

		let marker = TrendsBarMarker(unit: unit)
		marker.chartView = chartView
		chartView.marker = marker
		markerDismissTask?.cancel()
		chartView.highlightValue(nil)
	}
}

// MARK: - ChartViewDelegate

extension TrendsTripOverviewCardView: ChartViewDelegate {

	/// 点击柱子弹出气泡后 5 秒自动清除高亮（期间再点其他柱子重新计时）
	func chartValueSelected(
		_ chartView: ChartViewBase,
		entry: ChartDataEntry,
		highlight: Highlight
	) {
		markerDismissTask?.cancel()
		markerDismissTask = Task { [weak self] in
			try? await Task.sleep(for: .seconds(5))
			guard !Task.isCancelled else { return }
			self?.chartView.highlightValue(nil)
		}
	}

	func chartValueNothingSelected(_ chartView: ChartViewBase) {
		markerDismissTask?.cancel()
		markerDismissTask = nil
	}
}

// MARK: - TrendsBarMarker

/// 柱子点击气泡：圆角紫底 + 底部小三角，显示 "xx.x mi / km"
private final class TrendsBarMarker: MarkerImage {

	static let bubbleHeight: CGFloat = 24
	private static let arrowSize = CGSize(width: 10, height: 7)
	private static let textPadding: CGFloat = 8

	private static let textAttributes: [NSAttributedString.Key: Any] = [
		.font: UIFont.bud.heavy(size: 8),
		.foregroundColor: UIColor.white,
	]

	private let unit: String
	private var text = ""

	init(unit: String) {
		self.unit = unit
		super.init()
	}

	override func refreshContent(entry: ChartDataEntry, highlight: Highlight) {
		text = String(format: "%.1f %@", entry.y, unit)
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

// MARK: - TrendsOverviewStatItemView

/// 图下汇总项：值（上，黑粗）+ 说明（下，灰）
@QuickLayout
private final class TrendsOverviewStatItemView: UIView {

	private let valueLabel = UILabel().then {
		$0.font = .bud.heavy(size: 20)
		$0.textColor = UIColor(hexString: "#212121")
	}

	private let captionLabel = UILabel().then {
		$0.font = .bud.medium(size: 12)
		$0.textColor = UIColor(hexString: "#8A8A8A")
	}

	var body: Layout {
		VStack(alignment: .leading, spacing: 4) {
			valueLabel
			captionLabel
		}
	}

	func configure(value: String, label: String) {
		valueLabel.text = value
		captionLabel.text = label
		setNeedsLayout()
	}
}

// MARK: - TrendsMonthDayAxisFormatter

/// 月视图 X 轴：x 为 0 基的天序号，显示为日期数字；
/// 左边界刻度（负半格处）固定代表 1 日
private final class TrendsMonthDayAxisFormatter: AxisValueFormatter {

	func stringForValue(_ value: Double, axis: AxisBase?) -> String {
		guard value >= 0 else { return "1" }
		return "\(Int(value.rounded()) + 1)"
	}
}

// MARK: - TrendsSlotXAxisRenderer

/// 槽位边界 X 轴渲染器（week/year）：竖直网格线画在每个槽位的边界上，
/// 等分整个绘图区（首尾与边框重合）；标签经 centeredEntries 居中在槽位内
private final class TrendsSlotXAxisRenderer: XAxisRenderer {

	override func computeAxisValues(min: Double, max: Double) {
		let slotCount = Int((max - min).rounded())
		guard slotCount > 0 else {
			super.computeAxisValues(min: min, max: max)
			return
		}
		// 边界线 slotCount+1 条；centeredEntries 需与 entries 等长，
		// 末位落在范围外（不会被绘制，formatter 越界也返回空串）
		axis.entries = (0...slotCount).map { min + Double($0) }
		axis.centeredEntries = (0...slotCount).map { min + Double($0) + 0.5 }
		computeSize()
	}
}

// MARK: - TrendsMonthXAxisRenderer

/// 月视图 X 轴渲染器：刻度固定在 1/5/10/15/20/25 日（0 基坐标 0/4/9/14/19/24）
private final class TrendsMonthXAxisRenderer: XAxisRenderer {

	override func computeAxisValues(min: Double, max: Double) {
		// "1" 的刻度放在绘图区左边界（网格线与边框重合不可见），
		// 避免距边框半格处出现一条贴边的多余竖线
		var tickDays: [Double] = [min]
		tickDays += [4, 9, 14, 19, 24, 29].filter { $0 >= min && $0 <= max }
		// 不足 30 天的月份（二月）末档刻度显示当月最大天
		let lastDayIndex = (max - 0.5).rounded()
		if lastDayIndex < 29, let lastTick = tickDays.last, lastDayIndex > lastTick {
			tickDays.append(lastDayIndex)
		}
		axis.entries = tickDays
		computeSize()
	}
}

// MARK: - TrendsUnitAtZeroAxisFormatter

/// Y 轴：0 刻度显示单位（"mile" / "km"），其余显示整数值
private final class TrendsUnitAtZeroAxisFormatter: AxisValueFormatter {

	private let unit: String

	init(unit: String) {
		self.unit = unit
	}

	func stringForValue(_ value: Double, axis: AxisBase?) -> String {
		guard value > 0 else { return unit }
		// 小数值保留一位小数，避免多个刻度四舍五入后重复（如 0/0/1/1）
		return value < 10
			? String(format: "%.1f", value)
			: String(format: "%.0f", value)
	}
}
