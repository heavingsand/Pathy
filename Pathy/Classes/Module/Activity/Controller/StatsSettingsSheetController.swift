//
//  StatsSettingsSheetController.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import QuickLayout
import SnapKit
import UIKit

/// 「更多」菜单弹出的底部设置弹窗：一行 "Show Stats" + 系统开关，控制 HUD 副数据显隐。
/// 结构仿 `ActionSheetController`（遮罩淡入 + 从底滑入 + 点遮罩收起）。
final class StatsSettingsSheetController: UIViewController {

	/// 开关变化回调（实时）
	var onToggle: ((Bool) -> Void)?

	private let isOn: Bool
	private var isDismissing = false

	private static let animationDuration: TimeInterval = 0.25
	private static let fallbackBottomInset: CGFloat = 8

	private lazy var dimmingView = UIView().then {
		$0.backgroundColor = UIColor.black.withAlphaComponent(0.5)
		$0.alpha = 0
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleBackgroundTap))
		$0.addGestureRecognizer(tap)
	}

	private lazy var sheetView = StatsSettingsSheetView(isOn: isOn).then {
		$0.onToggle = { [weak self] isOn in
			self?.onToggle?(isOn)
		}
	}

	// MARK: - Initialization

	init(isOn: Bool) {
		self.isOn = isOn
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

	@objc private func handleBackgroundTap() {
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

// MARK: - StatsSettingsSheetView

/// 弹窗内容：grabber + 一行 "Show Stats" 标签 + 系统开关
@QuickLayout
private final class StatsSettingsSheetView: UIView {

	var onToggle: ((Bool) -> Void)?

	private lazy var grabber = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#D9D9D9")
		$0.layer.cornerRadius = 2.5
	}

	private lazy var titleLabel = UILabel().then {
		$0.text = "Show Stats"
		$0.font = .bud.medium(size: 16)
		$0.textColor = .black
	}

	private lazy var toggle = UISwitch().then {
		$0.addTarget(self, action: #selector(handleToggle), for: .valueChanged)
	}

	init(isOn: Bool) {
		super.init(frame: .zero)
		backgroundColor = .white
		layer.cornerRadius = 20
		layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
		layer.masksToBounds = true
		toggle.isOn = isOn
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	var body: Layout {
		VStack(spacing: 0) {
			grabber.frame(width: 41, height: 5).padding(.top, 5)
			HStack(alignment: .center, spacing: 12) {
				titleLabel
					.fixedSize(axis: .vertical)
				Spacer()
				toggle
			}
			.frame(maxWidth: .infinity)
			.padding(.horizontal, 24)
			.padding(.top, 36)
			.padding(.bottom, safeAreaInsets.bottom + 20)
		}
		.frame(maxWidth: .infinity)
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(CGSize(
			width: UIScreen.main.bounds.width,
			height: CGFloat.greatestFiniteMagnitude
		))
	}

	override func safeAreaInsetsDidChange() {
		super.safeAreaInsetsDidChange()
		setNeedsLayout()
		invalidateIntrinsicContentSize()
	}

	@objc private func handleToggle() {
		onToggle?(toggle.isOn)
	}
}
