//
//  VideoHistoryCell.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import QuickLayout
import UIKit

/// History 行：浅灰圆角卡片（标题 + 状态副标题 + 右侧取消/分享按钮）。
/// waiting/rendering 显示副标题与 × 取消；completed 标题垂直居中、右侧分享
@QuickLayout
final class VideoHistoryCell: UITableViewCell {

	static let reuseID = "VideoHistoryCell"

	// MARK: - Callbacks

	/// 右侧按钮点击（waiting/rendering = 取消，completed = 分享）
	var onAction: (() -> Void)?

	// MARK: - Properties

	private var state: VideoTaskState = .waiting

	// MARK: - Subviews

	private lazy var cardView = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#F2F2F3")
		$0.layer.cornerRadius = 16
	}

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.dmSansMedium(size: 14)
		$0.textColor = UIColor(hexString: "#212121")
		$0.lineBreakMode = .byTruncatingTail
	}

	private lazy var subtitleLabel = UILabel().then {
		$0.font = .bud.dmSansRegular(size: 12)
		$0.textColor = UIColor(hexString: "#8F8F8F")
	}

	private lazy var actionButton = UIButton(type: .custom).then {
		$0.addTarget(self, action: #selector(handleAction), for: .touchUpInside)
	}

	// MARK: - Initialization

	override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
		super.init(style: style, reuseIdentifier: reuseIdentifier)
		selectionStyle = .none
		backgroundColor = .clear
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		HStack(alignment: .center, spacing: 10) {
			VStack(alignment: .leading, spacing: 6) {
				titleLabel
				if state != .completed {
					subtitleLabel
						.fixedSize(axis: .vertical)
				}
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			// 36×36 扩大点按热区，图标按素材固有尺寸居中
			actionButton.resizable().frame(width: 36, height: 36)
		}
		.padding(.leading, 15)
		.padding(.trailing, 6)
		.frame(maxWidth: .infinity, minHeight: 63, maxHeight: 63)
		.background {
			cardView.resizable().frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.padding(.horizontal, 13)
		.padding(.bottom, 10)
		.frame(maxWidth: .infinity)
	}

	// MARK: - Public

	/// - Parameter progress: 仅 rendering 行传入（0...1）
	func configure(task: VideoTask, progress: Double?) {
		state = task.state
		titleLabel.text = task.title
		switch task.state {
		case .waiting:
			subtitleLabel.text = "Waiting to start..."
			actionButton.setImage(UIImage(named: "map-video-history-delete"), for: .normal)
		case .rendering:
			updateProgress(progress ?? 0)
			actionButton.setImage(UIImage(named: "map-video-history-delete"), for: .normal)
		case .completed:
			subtitleLabel.text = nil
			actionButton.setImage(UIImage(named: "map-video-history-share"), for: .normal)
		}
		setNeedsLayout()
	}

	/// 仅刷新渲染进度文案（可见 cell 原位更新，避免整表 reload 闪烁）
	func updateProgress(_ progress: Double) {
		subtitleLabel.text = "Rendering · \(Int(min(max(progress, 0), 1) * 100))%"
		// 文本变长后 label 的 frame 需要重新按固有尺寸测量，否则尾部截断
		setNeedsLayout()
	}

	// MARK: - Reuse

	override func prepareForReuse() {
		super.prepareForReuse()
		titleLabel.text = nil
		subtitleLabel.text = nil
		actionButton.setImage(nil, for: .normal)
		onAction = nil
	}

	// MARK: - Self Sizing

	override func systemLayoutSizeFitting(
		_ targetSize: CGSize,
		withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
		verticalFittingPriority: UILayoutPriority
	) -> CGSize {
		sizeThatFits(
			CGSize(width: targetSize.width, height: .greatestFiniteMagnitude)
		)
	}

	// MARK: - Actions

	@objc private func handleAction() {
		onAction?()
	}
}
