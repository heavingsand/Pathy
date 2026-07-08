//
//  CapsuleSegmentedControl.swift
//  Pathy
//
//  Created by liujie on 2026/7/7.
//

import UIKit

/// 胶囊样式分段控件：浅色胶囊轨道 + 内缩渐变胶囊选中块。
/// 设置透明背景图使 UISegmentedControl 进入旧版扁平绘制（去掉系统灰底与选中块，
/// iOS 26 上同样屏蔽 Liquid Glass），选中态由自绘的渐变胶囊视图呈现——
/// 旧版渲染对段间内边不套用图片圆角 cap，无法直接用背景图画出四角圆润的内缩胶囊。
final class CapsuleSegmentedControl: UISegmentedControl {

	/// 设计稿：轨道高 56，选中块四周内缩 4
	enum Metrics {
		static let height: CGFloat = 56
		static let selectionInset: CGFloat = 4
	}

	// MARK: - Properties

	/// selectionView 当前呈现的段索引，与 selectedSegmentIndex 解耦：
	/// iOS 26 以下点击后系统会在发出 valueChanged 前同步布局，若布局直接读
	/// selectedSegmentIndex 会提前把滑块吸到新位置，导致后续动画无 frame 变化
	private var displayedSegmentIndex: Int = UISegmentedControl.noSegment

	override var selectedSegmentIndex: Int {
		get { super.selectedSegmentIndex }
		set {
			super.selectedSegmentIndex = newValue
			displayedSegmentIndex = newValue
			setNeedsLayout()
		}
	}

	/// 自绘选中胶囊（渐变与主按钮一致）
	private lazy var selectionView = GradientView(
		colors: [
			UIColor(hexString: "778EFE"),
			UIColor(hexString: "6665F1"),
		],
		direction: .horizontal
	).then {
		$0.isUserInteractionEnabled = false
		$0.layer.cornerCurve = .circular
	}

	// MARK: - Lifecycle

	override init(items: [Any]?) {
		super.init(items: items)
		commonInit()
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
		setTitleTextAttributes(
			[
				.font: UIFont.bud.medium(size: 16),
				.foregroundColor: UIColor(hexString: "6E6E73"),
			],
			for: .normal
		)
		setTitleTextAttributes(
			[
				.font: UIFont.bud.medium(size: 16),
				.foregroundColor: UIColor.white,
			],
			for: .selected
		)
		backgroundColor = UIColor(hexString: "F0F0F6")
		// 透明背景图 + 空分隔图：关闭系统轨道与选中块绘制
		setBackgroundImage(Self.clearImage, for: .normal, barMetrics: .default)
		setBackgroundImage(Self.clearImage, for: .selected, barMetrics: .default)
		setDividerImage(
			UIImage(),
			forLeftSegmentState: .normal,
			rightSegmentState: .normal,
			barMetrics: .default
		)
		insertSubview(selectionView, at: 0)
		addTarget(self, action: #selector(handleValueChanged), for: .valueChanged)
	}

	// MARK: - Layout

	override func layoutSubviews() {
		super.layoutSubviews()
		layer.cornerRadius = bounds.height / 2
		layer.cornerCurve = .circular
		layer.masksToBounds = true
		applySelectionFrame()
	}

	// MARK: - Actions

	@objc private func handleValueChanged() {
		let target = super.selectedSegmentIndex
		guard target != displayedSegmentIndex else { return }
		displayedSegmentIndex = target
		UIView.animate(
			withDuration: 0.4,
			delay: 0,
			usingSpringWithDamping: 0.7,
			initialSpringVelocity: 0.5,
			options: [.allowUserInteraction]
		) {
			self.applySelectionFrame()
		}
	}

	// MARK: - Private

	private func applySelectionFrame() {
		guard numberOfSegments > 0, displayedSegmentIndex >= 0 else {
			selectionView.isHidden = true
			return
		}
		selectionView.isHidden = false
		let segmentWidth = bounds.width / CGFloat(numberOfSegments)
		let segmentFrame = CGRect(
			x: segmentWidth * CGFloat(displayedSegmentIndex),
			y: 0,
			width: segmentWidth,
			height: bounds.height
		)
		selectionView.frame = segmentFrame.insetBy(
			dx: Metrics.selectionInset,
			dy: Metrics.selectionInset
		)
		selectionView.layer.cornerRadius = selectionView.bounds.height / 2
	}

	private static let clearImage: UIImage = {
		let size = CGSize(width: 1, height: Metrics.height)
		return UIGraphicsImageRenderer(size: size).image { _ in }
	}()
}
