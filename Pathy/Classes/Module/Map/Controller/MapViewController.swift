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

/// Map 一级 Tab 页面：全屏浅色地图 + 个人热力轨迹叠加，常驻用户位置点（含 heading），
/// 按定位权限/记录有无处理默认视野与空状态。
final class MapViewController: BUDViewController {

  // MARK: - Properties

  private let viewModel = HeatmapViewModel()
  private var cancellables = Set<AnyCancellable>()

  /// 是否已应用过默认视野（避免每次位置更新都重置相机）
  private var hasAppliedInitialCamera = false
  /// 是否已按全部轨迹取景（数据到达后仅取景一次）
  private var hasAppliedTracksCamera = false
  /// 是否已应用过设备地区国家级过渡视野（无定位/轨迹锚点期间仅落一次）
  private var hasAppliedRegionFallbackCamera = false
  /// 首次取景后轨迹数据发生过变更（activity 增删），下次进入页面时重新取景
  private var needsTracksCameraRefreshOnAppear = false
  /// 上一次是否已授权（用于识别「设置里开启定位」的权限跃迁）
  private var wasAuthorized = false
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

  /// 回到当前位置按钮（胶囊：准星图标 + Recenter；仅已授权可见）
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

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    startLocationIfAuthorized()
    // 离屏期间轨迹发生过增删：重新取景到最新的全部轨迹
    if needsTracksCameraRefreshOnAppear {
      needsTracksCameraRefreshOnAppear = false
      hasAppliedTracksCamera = false
      applyDefaultCamera(animated: true)
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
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
      applyDefaultCamera()
    }
    bindLocation()
    bindViewModel()
    observeForeground()
    viewModel.load()
  }

  // MARK: - Bindings

  private func bindLocation() {
    let manager = LocationManager.shared

    manager.$authorizationStatus
      .receive(on: DispatchQueue.main)
      .sink { [weak self] status in
        self?.handleAuthorizationChange(status)
      }
      .store(in: &cancellables)

    manager.$currentLocation
      .receive(on: DispatchQueue.main)
      .sink { [weak self] location in
        guard let self, let location else { return }
        guard LocationManager.shared.authorizationStatus.isAuthorized else { return }
        mapView.updateUserLocation(location.coordinate)
        applyDefaultCamera()
      }
      .store(in: &cancellables)

    manager.$currentHeading
      .receive(on: DispatchQueue.main)
      .sink { [weak self] heading in
        guard let self, let heading else { return }
        mapView.updateUserHeading(heading)
      }
      .store(in: &cancellables)
  }

  private func bindViewModel() {
    viewModel.$trips
      .receive(on: DispatchQueue.main)
      .sink { [weak self] trips in
        guard let self else { return }
        mapView.setTrips(trips.map(\.segments))
        // 首次取景完成后轨迹再变（activity 增删的静默刷新）：下次进入页面重新取景
        if hasAppliedTracksCamera {
          needsTracksCameraRefreshOnAppear = true
        }
        applyDefaultCamera()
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
        applyDefaultCamera()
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

  private func observeForeground() {
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleDidBecomeActive),
      name: UIApplication.didBecomeActiveNotification,
      object: nil
    )
  }

  // MARK: - Permission

  private func startLocationIfAuthorized() {
    // 无权限不弹权限（权限收敛在「+」记录流程）
    guard LocationManager.shared.authorizationStatus.isAuthorized else { return }
    LocationManager.shared.startUpdatingCurrentLocation()
  }

  /// 仅处理 UI 与相机，不在此调用 LocationManager 的启停：
  /// startUpdatingCurrentLocation 内部会重设 authorizationStatus，@Published 再次触发本 sink，
  /// 若在此启动定位会形成无限递归（日志刷屏 Started updating current location）。定位启停放在生命周期里。
  private func handleAuthorizationChange(_ status: LocationAuthorizationStatus) {
    let isAuthorized = status.isAuthorized
    mapView.setUserLocationVisible(isAuthorized)
    // Recenter 按钮无权限时也显示：点击仍可取景全部轨迹（无轨迹且无定位则无操作）

    // 权限从无到有（如设置里开启后回前台）：按有权限口径重定位相机
    if isAuthorized, !wasAuthorized {
      hasAppliedInitialCamera = false
      applyDefaultCamera(animated: true)
    }
    wasAuthorized = isAuthorized
  }

  @objc private func handleDidBecomeActive() {
    guard view.window != nil else { return }
    // 回前台重查权限（3c）：授权变化由 CLLocationManager 驱动 $authorizationStatus 更新 UI/相机；
    // 这里负责在有权限时（重新）开启定位
    startLocationIfAuthorized()
  }

  // MARK: - Camera

  /// 应用默认视野：
  /// - 轨迹数据就绪且有轨迹 → 取景全部轨迹（水平跨度 ≤ 屏宽-60，安全区内居中），仅一次；
  /// - 数据未就绪 → 街道级视野居中当前位置（无权限时居中最近 trip 终点），仅一次
  private func applyDefaultCamera(animated: Bool = false) {
    guard mapView.isMapLoaded else { return }

    // 数据到达且有轨迹：取景全部轨迹（已有初始视野时动画过渡，否则直接落位）；
    // 无定位权限时以最近一条 trip 终点为中心（2a 口径）
    if viewModel.loadState == .loaded, viewModel.hasRecords {
      guard !hasAppliedTracksCamera else { return }
      hasAppliedTracksCamera = true
      mapView.fitAllTrips(
        fallbackCenter: viewModel.recentTripEndpoint,
        animated: true,
        duration: Self.loadedCameraDuration
      )
      return
    }
    guard !hasAppliedTracksCamera, !hasAppliedInitialCamera else { return }

    if LocationManager.shared.authorizationStatus.isAuthorized,
      let coordinate = LocationManager.shared.currentLocation?.coordinate {
      // 已授权且有定位：街道级居中当前位置
      mapView.center(on: coordinate, zoom: HeatmapMapView.streetZoom, animated: animated)
      hasAppliedInitialCamera = true
    } else if let endpoint = viewModel.recentTripEndpoint {
      // 无权限但有记录：街道级居中最近一条 trip 终点
      mapView.center(on: endpoint, zoom: HeatmapMapView.streetZoom, animated: false)
      hasAppliedInitialCamera = true
    } else if !hasAppliedRegionFallbackCamera, viewModel.loadState != .loading {
      // 仅在加载结束（成功但空数据 / 失败）且无任何定位/轨迹锚点时，
      // 才落设备地区国家级兜底视野；加载中保持初始相机不动。
      // 不标记 hasAppliedInitialCamera，定位/轨迹就绪后仍会接管
      hasAppliedRegionFallbackCamera = true
      mapView.centerOnDeviceRegion(animated: true, duration: Self.loadedCameraDuration)
    }
  }

  // MARK: - Actions

  /// 复位回默认视野：有轨迹 → 全轨迹取景；无轨迹有定位 → 当前位置；
  /// 无定位且无轨迹 → 设备地区（Locale.current.region）对应国家级视野
  @objc private func handleRecenter() {
    if viewModel.hasRecords {
      // 取景全部轨迹：用户位置（无权限时最近 trip 终点）居中，bearing/pitch 回正
      mapView.fitAllTrips(fallbackCenter: viewModel.recentTripEndpoint, animated: true)
    } else if let coordinate = LocationManager.shared.currentLocation?.coordinate {
      mapView.center(on: coordinate, animated: true)
    } else {
      mapView.centerOnDeviceRegion(animated: true)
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
