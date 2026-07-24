//
//  MapStatusBubbleView.swift
//  Pathy
//
//  Created by liujie on 2026/7/24.
//

import QuickLayout
import Then
import UIKit

/// Map 页顶部状态气泡：加载态（转圈 + 文案）/ 失败态（重试图标 + 红色文案，可点重试）。
/// 不影响地图浏览：仅气泡自身区域在失败态可点。
@QuickLayout
final class MapStatusBubbleView: UIView {

  // MARK: - Types

  enum State {
    case loading
    case failed
  }

  // MARK: - Callbacks

  /// 失败态点击气泡回调（重试）
  var onTap: (() -> Void)?

  // MARK: - Subviews

  private let spinner = UIActivityIndicatorView(style: .medium).then {
    $0.hidesWhenStopped = true
    $0.color = UIColor(hexString: "#9A9A9A")
    // .medium 原生 20pt，缩到 16×16
    $0.transform = CGAffineTransform(scaleX: 16.0 / 20.0, y: 16.0 / 20.0)
  }

  private let iconView = UIImageView(
    image: UIImage(named: "map-retry")?.withRenderingMode(.alwaysTemplate)
  ).then {
    $0.contentMode = .scaleAspectFit
    $0.tintColor = .white
  }

  private let messageLabel = UILabel().then {
    $0.font = .bud.roman(size: 14)
    $0.numberOfLines = 1
  }

  private var state: State = .loading

  // MARK: - Layout

  var body: Layout {
    HStack(spacing: 5) {
      if state == .loading {
        spinner.frame(width: 16, height: 16)
      } else {
        iconView.resizable().frame(width: 16, height: 16)
      }
      messageLabel.fixedSize()
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 12)
  }

  override var intrinsicContentSize: CGSize {
    sizeThatFits(UIView.layoutFittingExpandedSize)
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
    // 设计稿：圆角 10、阴影 0 0 3.7 @ 10%
    layer.cornerRadius = 10
    layer.shadowColor = UIColor.black.cgColor
    layer.shadowOpacity = 0.1
    layer.shadowRadius = 2
    layer.shadowOffset = .zero

    let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
    addGestureRecognizer(tap)

    configure(.loading)
  }

  // MARK: - Configure

  func configure(_ state: State) {
    self.state = state
    switch state {
    case .loading:
      backgroundColor = .white
      messageLabel.text = "Loading your drives…"
      messageLabel.textColor = .black
      spinner.startAnimating()
      isUserInteractionEnabled = false
    case .failed:
      // 设计稿：红底白字（Figma 2684-1677）
      backgroundColor = UIColor(hexString: "#E24848")
      messageLabel.text = "Failed to load map data. Tap to retry."
      messageLabel.textColor = .white
      spinner.stopAnimating()
      isUserInteractionEnabled = true
    }
    invalidateIntrinsicContentSize()
    setNeedsLayout()
  }

  // MARK: - Actions

  @objc private func handleTap() {
    onTap?()
  }
}
