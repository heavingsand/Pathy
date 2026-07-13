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

	private var statRows: [[ChartStatItemView]] = []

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

	func configure(title: String, chart: ChartConfig, statRows: [[Stat]]) {
		titleLabel.text = title
		self.statRows = statRows.map { row in
			row.map { stat in
				ChartStatItemView().then {
					$0.configure(value: stat.value, label: stat.label)
				}
			}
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
		chartView.isUserInteractionEnabled = false
		chartView.legend.enabled = false
		chartView.rightAxis.enabled = false
		chartView.noDataText = "No data yet"
		chartView.noDataFont = .bud.medium(size: 12)
		chartView.noDataTextColor = UIColor(hexString: "#8A8A8A")

		let xAxis = chartView.xAxis
		xAxis.labelPosition = .bottom
		xAxis.labelFont = .bud.roman(size: 8)
		xAxis.labelTextColor = .black
		xAxis.gridColor = UIColor(hexString: "#E6E6E6")
		xAxis.axisLineColor = UIColor(hexString: "#E6E6E6")
		xAxis.avoidFirstLastClippingEnabled = true

		let leftAxis = chartView.leftAxis
		leftAxis.labelFont = .bud.roman(size: 8)
		leftAxis.labelTextColor = .black
		leftAxis.gridColor = UIColor(hexString: "#E6E6E6")
		leftAxis.axisLineColor = UIColor(hexString: "#E6E6E6")
		leftAxis.drawTopYLabelEntryEnabled = false
	}

	private func applyChartData(_ config: ChartConfig) {
		// 单点/零距离轨迹无法成图（axisMin == axisMax 会渲染异常），走 noDataText 占位
		guard config.samples.count > 1, config.maxX > 0 else {
			chartView.data = nil
			return
		}

		let maxY = config.samples.map(\.y).max() ?? 0
		let xAxis = chartView.xAxis
		xAxis.axisMinimum = 0
		xAxis.axisMaximum = config.maxX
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
		chartView.data = LineChartData(dataSet: dataSet)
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
private final class UnitAxisValueFormatter: AxisValueFormatter {

	enum Style {
		case valueWithUnit
		case unitAtZero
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
		}
	}
}
