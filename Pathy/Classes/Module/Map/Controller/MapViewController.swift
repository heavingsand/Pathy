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
  /// 灰底是否已揭开：要等首屏镜头落定才揭，避免露出中途镜头
  private var hasRevealedCover = false
  /// 首屏镜头是否已落定（只落一次，落定后揭开灰底）
  private var hasAppliedInitialCamera = false
  /// 当前气泡状态（nil = 隐藏），用于去重与选择显隐/切换动画
  private var bubbleState: MapStatusBubbleView.State?
  /// 切档后待执行的重新取景（等新档位轨迹渲染落地后触发）
  private var pendingRecenterForRangeSwitch = false
  /// 是否存在未完成的视频任务（进度条的业务显示条件）
  private var isProgressBarNeeded = false
  /// 进度条当前是否已展示（去重显隐动画）
  private var isProgressBarShown = false
  /// Create video 底部约束：无进度条时贴安全区，有进度条时锚在条顶上方 12
  private var createButtonDefaultBottom: Constraint?
  private var createButtonAboveBarBottom: Constraint?
  /// Recenter 底部约束：My video 出现时锚它，否则直接锚 Create video
  private var recenterAboveMyVideoBottom: Constraint?
  private var recenterAboveCreateBottom: Constraint?

  private lazy var mapView = HeatmapMapView()

  /// 没有用户位置也没有轨迹可展示时的整屏灰底：不透明并拦住地图手势。
  /// 默认可见——进控制器时位置与轨迹都还没到，先盖住，避免闪一下设备地区的底图。
  private lazy var grayCoverView = UIView().then {
    $0.backgroundColor = UIColor(hexString: "#AFAFAF")
  }

  /// 顶部时间粒度切换（Week / Month / Year / All）
  private lazy var rangeSegmentView = MapRangeSegmentView().then {
    $0.selectedRange = viewModel.range
    // 切档后等新档位轨迹落地重新取景，口径与 Recenter 按钮一致
    $0.onSelect = { [weak self] range in
      guard let self else { return }
      pendingRecenterForRangeSwitch = true
      viewModel.select(range)
    }
  }

  /// 顶部加载/失败状态气泡
  private lazy var statusBubbleView = MapStatusBubbleView().then {
    $0.isHidden = true
    $0.onTap = { [weak self] in self?.viewModel.retry() }
  }

  /// 重新取景按钮（圆形纯图标，38×38 由 24pt 图标 + 7pt 内边距自然撑出）
  private lazy var recenterButton: UIButton = {
    var config = UIButton.Configuration.plain()
    config.image = Self.resizedIcon(named: "map-recenter", size: 24)
    config.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 7, bottom: 7, trailing: 7)
    let button = UIButton(configuration: config)
    button.backgroundColor = .white
    button.layer.cornerRadius = 19
    button.layer.shadowColor = UIColor.black.cgColor
    button.layer.shadowOpacity = 0.1
    button.layer.shadowRadius = 2
    button.layer.shadowOffset = CGSize(width: 0, height: 0)
    button.addTarget(self, action: #selector(handleRecenter), for: .touchUpInside)
    return button
  }()

  /// 生成历史入口（胶囊：视频图标 + My video），仅在已有视频任务时出现。
  /// 默认隐藏，由 `updateMyVideoButton()` 同步真实状态，避免首帧闪现
  private lazy var myVideoButton: UIButton = {
    var config = UIButton.Configuration.plain()
    config.image = Self.resizedIcon(named: "map-video", size: 15)
    config.title = "My video"
    config.imagePadding = 2
    config.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 9, bottom: 9, trailing: 9)
    config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attrs in
      var updated = attrs
      updated.font = .bud.medium(size: 12)
      updated.foregroundColor = UIColor(hexString: "#212121")
      return updated
    }
    let button = UIButton(configuration: config)
    button.isHidden = true
    button.backgroundColor = .white
    button.layer.cornerRadius = 16.5
    button.layer.shadowColor = UIColor.black.cgColor
    button.layer.shadowOpacity = 0.1
    button.layer.shadowRadius = 2
    button.layer.shadowOffset = CGSize(width: 0, height: 0)
    button.addTarget(self, action: #selector(handleMyVideo), for: .touchUpInside)
    return button
  }()

  /// 足迹视频入口（胶囊：生成图标 + Create video），与 Recenter 右对齐堆叠
  private lazy var createVideoButton: UIButton = {
    var config = UIButton.Configuration.plain()
    config.image = Self.resizedIcon(named: "map-generate", size: 15)
    config.title = "Create video"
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
    button.layer.cornerRadius = 16.5
    button.layer.shadowColor = UIColor.black.cgColor
    button.layer.shadowOpacity = 0.1
    button.layer.shadowRadius = 2
    button.layer.shadowOffset = CGSize(width: 0, height: 0)
    button.addTarget(self, action: #selector(handleCreateVideo), for: .touchUpInside)
    return button
  }()

  /// 底部视频生成进度条：有未完成任务时出现，点击进 History
  private lazy var videoProgressBarView = MapVideoProgressBarView().then {
    $0.isHidden = true
    $0.onTap = { [weak self] in
      guard let self else { return }
      Task { [weak self] in
        await self?.view.window?.bud.router?.open(route: .videoHistory)
      }
    }
  }

  // MARK: - Life Cycle

  override func viewDidLoad() {
    super.viewDidLoad()
    commonInit()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    requestLocationAuthorizationIfNeeded()
    // 轨迹数据量大，首次拉取放到转场动画结束后，避免与 tab 切换抢主线程
    viewModel.loadIfNeeded()
    startLocationUpdates()
    updateCoverAndRecenter()
    applyInitialCameraIfNeeded()
    // 冷启动恢复的待续渲任务/排队队头随 Map 出现拉起
    VideoGenerationManager.shared.resumeGenerationIfNeeded()
    // 先同步 My video 显隐，让约束变化被进度条那一次布局动画一起带上
    updateMyVideoButton()
    updateVideoProgressBar(animated: false)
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
    // 灰底压在地图之上、气泡与按钮之下
    view.insertSubview(grayCoverView, aboveSubview: mapView)
    view.addSubview(recenterButton)
    view.addSubview(myVideoButton)
    view.addSubview(createVideoButton)
    view.addSubview(videoProgressBarView)
    // 分段控件压在灰底之上：即使灰底还盖着（无定位且当前档位无轨迹），也能切档把内容拉出来
    view.addSubview(rangeSegmentView)
    view.addSubview(statusBubbleView)
  }

  private func layoutSubviews() {
    mapView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }
    grayCoverView.snp.makeConstraints { make in
      make.edges.equalToSuperview()
    }
    // 底部视频生成进度条：贴底距安全区 9，左右 16
    videoProgressBarView.snp.makeConstraints { make in
      make.left.right.equalTo(safeAreaLayoutGuide).inset(16)
      make.bottom.equalTo(safeAreaLayoutGuide).offset(-9)
    }
    // 右下角悬浮按钮堆叠（自上而下 Recenter → My video → Create video，间距各 10，右对齐）：
    // Create video 贴底；进度条出现时改锚到条顶上方 12，按钮堆整体顺延上移。
    // My video 可隐藏，隐藏时 Recenter 直接锚回 Create video（隐藏视图仍占位，只能切约束）
    createVideoButton.snp.makeConstraints { make in
      make.right.equalTo(safeAreaLayoutGuide).offset(-16)
      createButtonDefaultBottom = make.bottom.equalTo(safeAreaLayoutGuide).offset(-30).constraint
      createButtonAboveBarBottom = make.bottom.equalTo(videoProgressBarView.snp.top)
        .offset(-12).constraint
    }
    createButtonAboveBarBottom?.deactivate()
    myVideoButton.snp.makeConstraints { make in
      make.right.equalTo(createVideoButton)
      make.bottom.equalTo(createVideoButton.snp.top).offset(-10)
    }
    recenterButton.snp.makeConstraints { make in
      make.right.equalTo(createVideoButton)
      recenterAboveMyVideoBottom = make.bottom.equalTo(myVideoButton.snp.top)
        .offset(-10).constraint
      recenterAboveCreateBottom = make.bottom.equalTo(createVideoButton.snp.top)
        .offset(-10).constraint
    }
    recenterAboveMyVideoBottom?.deactivate()

    // 时间粒度切换：距安全区顶 12，水平居中，宽度由内容撑开
    rangeSegmentView.snp.makeConstraints { make in
      make.top.equalTo(view.safeAreaLayoutGuide.snp.top).offset(12)
      make.centerX.equalToSuperview()
    }

    // 顶部状态气泡：排在分段控件下方 12，水平居中
    statusBubbleView.snp.makeConstraints { make in
      make.top.equalTo(rangeSegmentView.snp.bottom).offset(12)
      make.centerX.equalToSuperview()
    }
  }

  private func configure() {
    view.backgroundColor = .white
    // Map 为 tab 根页，不显示导航栏返回按钮
    navBar.setBackButtonHidden(true)
    mapView.onMapLoaded = { [weak self] in
      guard let self else { return }
      mapView.setTrips(viewModel.trips)
      applyInitialCameraIfNeeded()
    }
    // 轨迹重绘是异步的，落地后再回来落首屏镜头 / 揭灰底 / 执行切档取景
    mapView.onTripsRendered = { [weak self] in
      guard let self else { return }
      let hadInitialCamera = hasAppliedInitialCamera
      applyInitialCameraIfNeeded()
      if pendingRecenterForRangeSwitch {
        pendingRecenterForRangeSwitch = false
        // 首屏镜头这一轮刚落定（不动画+揭底）时取景已就位，不再叠加动画取景
        if hadInitialCamera {
          handleRecenter()
        }
      }
    }
    // 灰底默认可见，同步一次 Recenter 的初始显隐
    updateCoverAndRecenter()
    bindLocation()
    bindViewModel()
    // 视频任务进度与队列变化驱动底部进度条
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleVideoTaskChanged),
      name: .videoGenerationStateDidChange,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleVideoTaskChanged),
      name: .videoTaskQueueDidChange,
      object: nil
    )
    updateMyVideoButton()
    updateVideoProgressBar(animated: false)
  }

  // MARK: - Bindings

  private func bindViewModel() {
    viewModel.$trips
      .receive(on: DispatchQueue.main)
      .sink { [weak self] trips in
        guard let self else { return }
        mapView.setTrips(trips)
        updateCoverAndRecenter()
        applyInitialCameraIfNeeded()
      }
      .store(in: &cancellables)

    // loadState 驱动顶部气泡与取景时机
    viewModel.$loadState
      .receive(on: DispatchQueue.main)
      .sink { [weak self] loadState in
        guard let self else { return }
        applyStatus(loadState)
        updateCoverAndRecenter()
        // 切到未缓存档位但拉取失败：轨迹没换，清掉切档取景标记，
        // 避免之后无关的静默刷新（记录增删）触发一次意外取景
        if loadState == .failed {
          pendingRecenterForRangeSwitch = false
        }
        // fetch 先赋 trips 再切 loadState，$trips 触发时还在 loading（首屏镜头不落），
        // 首屏取景的时机由 loadState 变化驱动
        applyInitialCameraIfNeeded()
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

  /// Map 页首次进入主动申请一次定位权限（首屏镜头依赖用户位置）。
  /// 必须保留 .notDetermined 守卫——`LocationManager.requestAuthorization()` 在
  /// .authorizedWhenInUse 下会转而申请 Always 权限，不守卫就会每次进页面都弹一次窗
  private func requestLocationAuthorizationIfNeeded() {
    guard LocationManager.shared.authorizationStatus == .notDetermined else { return }
    LocationManager.shared.requestAuthorization()
  }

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
    updateCoverAndRecenter()
    applyInitialCameraIfNeeded()
  }

  /// 灰底与 Recenter 按钮：既没有用户位置又从未加载到轨迹时整屏置灰，此时不给 Recenter。
  /// 有定位或轨迹（任一）时才具备揭开条件，但实际揭开时机由
  /// `revealCoverAfterCamera()` 在首屏镜头落定后触发，避免露出中途镜头。
  private func updateCoverAndRecenter() {
    // 用 hasEverLoadedRecords 而非当前档位的 hasRecords：某个档位没有行程只是没轨迹可画，
    // 地图仍要正常显示，不该整屏置灰
    let hasContent = userCoordinate != nil || viewModel.hasEverLoadedRecords
    if !hasContent {
      hasRevealedCover = false
    }
    // 具备揭开条件但首屏镜头还没落定时，灰底与 Recenter 一并继续压着
    let coverUp = !hasContent || !hasRevealedCover
    setCoverHidden(!coverUp)
    // 仅 Recenter 跟随灰底：Create video 与视频进度条即使置灰也保持可见/可用
    recenterButton.isHidden = coverUp
  }

  /// 首屏镜头落定后揭开灰底（仅首次有效）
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
    let hasContent = userCoordinate != nil || viewModel.hasEverLoadedRecords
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

  /// 取景镜头与顶/底控件之间的间隙
  private static let cameraFitGap: CGFloat = 20

  /// 取景的竖直可视边距：上让到分段控件底部、下让到 Recenter 按钮顶部，各加 20 间隙
  private func trackCameraVerticalPadding() -> (top: CGFloat, bottom: CGFloat) {
    // 首屏取景可能早于首次布局，先落位拿到真实 frame
    view.layoutIfNeeded()
    return (
      top: rangeSegmentView.frame.maxY + Self.cameraFitGap,
      bottom: view.bounds.height - recenterButton.frame.minY + Self.cameraFitGap
    )
  }

  /// 首屏只落一次镜头，口径与 Recenter 一致：有轨迹 → 取景最新一次轨迹；
  /// 否则有定位 → 用户位置街道级视野；两者都没有就继续等（灰底继续压着）。
  /// 加载中不落镜头，避免出现「先聚焦定位、再飞到轨迹」的两段跳变；
  /// 落镜头的整个过程都被灰底遮着，所以不做动画直接就位，就位后立刻揭底。
  ///
  /// 首屏镜头落定后 `hasAppliedInitialCamera` 即挡住后续调用，此后切档的取景
  /// 由 `onTripsRendered` 里的 `pendingRecenterForRangeSwitch` 走动画 Recenter；
  /// 而首个档位为空、镜头从没落过时切到有数据的档位，这里仍会落一次并揭底。
  private func applyInitialCameraIfNeeded() {
    guard !hasAppliedInitialCamera,
      mapView.isMapLoaded,
      viewModel.loadState != .loading
    else { return }

    if viewModel.hasRecords {
      // 轨迹还在后台串联时先不落镜头，否则会在空地图上揭底、轨迹随后才补上；
      // 渲染落地会经 onTripsRendered 再回到这里
      guard !mapView.isRenderingTrips else { return }
      hasAppliedInitialCamera = true
      mapView.fitLatestTrip(
        animated: false,
        verticalPadding: trackCameraVerticalPadding()
      ) { [weak self] in
        self?.revealCoverAfterCamera()
      }
    } else if let userCoordinate {
      hasAppliedInitialCamera = true
      mapView.center(
        on: userCoordinate,
        zoom: HeatmapMapView.streetZoom,
        animated: false
      ) { [weak self] in
        self?.revealCoverAfterCamera()
      }
    }
  }

  // MARK: - Actions

  /// 复位：有轨迹→最新一次轨迹视野；无轨迹→用户位置视野；两者皆无时保持当前镜头。
  @objc private func handleRecenter() {
    if viewModel.hasRecords {
      mapView.fitLatestTrip(animated: true, verticalPadding: trackCameraVerticalPadding())
    } else if let userCoordinate {
      mapView.center(on: userCoordinate, zoom: HeatmapMapView.streetZoom, animated: true)
    }
  }

  /// 生成历史入口：回看自己已有的视频，不过付费墙
  @objc private func handleMyVideo() {
    Task { [weak self] in
      await self?.view.window?.bud.router?.open(route: .videoHistory)
    }
  }

  /// 足迹视频入口：会员过付费墙后进选择行程页（生成中也可继续排队新任务，
  /// 进度查看入口是底部进度条 → History）
  @objc private func handleCreateVideo() {
    Task { [weak self] in
      guard let self else { return }
      guard await Paywall.tryPass(from: self) else { return }
      await view.window?.bud.router?.open(route: .selectTrips)
    }
  }

  // MARK: - Video Progress Bar

  @objc private func handleVideoTaskChanged() {
    updateMyVideoButton()
    updateVideoProgressBar(animated: true)
  }

  /// My video 显隐：口径与 History 页空态一致——排队中/渲染中/已完成任一存在即显示
  private func updateMyVideoButton() {
    let hasVideos = !VideoTaskDatabase.shared.allTasksForHistory().isEmpty
    guard myVideoButton.isHidden == hasVideos else { return }
    myVideoButton.isHidden = !hasVideos
    if hasVideos {
      recenterAboveCreateBottom?.deactivate()
      recenterAboveMyVideoBottom?.activate()
    } else {
      recenterAboveMyVideoBottom?.deactivate()
      recenterAboveCreateBottom?.activate()
    }
  }

  /// 刷新进度条文案/进度并同步显隐：
  /// 仅 1 个任务 → "Creating your video · 42%"；有排队 → "Creating video 1 of 3 · 42%"
  private func updateVideoProgressBar(animated: Bool) {
    let manager = VideoGenerationManager.shared
    let total = manager.remainingTaskCount
    isProgressBarNeeded = total > 0
    if total > 0 {
      let progress = manager.currentProgress
      let percent = Int(progress * 100)
      let title = total == 1
        ? "Creating your video · \(percent)%"
        : "Creating video 1 of \(total) · \(percent)%"
      videoProgressBarView.configure(title: title, progress: progress)
    }
    updateProgressBarVisibility(animated: animated)
  }

  /// 进度条显隐（含 Create video 底部约束切换，按钮堆随条一起滑动）
  private func updateProgressBarVisibility(animated: Bool) {
    let visible = isProgressBarNeeded
    guard visible != isProgressBarShown else { return }
    isProgressBarShown = visible

    if visible {
      createButtonDefaultBottom?.deactivate()
      createButtonAboveBarBottom?.activate()
      videoProgressBarView.isHidden = false
      guard animated else { return }
      videoProgressBarView.alpha = 0
      videoProgressBarView.transform = CGAffineTransform(translationX: 0, y: 12)
      UIView.animate(
        withDuration: 0.5, delay: 0,
        usingSpringWithDamping: 0.7, initialSpringVelocity: 0.5
      ) {
        self.videoProgressBarView.alpha = 1
        self.videoProgressBarView.transform = .identity
        self.view.layoutIfNeeded()
      }
    } else {
      createButtonAboveBarBottom?.deactivate()
      createButtonDefaultBottom?.activate()
      guard animated else {
        videoProgressBarView.isHidden = true
        return
      }
      UIView.animate(
        withDuration: 0.25,
        animations: {
          self.videoProgressBarView.alpha = 0
          self.videoProgressBarView.transform = CGAffineTransform(translationX: 0, y: 12)
          self.view.layoutIfNeeded()
        },
        completion: { _ in
          self.videoProgressBarView.isHidden = true
          self.videoProgressBarView.alpha = 1
          self.videoProgressBarView.transform = .identity
        }
      )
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
