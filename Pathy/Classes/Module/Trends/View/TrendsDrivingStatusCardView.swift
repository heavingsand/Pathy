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

	/// 当前展示气泡的日期格
	private weak var bubbledCell: TrendsDayCellView?

	/// 气泡自动消失计时
	private var bubbleDismissTask: Task<Void, Never>?

	/// 年视图柱子气泡自动消失计时（点击 5 秒后清除高亮）
	private var markerDismissTask: Task<Void, Never>?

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

	/// 年视图 Y 轴含义标签，悬于顶部网格线上方（设计稿 501-6156）
	private let daysLabel = UILabel().then {
		$0.text = "Days"
		$0.font = .bud.roman(size: 10)
		$0.textColor = UIColor(hexString: "#ABABAB")
	}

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
					.overlay(alignment: .topLeading) {
						daysLabel.fixedSize().padding(.leading, 8)
					}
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
		dismissBubble()
		titleLabel.text = title
		switch mode {
		case .week(let days):
			isYearMode = false
			cellRows = [days.map(makeDayCell)]
		case .month(let leadingBlanks, let days):
			isYearMode = false
			var cells: [UIView] = (0..<leadingBlanks).map { _ in Self.makeBlankCell() }
			cells.append(contentsOf: days.map(makeDayCell))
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

	/// 年视图柱状图：横向虚线网格，顶部 "Days" 标签；点击柱子弹出当月驾驶天数气泡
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
		chartView.renderer = TrendsRoundedBarRenderer(
			dataProvider: chartView,
			animator: chartView.chartAnimator,
			viewPortHandler: chartView.viewPortHandler
		).then {
			$0.roundedCorners = [.topLeft, .topRight]
		}

		let xAxis = chartView.xAxis
		xAxis.labelPosition = .bottom
		xAxis.labelFont = .bud.roman(size: 10)
		xAxis.labelTextColor = UIColor(red: 0.36, green: 0.36, blue: 0.36, alpha: 1)
		xAxis.drawGridLinesEnabled = false
		xAxis.drawAxisLineEnabled = false
		xAxis.granularity = 1
		xAxis.setLabelCount(12, force: false)
		xAxis.valueFormatter = IndexAxisValueFormatter(
			values: (1...12).map(String.init)
		)

		// 顶部留出 "Days" 标签的空间（标签经 overlay 悬于顶线上方）
		chartView.extraTopOffset = 16

		let leftAxis = chartView.leftAxis
		leftAxis.gridColor = UIColor(hexString: "#E6E6E6")
		leftAxis.gridLineDashLengths = [3, 3]
		leftAxis.drawAxisLineEnabled = false
		leftAxis.axisMinimum = 0
		leftAxis.granularity = 1
		// 设计稿年视图无数字刻度，只保留横向虚线与顶部 "Days" 标签
		leftAxis.drawLabelsEnabled = false
	}

	private func applyYearChartData(_ counts: [Int]) {
		let maxCount = counts.max() ?? 0
		// 取整让顶部网格线恰好贴住绘图区顶（"Days" 标签悬于其上）
		chartView.leftAxis.axisMaximum = maxCount > 0
			? (Double(maxCount) * 1.25).rounded(.up)
			: 1

		let entries = counts.enumerated().map { index, count in
			BarChartDataEntry(x: Double(index), y: Double(count))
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

		// 气泡显示当月驾驶天数，注意单复数
		let marker = TrendsChartMarker { value in
			let days = Int(value.rounded())
			return days == 1 ? "1 day" : "\(days) days"
		}
		marker.chartView = chartView
		chartView.marker = marker
		markerDismissTask?.cancel()
		chartView.highlightValue(nil)
	}

	private func makeDayCell(_ status: TrendsViewModel.DayStatus) -> UIView {
		let cell = TrendsDayCellView().then {
			$0.configure(status)
		}
		// 有记录的日期可点击弹出当天距离气泡
		if status.hasRecords {
			cell.onTap = { [weak self, weak cell] in
				guard let self, let cell else { return }
				self.showBubble(on: cell)
			}
		}
		return cell
	}

	/// 透明占位（月网格首行前导空位 / 末行补齐）
	private static func makeBlankCell() -> UIView {
		TrendsDayCellView().then {
			$0.isHidden = true
		}
	}

	/// 在指定日期格上方展示距离气泡（同时只显示一个），5 秒后自动消失
	private func showBubble(on cell: TrendsDayCellView) {
		bubbledCell?.setBubbleVisible(false)
		cell.setBubbleVisible(true)
		bubbledCell = cell

		bubbleDismissTask?.cancel()
		bubbleDismissTask = Task { [weak self, weak cell] in
			try? await Task.sleep(for: .seconds(5))
			guard !Task.isCancelled else { return }
			cell?.setBubbleVisible(false)
			if self?.bubbledCell === cell {
				self?.bubbledCell = nil
			}
		}
	}

	/// 立即隐藏气泡并取消计时（数据刷新/复用时调用）
	private func dismissBubble() {
		bubbleDismissTask?.cancel()
		bubbleDismissTask = nil
		bubbledCell?.setBubbleVisible(false)
		bubbledCell = nil
	}
}

// MARK: - ChartViewDelegate

extension TrendsDrivingStatusCardView: ChartViewDelegate {

	/// 年视图点击柱子弹出气泡后 5 秒自动清除高亮（期间再点其他柱子重新计时）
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

// MARK: - TrendsDayCellView

/// 一天的状态点：有记录 → 渐变底 + 车图标；无记录 → 灰底 + 日期数字。
/// 点击（有记录时）经 onTap 回调，由卡片决定展示上方的距离气泡
@QuickLayout
private final class TrendsDayCellView: UIView {

	/// 点击回调（仅有记录的日期由卡片赋值）
	var onTap: (() -> Void)?

	private var hasRecords = false
	private var showsBubble = false
	private var bubbleText: String?

	private let bubbleView = TrendsDayBubbleView()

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
			if showsBubble {
				// 气泡箭头尖端悬于格子顶上方 4pt（相对 30×30 格子中心上移）
				bubbleView
					.fixedSize()
					.offset(y: -(15 + 4 + TrendsDayBubbleView.totalHeight / 2))
			}
		}
	}

	override func sizeThatFits(_ size: CGSize) -> CGSize {
		CGSize(width: 30, height: 30)
	}

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	private func commonInit() {
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
	}

	func configure(_ status: TrendsViewModel.DayStatus) {
		hasRecords = status.hasRecords
		bubbleText = status.formattedDistance
		numberLabel.text = "\(status.dayNumber)"
		showsBubble = false
		setNeedsLayout()
	}

	/// 显示/隐藏当天距离气泡
	func setBubbleVisible(_ visible: Bool) {
		guard showsBubble != visible else { return }
		guard !visible || bubbleText != nil else { return }
		showsBubble = visible
		bubbleView.text = bubbleText ?? ""
		setNeedsLayout()
	}

	// MARK: - Actions

	@objc private func handleTap() {
		onTap?()
	}
}

// MARK: - TrendsDayBubbleView

/// 日期距离气泡（设计稿 2118-2714）：紫底圆角 + 底部下三角，白字距离文案；
/// 样式与 Trip Overview 的 TrendsBarMarker 保持一致
private final class TrendsDayBubbleView: UIView {

	private static let bubbleHeight: CGFloat = 24
	private static let arrowSize = CGSize(width: 10, height: 7)
	private static let textPadding: CGFloat = 8

	/// 气泡总高（含箭头），供外部定位
	static var totalHeight: CGFloat { bubbleHeight + arrowSize.height }

	private static let textAttributes: [NSAttributedString.Key: Any] = [
		.font: UIFont.bud.heavy(size: 8),
		.foregroundColor: UIColor.white,
	]

	var text: String = "" {
		didSet {
			guard text != oldValue else { return }
			setNeedsDisplay()
			superview?.setNeedsLayout()
		}
	}

	override init(frame: CGRect) {
		super.init(frame: frame)
		backgroundColor = .clear
		isOpaque = false
		isUserInteractionEnabled = false
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func sizeThatFits(_ size: CGSize) -> CGSize {
		let textWidth = (text as NSString)
			.size(withAttributes: Self.textAttributes).width
		return CGSize(
			width: ceil(textWidth) + Self.textPadding * 2,
			height: Self.totalHeight
		)
	}

	override func draw(_ rect: CGRect) {
		let bubbleRect = CGRect(
			x: 0, y: 0, width: bounds.width, height: Self.bubbleHeight
		)
		let fillColor = UIColor(red: 0.4, green: 0.4, blue: 0.95, alpha: 0.8)
		fillColor.setFill()
		UIBezierPath(roundedRect: bubbleRect, cornerRadius: 6).fill()

		let arrowPath = UIBezierPath()
		arrowPath.move(to: CGPoint(
			x: bounds.midX - Self.arrowSize.width / 2, y: bubbleRect.maxY
		))
		arrowPath.addLine(to: CGPoint(
			x: bounds.midX + Self.arrowSize.width / 2, y: bubbleRect.maxY
		))
		arrowPath.addLine(to: CGPoint(
			x: bounds.midX, y: bubbleRect.maxY + Self.arrowSize.height
		))
		arrowPath.close()
		arrowPath.fill()

		let textSize = (text as NSString).size(withAttributes: Self.textAttributes)
		(text as NSString).draw(
			at: CGPoint(
				x: (bounds.width - textSize.width) / 2,
				y: (Self.bubbleHeight - textSize.height) / 2
			),
			withAttributes: Self.textAttributes
		)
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
