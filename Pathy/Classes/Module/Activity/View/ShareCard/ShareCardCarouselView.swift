//
//  ShareCardCarouselView.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import QuickLayout
import SnapKit
import UIKit

// MARK: - ShareCardPageView

/// 轮播单页：棋盘格底图（仅预览展示，导出不包含）+ 分享卡片
@QuickLayout
final class ShareCardPageView: UIView {

	// MARK: - Properties

	let cardView: ActivityShareCardView

	/// 棋盘格底图：透明区域示意，导出时不参与渲染
	private let backgroundImageView = UIImageView(
		image: UIImage(named: "activity-share-sheet-image-bg")
	).then {
		$0.contentMode = .scaleAspectFill
		$0.layer.cornerRadius = 24
		$0.layer.masksToBounds = true
	}

	// MARK: - Initialization

	init(cardView: ActivityShareCardView) {
		self.cardView = cardView
		super.init(frame: .zero)
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Layout

	var body: Layout {
		ZStack {
			if cardView.style != .map {
				backgroundImageView.resizable().frame(
					width: ActivityShareCardView.cardSize.width,
					height: ActivityShareCardView.cardSize.height
				)
			}
			cardView.resizable().frame(
				width: ActivityShareCardView.cardSize.width,
				height: ActivityShareCardView.cardSize.height
			)
		}
	}
}

// MARK: - ShareCardCarouselView

/// 分享卡片轮播：居中分页、两侧露出相邻卡片边缘
final class ShareCardCarouselView: UIView {

	// MARK: - Properties

	/// 页码变化回调（滚动停止后触发）
	var onPageChanged: ((Int) -> Void)?

	private(set) var currentPage: Int = 0 {
		didSet {
			guard currentPage != oldValue else { return }
			onPageChanged?(currentPage)
		}
	}

	private let pageViews: [ShareCardPageView]

	/// 卡片间距（分页步长 = 卡宽 + 间距）
	private static let pageSpacing: CGFloat = 20

	/// 分页滚动区：宽度仅为一页步长，配合 clipsToBounds = false 露出两侧卡片
	private let scrollView = UIScrollView().then {
		$0.isPagingEnabled = true
		$0.clipsToBounds = false
		$0.showsHorizontalScrollIndicator = false
		$0.contentInsetAdjustmentBehavior = .never
	}

	private let contentStackView = UIStackView().then {
		$0.axis = .horizontal
		$0.alignment = .center
	}

	// MARK: - Initialization

	init(cardViews: [ActivityShareCardView]) {
		pageViews = cardViews.map { ShareCardPageView(cardView: $0) }
		super.init(frame: .zero)
		commonInit()
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	private func commonInit() {
		addSubviews()
		setupConstraints()
		configure()
	}

	private func addSubviews() {
		addSubview(scrollView)
		scrollView.addSubview(contentStackView)
		pageViews.forEach { contentStackView.addArrangedSubview($0) }
	}

	private func setupConstraints() {
		let pageStep = ActivityShareCardView.cardSize.width + Self.pageSpacing
		scrollView.snp.makeConstraints { make in
			make.centerX.equalToSuperview()
			make.top.bottom.equalToSuperview()
			make.width.equalTo(pageStep)
			make.height.equalTo(ActivityShareCardView.cardSize.height)
		}
		contentStackView.snp.makeConstraints { make in
			make.edges.equalTo(scrollView.contentLayoutGuide)
			make.height.equalTo(scrollView.frameLayoutGuide)
		}
		pageViews.forEach { page in
			page.snp.makeConstraints { make in
				make.width.equalTo(pageStep)
			}
		}
	}

	private func configure() {
		scrollView.delegate = self
	}

	// MARK: - Public

	func cardView(at index: Int) -> ActivityShareCardView? {
		guard pageViews.indices.contains(index) else { return nil }
		return pageViews[index].cardView
	}

	var currentCardView: ActivityShareCardView? {
		cardView(at: currentPage)
	}

	// MARK: - Touch Forwarding

	/// 露出的相邻卡片在 scrollView frame 之外，把整个轮播区域的触摸都交给 scrollView
	override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
		guard let view = super.hitTest(point, with: event) else { return nil }
		return view === self ? scrollView : view
	}
}

// MARK: - UIScrollViewDelegate

extension ShareCardCarouselView: UIScrollViewDelegate {

	func scrollViewDidScroll(_ scrollView: UIScrollView) {
		let pageStep = ActivityShareCardView.cardSize.width + Self.pageSpacing
		guard pageStep > 0 else { return }
		let page = Int((scrollView.contentOffset.x / pageStep).rounded())
		currentPage = min(max(page, 0), pageViews.count - 1)
	}
}
