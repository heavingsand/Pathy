//
//  UnitsPickerSheetView.swift
//  Pathy
//
//  Created by liujie on 2026/7/18.
//

import QuickLayout
import SnapKit
import Then
import UIKit

// MARK: - UnitsPickerSheetView

/// 单位选择底部弹窗内容视图（样式与日历选择器弹窗一致）
@QuickLayout
final class UnitsPickerSheetView: UIView {

	// MARK: - Public

	/// 关闭回调
	var onDismiss: (() -> Void)?

	/// 选择回调（点选即生效）
	var onSelect: ((SpeedUnit) -> Void)?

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

	private lazy var titleLabel = UILabel().then {
		$0.text = "Units"
		$0.font = .bud.heavy(size: 18)
		$0.textColor = .black
		$0.textAlignment = .center
	}

	private lazy var descriptionLabel = UILabel().then {
		$0.text = "Applies to speed, distance and elevation across the app."
		$0.font = .bud.medium(size: 14)
		$0.textColor = UIColor(hexString: "#454545")
		$0.textAlignment = .center
		$0.numberOfLines = 0
	}

	private lazy var cardView = UIView().then {
		$0.backgroundColor = .white
		$0.layer.cornerRadius = 12
		$0.layer.cornerCurve = .continuous
	}

	private lazy var kilometersRow = UnitsOptionRowView(
		title: "Kilometers",
		subtitle: "km/h · km · m"
	).then { row in
		row.onTap = { [weak self] in
			self?.onSelect?(.kmh)
		}
	}

	private lazy var milesRow = UnitsOptionRowView(
		title: "Miles",
		subtitle: "mph · mi · ft"
	).then { row in
		row.onTap = { [weak self] in
			self?.onSelect?(.mph)
		}
	}

	private lazy var rowDivider = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#EBEBEB")
	}

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 0) {
			dragIndicator
				.frame(width: 46, height: 5)
				.padding(.top, 6)

			ZStack {
				HStack {
					closeButton.frame(width: 38, height: 38).padding(.leading, 15)
					Spacer()
				}
				titleLabel
			}
			.frame(height: 38)
			.padding(.top, 9)

			descriptionLabel
				.frame(maxWidth: .infinity)
				.padding(.top, 10)
				.padding(.horizontal, 43)

			ZStack {
				cardView.resizable()
				VStack(spacing: 0) {
					kilometersRow.frame(maxWidth: .infinity)
					rowDivider
						.frame(maxWidth: .infinity)
						.frame(height: 1)
						.padding(.horizontal, 11)
					milesRow.frame(maxWidth: .infinity)
				}
			}
			.padding(.horizontal, 28)
			.padding(.top, 20)
			.padding(.bottom, 34)
		}
	}

	// MARK: - Initialization

	init(current: SpeedUnit) {
		super.init(frame: .zero)
		backgroundColor = .clear
		update(selected: current)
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

	// MARK: - Private

	private func update(selected: SpeedUnit) {
		kilometersRow.isSelected = selected == .kmh
		milesRow.isSelected = selected == .mph
	}

	// MARK: - Actions

	@objc private func handleClose() {
		onDismiss?()
	}
}

// MARK: - UnitsOptionRowView

/// 单位选项行：主标题 + 副标题，选中时右侧显示勾选图
@QuickLayout
final class UnitsOptionRowView: UIView {

	var onTap: (() -> Void)?

	var isSelected: Bool = false {
		didSet {
			checkImageView.isHidden = !isSelected
			setNeedsLayout()
		}
	}

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.heavy(size: 16)
		$0.textColor = .black
	}

	private lazy var subtitleLabel = UILabel().then {
		$0.font = .bud.medium(size: 12)
		$0.textColor = UIColor(hexString: "#5C5C5C")
	}

	private lazy var checkImageView = UIImageView().then {
		$0.image = .profileUnitsSheetSelected
		$0.contentMode = .scaleAspectFit
	}

	var body: Layout {
		HStack(spacing: 8) {
			VStack(alignment: .leading, spacing: 2) {
				titleLabel
				subtitleLabel
			}
			Spacer()
			checkImageView.resizable().frame(width: 20, height: 20)
		}
		.padding(EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14))
	}

	init(title: String, subtitle: String) {
		super.init(frame: .zero)
		titleLabel.text = title
		subtitleLabel.text = subtitle
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	@objc private func handleTap() {
		onTap?()
	}
}

// MARK: - UnitsPickerSheetController

/// 单位选择控制器（系统 UISheetPresentationController 底部弹出，同日历选择器）
final class UnitsPickerSheetController: UIViewController {

	// MARK: - Properties

	/// 选择回调（回调后由外部决定业务，控制器自行关闭）
	var onSelect: ((SpeedUnit) -> Void)?

	private let current: SpeedUnit

	private lazy var sheetView: UnitsPickerSheetView = {
		let view = UnitsPickerSheetView(current: current)
		view.onDismiss = { [weak self] in
			self?.dismiss(animated: true)
		}
		view.onSelect = { [weak self] unit in
			self?.onSelect?(unit)
			self?.dismiss(animated: true)
		}
		return view
	}()

	// MARK: - Initialization

	init(current: SpeedUnit) {
		self.current = current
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
		// 与日历弹窗一致的灰底，让系统圆角处颜色正确
		view.backgroundColor = UIColor(red: 0.93, green: 0.93, blue: 0.93, alpha: 1)
		view.addSubview(sheetView)
		sheetView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
	}
}
