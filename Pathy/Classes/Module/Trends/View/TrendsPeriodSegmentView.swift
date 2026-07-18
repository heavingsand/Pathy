//
//  TrendsPeriodSegmentView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import Then
import UIKit

// MARK: - TrendsPeriodSegmentView

/// 周期选择器（Week/Month/Year），带渐变胶囊指示器滑动动画
@QuickLayout
final class TrendsPeriodSegmentView: UIView {

	// MARK: - Public

	/// 选中周期回调
	var onSelect: ((TrendsPeriod) -> Void)?

	/// 当前选中周期（外部设置时同步指示器位置，带动画）
	var selectedPeriod: TrendsPeriod = .week {
		didSet {
			guard selectedPeriod != oldValue else { return }
			updateSelection(animated: true)
		}
	}

	// MARK: - Subviews

	/// 滑动指示器（渐变胶囊）
	private let indicatorView = GradientView(
		colors: [UIColor(hexString: "#778EFE"), UIColor(hexString: "#6665F1")],
		direction: .horizontal
	).then {
		$0.layer.cornerRadius = 14
		$0.layer.masksToBounds = true
	}

	private lazy var buttons: [UIButton] = TrendsPeriod.allCases.map { period in
		UIButton(type: .custom).then {
			$0.setTitle(period.title, for: .normal)
			$0.titleLabel?.font = .bud.heavy(size: 16)
			$0.tag = period.rawValue
			$0.addTarget(self, action: #selector(handleTap(_:)), for: .touchUpInside)
		}
	}

	// MARK: - Layout

	var body: Layout {
		ZStack(alignment: .leading) {
			indicatorView
				.resizable()
				.frame(width: slotWidth, height: 28)
				.padding(.leading, 3)
			HStack(spacing: 0) {
				for button in buttons {
					// resizable 让按钮铺满整个槽位（.frame 只定位不改尺寸），扩大点击热区
					button.resizable().frame(maxWidth: .infinity, maxHeight: .infinity)
				}
			}
		}
	}

	/// 单个选项槽位宽度（指示器宽度）
	private var slotWidth: CGFloat {
		max(0, (bounds.width - 6) / CGFloat(TrendsPeriod.allCases.count))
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
		backgroundColor = .white
		layer.cornerRadius = 17
		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOpacity = 0.05
		layer.shadowOffset = .zero
		layer.shadowRadius = 2
		updateSelection(animated: false)
	}

	// MARK: - Sizing

	override var intrinsicContentSize: CGSize {
		sizeThatFits(
			CGSize(
				width: CGFloat.greatestFiniteMagnitude,
				height: .greatestFiniteMagnitude
			)
		)
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		// 尺寸变化后（首次布局/旋转）同步指示器位置，不做动画
		updateSelection(animated: false)
	}

	// MARK: - Private

	/// 移动指示器（body 中固定在首个槽位，用 transform 平移到选中槽位）并更新文字颜色
	private func updateSelection(animated: Bool) {
		let translationX = slotWidth * CGFloat(selectedPeriod.rawValue)
		let updates = {
			self.indicatorView.transform = CGAffineTransform(translationX: translationX, y: 0)
		}
		if animated {
			UIView.animate(
				withDuration: 0.25,
				delay: 0,
				options: [.curveEaseInOut],
				animations: updates
			)
		} else {
			updates()
		}
		for button in buttons {
			let isSelected = button.tag == selectedPeriod.rawValue
			button.setTitleColor(
				isSelected ? .white : UIColor(hexString: "#6C7371"),
				for: .normal
			)
		}
	}

	// MARK: - Actions

	@objc private func handleTap(_ button: UIButton) {
		guard let period = TrendsPeriod(rawValue: button.tag),
			period != selectedPeriod
		else { return }
		selectedPeriod = period
		onSelect?(period)
	}
}
