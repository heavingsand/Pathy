//
//  TrackPlaybackSpeedMenuView.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import QuickLayout
import UIKit

/// 倍速选择气泡：竖排 5x…1x，选中项左侧打勾。浮在进度条倍速按钮上方。
@QuickLayout
final class TrackPlaybackSpeedMenuView: UIView {

	/// 选择某个倍速（1...5）
	var onSelect: ((Int) -> Void)?

	private static let options = [5, 4, 3, 2, 1]

	private let rows: [SpeedOptionRow]

	init(current: Int) {
		rows = Self.options.map { SpeedOptionRow(value: $0) }
		super.init(frame: .zero)
		backgroundColor = UIColor.black.withAlphaComponent(0.7)
		layer.cornerRadius = 10
		layer.masksToBounds = true
		for row in rows {
			row.isSelected = row.value == current
			row.onTap = { [weak self] value in
				self?.onSelect?(value)
			}
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	var body: Layout {
		VStack(spacing: 0) {
			for row in rows {
				row.resizable().frame(maxWidth: .infinity)
			}
		}
		.padding(.vertical, 10)
		.frame(width: 52)
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(CGSize(
			width: 52,
			height: CGFloat.greatestFiniteMagnitude
		))
	}
}

// MARK: - SpeedOptionRow

/// 单个倍速选项行：左侧勾选标记（占位对齐）+ "Nx" 文本
@QuickLayout
private final class SpeedOptionRow: UIView {

	let value: Int
	var onTap: ((Int) -> Void)?

	var isSelected = false {
		didSet { checkView.isHidden = !isSelected }
	}

	private lazy var checkView = UIImageView(
		image: UIImage(named: "activity-track-replay-speed-selected")
	).then {
		$0.contentMode = .scaleAspectFit
		$0.isHidden = true
	}

	private lazy var label = UILabel().then {
		$0.font = .bud.medium(size: 12)
		$0.textColor = .white
	}

	init(value: Int) {
		self.value = value
		super.init(frame: .zero)
		label.text = "\(value)x"
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
		addGestureRecognizer(tap)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	var body: Layout {
		HStack(spacing: 4) {
			checkView.frame(width: 10, height: 10)
			label
			Spacer()
		}
		.padding(.horizontal, 6)
		.frame(maxWidth: .infinity, minHeight: 20, maxHeight: 20)
	}

	@objc private func handleTap() {
		onTap?(value)
	}
}
