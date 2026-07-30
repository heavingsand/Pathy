//
//  MapViewController.swift
//  Pathy
//
//  Created by liujie on 2026/7/22.
//

import Combine
import CoreLocation
import SnapKit
import UIKit

/// Map 一级 Tab 页面：全屏浅色地图 + 个人热力轨迹叠加。
/// 加载期以用户位置为街道级镜头，拿不到位置且无轨迹时整屏置灰。
final class MapViewController: BUDViewController {

  // MARK: - Properties

  private let viewModel = HeatmapViewModel()
  private var cancellables = Set<AnyCancellable>()

  private var userCoordinate: CLLocationCoordinate2D?
  /// 加载期的用户位置镜头只落一次，避免连续定位更新反复拉镜头
  private var hasAppliedLoadingCamera = false
  /// 灰底是否已揭开：首次进入要等镜头动画结束才揭，之后由状态直接驱动
  private var hasRevealedCover = false

  /// 是否已按最新轨迹取景（数据到达后仅取景一次）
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

  /// 没有用户位置也没有轨迹可展示时的整屏灰底：不透明并拦住地图手势。
  /// 默认可见——进控制器时位置与轨迹都还没到，先盖住，避免闪一下设备地区的底图。
  private lazy var grayCoverView = UIView().then {
    $0.backgroundColor = UIColor(hexString: "#AFAFAF")
  }

  /// 顶部加载/失败状态气泡
  private lazy var statusBubbleView = MapStatusBubbleView().then {
    $0.isHidden = true
    $0.onTap = { [weak self] in self?.viewModel.retry() }
  }

  /// 重新取景按钮（胶囊：准星图标 + Recenter）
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
    startLocationUpdates()
    updateCoverAndRecenter()
    if needsTracksCameraRefresh {
      requestTracksCameraUpdate()
    } else {
      fitLatestTripIfNeeded()
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    isMapVisible = false
    LocationManager.shared.stopUpdatingCurrentLocation()
  }

  // MARK: - Setup

  private func commonInit() {
    addSubviews()
    layoutSubviews()
    configure()
  }

  private func addSubviews() {
    view.insertSubview(mapView, at: 0)
    // 灰底压在地图之上、气泡与按钮之下
    view.insertSubview(grayCoverView, aboveSubview: mapView)
    view.addSubview(recenterButton)
    view.addSubview(statusBubbleView)
  }

  private func layoutSubviews() {
    mapView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }
    grayCoverView.snp.makeConstraints { make in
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
      applyLoadingCameraIfNeeded()
      fitLatestTripIfNeeded()
    }
    // 灰底默认可见，同步一次 Recenter 的初始显隐
    updateCoverAndRecenter()
    bindLocation()
    bindViewModel()
    // Map 页首次进入主动申请一次定位权限（加载期镜头依赖用户位置）
    if LocationManager.shared.authorizationStatus == .notDetermined {
      LocationManager.shared.requestAuthorization()
    }
    viewModel.load()
  }

  // MARK: - Bindings

  private func bindViewModel() {
    viewModel.$trips
      .receive(on: DispatchQueue.main)
      .sink { [weak self] trips in
        guard let self else { return }
        mapView.setTrips(trips.map(\.segments))
        updateCoverAndRecenter()
        // 页面可见时立即取景；离屏期间只记录刷新，进入页面完成布局后再执行。
        if hasAppliedTracksCamera {
          requestTracksCameraUpdate()
        }
        fitLatestTripIfNeeded()
      }
      .store(in: &cancellables)

    // loadState 驱动顶部气泡与取景时机
    viewModel.$loadState
      .receive(on: DispatchQueue.main)
      .sink { [weak self] loadState in
        guard let self else { return }
        applyStatus(loadState)
        updateCoverAndRecenter()
        // fetch 先赋 trips 再切 loadState，$trips 触发时还在 loading，
        // 取景最新轨迹的时机由 loadState 变化兜底驱动
        fitLatestTripIfNeeded()
      }
      .store(in: &cancellables)
  }

  /// 定位绑定：仅更新坐标与镜头，不在 sink 内启停定位
  /// （`startUpdatingCurrentLocation` 内部会重设 `authorizationStatus`，在此调用会递归触发 sink）
  private func bindLocation() {
    LocationManager.shared.$currentLocation
      .compactMap { $0?.coordinate }
      .receive(on: DispatchQueue.main)
      .sink { [weak self] coordinate in
        self?.applyUserCoordinate(coordinate)
      }
      .store(in: &cancellables)
  }

  // MARK: - Location

  /// 无权限时调用也安全：仅置位「需要定位」，用户在系统弹窗授权后由
  /// `LocationManager` 的授权回调自动开始更新。
  private func startLocationUpdates() {
    let manager = LocationManager.shared
    manager.startUpdatingCurrentLocation()
    if let coordinate = manager.currentLocation?.coordinate {
      applyUserCoordinate(coordinate)
    }
  }

  private func applyUserCoordinate(_ coordinate: CLLocationCoordinate2D) {
    userCoordinate = coordinate
    applyLoadingCameraIfNeeded()
    updateCoverAndRecenter()
  }

  /// 灰底与 Recenter 按钮：既没有用户位置又没有轨迹时整屏置灰，此时不给 Recenter。
  /// 有定位或轨迹（任一）时才具备揭开条件，但首次进入的实际揭开时机由
  /// `revealCoverAfterCamera()` 在镜头动画结束后触发，避免露出中途镜头。
  private func updateCoverAndRecenter() {
    // 有定位或有轨迹才算「有东西可看」，否则退回盖着的状态
    let hasContent = userCoordinate != nil || viewModel.hasRecords
    if !hasContent {
      hasRevealedCover = false
    }
    // 具备揭开条件但镜头动画还没结束时，灰底与 Recenter 一并继续压着
    let coverUp = !hasContent || !hasRevealedCover
    setCoverHidden(!coverUp)
    recenterButton.isHidden = coverUp
  }

  /// 镜头动画结束后揭开灰底（仅首次有效）
  private func revealCoverAfterCamera() {
    guard !hasRevealedCover else { return }
    hasRevealedCover = true
    updateCoverAndRecenter()
    // 灰底与加载气泡同一帧开始退场
    hideStatusBubbleIfReady()
  }

  private func setCoverHidden(_ hidden: Bool) {
    guard grayCoverView.isHidden != hidden else { return }
    if hidden {
      UIView.animate(
        withDuration: 0.25,
        animations: { self.grayCoverView.alpha = 0 },
        completion: { _ in
          self.grayCoverView.isHidden = true
          self.grayCoverView.alpha = 1
        }
      )
    } else {
      grayCoverView.alpha = 0
      grayCoverView.isHidden = false
      UIView.animate(withDuration: 0.25) { self.grayCoverView.alpha = 1 }
    }
  }

  /// 顶部气泡：loading→转圈，failed→红色常驻可重试，loaded→消失
  private func applyStatus(_ loadState: HeatmapViewModel.LoadState) {
    switch loadState {
    case .loading:
      setStatusBubble(.loading)
    case .failed:
      setStatusBubble(.failed)
    case .loaded:
      hideStatusBubbleIfReady()
    }
  }

  /// 加载完成后隐藏气泡；首次进入若灰底还在等镜头动画，则留到揭底时与灰底同步消失。
  /// 没有任何内容可展示（灰底常驻）时不必等，加载已结束就收掉转圈。
  private func hideStatusBubbleIfReady() {
    guard viewModel.loadState == .loaded else { return }
    let hasContent = userCoordinate != nil || viewModel.hasRecords
    guard hasRevealedCover || !hasContent else { return }
    setStatusBubble(nil)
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

  /// 加载期镜头：以用户位置为中心的街道级视野，仅在轨迹镜头之前落一次。
  private func applyLoadingCameraIfNeeded() {
    guard mapView.isMapLoaded,
      !hasAppliedLoadingCamera,
      !hasAppliedTracksCamera,
      let userCoordinate
    else { return }
    hasAppliedLoadingCamera = true
    mapView.center(
      on: userCoordinate,
      zoom: HeatmapMapView.streetZoom,
      animated: true
    ) { [weak self] in
      self?.revealCoverAfterCamera()
    }
  }

  /// 轨迹数据就绪后取景最新一次轨迹，仅自动执行一次。
  private func fitLatestTripIfNeeded() {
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
    mapView.fitLatestTrip(animated: true, duration: Self.loadedCameraDuration) { [weak self] in
      self?.revealCoverAfterCamera()
    }
  }

  // MARK: - Actions

  /// 复位：有轨迹→最新一次轨迹视野；无轨迹→加载期的用户位置视野；两者皆无时保持当前镜头。
  @objc private func handleRecenter() {
    if viewModel.hasRecords {
      mapView.fitLatestTrip(animated: true)
    } else if let userCoordinate {
      mapView.center(on: userCoordinate, zoom: HeatmapMapView.streetZoom, animated: true)
    }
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
