//
//  DatePickerSheetView.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import QuickLayout
import SnapKit
import UIKit

// MARK: - DatePickerSheetView

/// 日期选择器内容视图（UIKit + QuickLayout）—— 底部弹出 sheet 内容
///
/// 用系统 `UIPickerView`（月/日/年 三列）替代 SwiftUI Picker，保留原有样式。
@QuickLayout
final class DatePickerSheetView: UIView {

	// MARK: - Public

	/// 关闭回调
	var onDismiss: (() -> Void)?

	/// 确认回调
	var onConfirm: ((Date) -> Void)?

	// MARK: - Properties

	private let viewModel: DatePickerViewModel

	/// 月份英文名
	private let monthNames = [
		"January", "February", "March", "April", "May", "June",
		"July", "August", "September", "October", "November", "December",
	]

	/// 可选年份
	private let years: [Int] = {
		let currentYear = Calendar.current.component(.year, from: Date())
		return Array(2020...max(2020, currentYear))
	}()

	private var didSetupPicker = false

	// MARK: - Subviews

	private lazy var dragIndicator: UIView = {
		let view = UIView()
		view.backgroundColor = UIColor(hexString: "#B2B2B4")
		view.layer.cornerRadius = 2.5
		return view
	}()

	private lazy var closeButton: FixedSizeButton = {
		let button = FixedSizeButton()
		button.preferredSize = CGSize(width: 38, height: 38)
		button
			.setImage(UIImage(named: "home-date-picker-sheet-close"), for: .normal)
		button.addTarget(self, action: #selector(handleClose), for: .touchUpInside)
		return button
	}()

	private lazy var selectionBackground: UIView = {
		let view = UIView()
		view.backgroundColor = UIColor(red: 0.88, green: 0.88, blue: 0.89, alpha: 1)
		view.layer.cornerRadius = 16
		return view
	}()

	private lazy var pickerView: UIPickerView = {
		let picker = UIPickerView()
		picker.dataSource = self
		picker.delegate = self
		return picker
	}()

	private lazy var continueButton: GradientPillButton = {
		let button = GradientPillButton()
		button.setTitle("Continue", for: .normal)
		button.setTitleColor(.white, for: .normal)
		button.titleLabel?.font = .bud.heavy(size: 16)
		button.addTarget(
			self,
			action: #selector(handleConfirm),
			for: .touchUpInside
		)
		return button
	}()

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 0) {
			dragIndicator.frame(width: 35, height: 5).padding(.top, 0)

			HStack {
				closeButton.frame(width: 38, height: 38).padding(.leading, 28)
				Spacer()
			}
			.padding(.top, 7)

			ZStack {
				selectionBackground.frame(height: 32).padding(.horizontal, 36)
				pickerView
			}
			.frame(height: 200)

			continueButton
				.frame(maxWidth: .infinity, minHeight: 42, maxHeight: 42)
				.padding(.horizontal, 62)
				.padding(.top, 16)
				.padding(.bottom, 15)
		}
	}

	// MARK: - Initialization

	init(viewModel: DatePickerViewModel) {
		self.viewModel = viewModel
		super.init(frame: .zero)
		backgroundColor = .clear
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Sizing

	override var intrinsicContentSize: CGSize {
		return sizeThatFits(CGSize(
			width: CGFloat.greatestFiniteMagnitude,
			height: CGFloat.greatestFiniteMagnitude
		))
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		guard !didSetupPicker, pickerView.bounds.height > 0 else { return }
		didSetupPicker = true
		pickerView.reloadAllComponents()
		selectInitialRows()
		hidePickerSelectionBackground()
	}

	// MARK: - Private

	/// 按 ViewModel 设置各列初始选中
	private func selectInitialRows() {
		if let monthIndex = viewModel.availableMonths.firstIndex(
			of: viewModel.selectedMonth
		) {
			pickerView.selectRow(monthIndex, inComponent: 0, animated: false)
		}
		if let dayIndex = viewModel.availableDays.firstIndex(
			of: viewModel.selectedDay
		) {
			pickerView.selectRow(dayIndex, inComponent: 1, animated: false)
		}
		if let yearIndex = years.firstIndex(of: viewModel.selectedYear) {
			pickerView.selectRow(yearIndex, inComponent: 2, animated: false)
		}
	}

	/// 月/年变化后重载日列并同步选中
	private func reloadDayComponent() {
		pickerView.reloadComponent(1)
		if let dayIndex = viewModel.availableDays.firstIndex(
			of: viewModel.selectedDay
		) {
			pickerView.selectRow(dayIndex, inComponent: 1, animated: false)
		}
	}

	/// 年变化后重载月列并同步选中
	private func reloadMonthComponent() {
		pickerView.reloadComponent(0)
		if let monthIndex = viewModel.availableMonths.firstIndex(
			of: viewModel.selectedMonth
		) {
			pickerView.selectRow(monthIndex, inComponent: 0, animated: false)
		}
	}

	/// 隐藏 UIPickerView 默认的选中行背景与分隔线（仅保留自定义灰色圆角条）
	private func hidePickerSelectionBackground() {
		for subview in pickerView.subviews {
			subview.backgroundColor = .clear
			for inner in subview.subviews where inner.frame.height < 1 {
				inner.isHidden = true
			}
		}
	}

	// MARK: - Actions

	@objc private func handleClose() {
		onDismiss?()
	}

	@objc private func handleConfirm() {
		// didSelectRow 在滚轮停稳前不会回调，确认时直接读各列当前行同步 ViewModel，避免拿到旧值
		let monthRow = pickerView.selectedRow(inComponent: 0)
		let dayRow = pickerView.selectedRow(inComponent: 1)
		let yearRow = pickerView.selectedRow(inComponent: 2)
		let day = viewModel.availableDays.indices.contains(dayRow)
			? viewModel.availableDays[dayRow] : viewModel.selectedDay
		if years.indices.contains(yearRow) {
			viewModel.selectedYear = years[yearRow]
		}
		if viewModel.availableMonths.indices.contains(monthRow) {
			viewModel.selectedMonth = viewModel.availableMonths[monthRow]
		}
		// 年/月同步后可选天数可能收窄，日需钳制在有效范围内
		viewModel.selectedDay = min(day, viewModel.availableDays.last ?? day)
		onConfirm?(viewModel.getSelectedDate())
	}
}

// MARK: - UIPickerViewDataSource / Delegate

extension DatePickerSheetView: UIPickerViewDataSource, UIPickerViewDelegate {

	func numberOfComponents(in pickerView: UIPickerView) -> Int {
		3
	}

	func pickerView(
		_ pickerView: UIPickerView,
		numberOfRowsInComponent component: Int
	) -> Int {
		switch component {
		case 0: return viewModel.availableMonths.count
		case 1: return viewModel.availableDays.count
		default: return years.count
		}
	}

	func pickerView(_ pickerView: UIPickerView, widthForComponent component: Int)
		-> CGFloat
	{
		switch component {
		case 1: return 50
		case 2: return 100
		default: return max(80, pickerView.bounds.width - 150 - 40)
		}
	}

	func pickerView(
		_ pickerView: UIPickerView,
		rowHeightForComponent component: Int
	) -> CGFloat {
		36
	}

	func pickerView(
		_ pickerView: UIPickerView,
		viewForRow row: Int,
		forComponent component: Int,
		reusing view: UIView?
	) -> UIView {
		let label = (view as? UILabel) ?? UILabel()
		label.font = .bud.roman(size: 22)
		label.textColor = .black
		label.textAlignment = .center

		switch component {
		case 0:
			if row < viewModel.availableMonths.count {
				label.text = monthNames[viewModel.availableMonths[row] - 1]
			}
		case 1:
			if row < viewModel.availableDays.count {
				label.text = "\(viewModel.availableDays[row])"
			}
		default:
			label.text = "\(years[row])"
		}
		return label
	}

	func pickerView(
		_ pickerView: UIPickerView,
		didSelectRow row: Int,
		inComponent component: Int
	) {
		switch component {
		case 0:
			if row < viewModel.availableMonths.count {
				viewModel.selectedMonth = viewModel.availableMonths[row]
			}
			reloadDayComponent()
		case 1:
			if row < viewModel.availableDays.count {
				viewModel.selectedDay = viewModel.availableDays[row]
			}
		default:
			viewModel.selectedYear = years[row]
			reloadMonthComponent()
			reloadDayComponent()
		}
	}
}

// MARK: - FixedSizeButton

/// 固定尺寸按钮（QuickLayout 下让 UIButton 真正占满指定尺寸）
final class FixedSizeButton: UIButton {

	var preferredSize: CGSize = .zero

	override func sizeThatFits(_ size: CGSize) -> CGSize {
		preferredSize
	}
}

// MARK: - GradientPillButton

/// 水平渐变胶囊按钮（铺满可用宽度，高 42）
final class GradientPillButton: UIButton {

	private let gradientLayer = CAGradientLayer()

	override init(frame: CGRect) {
		super.init(frame: frame)
		gradientLayer.colors = [
			UIColor(hexString: "#778EFE").cgColor,
			UIColor(hexString: "#6665F1").cgColor,
		]
		gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
		gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
		layer.insertSublayer(gradientLayer, at: 0)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		gradientLayer.frame = bounds
		gradientLayer.cornerRadius = 21
		layer.cornerRadius = 21
		layer.masksToBounds = true
	}

	override func sizeThatFits(_ size: CGSize) -> CGSize {
		CGSize(width: size.width, height: 42)
	}
}

// MARK: - DatePickerSheetController

/// 日期选择器控制器（系统 UISheetPresentationController 底部弹出）
final class DatePickerSheetController: UIViewController {

	// MARK: - Properties

	private let viewModel: DatePickerViewModel

	/// 日期选择完成回调
	var onDateSelected: ((Date) -> Void)?

	private lazy var sheetView: DatePickerSheetView = {
		let view = DatePickerSheetView(viewModel: viewModel)
		view.onDismiss = { [weak self] in
			self?.dismiss(animated: true)
		}
		view.onConfirm = { [weak self] date in
			self?.onDateSelected?(date)
			self?.dismiss(animated: true)
		}
		return view
	}()

	// MARK: - Initialization

	init(initialDate: Date = Date()) {
		self.viewModel = DatePickerViewModel(initialDate: initialDate)
		super.init(nibName: nil, bundle: nil)
		modalPresentationStyle = .pageSheet
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()
		setupUI()
	}

	// MARK: - Setup

	private func setupUI() {
		// 原 sheet 灰底，让系统圆角处颜色正确
		view.backgroundColor = UIColor(red: 0.93, green: 0.93, blue: 0.93, alpha: 1)
		view.addSubview(sheetView)
		sheetView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
	}
}
