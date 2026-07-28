//
//  DepartureTimeSheetController.swift
//  Pathy
//
//  Created by liujie on 2026/7/28.
//

import QuickLayout
import SnapKit
import UIKit

// MARK: - DepartureTime

/// 生成行程的出发时间选择结果
enum DepartureTime: Equatable {
	/// 出发时间 = 点击 Generate 的提交时刻
	case now
	/// 自定义出发时间（不允许晚于当前时间）
	case custom(Date)

	/// 卡片行展示文案
	var displayText: String {
		switch self {
		case .now:
			return "Now"
		case .custom(let date):
			return "\(Self.dateFormatter.string(from: date)) \(Self.timeFormatter.string(from: date))"
		}
	}

	/// "Jul 27, 2026"
	static let dateFormatter = DateFormatter().then {
		$0.locale = Locale(identifier: "en_US_POSIX")
		$0.dateFormat = "MMM d, yyyy"
	}

	/// "9:41 AM"
	static let timeFormatter = DateFormatter().then {
		$0.locale = Locale(identifier: "en_US_POSIX")
		$0.dateFormat = "h:mm a"
	}
}

// MARK: - DepartureTimeSheetController

/// 出发时间底部弹窗（遮罩淡入 + 从底滑入 + 点遮罩收起，结构仿 `StatsSettingsSheetController`）
final class DepartureTimeSheetController: UIViewController {

	/// 点 Done 回传选择结果（点遮罩收起不回传）
	var onDone: ((DepartureTime) -> Void)?

	private let current: DepartureTime
	private var isDismissing = false

	private static let animationDuration: TimeInterval = 0.25

	private lazy var dimmingView = UIView().then {
		$0.backgroundColor = UIColor(red: 0, green: 0, blue: 0, alpha: 0.6)
		$0.alpha = 0
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleBackgroundTap))
		$0.addGestureRecognizer(tap)
	}

	private lazy var sheetView = DepartureTimeSheetView(current: current).then { sheet in
		sheet.onDone = { [weak self, weak sheet] in
			guard let self, let sheet else { return }
			onDone?(sheet.result)
			animateDismiss()
		}
	}

	// MARK: - Initialization

	init(current: DepartureTime) {
		self.current = current
		super.init(nibName: nil, bundle: nil)
		modalPresentationStyle = .overFullScreen
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		view.backgroundColor = .clear
		view.addSubview(dimmingView)
		view.addSubview(sheetView)
		dimmingView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		sheetView.snp.makeConstraints { make in
			make.leading.trailing.equalToSuperview()
			make.bottom.equalToSuperview()
		}
	}

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		view.layoutIfNeeded()
		sheetView.transform = CGAffineTransform(
			translationX: 0,
			y: view.bounds.height - sheetView.frame.minY
		)
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		UIView.animate(withDuration: Self.animationDuration) {
			self.dimmingView.alpha = 1
			self.sheetView.transform = .identity
		}
	}

	// MARK: - Actions

	@objc private func handleBackgroundTap() {
		animateDismiss()
	}

	private func animateDismiss() {
		guard !isDismissing else { return }
		isDismissing = true
		UIView.animate(withDuration: Self.animationDuration) {
			self.dimmingView.alpha = 0
			self.sheetView.transform = CGAffineTransform(
				translationX: 0,
				y: self.view.bounds.height - self.sheetView.frame.minY
			)
		} completion: { _ in
			self.dismiss(animated: false)
		}
	}
}

// MARK: - DepartureTimeSheetView

/// 弹窗内容：grabber + 标题 + Now/Custom 分段 + Date/Time 行 + Done 按钮
@QuickLayout
private final class DepartureTimeSheetView: UIView {

	var onDone: (() -> Void)?

	/// 当前选择结果
	var result: DepartureTime {
		isCustom ? .custom(date) : .now
	}

	private var isCustom: Bool
	private var date: Date

	private lazy var grabber = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#D0D0D5")
		$0.layer.cornerRadius = 2
	}

	private lazy var titleLabel = UILabel().then {
		$0.text = "Departure Time"
		$0.font = .bud.heavy(size: 16)
		$0.textColor = UIColor(hexString: "#212121")
	}

	private lazy var segmentedControl = PillSegmentedControl(
		items: ["Now", "Custom"],
		selectedIndex: isCustom ? 1 : 0
	).then {
		$0.onChange = { [weak self] index in
			guard let self else { return }
			isCustom = index == 1
			updateFieldRows()
			collapseAllRows()
		}
	}

	private lazy var datePicker = DateWheelPickerView().then {
		$0.onDateChange = { [weak self] newDate in self?.handlePicked(date: newDate) }
	}

	private lazy var timePicker = TimeWheelPickerView().then {
		$0.onDateChange = { [weak self] newDate in self?.handlePicked(date: newDate) }
	}

	private lazy var dateRow = DepartureFieldRowView(title: "Date", pickerView: datePicker).then {
		$0.onToggle = { [weak self] in self?.handleRowToggle(isDate: true) }
	}

	private lazy var timeRow = DepartureFieldRowView(title: "Time", pickerView: timePicker).then {
		$0.onToggle = { [weak self] in self?.handleRowToggle(isDate: false) }
	}

	private lazy var doneButton = StretchButton.bud.create(
		using: .prominentGlass().normal { style in
			style.title = "Done"
			style.font = .bud.heavy(size: 16)
			style.cornerStyle = .fixed
			style.cornerRadius = 22
		}
	).then {
		$0.bud.addAction { [weak self] _ in self?.onDone?() }
	}

	// MARK: - Initialization

	init(current: DepartureTime) {
		switch current {
		case .now:
			isCustom = false
			date = Date()
		case .custom(let customDate):
			isCustom = true
			date = customDate
		}
		super.init(frame: .zero)
		backgroundColor = .white
		layer.cornerRadius = 20
		layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
		layer.masksToBounds = true
		updateFieldRows()
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 16) {
			grabber.frame(width: 36, height: 4)
			titleLabel.fixedSize()
			segmentedControl
			dateRow
			timeRow
			doneButton
		}
		.padding(.top, 12)
		.padding(.horizontal, 20)
		.padding(.bottom, 40)
		.frame(maxWidth: .infinity)
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(CGSize(
			width: UIScreen.main.bounds.width,
			height: CGFloat.greatestFiniteMagnitude
		))
	}

	// MARK: - Private

	private func updateFieldRows() {
		dateRow.setValue(DepartureTime.dateFormatter.string(from: date))
		timeRow.setValue(DepartureTime.timeFormatter.string(from: date))
		dateRow.setEnabled(isCustom)
		timeRow.setEnabled(isCustom)
	}

	/// 滚轮选择（已按「不晚于当前」钳制）写回，双滚轮与两行文案保持同步
	private func handlePicked(date: Date) {
		self.date = date
		datePicker.setDate(date, animated: false)
		timePicker.setDate(date, animated: false)
		updateFieldRows()
	}

	/// 展开/收起一行（互斥：展开时收起另一行；点已展开行则收起）
	private func handleRowToggle(isDate: Bool) {
		let row = isDate ? dateRow : timeRow
		let other = isDate ? timeRow : dateRow
		let expanding = !row.isExpanded
		if expanding {
			// 展开前把滚轮同步到当前值
			datePicker.setDate(date, animated: false)
			timePicker.setDate(date, animated: false)
		}
		animateLayoutChange {
			row.setExpanded(expanding)
			other.setExpanded(false)
		}
	}

	/// 切回 Now 段时收起所有已展开行
	private func collapseAllRows() {
		guard dateRow.isExpanded || timeRow.isExpanded else { return }
		animateLayoutChange { [self] in
			dateRow.setExpanded(false)
			timeRow.setExpanded(false)
		}
	}

	/// 展开/收起的弹簧动画：行内样式与布局变化 + sheet 高度联动（底边固定向上生长）
	private func animateLayoutChange(_ changes: @escaping () -> Void) {
		UIView.spring(duration: 0.35, bounce: 0) { [self] in
			changes()
			invalidateIntrinsicContentSize()
			setNeedsLayout()
			layoutIfNeeded()
			superview?.layoutIfNeeded()
		}
	}
}

// MARK: - PillSegmentedControl

/// 药丸样式分段控件（Now / Custom）
@QuickLayout
private final class PillSegmentedControl: UIView {

	var onChange: ((Int) -> Void)?

	private(set) var selectedIndex: Int

	private let segments: [SegmentItemView]

	private static let selectionAnimationDuration: TimeInterval = 0.35

	/// 选中态滑块：白底 + 阴影，随 selectedIndex 在段间滑动
	private lazy var thumbView = UIView().then {
		$0.backgroundColor = .white
		$0.layer.cornerRadius = 8
		$0.layer.shadowColor = UIColor.black.cgColor
		$0.layer.shadowOpacity = 0.12
		$0.layer.shadowOffset = CGSize(width: 0, height: 1)
		$0.layer.shadowRadius = 1
	}

	// MARK: - Initialization

	init(items: [String], selectedIndex: Int = 0) {
		self.selectedIndex = selectedIndex
		self.segments = items.map { SegmentItemView(title: $0) }
		super.init(frame: .zero)
		backgroundColor = UIColor(hexString: "#F2F2F3")
		layer.cornerRadius = 10
		for (index, segment) in segments.enumerated() {
			segment.onTap = { [weak self] in self?.select(index) }
		}
		updateSelection()
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		HStack(spacing: 0) {
			for segment in segments {
				segment.resizable(axis: .horizontal).frame(maxWidth: .infinity)
			}
		}
		// 滑块层：等分弹性宽度，用 Spacer 数量把滑块推到选中段的位置。
		// Stack 按 layoutPriority 降序分配宽度，Spacer 优先级是 -infinity，
		// 滑块必须降到同组才能与 Spacer 均分，否则会先吃掉全部宽度铺满整个控件
		.background {
			HStack(spacing: 0) {
				for _ in 0..<selectedIndex {
					Spacer()
				}
				thumbView
					.resizable()
					.frame(maxWidth: .infinity, maxHeight: .infinity)
					.layoutPriority(-.infinity)
				for _ in 0..<(segments.count - 1 - selectedIndex) {
					Spacer()
				}
			}
		}
		.padding(3)
		.frame(maxWidth: .infinity)
	}

	// MARK: - Private

	private func select(_ index: Int) {
		guard index != selectedIndex else { return }
		selectedIndex = index
		updateSelection()
		UIView.spring(duration: Self.selectionAnimationDuration) {
			self.setNeedsLayout()
			self.layoutIfNeeded()
		}
		onChange?(index)
	}

	private func updateSelection() {
		for (index, segment) in segments.enumerated() {
			segment.setSelected(index == selectedIndex)
		}
	}
}

// MARK: - SegmentItemView

/// 分段控件的单段：居中文字（选中态白底滑块由 `PillSegmentedControl.thumbView` 承担）
@QuickLayout
private final class SegmentItemView: UIView {

	var onTap: (() -> Void)?

	private lazy var titleLabel = UILabel()

	// MARK: - Initialization

	init(title: String) {
		super.init(frame: .zero)
		titleLabel.text = title
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		titleLabel
			.fixedSize()
			.padding(.vertical, 8)
	}

	// MARK: - Public

	func setSelected(_ selected: Bool) {
		titleLabel.font = selected ? .bud.heavy(size: 14) : .bud.regular(size: 14)
		titleLabel.textColor = selected
			? UIColor(hexString: "#212121")
			: UIColor(hexString: "#8E8E93")
		setNeedsLayout()
	}

	// MARK: - Actions

	@objc private func handleTap() {
		onTap?()
	}
}

// MARK: - DepartureFieldRowView

/// Date / Time 可展开卡片：header（标签 + 值 + 箭头）点击切换展开内联滚轮，
/// Now 态整卡置灰不可点
@QuickLayout
private final class DepartureFieldRowView: UIView {

	/// 点击 header 请求切换展开状态（互斥与动画由父级统一协调）
	var onToggle: (() -> Void)?

	private(set) var isExpanded = false

	private let headerView: DepartureFieldHeaderView
	private let pickerView: UIView

	private lazy var divider = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#EAEAEC")
	}

	// MARK: - Initialization

	init(title: String, pickerView: UIView) {
		self.headerView = DepartureFieldHeaderView(title: title)
		self.pickerView = pickerView
		super.init(frame: .zero)
		backgroundColor = UIColor(hexString: "#F7F7F8")
		layer.cornerRadius = 12
		layer.masksToBounds = true
		headerView.onTap = { [weak self] in self?.onToggle?() }
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 0) {
			headerView
			if isExpanded {
				divider.resizable().frame(maxWidth: .infinity, minHeight: 1, maxHeight: 1)
				pickerView.resizable().frame(maxWidth: .infinity, minHeight: 170, maxHeight: 170)
			}
		}
		.frame(maxWidth: .infinity)
	}

	// MARK: - Public

	func setValue(_ text: String) {
		headerView.setValue(text)
	}

	func setEnabled(_ enabled: Bool) {
		alpha = enabled ? 1 : 0.6
		isUserInteractionEnabled = enabled
	}

	/// 切换展开态并联动样式；布局刷新交给调用方的动画块
	func setExpanded(_ expanded: Bool) {
		guard expanded != isExpanded else { return }
		isExpanded = expanded
		backgroundColor = UIColor(hexString: expanded ? "#F2F2F3" : "#F7F7F8")
		headerView.setExpanded(expanded)
		setNeedsLayout()
	}
}

// MARK: - DepartureFieldHeaderView

/// 可展开卡片的 header 行：点击区域仅限本行（滚轮触摸不受影响），
/// 展开态值文字与箭头变主题色、箭头转向下
@QuickLayout
private final class DepartureFieldHeaderView: UIView {

	var onTap: (() -> Void)?

	private static let accentColor = UIColor(hexString: "#696CF3")
	private static let normalColor = UIColor(hexString: "#8E8E93")

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.regular(size: 15)
		$0.textColor = UIColor(hexString: "#212121")
	}

	private lazy var valueLabel = UILabel().then {
		$0.font = .bud.medium(size: 15)
		$0.textColor = Self.normalColor
	}

	/// 箭头包一层容器：QuickLayout 只给容器定位，
	/// 避免带旋转 transform 的视图被布局重设 frame 而形变
	private lazy var chevronContainer = UIView().then {
		$0.addSubview(chevronView)
		chevronView.snp.makeConstraints { make in
			make.center.equalToSuperview()
		}
	}

	private lazy var chevronView = UIImageView(
		image: UIImage(
			systemName: "chevron.right",
			withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
		)
	).then {
		$0.tintColor = Self.normalColor
		$0.contentMode = .center
	}

	// MARK: - Initialization

	init(title: String) {
		super.init(frame: .zero)
		titleLabel.text = title
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		HStack(alignment: .center, spacing: 8) {
			titleLabel.fixedSize(axis: .vertical)
			Spacer()
			valueLabel.fixedSize()
			chevronContainer.resizable().frame(width: 16, height: 16)
		}
		.padding(14)
		.frame(maxWidth: .infinity)
	}

	// MARK: - Public

	func setValue(_ text: String) {
		valueLabel.text = text
		setNeedsLayout()
	}

	/// 展开态：值/箭头主题色，箭头右转 90° 指向下（transform 在动画块中调用即有转动过程）
	func setExpanded(_ expanded: Bool) {
		valueLabel.textColor = expanded ? Self.accentColor : Self.normalColor
		chevronView.tintColor = expanded ? Self.accentColor : Self.normalColor
		chevronView.transform = expanded ? CGAffineTransform(rotationAngle: .pi / 2) : .identity
	}

	// MARK: - Actions

	@objc private func handleTap() {
		onTap?()
	}
}

// MARK: - StretchButton

/// QuickLayout 下铺满可用宽度、固定高 46 的按钮
private final class StretchButton: UIButton {

	override func sizeThatFits(_ size: CGSize) -> CGSize {
		CGSize(width: size.width, height: 46)
	}
}
