//
//  ActivityShareCardView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import UIKit

/// 分享卡片：单类多版式（样式见 ActivityShareCardStyle），
/// 深色版式为渐变/地图铺底，旧版式卡片自身透明底（棋盘格底图在轮播 cell 中、导出时不包含）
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
		case .darkStats, .darkTrack, .darkSpeed:
			ShareCardStatsView(items: statsItems, axis: .grid, rowSpacing: 35)
		case .darkMap:
			ShareCardStatsView(
				items: statsItems,
				axis: .grid,
				rowSpacing: 35,
				rowSeparatorColor: UIColor(hexString: "#D9D9D9").withAlphaComponent(0.3)
			)
		}
	}()

	private let statsItems: [ShareCardStatsView.Item]

	// MARK: 深色版式（darkStats / darkTrack / darkMap / darkSpeed）

	private lazy var backgroundGradientView = GradientView(
		colors: [
			UIColor(hexString: "#3F3F3F"),
			UIColor(hexString: "#363645"),
			UIColor(hexString: "#2D2D4F"),
			UIColor(hexString: "#0D0A0A"),
		],
		// 设计稿 140.66° 渐变（终点沿方向延伸至 109% 色标）
		direction: .custom(start: CGPoint(x: -0.02, y: 0.02), end: CGPoint(x: 1.11, y: 1.07)),
		locations: [0.014, 0.275, 0.514, 1.0]
	)

	private lazy var appLogoView = UIImageView(image: UIImage(named: "app-logo")).then {
		$0.contentMode = .scaleAspectFit
	}

	private lazy var darkTitleLabel = UILabel().then {
		$0.text = "Pathy"
		$0.font = .bud.black(size: 20)
		$0.textColor = .white
	}

	private lazy var speedChartView = SpeedChartView()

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
		var items: [ShareCardStatsView.Item] = [
			.init(caption: "Distance", value: data.distance),
			.init(caption: "Time", value: data.duration),
			.init(caption: "Average Speed", value: data.averageSpeed),
		]
		// 深色版式为 2×2 网格，补第四格 Top Speed
		switch style {
		case .darkStats, .darkTrack, .darkMap, .darkSpeed:
			items.append(.init(caption: "Top Speed", value: data.topSpeed))
		default:
			break
		}
		statsItems = items
		super.init(frame: CGRect(origin: .zero, size: Self.cardSize))
		commonInit()
		if style == .trajectory || style == .combined || style == .darkTrack {
			trackPathView.configure(segments: data.segments)
		}
		if style == .darkSpeed {
			speedChartView.configure(
				.init(samples: data.speedCurve, topSpeed: data.topSpeedValue, unit: data.speedUnit)
			)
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
		if style.needsMapImage {
			mapLoadingIndicator.startAnimating()
		}
	}

	// MARK: - Layout

	var body: Layout {
		switch style {
		case .darkStats: darkStatsBody
		case .darkTrack: darkTrackBody
		case .darkMap: darkMapBody
		case .darkSpeed: darkSpeedBody
		case .trajectory: trajectoryBody
		case .stats: statsBody
		case .thumbsUp: thumbsUpBody
		case .combined: combinedBody
		case .map: mapBody
		}
	}

	// MARK: 深色版式布局

	/// 深色版式共用 header：app logo + "Pathy"
	private var darkHeaderLayout: Layout {
		HStack(spacing: 6) {
			appLogoView.resizable().frame(width: 27, height: 27)
			darkTitleLabel
		}
	}

	/// 深色版式共用 2×2 数据区（横向撑满，列中心约在 25% / 75%）
	private var darkStatsLayout: Layout {
		statsView
			.resizable(axis: .horizontal)
			.frame(maxWidth: .infinity)
			.padding(.horizontal, 21)
	}

	/// 样式 A：深色渐变 + 居中 header + 2×2 数据
	private var darkStatsBody: Layout {
		ZStack {
			backgroundGradientView.resizable().frame(
				width: Self.cardSize.width, height: Self.cardSize.height
			)
			VStack(spacing: 0) {
				Spacer(67)
				darkHeaderLayout
				Spacer(50)
				darkStatsLayout
				Spacer()
			}
			.frame(width: Self.cardSize.width, height: Self.cardSize.height)
		}
	}

	/// 样式 B：深色渐变 + 2×2 数据 + 下半区居中轨迹
	private var darkTrackBody: Layout {
		ZStack {
			backgroundGradientView.resizable().frame(
				width: Self.cardSize.width, height: Self.cardSize.height
			)
			VStack(spacing: 0) {
				Spacer(26)
				darkHeaderLayout
				Spacer(20)
				darkStatsLayout
				Spacer(26)
				trackPathView
					.resizable()
					.frame(maxWidth: .infinity, maxHeight: .infinity)
					.padding(.horizontal, 60)
				Spacer(36)
			}
			.frame(width: Self.cardSize.width, height: Self.cardSize.height)
		}
	}

	/// 样式 C：地图快照全铺底 + 左对齐 header + 2×2 数据（含行间分隔线）
	private var darkMapBody: Layout {
		ZStack {
			mapImageView.resizable().frame(
				width: Self.cardSize.width, height: Self.cardSize.height
			)
			if !isMapImageReady {
				mapLoadingIndicator
			}
			VStack(alignment: .leading, spacing: 0) {
				Spacer()
				darkHeaderLayout
					.padding(.leading, 10)
				Spacer(10)
				darkStatsLayout
				Spacer(26)
			}
			.frame(width: Self.cardSize.width, height: Self.cardSize.height)
		}
	}

	/// 样式 D：深色渐变 + 2×2 数据 + 底部速度面积图
	private var darkSpeedBody: Layout {
		ZStack {
			backgroundGradientView.resizable().frame(
				width: Self.cardSize.width, height: Self.cardSize.height
			)
			VStack(spacing: 0) {
				Spacer(26)
				darkHeaderLayout
				Spacer(20)
				darkStatsLayout
				Spacer()
				HStack(spacing: 0) {
					speedChartView.fixedSize()
					Spacer()
				}
				.padding(.leading, 21)
				Spacer(27)
			}
			.frame(width: Self.cardSize.width, height: Self.cardSize.height)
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

	/// 注入地图快照（地图底版式：darkMap / map）
	func setMapImage(_ image: UIImage?) {
		guard style.needsMapImage else { return }
		isMapImageReady = image != nil
		mapImageView.image = image
		if isMapImageReady {
			mapLoadingIndicator.stopAnimating()
		}
		setNeedsLayout()
	}
}
