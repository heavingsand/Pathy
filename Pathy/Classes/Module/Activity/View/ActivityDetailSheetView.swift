//
//  ActivityDetailSheetView.swift
//  Pathy
//
//  Created by liujie on 2026/7/11.
//

import SnapKit
import UIKit

/// 活动详情的可拖拽数据面板：三档高度（minimal / compact / expand），
/// 拖拽速度决定落点；expand 档内层可滚动，滚动到顶后继续下拉收起面板
final class ActivityDetailSheetView: UIView {

	enum Detent {
		case minimal
		case compact
		case expand
	}

	/// 三档高度，由控制器在 viewDidLayoutSubviews 里按最终 bounds 计算注入
	struct Metrics: Equatable {
		var minimal: CGFloat = 0
		var compact: CGFloat = 0
		var expand: CGFloat = 0

		func height(for detent: Detent) -> CGFloat {
			switch detent {
			case .minimal: return minimal
			case .compact: return compact
			case .expand: return expand
			}
		}
	}

	// MARK: - Properties

	private(set) var detent: Detent = .compact

	/// 档位变化回调（外部据此旋转返回键、重新适配地图相机）
	var onDetentChanged: ((Detent) -> Void)?

	var metrics = Metrics() {
		didSet {
			guard metrics != oldValue, !isDragging else { return }
			applyHeight(metrics.height(for: detent), animated: false)
		}
	}

	/// expand 档内容的顶部让位（状态栏高度），由控制器注入
	var expandContentTopInset: CGFloat = 0

	/// 内容滚动容器，控制器往里装内容
	let scrollView = UIScrollView().then {
		$0.contentInsetAdjustmentBehavior = .never
		$0.showsVerticalScrollIndicator = false
		$0.isScrollEnabled = false
		$0.alwaysBounceVertical = true
		$0.contentInset.bottom = 30
	}

	/// 高度约束，由控制器 makeConstraints 后注入
	var heightConstraint: Constraint?

	private let grabber = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#E6E6E6")
		$0.layer.cornerRadius = 2.5
	}

	private var isDragging = false
	/// expand 档下需先满足「内层滚到顶 + 继续下拉」才由面板接管拖拽
	private var sheetOwnsDrag = false
	private var dragStartHeight: CGFloat = 0
	private var dragStartDetent: Detent = .compact

	/// 快甩阈值（跨档）与移动阈值（相邻档），pt/s
	private static let flingVelocity: CGFloat = 1600
	private static let moveVelocity: CGFloat = 300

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
		layer.cornerRadius = 20
		layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
		clipsToBounds = true

		// iOS 26+ 用玻璃背景垫底（scrollView/grabber 作兄弟视图叠在上面），低版本保持纯色
		if #available(iOS 26.0, *) {
			backgroundColor = .clear
			let effectView = UIVisualEffectView(effect: UIGlassEffect())
			addSubview(effectView)
			effectView.snp.makeConstraints { make in
				make.edges.equalToSuperview()
			}
		} else {
			backgroundColor = UIColor(hexString: "#F9F9F9")
		}

		addSubview(scrollView)
		addSubview(grabber)

		grabber.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(8)
			make.centerX.equalToSuperview()
			make.width.equalTo(41)
			make.height.equalTo(5)
		}
		scrollView.snp.makeConstraints { make in
			make.top.equalTo(grabber.snp.bottom)
			make.leading.trailing.equalToSuperview()
			// 初始 height==0（metrics 注入前）装不下 grabber 固定高度，
			// 钉底降为 high 让引擎优雅让位，避免约束冲突告警
			make.bottom.equalToSuperview().priority(.high)
		}

		let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
		pan.delegate = self
		addGestureRecognizer(pan)
	}

	// MARK: - Public

	func setDetent(_ target: Detent, animated: Bool, velocity: CGFloat = 0) {
		let changed = target != detent
		detent = target
		scrollView.isScrollEnabled = target == .expand
		updateContentInset(for: target)
		applyHeight(metrics.height(for: target), animated: animated, velocity: velocity)
		if changed {
			onDetentChanged?(target)
		}
	}

	// MARK: - Actions

	@objc private func handlePan(_ pan: UIPanGestureRecognizer) {
		switch pan.state {
		case .began:
			isDragging = true
			sheetOwnsDrag = detent != .expand
			dragStartDetent = detent
			dragStartHeight = bounds.height
		case .changed:
			if !sheetOwnsDrag {
				// expand 档：内层滚到顶且继续下拉时才接管，否则让内层正常滚动
				guard isScrolledToTop, pan.translation(in: self).y > 0 else {
					pan.setTranslation(.zero, in: self)
					return
				}
				sheetOwnsDrag = true
				dragStartHeight = bounds.height
				pan.setTranslation(.zero, in: self)
			}
			let dy = pan.translation(in: self).y
			let height = min(max(dragStartHeight - dy, metrics.minimal), metrics.expand)
			heightConstraint?.update(offset: height)
			if dragStartDetent == .expand {
				// 接管期间钉住内层滚动，防止同步 rubber-band
				scrollView.contentOffset = CGPoint(x: 0, y: -scrollView.contentInset.top)
			}
			superview?.layoutIfNeeded()
		case .ended, .cancelled, .failed:
			isDragging = false
			guard sheetOwnsDrag else { return }
			let velocity = pan.velocity(in: self).y
			setDetent(targetDetent(velocity: velocity), animated: true, velocity: velocity)
		default:
			break
		}
	}

	// MARK: - Private

	private var isScrolledToTop: Bool {
		scrollView.contentOffset.y <= -scrollView.contentInset.top + 1
	}

	/// 按松手速度决定落点：快甩跨档、慢移相邻档、静止就近吸附
	private func targetDetent(velocity: CGFloat) -> Detent {
		if velocity > Self.flingVelocity { return .minimal }
		if velocity < -Self.flingVelocity { return .expand }
		if velocity > Self.moveVelocity {
			return dragStartDetent == .expand ? .compact : .minimal
		}
		if velocity < -Self.moveVelocity {
			return dragStartDetent == .minimal ? .compact : .expand
		}
		return nearestDetent(to: bounds.height)
	}

	private func nearestDetent(to height: CGFloat) -> Detent {
		let candidates: [(detent: Detent, height: CGFloat)] = [
			(.minimal, metrics.minimal),
			(.compact, metrics.compact),
			(.expand, metrics.expand),
		]
		let nearest = candidates.min {
			abs($0.height - height) < abs($1.height - height)
		}
		return nearest?.detent ?? .compact
	}

	private func updateContentInset(for detent: Detent) {
		let inset = detent == .expand ? expandContentTopInset : 0
		guard scrollView.contentInset.top != inset else { return }
		scrollView.contentInset.top = inset
		// 复位到（含让位的）顶部，避免收起后停在滚动到一半的位置
		scrollView.contentOffset = CGPoint(x: 0, y: -inset)
	}

	private func applyHeight(_ target: CGFloat, animated: Bool, velocity: CGFloat = 0) {
		heightConstraint?.update(offset: target)
		guard animated, let superview else { return }
		let distance = max(1, abs(target - bounds.height))
		UIView.animate(
			withDuration: 0.4,
			delay: 0,
			usingSpringWithDamping: 0.9,
			initialSpringVelocity: abs(velocity) / distance,
			options: [.allowUserInteraction, .curveEaseOut]
		) {
			superview.layoutIfNeeded()
		}
	}
}

// MARK: - UIGestureRecognizerDelegate

extension ActivityDetailSheetView: UIGestureRecognizerDelegate {
	func gestureRecognizer(
		_ gestureRecognizer: UIGestureRecognizer,
		shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
	) -> Bool {
		otherGestureRecognizer == scrollView.panGestureRecognizer
	}
}
