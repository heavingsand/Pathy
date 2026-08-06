//
//  MapRangeSegmentView.swift
//  Pathy
//
//  Created by liujie on 2026/7/31.
//

import QuickLayout
import Then
import UIKit

// MARK: - MapRangeSegmentView

/// Map 页时间粒度选择器（Week/Month/Year/All），带渐变胶囊指示器滑动动画。
/// 与 Trends 页的 `TrendsPeriodSegmentView` 视觉一致，区别是这里每段按标题文本宽度自适应
/// （而非等分槽位），整体宽度由内容撑开
@QuickLayout
final class MapRangeSegmentView: UIView {

  // MARK: - Public

  /// 选中档位回调（仅用户点击触发）
  var onSelect: ((MapTrackRange) -> Void)?

  /// 当前选中档位（外部设置时同步指示器位置，带动画）
  var selectedRange: MapTrackRange = .week {
    didSet {
      guard selectedRange != oldValue else { return }
      updateSelection(animated: true)
    }
  }

  // MARK: - Constants

  /// 容器高度
  private static let height: CGFloat = 34
  /// 指示器高度
  private static let indicatorHeight: CGFloat = 28
  /// 指示器相对容器的左右内缩
  private static let horizontalInset: CGFloat = 5
  /// 单段文本两侧的内边距
  private static let segmentPadding: CGFloat = 14

  private static let titleFont: UIFont = .bud.heavy(size: 16)
  private static let normalTitleColor = UIColor(hexString: "#6C7371")

  // MARK: - Subviews

  /// 滑动指示器（渐变胶囊）
  private let indicatorView = GradientView(
    colors: [UIColor(hexString: "#778EFE"), UIColor(hexString: "#6665F1")],
    direction: .horizontal
  ).then {
    $0.layer.cornerRadius = MapRangeSegmentView.indicatorHeight / 2
    $0.layer.masksToBounds = true
  }

  private lazy var buttons: [UIButton] = MapTrackRange.allCases.map { range in
    UIButton(type: .custom).then {
      $0.setTitle(range.title, for: .normal)
      $0.titleLabel?.font = Self.titleFont
      $0.tag = range.rawValue
      $0.addTarget(self, action: #selector(handleTap(_:)), for: .touchUpInside)
    }
  }

  /// 各段宽度：标题文本宽度 + 两侧内边距（标题为静态英文，只算一次）
  private lazy var segmentWidths: [CGFloat] = MapTrackRange.allCases.map { range in
    let textWidth = (range.title as NSString)
      .size(withAttributes: [.font: Self.titleFont])
      .width
    return ceil(textWidth) + Self.segmentPadding * 2
  }

  // MARK: - Layout

  var body: Layout {
    ZStack(alignment: .leading) {
      indicatorView
        .resizable()
        .frame(width: segmentWidths[selectedRange.rawValue], height: Self.indicatorHeight)
        .padding(.leading, indicatorLeading)
      HStack(spacing: 0) {
        for (index, button) in buttons.enumerated() {
          // resizable 让按钮铺满整段（.frame 只定位不改尺寸），扩大点击热区
          button.resizable()
            .frame(width: segmentWidths[index])
            .frame(maxHeight: .infinity)
        }
      }
      .padding(.horizontal, Self.horizontalInset)
    }
  }

  /// 指示器左偏移：左内缩 + 选中段之前各段宽度之和
  private var indicatorLeading: CGFloat {
    Self.horizontalInset
      + segmentWidths.prefix(selectedRange.rawValue).reduce(0, +)
  }

  override var intrinsicContentSize: CGSize {
    CGSize(
      width: segmentWidths.reduce(0, +) + Self.horizontalInset * 2,
      height: Self.height
    )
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
    layer.cornerRadius = Self.height / 2
    layer.shadowColor = UIColor.black.cgColor
    layer.shadowOpacity = 0.05
    layer.shadowOffset = .zero
    layer.shadowRadius = 2
    applyTitleColors()
  }

  // MARK: - Private

  /// 指示器随选中段变宽变窄，不能只用 transform 平移（会拉伸圆角），
  /// 由 body 按选中项算出宽度与偏移，这里触发一次带弹簧的重新布局
  private func updateSelection(animated: Bool) {
    // 文字颜色不参与弹簧曲线，避免回弹过程中反复变色
    applyTitleColors()
    setNeedsLayout()
    guard animated else {
      layoutIfNeeded()
      return
    }
    UIView.spring(duration: 0.35, bounce: 0.2) {
      self.layoutIfNeeded()
    }
  }

  private func applyTitleColors() {
    for button in buttons {
      let isSelected = button.tag == selectedRange.rawValue
      button.setTitleColor(isSelected ? .white : Self.normalTitleColor, for: .normal)
    }
  }

  // MARK: - Actions

  @objc private func handleTap(_ button: UIButton) {
    guard let range = MapTrackRange(rawValue: button.tag),
      range != selectedRange
    else { return }
    selectedRange = range
    onSelect?(range)
  }
}
