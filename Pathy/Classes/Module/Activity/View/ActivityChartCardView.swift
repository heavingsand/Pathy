//
//  ActivityChartCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/11.
//

import DGCharts
import QuickLayout
import UIKit

/// 活动详情图表卡片：标题 + 面积折线图 + 底部统计网格（Elevation / Speed 共用）
@QuickLayout
final class ActivityChartCardView: UIView {

	/// 底部统计项（值在上、说明在下）
	struct Stat {
		let value: String
		let label: String
	}

	/// 图表数据与坐标轴配置
	struct ChartConfig {
		let samples: [ActivityDetailViewModel.ChartSample]
		/// X 轴上限（显示单位的总距离）
		let maxX: Double
		/// X 轴刻度单位（"mi" / "km"），跟随数值展示
		let xUnit: String
		/// Y 轴单位（"ft" / "mph" 等），展示在 0 刻度处
		let yUnit: String
		/// Y 轴数值小数位（海拔 0 位、速度 1 位）
		let yDecimals: Int
		/// Y 轴刻度数（含 0 处单位刻度与隐藏的顶部刻度）：海拔 4、速度 5
		let yLabelCount: Int
		let fillColor: UIColor
	}

	// MARK: - Properties

	private let titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 18)
		$0.textColor = .black
	}

	private let chartView = LineChartView()

	/// 数据不足时覆盖在图表中央的提示（设计稿 1853-15264 / 1853-15284）
	private let emptyLabel = UILabel().then {
		$0.text = "Not enough data to show this chart"
		$0.font = .bud.roman(size: 13)
		$0.textColor = UIColor(hexString: "#ABABAB")
		$0.textAlignment = .center
		$0.isHidden = true
	}

	private var statRows: [[ChartStatItemView]] = []
	private let distributionView = SpeedDistributionView()
	private var showsDistribution = false

	var body: Layout {
		VStack(alignment: .leading, spacing: 0) {
			titleLabel
				.padding(.top, 25)
				.padding(.leading, 17)
			chartView
				.resizable()
				.frame(height: 240)
				.overlay { emptyLabel }
				.padding(.top, 13)
				.padding(.horizontal, 12)
			if !statRows.isEmpty {
				VStack(alignment: .leading, spacing: 20) {
					for row in statRows {
						HStack(alignment: .top, spacing: 0) {
							for item in row {
								item.frame(maxWidth: .infinity, alignment: .leading)
							}
						}
					}
				}
				.padding(.top, 16)
				.padding(.leading, 50)
				.padding(.trailing, 17)
				.padding(.bottom, 25)
			}
			if showsDistribution {
				distributionView
					.resizable(axis: .horizontal)
					.padding(.top, 16)
					.padding(.horizontal, 18)
					.padding(.bottom, 25)
			}
			if statRows.isEmpty && !showsDistribution {
				// 无底部内容时兜底卡片底边距
				Spacer(25)
			}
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

	func configure(
		title: String,
		chart: ChartConfig,
		statRows: [[Stat]],
		distribution: [SpeedDistributionView.Item]? = nil
	) {
		titleLabel.text = title
		self.statRows = statRows.map { row in
			row.map { stat in
				ChartStatItemView().then {
					$0.configure(value: stat.value, label: stat.label)
				}
			}
		}
		showsDistribution = distribution != nil
		if let distribution {
			distributionView.configure(items: distribution)
		}
		applyChartData(chart)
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
		// 只保留自定义按压手势的交互：禁掉 DGCharts 内建的拖移/缩放/点击高亮
		chartView.dragEnabled = false
		chartView.setScaleEnabled(false)
		chartView.pinchZoomEnabled = false
		chartView.doubleTapToZoomEnabled = false
		chartView.highlightPerTapEnabled = false
		chartView.highlightPerDragEnabled = false
		chartView.legend.enabled = false
		chartView.rightAxis.enabled = false
		chartView.noDataText = "No data yet"
		chartView.noDataFont = .bud.medium(size: 12)
		chartView.noDataTextColor = UIColor(hexString: "#8A8A8A")
		// 顶部留出按压气泡的空间（气泡 44pt，底部悬于绘图区顶下方 10pt）
		chartView.extraTopOffset = ChartScrubMarker.bubbleHeight - 10

		// 按住/拖动显示对应 x 的数值气泡，松手消失。
		// 0.15s 触发延时用于与滚动/面板拖拽区分：快速滑动会先触发滚动手势并让长按失败，
		// 按住片刻后再拖动则进入取值模式（此时长按已识别，滚动被阻断）
		let press = UILongPressGestureRecognizer(
			target: self, action: #selector(handleChartPress(_:))
		)
		press.minimumPressDuration = 0.15
		chartView.addGestureRecognizer(press)

		let xAxis = chartView.xAxis
		xAxis.labelPosition = .bottom
		xAxis.labelFont = .bud.roman(size: 8)
		xAxis.labelTextColor = UIColor(red: 0, green: 0, blue: 0, alpha: 1)
		xAxis.gridColor = UIColor(hexString: "#E6E6E6")
		xAxis.axisLineColor = UIColor(hexString: "#E6E6E6")
		xAxis.avoidFirstLastClippingEnabled = true

		let leftAxis = chartView.leftAxis
		leftAxis.labelFont = .bud.roman(size: 8)
		leftAxis.labelTextColor = UIColor(red: 0, green: 0, blue: 0, alpha: 1)
		leftAxis.gridColor = UIColor(hexString: "#E6E6E6")
		leftAxis.axisLineColor = UIColor(hexString: "#E6E6E6")
		leftAxis.drawTopYLabelEntryEnabled = false
	}

	private func applyChartData(_ config: ChartConfig) {
		// 单点/零距离轨迹无法成图（axisMin == axisMax 会渲染异常），走空态占位
		guard config.samples.count > 1, config.maxX > 0 else {
			applyEmptyChart(config)
			return
		}

		emptyLabel.isHidden = true
		let maxY = config.samples.map(\.y).max() ?? 0
		let xAxis = chartView.xAxis
		xAxis.axisMinimum = 0
		xAxis.axisMaximum = config.maxX
		xAxis.drawLabelsEnabled = true
		// 8 个刻度 = 等分 7 段；0 处不显示文案
		xAxis.setLabelCount(8, force: true)
		xAxis.valueFormatter = UnitAxisValueFormatter(
			style: .valueWithUnit, unit: config.xUnit, decimals: 1
		)

		let leftAxis = chartView.leftAxis
		leftAxis.axisMinimum = 0
		// 上限加 10% padding，避免曲线贴顶
		leftAxis.axisMaximum = maxY > 0 ? maxY * 1.1 : 1
		leftAxis.setLabelCount(config.yLabelCount, force: true)
		leftAxis.valueFormatter = UnitAxisValueFormatter(
			style: .unitAtZero, unit: config.yUnit, decimals: config.yDecimals
		)

		let entries = config.samples.map { ChartDataEntry(x: $0.x, y: $0.y) }
		let dataSet = LineChartDataSet(entries: entries, label: "")
		dataSet.mode = .cubicBezier
		dataSet.drawCirclesEnabled = false
		dataSet.drawValuesEnabled = false
		// 不描边，只显示填充面积（lineWidth 0 在 CG 里是发丝线，需同时透明化）
		dataSet.lineWidth = 0
		dataSet.setColor(.clear)
		dataSet.drawFilledEnabled = true
		dataSet.fillColor = config.fillColor
		dataSet.fillAlpha = 1

		// 按压指示：竖直高亮线 + 顶部气泡（设计稿 1539-14103）
		dataSet.highlightEnabled = true
		dataSet.drawVerticalHighlightIndicatorEnabled = true
		dataSet.drawHorizontalHighlightIndicatorEnabled = false
		dataSet.highlightColor = UIColor.tintColor.withAlphaComponent(0.5)
		dataSet.highlightLineWidth = 1
		let marker = ChartScrubMarker(
			yUnit: config.yUnit,
			yDecimals: config.yDecimals,
			xUnitText: config.xUnit == "mi" ? "miles" : "km"
		)
		marker.chartView = chartView
		chartView.marker = marker

		chartView.data = LineChartData(dataSet: dataSet)
	}

	/// 空态（设计稿 1853-15264 / 1853-15284）：保留坐标网格与 0 处单位刻度，
	/// 不显示数字刻度与数据，中央盖灰色提示文案
	private func applyEmptyChart(_ config: ChartConfig) {
		emptyLabel.isHidden = false

		let xAxis = chartView.xAxis
		xAxis.axisMinimum = 0
		xAxis.axisMaximum = 1
		xAxis.setLabelCount(8, force: true)
		xAxis.drawLabelsEnabled = false

		let leftAxis = chartView.leftAxis
		leftAxis.axisMinimum = 0
		leftAxis.axisMaximum = 1
		leftAxis.setLabelCount(config.yLabelCount, force: true)
		leftAxis.valueFormatter = UnitAxisValueFormatter(
			style: .unitOnly, unit: config.yUnit, decimals: 0
		)

		// 透明单点数据集：让 DGCharts 绘制坐标网格（entryCount == 0 会走 noData 分支不画轴）
		let dataSet = LineChartDataSet(entries: [ChartDataEntry(x: 0, y: 0)], label: "")
		dataSet.drawCirclesEnabled = false
		dataSet.drawValuesEnabled = false
		dataSet.lineWidth = 0
		dataSet.setColor(.clear)
		dataSet.highlightEnabled = false
		chartView.marker = nil
		chartView.data = LineChartData(dataSet: dataSet)
	}

	// MARK: - Actions

	/// 按住/拖动图表：高亮触点对应 x 的数据；松手清除
	@objc private func handleChartPress(_ gesture: UILongPressGestureRecognizer) {
		switch gesture.state {
		case .began, .changed:
			guard chartView.data != nil else { return }
			let point = gesture.location(in: chartView)
			chartView.highlightValue(chartView.getHighlightByTouchPoint(point))
		default:
			chartView.highlightValue(nil)
		}
	}
}

// MARK: - ChartScrubMarker

/// 按压指示气泡（设计稿 1539-14103）：顶部强调色圆角气泡显示「y 值 + x 距离」，
/// 数据点处画白底圆点；配合数据集的竖直高亮线使用
private final class ChartScrubMarker: MarkerImage {

	static let bubbleHeight: CGFloat = 44
	private static let textPadding: CGFloat = 8

	private static let valueAttributes: [NSAttributedString.Key: Any] = [
		.font: UIFont.bud.heavy(size: 12),
		.foregroundColor: UIColor.white,
	]
	private static let distanceAttributes: [NSAttributedString.Key: Any] = [
		.font: UIFont.bud.medium(size: 10),
		.foregroundColor: UIColor.white.withAlphaComponent(0.85),
	]

	private let yUnit: String
	private let yDecimals: Int
	private let xUnitText: String
	private var valueText = ""
	private var distanceText = ""

	init(yUnit: String, yDecimals: Int, xUnitText: String) {
		self.yUnit = yUnit
		self.yDecimals = yDecimals
		self.xUnitText = xUnitText
		super.init()
	}

	override func refreshContent(entry: ChartDataEntry, highlight: Highlight) {
		valueText = String(format: "%.\(yDecimals)f %@", entry.y, yUnit)
		distanceText = String(format: "%.2f %@", entry.x, xUnitText)
	}

	override func draw(context: CGContext, point: CGPoint) {
		guard let chartView else { return }
		let content = chartView.contentRect

		// 顶部气泡：宽度随文本自适应，中心 x 跟随触点，
		// 靠近两端时钳制在图表视图内避免被裁切；
		// 底部悬于绘图区顶（y 轴最大值线）下方 10pt
		let valueWidth = (valueText as NSString).size(withAttributes: Self.valueAttributes).width
		let distanceWidth = (distanceText as NSString)
			.size(withAttributes: Self.distanceAttributes).width
		let bubbleWidth = max(valueWidth, distanceWidth) + Self.textPadding * 2
		let bubbleX = min(
			max(point.x - bubbleWidth / 2, 0),
			chartView.bounds.width - bubbleWidth
		)
		let bubbleRect = CGRect(
			x: bubbleX,
			y: content.minY + 10 - Self.bubbleHeight,
			width: bubbleWidth,
			height: Self.bubbleHeight
		)

		UIGraphicsPushContext(context)

		let bubblePath = UIBezierPath(roundedRect: bubbleRect, cornerRadius: 8)
		UIColor.tintColor.setFill()
		bubblePath.fill()

		(valueText as NSString).draw(
			at: CGPoint(x: bubbleRect.minX + Self.textPadding, y: bubbleRect.minY + 7),
			withAttributes: Self.valueAttributes
		)
		(distanceText as NSString).draw(
			at: CGPoint(x: bubbleRect.minX + Self.textPadding, y: bubbleRect.minY + 25),
			withAttributes: Self.distanceAttributes
		)

		// 数据点圆点：白底 + 强调色描边 + 强调色圆心
		let dotRect = CGRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12)
		UIColor.white.setFill()
		context.fillEllipse(in: dotRect)
		UIColor.tintColor.setStroke()
		context.setLineWidth(1)
		context.strokeEllipse(in: dotRect.insetBy(dx: 0.5, dy: 0.5))
		UIColor.tintColor.setFill()
		context.fillEllipse(in: CGRect(x: point.x - 2, y: point.y - 2, width: 4, height: 4))

		UIGraphicsPopContext()
	}
}

// MARK: - ChartStatItemView

/// 卡片底部统计项：值（上）+ 说明（下）
@QuickLayout
private final class ChartStatItemView: UIView {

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

// MARK: - UnitAxisValueFormatter

/// 坐标轴单位格式化：
/// - X 轴：数值 + 单位（"0.5 mi"），0 处留空
/// - Y 轴：0 刻度显示单位（"ft" / "mph"），其余显示数值
/// - 空态 Y 轴：只显示 0 处单位，其余留空
private final class UnitAxisValueFormatter: AxisValueFormatter {

	enum Style {
		case valueWithUnit
		case unitAtZero
		case unitOnly
	}

	private let style: Style
	private let unit: String
	private let decimals: Int

	init(style: Style, unit: String, decimals: Int) {
		self.style = style
		self.unit = unit
		self.decimals = decimals
	}

	func stringForValue(_ value: Double, axis: AxisBase?) -> String {
		switch style {
		case .valueWithUnit:
			guard value > 0 else { return "" }
			return String(format: "%.\(decimals)f %@", value, unit)
		case .unitAtZero:
			guard value > 0 else { return unit }
			return String(format: "%.\(decimals)f", value)
		case .unitOnly:
			return value > 0 ? "" : unit
		}
	}
}
