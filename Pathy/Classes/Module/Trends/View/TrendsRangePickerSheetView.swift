//
//  TrendsRangePickerSheetView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import SnapKit
import Then
import UIKit

// MARK: - TrendsRangePickerSheetView

/// 时间范围选择器内容视图 —— 与 Home 日期选择器同款样式，单列
@QuickLayout
final class TrendsRangePickerSheetView: UIView {

	// MARK: - Public

	/// 关闭回调
	var onDismiss: (() -> Void)?

	/// 确认回调
	var onConfirm: ((TrendsDateRange) -> Void)?

	// MARK: - Properties

	private let ranges: [TrendsDateRange]
	private var selectedIndex: Int
	private var didSetupPicker = false

	// MARK: - Subviews

	private lazy var dragIndicator = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#B2B2B4")
		$0.layer.cornerRadius = 2.5
	}

	private lazy var closeButton = FixedSizeButton().then {
		$0.preferredSize = CGSize(width: 38, height: 38)
		$0.setImage(UIImage(named: "home-date-picker-sheet-close"), for: .normal)
		$0.addTarget(self, action: #selector(handleClose), for: .touchUpInside)
	}

	private lazy var selectionBackground = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#E0E0E3")
		$0.layer.cornerRadius = 16
	}

	private lazy var pickerView = UIPickerView().then {
		$0.dataSource = self
		$0.delegate = self
	}

	private lazy var continueButton = GradientPillButton().then {
		$0.setTitle("Continue", for: .normal)
		$0.setTitleColor(.white, for: .normal)
		$0.titleLabel?.font = .bud.heavy(size: 16)
		$0.addTarget(self, action: #selector(handleConfirm), for: .touchUpInside)
	}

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

	/// - Parameters:
	///   - ranges: 可选范围（升序）
	///   - selectedIndex: 初始选中行
	init(ranges: [TrendsDateRange], selectedIndex: Int) {
		self.ranges = ranges
		self.selectedIndex = min(max(0, selectedIndex), max(0, ranges.count - 1))
		super.init(frame: .zero)
		backgroundColor = .clear
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Sizing

	override var intrinsicContentSize: CGSize {
		sizeThatFits(CGSize(
			width: CGFloat.greatestFiniteMagnitude,
			height: CGFloat.greatestFiniteMagnitude
		))
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		guard !didSetupPicker, pickerView.bounds.height > 0 else { return }
		didSetupPicker = true
		pickerView.reloadAllComponents()
		pickerView.selectRow(selectedIndex, inComponent: 0, animated: false)
		hidePickerSelectionBackground()
	}

	// MARK: - Private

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
		// didSelectRow 在滚轮停稳前不会回调，确认时直接读当前行，避免拿到旧值
		let row = pickerView.selectedRow(inComponent: 0)
		guard ranges.indices.contains(row) else { return }
		onConfirm?(ranges[row])
	}
}

// MARK: - UIPickerViewDataSource / Delegate

extension TrendsRangePickerSheetView: UIPickerViewDataSource, UIPickerViewDelegate {

	func numberOfComponents(in pickerView: UIPickerView) -> Int {
		1
	}

	func pickerView(
		_ pickerView: UIPickerView,
		numberOfRowsInComponent component: Int
	) -> Int {
		ranges.count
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
		if ranges.indices.contains(row) {
			label.text = ranges[row].displayTitle
		}
		return label
	}

	func pickerView(
		_ pickerView: UIPickerView,
		didSelectRow row: Int,
		inComponent component: Int
	) {
		selectedIndex = row
	}
}

// MARK: - TrendsRangePickerSheetController

/// 时间范围选择器控制器（系统 UISheetPresentationController 底部弹出，同 Home 日期选择器）
final class TrendsRangePickerSheetController: UIViewController {

	// MARK: - Properties

	/// 范围选择完成回调
	var onRangeSelected: ((TrendsDateRange) -> Void)?

	private let ranges: [TrendsDateRange]
	private let selectedIndex: Int

	private lazy var sheetView: TrendsRangePickerSheetView = {
		let view = TrendsRangePickerSheetView(
			ranges: ranges,
			selectedIndex: selectedIndex
		)
		view.onDismiss = { [weak self] in
			self?.dismiss(animated: true)
		}
		view.onConfirm = { [weak self] range in
			self?.onRangeSelected?(range)
			self?.dismiss(animated: true)
		}
		return view
	}()

	// MARK: - Initialization

	init(ranges: [TrendsDateRange], selectedIndex: Int) {
		self.ranges = ranges
		self.selectedIndex = selectedIndex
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
		// 与 Home 日期选择器一致的 sheet 灰底，让系统圆角处颜色正确
		view.backgroundColor = UIColor(hexString: "#EDEDED")
		view.addSubview(sheetView)
		sheetView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
	}
}
