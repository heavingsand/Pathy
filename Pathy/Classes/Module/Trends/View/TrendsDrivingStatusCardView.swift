//
//  TrendsDrivingStatusCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import DGCharts
import QuickLayout
import Then
import UIKit

// MARK: - TrendsDrivingStatusCardView

/// Driving Status 卡片：
/// - Week：横排 Mon–Sun，每天一个状态点（车图标 / 灰底日期）
/// - Month：7 列日历网格，同样的状态点
/// - Year：按月柱状图（当月有记录的天数）
@QuickLayout
final class TrendsDrivingStatusCardView: UIView {

	// MARK: - Types

	enum Mode {
		case week([TrendsViewModel.DayStatus])
		case month(leadingBlanks: Int, days: [TrendsViewModel.DayStatus])
		case year(activeDayCounts: [Int])
	}

	// MARK: - Properties

	private var isYearMode = false

	private static let weekdaySymbols = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

	// MARK: - Subviews

	private let titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 16)
		$0.textColor = .black
	}

	private lazy var weekdayLabels: [UILabel] = Self.weekdaySymbols.map { symbol in
		UILabel().then {
			$0.text = symbol
			$0.font = .bud.medium(size: 13)
			$0.textColor = UIColor(hexString: "#212121")
			$0.textAlignment = .center
		}
	}

	/// 状态点网格（week 一行 / month 多行），行内不足 7 个用透明占位补齐
	private var cellRows: [[UIView]] = []

	private let chartView = BarChartView()

	// MARK: - Layout

	var body: Layout {
		VStack(alignment: .leading, spacing: 0) {
			titleLabel
				.padding(.top, 25)
				.padding(.leading, 17)
			if isYearMode {
				chartView
					.resizable()
					.frame(height: 180)
					.padding(.top, 13)
					.padding(.horizontal, 12)
					.padding(.bottom, 17)
			} else {
				HStack(spacing: 0) {
					for label in weekdayLabels {
						label.frame(maxWidth: .infinity)
					}
				}
				.padding(.top, 25)
				.padding(.horizontal, 17)
				VStack(spacing: 14) {
					for row in cellRows {
						HStack(spacing: 0) {
							for cell in row {
								cell.frame(maxWidth: .infinity)
							}
						}
					}
				}
				.padding(.top, 14)
				.padding(.horizontal, 17)
				.padding(.bottom, 25)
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

	func configure(title: String, mode: Mode) {
		titleLabel.text = title
		switch mode {
		case .week(let days):
			isYearMode = false
			cellRows = [days.map(Self.makeDayCell)]
		case .month(let leadingBlanks, let days):
			isYearMode = false
			var cells: [UIView] = (0..<leadingBlanks).map { _ in Self.makeBlankCell() }
			cells.append(contentsOf: days.map(Self.makeDayCell))
			while cells.count % 7 != 0 {
				cells.append(Self.makeBlankCell())
			}
			cellRows = stride(from: 0, to: cells.count, by: 7).map {
				Array(cells[$0..<min($0 + 7, cells.count)])
			}
		case .year(let activeDayCounts):
			isYearMode = true
			cellRows = []
			applyYearChartData(activeDayCounts)
		}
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

	/// 年视图柱状图：无交互，横向虚线网格，顶部刻度显示 "Days"
	private func setupChart() {
		chartView.dragEnabled = false
		chartView.setScaleEnabled(false)
		chartView.pinchZoomEnabled = false
		chartView.doubleTapToZoomEnabled = false
		chartView.highlightPerTapEnabled = false
		chartView.highlightPerDragEnabled = false
		chartView.legend.enabled = false
		chartView.rightAxis.enabled = false
		chartView.renderer = TrendsRoundedBarRenderer(
			dataProvider: chartView,
			animator: chartView.chartAnimator,
			viewPortHandler: chartView.viewPortHandler
		)

		let xAxis = chartView.xAxis
		xAxis.labelPosition = .bottom
		xAxis.labelFont = .bud.roman(size: 10)
		xAxis.labelTextColor = UIColor(hexString: "#8A8A8A")
		xAxis.drawGridLinesEnabled = false
		xAxis.drawAxisLineEnabled = false
		xAxis.granularity = 1
		xAxis.setLabelCount(12, force: false)
		xAxis.valueFormatter = IndexAxisValueFormatter(
			values: (1...12).map(String.init)
		)

		let leftAxis = chartView.leftAxis
		leftAxis.labelFont = .bud.roman(size: 10)
		leftAxis.labelTextColor = UIColor(hexString: "#ABABAB")
		leftAxis.gridColor = UIColor(hexString: "#E6E6E6")
		leftAxis.gridLineDashLengths = [3, 3]
		leftAxis.drawAxisLineEnabled = false
		leftAxis.axisMinimum = 0
		leftAxis.granularity = 1
		leftAxis.drawTopYLabelEntryEnabled = true
		leftAxis.valueFormatter = TrendsTopLabelAxisFormatter(text: "Days")
	}

	private func applyYearChartData(_ counts: [Int]) {
		let maxCount = counts.max() ?? 0
		chartView.leftAxis.axisMaximum = maxCount > 0 ? Double(maxCount) * 1.25 : 1

		let entries = counts.enumerated().map { index, count in
			BarChartDataEntry(x: Double(index), y: Double(count))
		}
		let dataSet = BarChartDataSet(entries: entries, label: "").then {
			$0.setColor(UIColor(hexString: "#778EFE"))
			$0.drawValuesEnabled = false
			$0.highlightEnabled = false
		}
		let data = BarChartData(dataSet: dataSet)
		data.barWidth = 0.55
		chartView.data = data
	}

	private static func makeDayCell(_ status: TrendsViewModel.DayStatus) -> UIView {
		TrendsDayCellView().then {
			$0.configure(status)
		}
	}

	/// 透明占位（月网格首行前导空位 / 末行补齐）
	private static func makeBlankCell() -> UIView {
		TrendsDayCellView().then {
			$0.isHidden = true
		}
	}
}

// MARK: - TrendsDayCellView

/// 一天的状态点：有记录 → 渐变底 + 车图标；无记录 → 灰底 + 日期数字
@QuickLayout
private final class TrendsDayCellView: UIView {

	private var hasRecords = false

	private let gradientView = GradientView(
		colors: [UIColor(hexString: "#778EFE"), UIColor(hexString: "#6665F1")],
		direction: .horizontal
	).then {
		$0.layer.cornerRadius = 10
		$0.layer.masksToBounds = true
	}

	private let iconView = UIImageView(
		image: UIImage(named: "trends-day-active-car")
	)

	private let inactiveBackground = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#F5F5F5")
		$0.layer.cornerRadius = 10
	}

	private let numberLabel = UILabel().then {
		$0.font = .bud.roman(size: 13)
		$0.textColor = UIColor(hexString: "#ABABAB")
		$0.textAlignment = .center
	}

	var body: Layout {
		ZStack {
			if hasRecords {
				gradientView.resizable().frame(width: 30, height: 30)
				iconView.fixedSize()
			} else {
				inactiveBackground.resizable().frame(width: 30, height: 30)
				numberLabel.fixedSize()
			}
		}
	}

	override func sizeThatFits(_ size: CGSize) -> CGSize {
		CGSize(width: 30, height: 30)
	}

	func configure(_ status: TrendsViewModel.DayStatus) {
		hasRecords = status.hasRecords
		numberLabel.text = "\(status.dayNumber)"
		setNeedsLayout()
	}
}

// MARK: - TrendsTopLabelAxisFormatter

/// 只在轴顶部刻度显示固定文案（如 "Days"），其余刻度留空
final class TrendsTopLabelAxisFormatter: AxisValueFormatter {

	private let text: String

	init(text: String) {
		self.text = text
	}

	func stringForValue(_ value: Double, axis: AxisBase?) -> String {
		guard let axis, value >= axis.axisMaximum - 0.0001 else { return "" }
		return text
	}
}
