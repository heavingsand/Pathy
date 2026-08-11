//
//  MapVideoProgressBarView.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import QuickLayout
import Then
import UIKit

/// Map 页底部足迹视频生成进度条：图标 + 文案（Creating video 1 of 3 · 42%）+
/// 右侧箭头 + 底部进度条，点击整条进入 History
@QuickLayout
final class MapVideoProgressBarView: UIView {

  // MARK: - Callbacks

  var onTap: (() -> Void)?

  // MARK: - Subviews

  private let iconView = UIImageView(
    image: UIImage(named: "map-video-progress")
  ).then {
    $0.contentMode = .scaleAspectFit
  }

  private let titleLabel = UILabel().then {
    $0.font = .bud.dmSansSemiBold(size: 13)
    $0.textColor = UIColor(hexString: "#212121")
    $0.numberOfLines = 1
  }

  private let chevronView = UIImageView(
    image: UIImage(named: "map-video-nav")
  ).then {
    $0.contentMode = .scaleAspectFit
  }

  private let trackView = ProgressTrackView()

  // MARK: - Layout

  var body: Layout {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .center, spacing: 5) {
        iconView.resizable().frame(width: 18, height: 18)
        titleLabel
					.fixedSize(axis: .vertical)
        Spacer()
        chevronView.resizable().frame(width: 22, height: 22)
      }
      .frame(maxWidth: .infinity)
      trackView.resizable().frame(maxWidth: .infinity, minHeight: 4, maxHeight: 4)
    }
    .padding(.horizontal, 12)
    .padding(.top, 8)
    .padding(.bottom, 12)
    .frame(maxWidth: .infinity)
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
    layer.cornerRadius = 12
    layer.shadowColor = UIColor.black.cgColor
    layer.shadowOpacity = 0.1
    layer.shadowRadius = 2
    layer.shadowOffset = .zero

    let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
    addGestureRecognizer(tap)
  }
	
	override var intrinsicContentSize: CGSize {
		sizeThatFits(
			CGSize(
				width: CGFloat.greatestFiniteMagnitude,
				height: .greatestFiniteMagnitude
			)
		)
	}

  // MARK: - Configure

  func configure(title: String, progress: Double) {
    titleLabel.text = title
    trackView.progress = progress
    // 文本变长后 label 的 frame 需要重新按固有尺寸测量，否则尾部截断
    setNeedsLayout()
  }

  // MARK: - Actions

  @objc private func handleTap() {
    onTap?()
  }
}

// MARK: - ProgressTrackView

/// 进度轨道：灰底 + 紫色填充按比例铺宽（叶子视图，frame 计算仅限于此）
private final class ProgressTrackView: UIView {

  var progress: Double = 0 {
    didSet { setNeedsLayout() }
  }

  private let fillView = UIView().then {
    $0.backgroundColor = UIColor(hexString: "#778AFD")
    $0.layer.cornerRadius = 2
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = UIColor(hexString: "#E6E6E6")
    layer.cornerRadius = 2
    addSubview(fillView)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let clamped = min(max(progress, 0), 1)
    fillView.frame = CGRect(
      x: 0,
      y: 0,
      width: bounds.width * CGFloat(clamped),
      height: bounds.height
    )
  }
}
