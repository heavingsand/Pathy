//
//  MapViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import Combine
import SnapKit
import UIKit

/// Map 一级 Tab 页面：全屏浅色地图 + 个人热力轨迹叠加。
final class MapViewController: BUDViewController {

  // MARK: - Properties

  private let viewModel = HeatmapViewModel()
  private var cancellables = Set<AnyCancellable>()

  /// 是否已按全部轨迹取景（数据到达后仅取景一次）
  private var hasAppliedTracksCamera = false
  /// 离屏期间轨迹发生变化，进入页面并完成布局后再刷新镜头。
  private var needsTracksCameraRefresh = false
  /// 仅在页面已显示时执行镜头动画，避免离屏动画不生效。
  private var isMapVisible = false
  /// 当前气泡状态（nil = 隐藏），用于去重与选择显隐/切换动画
  private var bubbleState: MapStatusBubbleView.State?
  /// 加载结束后镜头变化的动画时长（慢速过渡）
  private static let loadedCameraDuration: TimeInterval = 1.5

  private lazy var mapView = HeatmapMapView()

  /// 顶部加载/失败状态气泡
  private lazy var statusBubbleView = MapStatusBubbleView().then {
    $0.isHidden = true
    $0.onTap = { [weak self] in self?.viewModel.retry() }
  }

  /// 重新取景全部轨迹按钮（胶囊：准星图标 + Recenter）
  private lazy var recenterButton: UIButton = {
    var config = UIButton.Configuration.plain()
    config.image = Self.resizedIcon(named: "home-map-focus", size: 15)
    config.title = "Recenter"
    config.imagePadding = 3
    config.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 9, bottom: 9, trailing: 9)
    config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attrs in
      var updated = attrs
      updated.font = .bud.medium(size: 12)
      updated.foregroundColor = UIColor(hexString: "#212121")
      return updated
    }
    let button = UIButton(configuration: config)
    button.backgroundColor = .white
    button.layer.cornerRadius = 10
    button.layer.shadowColor = UIColor.black.cgColor
    button.layer.shadowOpacity = 0.1
    button.layer.shadowRadius = 2
    button.layer.shadowOffset = CGSize(width: 0, height: 0)
    button.addTarget(self, action: #selector(handleRecenter), for: .touchUpInside)
    return button
  }()

  // MARK: - Life Cycle

  override func viewDidLoad() {
    super.viewDidLoad()
    commonInit()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    isMapVisible = true
    if needsTracksCameraRefresh {
      requestTracksCameraUpdate()
    } else {
      fitAllTripsIfNeeded()
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    isMapVisible = false
  }

  // MARK: - Setup

  private func commonInit() {
    addSubviews()
    layoutSubviews()
    configure()
  }

  private func addSubviews() {
    view.insertSubview(mapView, at: 0)
    view.addSubview(recenterButton)
    view.addSubview(statusBubbleView)
  }

  private func layoutSubviews() {
    mapView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }
    recenterButton.snp.makeConstraints { make in
      make.right.equalTo(safeAreaLayoutGuide).offset(-16)
      make.bottom.equalTo(safeAreaLayoutGuide).offset(-11)
    }

    // 顶部状态气泡：距安全区顶 20，水平居中
    statusBubbleView.snp.makeConstraints { make in
      make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(20)
      make.centerX.equalToSuperview()
    }
  }

  private func configure() {
    view.backgroundColor = .white
    // Map 为 tab 根页，不显示导航栏返回按钮
    navBar.setBackButtonHidden(true)
    mapView.onMapLoaded = { [weak self] in
      guard let self else { return }
      mapView.setTrips(viewModel.trips.map(\.segments))
      fitAllTripsIfNeeded()
    }
    bindViewModel()
    viewModel.load()
  }

  // MARK: - Bindings

  private func bindViewModel() {
    viewModel.$trips
      .receive(on: DispatchQueue.main)
      .sink { [weak self] trips in
        guard let self else { return }
        mapView.setTrips(trips.map(\.segments))
        // 页面可见时立即取景；离屏期间只记录刷新，进入页面完成布局后再执行。
        if hasAppliedTracksCamera {
          requestTracksCameraUpdate()
        }
        fitAllTripsIfNeeded()
      }
      .store(in: &cancellables)

    // loadState 驱动顶部气泡与取景时机
    viewModel.$loadState
      .receive(on: DispatchQueue.main)
      .sink { [weak self] loadState in
        guard let self else { return }
        applyStatus(loadState)
        // fetch 先赋 trips 再切 loadState，$trips 触发时还在 loading，
        // 取景全部轨迹的时机由 loadState 变化兜底驱动
        fitAllTripsIfNeeded()
      }
      .store(in: &cancellables)
  }

  /// 顶部气泡：loading→转圈，failed→红色常驻可重试，loaded→消失
  private func applyStatus(_ loadState: HeatmapViewModel.LoadState) {
    switch loadState {
    case .loading:
      setStatusBubble(.loading)
    case .failed:
      setStatusBubble(.failed)
    case .loaded:
      setStatusBubble(nil)
    }
  }

  /// 气泡显隐与状态切换（spring 动画）：nil = 隐藏
  private func setStatusBubble(_ state: MapStatusBubbleView.State?) {
    guard state != bubbleState else { return }
    bubbleState = state

    if let state {
      statusBubbleView.configure(state)
      if statusBubbleView.isHidden {
        // 入场：自上方滑入 + 回弹
        statusBubbleView.isHidden = false
        statusBubbleView.alpha = 0
        statusBubbleView.transform = CGAffineTransform(translationX: 0, y: -12)
          .scaledBy(x: 0.9, y: 0.9)
        UIView.animate(
          withDuration: 0.5, delay: 0,
          usingSpringWithDamping: 0.7, initialSpringVelocity: 0.5
        ) {
          self.statusBubbleView.alpha = 1
          self.statusBubbleView.transform = .identity
        }
      } else {
        // 状态切换：内容/宽度变化 spring 过渡（QuickLayout 对增删子视图自动淡入淡出）
        UIView.animate(
          withDuration: 0.5, delay: 0,
          usingSpringWithDamping: 0.7, initialSpringVelocity: 0
        ) {
          self.statusBubbleView.layoutIfNeeded()
          self.view.layoutIfNeeded()
        }
      }
    } else if !statusBubbleView.isHidden {
      // 退场：淡出并向上收起
      UIView.animate(
        withDuration: 0.25,
        animations: {
          self.statusBubbleView.alpha = 0
          self.statusBubbleView.transform = CGAffineTransform(translationX: 0, y: -12)
            .scaledBy(x: 0.9, y: 0.9)
        },
        completion: { _ in
          self.statusBubbleView.isHidden = true
          self.statusBubbleView.alpha = 1
          self.statusBubbleView.transform = .identity
        }
      )
    }
  }

  // MARK: - Camera

  /// 轨迹数据就绪后取景全部轨迹，仅自动执行一次。
  private func fitAllTripsIfNeeded() {
    guard !hasAppliedTracksCamera else { return }
    requestTracksCameraUpdate()
  }

  private func requestTracksCameraUpdate() {
    guard mapView.isMapLoaded, viewModel.loadState == .loaded else { return }
    guard viewModel.hasRecords else {
      needsTracksCameraRefresh = false
      return
    }
    guard isMapVisible else {
      needsTracksCameraRefresh = true
      return
    }

    needsTracksCameraRefresh = false
    hasAppliedTracksCamera = true
    mapView.fitAllTrips(animated: true, duration: Self.loadedCameraDuration)
  }

  // MARK: - Actions

  /// 复位到全部轨迹视野；无有效轨迹时保持当前镜头。
  @objc private func handleRecenter() {
    mapView.fitAllTrips(animated: true)
  }

  // MARK: - Helpers

  /// 等比缩放资源图到指定边长（居中），供胶囊按钮内小图标使用
  private static func resizedIcon(named name: String, size: CGFloat) -> UIImage? {
    guard let image = UIImage(named: name), image.size.width > 0, image.size.height > 0
    else { return UIImage(named: name) }
    let target = CGSize(width: size, height: size)
    return UIGraphicsImageRenderer(size: target).image { _ in
      let scale = min(size / image.size.width, size / image.size.height)
      let drawing = CGSize(width: image.size.width * scale, height: image.size.height * scale)
      image.draw(
        in: CGRect(
          x: (size - drawing.width) / 2,
          y: (size - drawing.height) / 2,
          width: drawing.width,
          height: drawing.height
        )
      )
    }.withRenderingMode(.alwaysOriginal)
  }
}
