//
//  ActivityShareCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import UIKit

/// 分享卡片：单类五种版式（样式见 ActivityShareCardStyle），
/// 卡片自身透明底（棋盘格底图在轮播 cell 中、导出时不包含），地图样式为图片全铺底
@QuickLayout
final class ActivityShareCardView: UIView {

	// MARK: - Properties

	/// 卡片设计尺寸
	static let cardSize = CGSize(width: 266, height: 347)

	let style: ActivityShareCardStyle

	// MARK: 通用

	private let footerView = ShareCardFooterView()

	private lazy var bigTitleLabel = UILabel().then {
		$0.text = "Pathy"
		$0.font = .bud.black(size: 22)
		$0.textColor = .white
	}

	private lazy var trackPathView = TrackPathView()

	private lazy var statsView: ShareCardStatsView = {
		switch style {
		case .thumbsUp:
			ShareCardStatsView(items: statsItems, axis: .vertical)
		case .combined:
			ShareCardStatsView(items: statsItems, axis: .vertical, alignment: .center)
		case .trajectory, .stats, .map:
			ShareCardStatsView(items: statsItems, axis: .horizontal)
		}
	}()

	private let statsItems: [ShareCardStatsView.Item]

	private lazy var nameLogoView = UIImageView(
		image: UIImage(named: "activity-share-sheet-name-logo")
	).then {
		$0.contentMode = .scaleAspectFit
	}

	private lazy var thumbsUpView = UIImageView(
		image: UIImage(named: "activity-share-sheet-thumbs-up")
	).then {
		$0.contentMode = .scaleAspectFit
	}

	// MARK: 地图样式

	private lazy var mapImageView = UIImageView().then {
		$0.contentMode = .scaleAspectFill
		$0.clipsToBounds = true
	}

	private lazy var mapLoadingIndicator = UIActivityIndicatorView(style: .medium).then {
		$0.color = .white
		$0.hidesWhenStopped = true
	}

	private var isMapImageReady = false

	// MARK: - Initialization

	init(style: ActivityShareCardStyle, data: ShareCardData) {
		self.style = style
		statsItems = [
			.init(caption: "Distance", value: data.distance),
			.init(caption: "Time", value: data.duration),
			.init(caption: "Average Speed", value: data.averageSpeed),
		]
		super.init(frame: CGRect(origin: .zero, size: Self.cardSize))
		commonInit()
		if style == .trajectory || style == .combined {
			trackPathView.configure(segments: data.segments)
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	private func commonInit() {
		backgroundColor = .clear
		layer.cornerRadius = 24
		layer.masksToBounds = true
		// 地图样式底部有黑色渐变蒙层，叠层文字保持白色
		if style == .map {
			mapLoadingIndicator.startAnimating()
		}
	}

	// MARK: - Layout

	var body: Layout {
		switch style {
		case .trajectory: trajectoryBody
		case .stats: statsBody
		case .thumbsUp: thumbsUpBody
		case .combined: combinedBody
		case .map: mapBody
		}
	}

	/// 样式一：大轨迹 + 大标题
	private var trajectoryBody: Layout {
		VStack(spacing: 0) {
			Spacer(31)
			trackPathView.resizable().frame(width: 114, height: 175)
			Spacer(29)
			bigTitleLabel
			Spacer()
			footerView
		}
		.padding(.horizontal, 10)
		.padding(.bottom, 11)
	}

	/// 样式二：头部 logo + 横向统计
	private var statsBody: Layout {
		VStack(alignment: .leading, spacing: 0) {
			Spacer(86)
			HStack(spacing: 10) {
				nameLogoView.resizable().frame(width: 30, height: 30)
				bigTitleLabel
			}
			Spacer(20)
			statsView
			Spacer()
			footerView
		}
		.padding(.horizontal, 12)
		.padding(.bottom, 11)
	}

	/// 样式三：点赞图形 + 纵向统计
	private var thumbsUpBody: Layout {
		VStack(spacing: 0) {
			Spacer()
			HStack(alignment: .center, spacing: 24) {
				thumbsUpView.resizable().frame(width: 101, height: 100)
				VStack(alignment: .leading, spacing: 14) {
					bigTitleLabel
					statsView
				}
			}
			Spacer()
			footerView
		}
		.padding(.horizontal, 12)
		.padding(.bottom, 11)
	}

	/// 样式四：统计 + 小轨迹组合
	private var combinedBody: Layout {
		VStack(spacing: 0) {
			Spacer(20)
			statsView
			Spacer(17)
			trackPathView
				.resizable()
				.frame(maxWidth: .infinity, maxHeight: .infinity)
			Spacer(10)
			bigTitleLabel
				.fixedSize(axis: .vertical)
			Spacer(10)
			footerView
		}
		.padding(.horizontal, 12)
		.padding(.bottom, 11)
	}

	/// 样式五：地图快照全铺底 + 叠层信息
	private var mapBody: Layout {
		ZStack {
			mapImageView.resizable().frame(
				width: Self.cardSize.width, height: Self.cardSize.height
			)
			if !isMapImageReady {
				mapLoadingIndicator
			}
			VStack(alignment: .leading, spacing: 0) {
				Spacer()
				HStack(spacing: 8) {
					nameLogoView.resizable().frame(width: 36, height: 36)
					bigTitleLabel
				}
				Spacer(12)
				statsView
				Spacer(18)
				footerView
			}
			.padding(.horizontal, 12)
			.padding(.bottom, 11)
			.frame(width: Self.cardSize.width, height: Self.cardSize.height)
		}
	}

	override var intrinsicContentSize: CGSize {
		Self.cardSize
	}

	// MARK: - Public

	/// 注入地图快照（样式五）
	func setMapImage(_ image: UIImage?) {
		guard style == .map else { return }
		isMapImageReady = image != nil
		mapImageView.image = image
		if isMapImageReady {
			mapLoadingIndicator.stopAnimating()
		}
		setNeedsLayout()
	}
}
