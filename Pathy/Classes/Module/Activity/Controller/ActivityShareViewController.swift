//
//  ActivityShareViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/13.
//

import Photos
import SnapKit
import UIKit
import UniformTypeIdentifiers

/// 分享弹窗（系统 sheet，自适应内容高度）：
/// 多样式卡片轮播 + 页码指示器 + 拷贝/保存/更多
final class ActivityShareViewController: UIViewController {

	// MARK: - Properties

	private let viewModel: ActivityShareViewModel

	/// 地图快照的轨迹边距（按样式区分底部叠层预留空间）
	private static func snapshotPadding(for style: ActivityShareCardStyle) -> UIEdgeInsets {
		switch style {
		// 暗色地图卡：底部预留 header + 2×2 数据叠层
		case .darkMap:
			UIEdgeInsets(top: 10, left: 44, bottom: 167, right: 44)
		// 地图卡：底部预留 footer 与统计叠层
		default:
			UIEdgeInsets(top: 10, left: 44, bottom: 135, right: 44)
		}
	}

	private lazy var closeButton = UIButton(type: .system).then {
		$0.setImage(
			UIImage(named: "icon-nav-close")?.withRenderingMode(.alwaysOriginal), for: .normal
		)
		$0.addTarget(self, action: #selector(handleClose), for: .touchUpInside)
	}

	private let titleLabel = UILabel().then {
		$0.text = "Share your record"
		$0.font = .bud.heavy(size: 16)
		$0.textColor = UIColor(hexString: "#212121")
		$0.textAlignment = .center
	}

	private lazy var carouselView = ShareCardCarouselView(
		cardViews: ActivityShareCardStyle.allCases.map {
			ActivityShareCardView(style: $0, data: viewModel.cardData)
		}
	)

	private lazy var pageIndicatorView = OnboardingPageIndicatorView(
		numberOfPages: ActivityShareCardStyle.allCases.count
	)

	private let shareToLabel = UILabel().then {
		$0.text = "Share to"
		$0.font = .bud.heavy(size: 16)
		$0.textColor = UIColor(hexString: "#212121")
	}

	private lazy var copyButton = ShareActionButton(
		imageName: "activity-share-sheet-copy", caption: "Copy to Clipboard"
	).then { button in
		button.onTap = { [weak self] in self?.handleCopy() }
	}

	private lazy var saveButton = ShareActionButton(
		imageName: "activity-share-sheet-save", caption: "Save"
	).then { button in
		button.onTap = { [weak self] in self?.handleSave() }
	}

	private lazy var moreButton = ShareActionButton(
		imageName: "activity-share-sheet-more", caption: "More"
	).then { button in
		button.onTap = { [weak self] in self?.handleMore() }
	}

	/// 内容滚动区：高度不足（如 iPad sheet 上限）时可滚动，够高则禁止滚动
	private let scrollView = UIScrollView().then {
		$0.showsVerticalScrollIndicator = false
		$0.alwaysBounceVertical = false
	}

	private let contentView = UIView()

	/// 权限引导弹窗的包装控制器（关闭时置 nil）
	private weak var photoAccessPopupController: UIViewController?

	// MARK: - Initialization

	init(viewModel: ActivityShareViewModel) {
		self.viewModel = viewModel
		super.init(nibName: nil, bundle: nil)
		modalPresentationStyle = .pageSheet
		if let sheet = sheetPresentationController {
			sheet.prefersGrabberVisible = false
			sheet.preferredCornerRadius = 24
			sheet.detents = [.large()]
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	// MARK: - Lifecycle

	override func viewDidLoad() {
		super.viewDidLoad()
		commonInit()
		prepareMapSnapshots()
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		updateSheetHeightIfNeeded()
	}

	// MARK: - Setup

	private func commonInit() {
		addSubviews()
		layoutSubviews()
		configure()
	}

	private func addSubviews() {
		view.addSubview(scrollView)
		scrollView.addSubview(contentView)
		contentView.addSubview(closeButton)
		contentView.addSubview(titleLabel)
		contentView.addSubview(carouselView)
		contentView.addSubview(pageIndicatorView)
		contentView.addSubview(shareToLabel)
		contentView.addSubview(copyButton)
		contentView.addSubview(saveButton)
		contentView.addSubview(moreButton)
	}

	private func layoutSubviews() {
		scrollView.snp.makeConstraints { make in
			make.edges.equalToSuperview()
		}
		contentView.snp.makeConstraints { make in
			make.edges.equalTo(scrollView.contentLayoutGuide)
			make.width.equalTo(scrollView.frameLayoutGuide)
		}
		closeButton.snp.makeConstraints { make in
			make.leading.equalToSuperview().offset(14)
			make.centerY.equalTo(titleLabel)
			make.size.equalTo(30)
		}
		titleLabel.snp.makeConstraints { make in
			make.top.equalToSuperview().offset(24)
			make.centerX.equalToSuperview()
		}
		carouselView.snp.makeConstraints { make in
			make.top.equalTo(titleLabel.snp.bottom).offset(23)
			make.leading.trailing.equalToSuperview()
			make.height.equalTo(ActivityShareCardView.cardSize.height)
		}
		pageIndicatorView.snp.makeConstraints { make in
			make.top.equalTo(carouselView.snp.bottom).offset(43)
			make.centerX.equalToSuperview()
		}
		shareToLabel.snp.makeConstraints { make in
			make.top.equalTo(pageIndicatorView.snp.bottom).offset(37)
			make.leading.equalToSuperview().offset(20)
		}
		// 三按钮圆心间距 110（设计稿 x=50/160/270）
		saveButton.snp.makeConstraints { make in
			make.top.equalTo(shareToLabel.snp.bottom).offset(25)
			make.centerX.equalToSuperview()
		}
		copyButton.snp.makeConstraints { make in
			make.top.equalTo(saveButton)
			make.centerX.equalTo(saveButton).offset(-110)
		}
		moreButton.snp.makeConstraints { make in
			make.top.equalTo(saveButton)
			make.centerX.equalTo(saveButton).offset(110)
		}
		// 内容底边界定滚动区高度（按钮下方留边距）
		copyButton.snp.makeConstraints { make in
			make.bottom.equalToSuperview().inset(24)
		}
	}

	private func configure() {
		view.backgroundColor = .white
		carouselView.onPageChanged = { [weak self] page in
			self?.pageIndicatorView.currentPage = page
		}
	}

	// MARK: - Sheet Height

	private var appliedSheetHeight: CGFloat = 0

	/// 自适应内容高度：内容总高作为 detent 高度（超过系统上限时由系统钳制），
	/// 实际可视高度装得下内容则禁止滚动，否则允许滚动（如 iPad sheet 高度受限）
	private func updateSheetHeightIfNeeded() {
		let height = ceil(scrollView.contentSize.height)
		scrollView.isScrollEnabled = height > scrollView.bounds.height + 1
		guard height > 100, abs(height - appliedSheetHeight) > 0.5 else { return }
		appliedSheetHeight = height
		sheetPresentationController?.animateChanges { [weak self] in
			self?.sheetPresentationController?.detents = [
				.custom { context in min(height, context.maximumDetentValue) }
			]
		}
	}

	// MARK: - Map Snapshot

	/// 打开弹窗即生成所有地图底样式的快照，就绪后注入对应卡片
	private func prepareMapSnapshots() {
		for style in ActivityShareCardStyle.allCases where style.needsMapImage {
			viewModel.prepareMapImage(
				for: style,
				size: ActivityShareCardView.cardSize,
				edgePadding: Self.snapshotPadding(for: style)
			) { [weak self] image in
				self?.carouselView.cardView(at: style.rawValue)?.setMapImage(image)
			}
		}
	}

	// MARK: - Export

	/// 导出当前卡片为图片（去圆角、白底不透明，JPEG 用；3x 分辨率）
	private func exportCurrentCard() async -> UIImage? {
		guard let cardView = carouselView.currentCardView else { return nil }
		if cardView.style.needsMapImage {
			// 快照未就绪则等待（失败也继续导出，仅缺地图底）
			if viewModel.cachedMapImage(for: cardView.style) == nil {
				HUD.show()
				let image = await viewModel.awaitMapImage(
					for: cardView.style,
					size: ActivityShareCardView.cardSize,
					edgePadding: Self.snapshotPadding(for: cardView.style)
				)
				await HUD.dismiss()
				cardView.setMapImage(image)
				cardView.layoutIfNeeded()
			}
		}
		// 导出去圆角、补白底（JPEG 无透明通道，透明版式落到白底而非黑底）
		let originalCornerRadius = cardView.layer.cornerRadius
		let originalBackgroundColor = cardView.backgroundColor
		cardView.layer.cornerRadius = 0
		cardView.backgroundColor = .white
		defer {
			cardView.layer.cornerRadius = originalCornerRadius
			cardView.backgroundColor = originalBackgroundColor
		}
		let format = UIGraphicsImageRendererFormat()
		format.scale = 3
		format.opaque = true
		return UIGraphicsImageRenderer(bounds: cardView.bounds, format: format).image { context in
			cardView.layer.render(in: context.cgContext)
		}
	}

	/// 导出当前卡片为 JPEG 数据
	private func exportCurrentCardJPEGData() async -> Data? {
		await exportCurrentCard()?.jpegData(compressionQuality: 0.9)
	}

	// MARK: - Actions

	@objc private func handleClose() {
		dismiss(animated: true)
	}

	private func handleCopy() {
		Task { [weak self] in
			guard let self, let data = await exportCurrentCardJPEGData() else { return }
			UIPasteboard.general.setData(data, forPasteboardType: UTType.jpeg.identifier)
			HUD.showMessage("Copied to clipboard")
		}
	}

	private func handleSave() {
		Task { [weak self] in
			guard let self else { return }
			let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
			guard status == .authorized || status == .limited else {
				presentPhotoAccessPopup()
				return
			}
			guard let data = await exportCurrentCardJPEGData() else { return }
			do {
				try await PHPhotoLibrary.shared().performChanges {
					let request = PHAssetCreationRequest.forAsset()
					request.addResource(with: .photo, data: data, options: nil)
				}
				HUD.showMessage("Saved to Photos")
			} catch {
				BUDLog("Failed to save share image: \(error)")
				HUD.showError("Couldn't save. Try again.")
			}
		}
	}

	private func handleMore() {
		Task { [weak self] in
			guard let self, let data = await exportCurrentCardJPEGData() else { return }
			let fileURL = FileManager.default.temporaryDirectory
				.appendingPathComponent("Pathy Record.jpg")
			do {
				try data.write(to: fileURL)
			} catch {
				BUDLog("Failed to write share image: \(error)")
				return
			}
			let activityController = UIActivityViewController(
				activityItems: [fileURL], applicationActivities: nil
			)
			activityController.popoverPresentationController?.sourceView = moreButton
			present(activityController, animated: true)
		}
	}

	// MARK: - Photo Access Popup

	/// 相册权限被拒时的引导弹窗（Presentation/Popup 基建）
	private func presentPhotoAccessPopup() {
		guard photoAccessPopupController == nil else { return }
		let popupView = PhotoAccessPopupView()
		let popupController = presentation.presentPopup(popupView)
		popupView.onLater = { [weak self, weak popupController] in
			popupController?.dismiss(animated: true)
			self?.photoAccessPopupController = nil
		}
		popupView.onGoToSettings = { [weak self, weak popupController] in
			popupController?.dismiss(animated: true)
			self?.photoAccessPopupController = nil
			guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
			UIApplication.shared.open(url)
		}
		photoAccessPopupController = popupController
	}
}
