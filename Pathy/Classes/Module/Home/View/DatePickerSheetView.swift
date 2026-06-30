//
//  DatePickerSheetView.swift
//  Pathy
//
//  Created by Pan on 2025/12/15.
//

import QuickLayout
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
		button.titleLabel?.font = .heavyAvenir(size: 16)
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
			dragIndicator.frame(width: 35, height: 5).padding(.top, 10)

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
		sizeThatFits(
			CGSize(
				width: UIScreen.main.bounds.width,
				height: .greatestFiniteMagnitude
			)
		)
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
		label.font = .romanAvenir(size: 22)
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

// MARK: - BUDDatePickerController

/// 日期选择器控制器（底部弹出）
class BUDDatePickerController: UIViewController {

	// MARK: - Properties

	private let viewModel: DatePickerViewModel

	/// 日期选择完成回调
	var onDateSelected: ((Date) -> Void)?

	private let containerHeight: CGFloat = 380

	// 背景遮罩
	private lazy var dimmingView: UIView = {
		let view = UIView()
		view.backgroundColor = UIColor.black.withAlphaComponent(0.2)
		view.alpha = 0
		let tap = UITapGestureRecognizer(
			target: self,
			action: #selector(handleDismiss)
		)
		view.addGestureRecognizer(tap)
		return view
	}()

	// 内容容器
	private lazy var containerView: UIView = {
		let view = UIView()
		view.backgroundColor = UIColor(red: 0.93, green: 0.93, blue: 0.93, alpha: 1)
		view.layer.cornerRadius = 20
		view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
		return view
	}()

	// MARK: - Initialization

	init(initialDate: Date = Date()) {
		self.viewModel = DatePickerViewModel(initialDate: initialDate)
		super.init(nibName: nil, bundle: nil)
		modalPresentationStyle = .overFullScreen
		modalTransitionStyle = .coverVertical
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Life Cycle

	override func viewDidLoad() {
		super.viewDidLoad()
		setupUI()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		showPicker()
	}

	// MARK: - Setup

	private func setupUI() {
		view.backgroundColor = .clear

		// 添加遮罩
		view.addSubview(dimmingView)
		dimmingView.frame = view.bounds
		dimmingView.autoresizingMask = [.flexibleWidth, .flexibleHeight]

		// 添加内容容器
		view.addSubview(containerView)

		// 创建 UIKit 内容视图
		let sheetView = DatePickerSheetView(viewModel: viewModel)
		sheetView.onDismiss = { [weak self] in
			self?.handleDismiss()
		}
		sheetView.onConfirm = { [weak self] date in
			self?.onDateSelected?(date)
			self?.handleDismiss()
		}

		containerView.addSubview(sheetView)
		sheetView.translatesAutoresizingMaskIntoConstraints = false
		NSLayoutConstraint.activate([
			sheetView.topAnchor.constraint(equalTo: containerView.topAnchor),
			sheetView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
			sheetView.trailingAnchor.constraint(
				equalTo: containerView.trailingAnchor
			),
		])

		// 初始位置在屏幕外
		containerView.frame = CGRect(
			x: 0,
			y: view.bounds.height,
			width: view.bounds.width,
			height: containerHeight
		)
	}

	// MARK: - Animation

	private func showPicker() {
		UIView.animate(
			withDuration: 0.5,
			delay: 0,
			usingSpringWithDamping: 0.82,
			initialSpringVelocity: 0,
			options: [.curveEaseOut, .allowUserInteraction]
		) {
			self.dimmingView.alpha = 1
			self.containerView.frame = CGRect(
				x: 0,
				y: self.view.bounds.height - self.containerHeight,
				width: self.view.bounds.width,
				height: self.containerHeight
			)
		}
	}

	@objc private func handleDismiss() {
		UIView.animate(
			withDuration: 0.4,
			delay: 0,
			usingSpringWithDamping: 0.9,
			initialSpringVelocity: 0,
			options: [.curveEaseIn, .allowUserInteraction]
		) {
			self.dimmingView.alpha = 0
			self.containerView.frame = CGRect(
				x: 0,
				y: self.view.bounds.height,
				width: self.view.bounds.width,
				height: self.containerView.bounds.height
			)
		} completion: { _ in
			self.dismiss(animated: false)
		}
	}
}
