//
//  DepartureWheelPickerView.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import SnapKit
import UIKit

// MARK: - AccentWheelPickerView

/// 主题色滚轮选择器：隐藏系统选中条，居中垫主题色胶囊，
/// 选中行白字加粗、非选中灰字（边缘渐淡由 UIPickerView 自带透视提供）
class AccentWheelPickerView: UIView {

	/// 某列选中行变化（已停稳）
	var onSelect: ((_ component: Int, _ row: Int) -> Void)?

	/// 列数据，赋值后整体刷新；已选行超出新列数时钳制
	var columns: [[String]] = [] {
		didSet {
			if selectedRows.count != columns.count {
				selectedRows = Array(repeating: 0, count: columns.count)
			}
			for (component, column) in columns.enumerated()
			where selectedRows[component] >= column.count {
				selectedRows[component] = max(0, column.count - 1)
			}
			pickerView.reloadAllComponents()
		}
	}

	/// 自己维护选中行：picker 未上屏时 `selectRow` 不生效、`selectedRow` 不可信，
	/// 渲染行样式（白字加粗）必须以此为准，上屏时再重放给系统
	private var selectedRows: [Int] = []

	static let rowHeight: CGFloat = 34
	private static let totalHeight: CGFloat = 170
	private static let capsuleInset: CGFloat = 24

	private lazy var capsuleView = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#686AF2")
		$0.layer.cornerRadius = 8
	}

	private lazy var pickerView = PlainSelectionPickerView().then {
		$0.dataSource = self
		$0.delegate = self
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
		addSubview(capsuleView)
		addSubview(pickerView)
		capsuleView.snp.makeConstraints { make in
			make.centerY.equalToSuperview()
			// 999：本视图由 QuickLayout 按 frame 布局，展开瞬间有宽度为 0 的过渡帧，
			// autoresizing 的 width==0 与左右 inset 24（隐含最小宽 48）冲突刷警告；
			// 降为高优先级让系统在过渡帧静默让步，真实 frame 到位后无差别
			make.leading.trailing.equalToSuperview().inset(Self.capsuleInset).priority(999)
			make.height.equalTo(Self.rowHeight)
		}
		pickerView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
	}

	override var intrinsicContentSize: CGSize {
		CGSize(width: UIView.noIntrinsicMetric, height: Self.totalHeight)
	}

	/// 上屏时重放选中并刷新样式（未上屏期间的 selectRow 会被系统忽略）
	override func didMoveToWindow() {
		super.didMoveToWindow()
		guard window != nil else { return }
		for (component, row) in selectedRows.enumerated() where !columns[component].isEmpty {
			pickerView.selectRow(row, inComponent: component, animated: false)
		}
		pickerView.reloadAllComponents()
	}

	// MARK: - Public

	func selectRow(_ row: Int, inComponent component: Int, animated: Bool) {
		selectedRows[component] = row
		pickerView.selectRow(row, inComponent: component, animated: animated)
		pickerView.reloadAllComponents()
	}

	func selectedRow(inComponent component: Int) -> Int {
		selectedRows.indices.contains(component) ? selectedRows[component] : 0
	}

	func reloadComponent(_ component: Int) {
		pickerView.reloadComponent(component)
	}
}

// MARK: - PlainSelectionPickerView

/// 去掉系统选中高亮的 UIPickerView：iOS 14+ 会给中间行加灰色圆角背景，
/// 且该高亮视图懒创建、时机不定，只能在 picker 自己的每次布局后清理。
/// 滚轮内容子视图本身是透明背景，整层清空是安全的。
private final class PlainSelectionPickerView: UIPickerView {

	override func layoutSubviews() {
		super.layoutSubviews()
		for subview in subviews {
			subview.backgroundColor = .clear
		}
	}
}

// MARK: - UIPickerViewDataSource & Delegate

extension AccentWheelPickerView: UIPickerViewDataSource, UIPickerViewDelegate {

	func numberOfComponents(in pickerView: UIPickerView) -> Int {
		columns.count
	}

	func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
		columns[component].count
	}

	func pickerView(_ pickerView: UIPickerView, rowHeightForComponent component: Int) -> CGFloat {
		Self.rowHeight
	}

	func pickerView(
		_ pickerView: UIPickerView,
		viewForRow row: Int,
		forComponent component: Int,
		reusing view: UIView?
	) -> UIView {
		let label = (view as? UILabel) ?? UILabel()
		label.text = columns[component][row]
		label.textAlignment = .center
		let isSelected = row == selectedRow(inComponent: component)
		label.font = isSelected ? .bud.heavy(size: 16) : .bud.regular(size: 14)
		label.textColor = isSelected ? .white : UIColor.black
		return label
	}

	func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
		selectedRows[component] = row
		// 停稳后刷新样式（选中行白字加粗）
		pickerView.reloadAllComponents()
		onSelect?(component, row)
	}
}

// MARK: - DateWheelPickerView

/// 日期滚轮（月 / 日 / 年），选择结果不允许超过当前时间（超出自动回滚，仿 maximumDate）
final class DateWheelPickerView: AccentWheelPickerView {

	/// 钳制后的日期变化回调（保留原 date 的时分）
	var onDateChange: ((Date) -> Void)?

	private(set) var date = Date()

	private let calendar = Calendar.current
	private let months = Calendar.current.shortMonthSymbols
	private let years: [Int]

	private enum Component: Int {
		case month = 0, day, year
	}

	// MARK: - Initialization

	override init(frame: CGRect) {
		let currentYear = Calendar.current.component(.year, from: Date())
		years = Array((currentYear - 5)...currentYear)
		super.init(frame: frame)
		columns = [months, dayTitles(count: 31), years.map(String.init)]
		onSelect = { [weak self] _, _ in self?.handleSelectionChange() }
		setDate(Date(), animated: false)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Public

	/// 同步滚轮到指定日期，不触发 onDateChange
	func setDate(_ date: Date, animated: Bool) {
		self.date = date
		let comps = calendar.dateComponents([.year, .month, .day], from: date)
		guard
			let year = comps.year, let month = comps.month, let day = comps.day,
			let yearIndex = years.firstIndex(of: year)
		else { return }
		reloadMonthColumn(year: year)
		reloadDayColumn(year: year, month: month)
		selectRow(month - 1, inComponent: Component.month.rawValue, animated: animated)
		selectRow(day - 1, inComponent: Component.day.rawValue, animated: animated)
		selectRow(yearIndex, inComponent: Component.year.rawValue, animated: animated)
	}

	// MARK: - Private

	private func dayTitles(count: Int) -> [String] {
		(1...count).map(String.init)
	}

	/// 月列数随年联动：当前年只到当前月，重建后钳制已选月
	private func reloadMonthColumn(year: Int) {
		let monthCount = maxMonth(inYear: year)
		guard columns[Component.month.rawValue].count != monthCount else { return }
		let selectedMonth = selectedRow(inComponent: Component.month.rawValue) + 1
		columns[Component.month.rawValue] = Array(months.prefix(monthCount))
		reloadComponent(Component.month.rawValue)
		if selectedMonth > monthCount {
			selectRow(monthCount - 1, inComponent: Component.month.rawValue, animated: true)
		}
	}

	/// 日列数随月/年联动：当前年当前月只到今天，重建后钳制已选日
	private func reloadDayColumn(year: Int, month: Int) {
		let dayCount = maxDay(inYear: year, month: month)
		guard columns[Component.day.rawValue].count != dayCount else { return }
		let selectedDay = selectedRow(inComponent: Component.day.rawValue) + 1
		columns[Component.day.rawValue] = dayTitles(count: dayCount)
		reloadComponent(Component.day.rawValue)
		if selectedDay > dayCount {
			selectRow(dayCount - 1, inComponent: Component.day.rawValue, animated: true)
		}
	}

	/// 该年可选的最大月份（当前年截止到当前月）
	private func maxMonth(inYear year: Int) -> Int {
		let now = calendar.dateComponents([.year, .month], from: Date())
		return year == now.year ? (now.month ?? 12) : 12
	}

	/// 该年月可选的最大日（当前年当前月截止到今天）
	private func maxDay(inYear year: Int, month: Int) -> Int {
		let days = daysIn(year: year, month: month)
		let now = calendar.dateComponents([.year, .month, .day], from: Date())
		if year == now.year, month == now.month, let today = now.day {
			return min(days, today)
		}
		return days
	}

	private func daysIn(year: Int, month: Int) -> Int {
		let comps = DateComponents(year: year, month: month)
		guard
			let monthDate = calendar.date(from: comps),
			let range = calendar.range(of: .day, in: .month, for: monthDate)
		else { return 31 }
		return range.count
	}

	private func handleSelectionChange() {
		let year = years[selectedRow(inComponent: Component.year.rawValue)]
		reloadMonthColumn(year: year)
		let month = selectedRow(inComponent: Component.month.rawValue) + 1
		reloadDayColumn(year: year, month: month)
		let day = selectedRow(inComponent: Component.day.rawValue) + 1

		let timeComps = calendar.dateComponents([.hour, .minute], from: date)
		var comps = DateComponents(year: year, month: month, day: day)
		comps.hour = timeComps.hour
		comps.minute = timeComps.minute
		let candidate = calendar.date(from: comps) ?? date

		let now = Date()
		if candidate > now {
			// 超过当前时间：钳制并回滚滚轮
			setDate(now, animated: true)
		} else {
			date = candidate
		}
		onDateChange?(date)
	}
}

// MARK: - TimeWheelPickerView

/// 时间滚轮（时 / 分 / AM-PM），选择结果不允许超过当前时间：
/// date 为今天时按当前时间截断各列（AM/PM、时、分逐级联动），超出兜底回滚
final class TimeWheelPickerView: AccentWheelPickerView {

	/// 钳制后的时间变化回调（保留原 date 的年月日）
	var onDateChange: ((Date) -> Void)?

	private(set) var date = Date()

	private let calendar = Calendar.current

	/// 时列按时钟序 12,1,2...11 排列（12 是该段起点），截断才能按前缀进行
	private static let hourTitles = ["12"] + (1...11).map(String.init)
	private static let minuteTitles = (0...59).map { String(format: "%02d", $0) }
	private static let meridiemTitles = ["AM", "PM"]

	private enum Component: Int {
		case hour = 0, minute, meridiem
	}

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		columns = [Self.hourTitles, Self.minuteTitles, Self.meridiemTitles]
		onSelect = { [weak self] _, _ in self?.handleSelectionChange() }
		setDate(Date(), animated: false)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Public

	/// 同步滚轮到指定时间，不触发 onDateChange
	func setDate(_ date: Date, animated: Bool) {
		self.date = date
		let comps = calendar.dateComponents([.hour, .minute], from: date)
		guard let hour24 = comps.hour, let minute = comps.minute else { return }
		let hour12 = (hour24 + 11) % 12 + 1
		selectRow(hour24 >= 12 ? 1 : 0, inComponent: Component.meridiem.rawValue, animated: animated)
		reloadTruncatedColumns()
		selectRow(Self.hourIndex(of: hour12), inComponent: Component.hour.rawValue, animated: animated)
		reloadTruncatedColumns()
		selectRow(minute, inComponent: Component.minute.rawValue, animated: animated)
	}

	// MARK: - Private

	private static func hour12(atIndex index: Int) -> Int {
		index == 0 ? 12 : index
	}

	private static func hourIndex(of hour12: Int) -> Int {
		hour12 == 12 ? 0 : hour12
	}

	/// date 为今天时按当前时间逐级截断三列：
	/// AM/PM（上午隐藏 PM）→ 时（同段截到当前时）→ 分（同段同时截到当前分）
	private func reloadTruncatedColumns() {
		let now = Date()
		let isToday = calendar.isDate(date, inSameDayAs: now)
		let nowComps = calendar.dateComponents([.hour, .minute], from: now)
		let nowHour24 = nowComps.hour ?? 23
		let nowMinute = nowComps.minute ?? 59
		let nowIsPM = nowHour24 >= 12
		let nowHour12 = (nowHour24 + 11) % 12 + 1

		let meridiemCount = (isToday && !nowIsPM) ? 1 : 2
		updateColumn(.meridiem, count: meridiemCount, titles: Self.meridiemTitles)

		let isPM = selectedRow(inComponent: Component.meridiem.rawValue) == 1
		let sameMeridiem = isToday && isPM == nowIsPM
		let hourCount = sameMeridiem ? Self.hourIndex(of: nowHour12) + 1 : 12
		updateColumn(.hour, count: hourCount, titles: Self.hourTitles)

		let hour12 = Self.hour12(atIndex: selectedRow(inComponent: Component.hour.rawValue))
		let minuteCount = (sameMeridiem && hour12 == nowHour12) ? nowMinute + 1 : 60
		updateColumn(.minute, count: minuteCount, titles: Self.minuteTitles)
	}

	/// 截断列到前 count 个，已选行超出时动画钳到最后一个合法值
	private func updateColumn(_ component: Component, count: Int, titles: [String]) {
		guard columns[component.rawValue].count != count else { return }
		let selected = selectedRow(inComponent: component.rawValue)
		columns[component.rawValue] = Array(titles.prefix(count))
		reloadComponent(component.rawValue)
		if selected >= count {
			selectRow(count - 1, inComponent: component.rawValue, animated: true)
		}
	}

	private func handleSelectionChange() {
		reloadTruncatedColumns()
		let hour12 = Self.hour12(atIndex: selectedRow(inComponent: Component.hour.rawValue))
		let minute = selectedRow(inComponent: Component.minute.rawValue)
		let isPM = selectedRow(inComponent: Component.meridiem.rawValue) == 1
		let hour24 = hour12 % 12 + (isPM ? 12 : 0)

		var comps = calendar.dateComponents([.year, .month, .day], from: date)
		comps.hour = hour24
		comps.minute = minute
		let candidate = calendar.date(from: comps) ?? date

		let now = Date()
		if candidate > now {
			// 超过当前时间：钳制并回滚滚轮
			setDate(now, animated: true)
		} else {
			date = candidate
		}
		onDateChange?(date)
	}
}
