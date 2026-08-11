//
//  VideoQualitySheetController.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import QuickLayout
import SnapKit
import UIKit

// MARK: - VideoQualitySheetView

/// 视频质量选择底部弹窗内容视图（样式同单位选择弹窗，无左上角关闭按钮）
@QuickLayout
final class VideoQualitySheetView: UIView {

	// MARK: - Public

	/// 选择回调（点选即生效）
	var onSelect: ((VideoQuality) -> Void)?

	// MARK: - Subviews

	private lazy var dragIndicator = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#B2B2B4")
		$0.layer.cornerRadius = 2.5
	}

	private lazy var titleLabel = UILabel().then {
		$0.text = "Video quality"
		$0.font = .bud.heavy(size: 18)
		$0.textColor = .black
		$0.textAlignment = .center
	}

	private lazy var descriptionLabel = UILabel().then {
		$0.text = "Higher quality takes longer to generate."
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

	private lazy var qualityRow720 = VideoQualityOptionRowView(quality: .p720).then { row in
		row.onTap = { [weak self] in
			self?.onSelect?(.p720)
		}
	}

	private lazy var qualityRow1080 = VideoQualityOptionRowView(quality: .p1080).then { row in
		row.onTap = { [weak self] in
			self?.onSelect?(.p1080)
		}
	}

	private lazy var rowDivider = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#EBEBEB")
	}

	// MARK: - Layout

	var body: Layout {
		VStack(spacing: 0) {
			dragIndicator
				.resizable()
				.frame(width: 46, height: 5)

			titleLabel
				.fixedSize(axis: .vertical)
				.padding(.top, 13)

			descriptionLabel
				.fixedSize(axis: .vertical)
				.padding(.top, 10)
				.padding(.horizontal, 20)
			
			VStack(spacing: 0) {
				qualityRow720.frame(maxWidth: .infinity)
				rowDivider
					.frame(maxWidth: .infinity)
					.frame(height: 1)
					.padding(.horizontal, 11)
				qualityRow1080.frame(maxWidth: .infinity)
			}
			.background {
				cardView.frame(maxWidth: .infinity, maxHeight: .infinity)
			}
			.padding(.horizontal, 15)
			.padding(.top, 20)
			.padding(.bottom, window.flatMap({ $0.safeAreaInsets.bottom + 10 }) ?? 34)
		}
	}

	// MARK: - Initialization

	override init(frame: CGRect) {
		super.init(frame: frame)
		backgroundColor = .clear
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Sizing

	override var intrinsicContentSize: CGSize {
		sizeThatFits(CGSize(
			width: CGFloat.greatestFiniteMagnitude,
			height: CGFloat.greatestFiniteMagnitude
		))
	}
}

// MARK: - VideoQualityOptionRowView

/// 质量选项行：仅标题，整行可点（点选即关闭，无选中态）
@QuickLayout
final class VideoQualityOptionRowView: UIView {

	var onTap: (() -> Void)?

	private lazy var titleLabel = UILabel().then {
		$0.font = .bud.medium(size: 16)
		$0.textColor = .black
	}

	var body: Layout {
		HStack(spacing: 8) {
			titleLabel
			Spacer()
		}
		.padding(EdgeInsets(top: 15, leading: 20, bottom: 15, trailing: 20))
	}

	init(quality: VideoQuality) {
		super.init(frame: .zero)
		titleLabel.text = quality.rawValue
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

// MARK: - VideoQualitySheetController

/// 视频质量选择控制器（系统 UISheetPresentationController 底部弹出，同单位选择）
final class VideoQualitySheetController: UIViewController {

	// MARK: - Properties

	/// 选择回调（在弹窗关闭动画完成后触发，供外部接续提交与跳转）
	var onSelect: ((VideoQuality) -> Void)?

	private lazy var sheetView = VideoQualitySheetView().then { view in
		view.onSelect = { [weak self] quality in
			self?.dismiss(animated: true) {
				self?.onSelect?(quality)
			}
		}
	}

	// MARK: - Initialization

	init() {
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
		// 与单位选择弹窗一致的灰底，让系统圆角处颜色正确
		view.backgroundColor = UIColor(hexString: "#EDEDED")
		view.addSubview(sheetView)
		sheetView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
	}
}
