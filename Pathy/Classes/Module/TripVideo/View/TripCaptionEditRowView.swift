//
//  TripCaptionEditRowView.swift
//  Pathy
//
//  Created by liujie on 2026/8/10.
//

import QuickLayout
import UIKit

/// Edit content 页的单条行程编辑模块：
/// 行间分隔线（首行无）/ 起终点 + Delete 链接 / 日期时间段 / caption 标签与字数 / 文案输入框
@QuickLayout
final class TripCaptionEditRowView: UIView {

	// MARK: - Properties

	/// caption 最大字数
	static let captionLimit = 50

	let activityId: String

	/// 行间分隔线放在行顶部：首行隐藏，其余显示。
	/// 相比放行底，只需判断"是否首行"，无需依赖行总数（删行后由控制器刷新首行）
	var showsTopDivider = false {
		didSet {
			guard showsTopDivider != oldValue else { return }
			invalidateIntrinsicContentSize()
			setNeedsLayout()
		}
	}

	/// 点击 Delete，移出本次生成范围
	var onDelete: (() -> Void)?
	/// 文案变化（已截断到上限）
	var onCaptionChanged: ((String) -> Void)?

	var caption: String { textField.text ?? "" }

	/// 输入区域（含空白处）：供页面级"点空白收键盘"手势排除——点这里是聚焦而非收起
	var captionInputArea: UIView { inputBackgroundView }

	/// 地名反查失败（空串）时的占位，口径同 TripSelectCell
	private static let unknownPlace = "Unknown"

	// MARK: - Subviews

	private lazy var routeLabel = UILabel().then {
		$0.font = .bud.dmSansMedium(size: 14)
		$0.textColor = UIColor(hexString: "#232323")
		$0.lineBreakMode = .byTruncatingTail
	}

	private lazy var deleteButton = UIButton(type: .system).then {
		$0.setTitle("Delete", for: .normal)
		$0.setTitleColor(UIColor(hexString: "#FF3B30"), for: .normal)
		$0.titleLabel?.font = .bud.dmSansRegular(size: 13)
		$0.addTarget(self, action: #selector(handleDelete), for: .touchUpInside)
	}

	private lazy var dateLabel = UILabel().then {
		$0.font = .bud.dmSansRegular(size: 12)
		$0.textColor = UIColor(hexString: "#7F7F7F")
	}

	private lazy var separator = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#EEEEEE")
	}

	private lazy var captionTitleLabel = UILabel().then {
		$0.text = "Add a caption"
		$0.font = .bud.dmSansRegular(size: 13)
		$0.textColor = UIColor(hexString: "#464646")
	}

	private lazy var countLabel = UILabel().then {
		$0.text = "0/\(Self.captionLimit)"
		$0.font = .bud.dmSansRegular(size: 12)
		$0.textColor = UIColor(hexString: "#9EADC2")
		$0.textAlignment = .right
	}

	private lazy var inputBackgroundView = UIView().then {
		$0.backgroundColor = UIColor(hexString: "#EDEDED")
		$0.layer.cornerRadius = 8
		$0.layer.borderWidth = 1
		$0.layer.borderColor = UIColor(hexString: "#EEEEEE").cgColor
		// 点输入框空白区域也能唤起键盘（textField 只占文本宽度）
		let tap = UITapGestureRecognizer(target: self, action: #selector(handleInputTap))
		$0.addGestureRecognizer(tap)
	}

	private lazy var textField = UITextField().then {
		$0.font = .bud.dmSansRegular(size: 12)
		$0.textColor = UIColor(hexString: "#232323")
		$0.attributedPlaceholder = NSAttributedString(
			string: "e.g. Sunset drive to the coast",
			attributes: [.foregroundColor: UIColor(hexString: "#B8B8B8")]
		)
		$0.returnKeyType = .done
		$0.addTarget(self, action: #selector(handleEditingChanged), for: .editingChanged)
		$0.addTarget(self, action: #selector(handleReturn), for: .editingDidEndOnExit)
	}

	private lazy var clearButton = UIButton(type: .custom).then {
		$0.setImage(UIImage(named: "map-trip-content-caption-clear"), for: .normal)
		$0.isHidden = true
		$0.addTarget(self, action: #selector(handleClear), for: .touchUpInside)
	}

	// MARK: - Initialization

	init(activity: PagedActivity) {
		activityId = activity.id
		super.init(frame: .zero)
		configure(activity: activity)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		VStack(alignment: .leading, spacing: 0) {
			if showsTopDivider {
				separator
					.resizable()
					.frame(maxWidth: .infinity, minHeight: 1, maxHeight: 1)
					.padding(.bottom, 15)
			}
			HStack(alignment: .center, spacing: 8) {
				routeLabel
				Spacer()
				deleteButton.fixedSize()
			}
			.frame(maxWidth: .infinity)
			dateLabel
				.padding(.top, 5)
			HStack(alignment: .center, spacing: 8) {
				captionTitleLabel
				Spacer()
				countLabel
					.fixedSize(axis: .vertical)
			}
			.frame(maxWidth: .infinity)
			.padding(.top, 10)
			ZStack {
				inputBackgroundView.resizable()
				HStack(alignment: .center, spacing: 8) {
					textField.fixedSize(axis: .vertical)
					Spacer()
					clearButton.resizable().frame(width: 18, height: 18)
				}
				.padding(.horizontal, 10)
			}
			.frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
			.padding(.top, 8)
		}
		.frame(maxWidth: .infinity)
	}

	override var intrinsicContentSize: CGSize {
		sizeThatFits(UIView.layoutFittingExpandedSize)
	}

	// MARK: - Private

	private func configure(activity: PagedActivity) {
		let start = Self.placeText(activity.startPlace)
		let end = Self.placeText(activity.endPlace)
		routeLabel.text = "\(start) → \(end)"
		dateLabel.text = Self.dateText(startTime: activity.startTime, endTime: activity.endTime)
	}

	private static func placeText(_ place: String?) -> String {
		guard let place, !place.isEmpty else { return unknownPlace }
		return place
	}

	/// "Jun 21, 2026 · 3:30 PM – 5:05 PM"（endTime 缺失时省略区间尾）
	private static func dateText(startTime: Int?, endTime: Int?) -> String? {
		guard let startTime else { return nil }
		let startDate = Date(timeIntervalSince1970: TimeInterval(startTime))
		var text = DateFormatter.budMonthDayYear.string(from: startDate)
			+ " · "
			+ DateFormatter.budHourMinuteMeridiem.string(from: startDate)
		if let endTime {
			let endDate = Date(timeIntervalSince1970: TimeInterval(endTime))
			text += " – " + DateFormatter.budHourMinuteMeridiem.string(from: endDate)
		}
		return text
	}

	private func updateCaptionUI() {
		clearButton.isHidden = caption.isEmpty
		countLabel.text = "\(min(caption.count, Self.captionLimit))/\(Self.captionLimit)"
		setNeedsLayout()
	}

	// MARK: - Actions

	@objc private func handleDelete() {
		onDelete?()
	}

	@objc private func handleInputTap() {
		textField.becomeFirstResponder()
	}

	@objc private func handleEditingChanged() {
		// 超上限截断；输入法组字（marked text）期间跳过，避免拼音被误裁，组字落定后再截
		if textField.markedTextRange == nil,
			let text = textField.text, text.count > Self.captionLimit {
			textField.text = String(text.prefix(Self.captionLimit))
		}
		updateCaptionUI()
		onCaptionChanged?(caption)
	}

	@objc private func handleReturn() {
		textField.resignFirstResponder()
	}

	@objc private func handleClear() {
		textField.text = nil
		updateCaptionUI()
		onCaptionChanged?("")
	}
}
