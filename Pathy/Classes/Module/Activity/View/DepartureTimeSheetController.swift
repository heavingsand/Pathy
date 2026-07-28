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
		}
	}

	private lazy var dateRow = DepartureFieldRowView(title: "Date").then {
		$0.onTap = { [weak self] in
			guard self != nil else { return }
			// TODO: - 日期选择器交互待定
		}
	}

	private lazy var timeRow = DepartureFieldRowView(title: "Time").then {
		$0.onTap = { [weak self] in
			guard self != nil else { return }
			// TODO: - 时间选择器交互待定
		}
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
}

// MARK: - PillSegmentedControl

/// 药丸样式分段控件（Now / Custom）
@QuickLayout
private final class PillSegmentedControl: UIView {

	var onChange: ((Int) -> Void)?

	private(set) var selectedIndex: Int

	private let segments: [SegmentItemView]

	private static let selectionAnimationDuration: TimeInterval = 0.25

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
		UIView.animate(
			withDuration: Self.selectionAnimationDuration,
			delay: 0,
			options: [.curveEaseInOut]
		) {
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

/// Date / Time 字段行：标签 + 值 + 小箭头，Now 态整行置灰不可点
@QuickLayout
private final class DepartureFieldRowView: UIView {

	var onTap: (() -> Void)?

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.regular(size: 15)
		$0.textColor = UIColor(hexString: "#212121")
	}

	private lazy var valueLabel = UILabel().then {
		$0.font = .bud.medium(size: 15)
		$0.textColor = UIColor(hexString: "#8E8E93")
	}

	private lazy var chevronView = UIImageView(
		image: UIImage(
			systemName: "chevron.right",
			withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
		)
	).then {
		$0.tintColor = UIColor(hexString: "#8E8E93")
		$0.contentMode = .center
	}

	// MARK: - Initialization

	init(title: String) {
		super.init(frame: .zero)
		titleLabel.text = title
		backgroundColor = UIColor(hexString: "#F7F7F8")
		layer.cornerRadius = 12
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
			chevronView.frame(width: 16, height: 16)
		}
		.padding(14)
		.frame(maxWidth: .infinity)
	}

	// MARK: - Public

	func setValue(_ text: String) {
		valueLabel.text = text
		setNeedsLayout()
	}

	func setEnabled(_ enabled: Bool) {
		alpha = enabled ? 1 : 0.6
		isUserInteractionEnabled = enabled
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
