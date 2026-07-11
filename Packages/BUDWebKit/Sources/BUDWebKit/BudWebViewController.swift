import Combine
import UIKit
import WebKit
import os

open class BudWebViewController: UIViewController {
	public var config: Configuration {
		didSet {
			if config != oldValue {
				apply(config: config)
			}
		}
	}
	private var webView: WKWebView!

	private lazy var progressBar = {
		let view = UIProgressView(progressViewStyle: .bar)
		view.progressTintColor = config.progressBarFillColor
		view.trackTintColor = config.progressBarTrackColor
		return view
	}()
	private var cancellables: Set<AnyCancellable> = []
	private let vm: BudWebViewModel
	private let url: URL

	public init(
		url: URL,
		config: Configuration = .init(),
		viewModel: BudWebViewModel = BudWebViewModel()
	) {
		self.config = config
		self.vm = viewModel
		self.url = url
		super.init(nibName: nil, bundle: nil)
	}

	func load(url: URL, timeout: TimeInterval) {
		// 停止刷新
		if webView.isLoading {
			webView.stopLoading()
		}

		// 分开加载本地和网页
		if url.isFileURL {
			webView.loadFileURL(url, allowingReadAccessTo: url)
		} else {
			let request = URLRequest(
				url: url,
				timeoutInterval: timeout
			)
			webView.load(request)
		}
	}

	public required init?(coder: NSCoder) {
		fatalError()
	}

	private func makeWebView() -> WKWebView {
		let injectScript = """
			var meta = document.createElement('meta');
			meta.setAttribute('name', 'viewport');
			meta.setAttribute('content', 'width=device-width');
			document.getElementsByTagName('head')[0].appendChild(meta);
			"""
		let userScript = WKUserScript(
			source: injectScript,
			injectionTime: .atDocumentEnd,
			forMainFrameOnly: true
		)
		let userContentController = WKUserContentController()
		userContentController.addUserScript(userScript)

		let webView = WKWebView(frame: view.bounds)
		let configuration = webView.configuration

		configuration.userContentController = userContentController
		configuration.allowsInlineMediaPlayback = true
		configuration.allowsPictureInPictureMediaPlayback = true
		configuration.applicationNameForUserAgent = config.userAgent
		configuration.defaultWebpagePreferences.preferredContentMode = .mobile

		webView.backgroundColor = .clear
		webView.isOpaque = false
		webView.uiDelegate = self
		webView.navigationDelegate = self
		webView.allowsBackForwardNavigationGestures = config.allowsBackForward
		webView.scrollView.backgroundColor = .clear
		webView.scrollView.keyboardDismissMode = .onDrag
		webView.scrollView.showsVerticalScrollIndicator = false
		webView.scrollView.showsHorizontalScrollIndicator = false
		webView.scrollView.contentInsetAdjustmentBehavior = .never
		return webView
	}
	open override func viewDidLoad() {
		super.viewDidLoad()
		webView = makeWebView()
		view.addSubview(webView)
		view.addSubview(progressBar)
		webView.translatesAutoresizingMaskIntoConstraints = false
		
		NSLayoutConstraint.activate([
			webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
			webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
			webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
			webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
		])
		progressBar.translatesAutoresizingMaskIntoConstraints = false
		NSLayoutConstraint.activate([
			progressBar.topAnchor.constraint(
				equalTo: view.safeAreaLayoutGuide.topAnchor
			),
			progressBar.leftAnchor
				.constraint(equalTo: view.safeAreaLayoutGuide.leftAnchor),
			progressBar.rightAnchor
				.constraint(equalTo: view.safeAreaLayoutGuide.rightAnchor),
			progressBar.heightAnchor.constraint(equalToConstant: 2),
		])
		navigationItem.title = config.title
		navigationItem.leftBarButtonItem = .init(
			barButtonSystemItem: .close,
			target: self,
			action: #selector(dismissSelf)
		)
		if #available(iOS 26.0, *) {
			
		} else {
			
		}
		vm.$progress
			.dropFirst()
			.removeDuplicates()
			.receive(on: DispatchQueue.main)
			.sink { [weak self] progress in
				self?.progressBar.setProgress(Float(progress), animated: true)
				if progress >= 1.0 {
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
						self?.progressBar.alpha = 0
						self?.progressBar.progress = 0
					}
				} else {
					if let url = self?.webView.url {
						self?.vm.status = .loading(url)
					}

					self?.progressBar.alpha = 1
				}

			}
			.store(in: &cancellables)
		webView.publisher(for: \.title, options: [.new, .initial])
			.receive(on: DispatchQueue.main)
			.sink { [weak self] title in
				self?.navigationItem.title = title
			}
			.store(in: &cancellables)
		webView.publisher(for: \.estimatedProgress, options: .new)
			.receive(on: DispatchQueue.main)
			.sink { [weak self] progress in
				self?.vm.progress = progress
			}
			.store(in: &cancellables)
		// 布局修复
		NotificationCenter.default.publisher(
			for: UIResponder.keyboardDidHideNotification
		)
		.receive(on: DispatchQueue.main)
		.sink(receiveValue: { [weak self] _ in
			self?.webView.setNeedsLayout()
		})
		.store(in: &cancellables)
		load(url: url, timeout: config.timeout)

	}
}
extension BudWebViewController {
	@objc private func dismissSelf() {
		if let navigationController {
			if navigationController.viewControllers.count == 1,
				navigationController.topViewController === self
			{
				if navigationController.presentingViewController != nil {
					navigationController.dismiss(animated: true)
					return
				}
			}
			if let index = navigationController.viewControllers.firstIndex(
				of: self
			), index > 0 {
				navigationController
					.popToViewController(
						navigationController.viewControllers[index - 1],
						animated: true
					)
				return
			}
			navigationController.popViewController(animated: true)
			return
		}
		if presentedViewController != nil {
			dismiss(animated: true)
		}
	}
	private func apply(config: Configuration) {
		let configuration = webView.configuration
		configuration.applicationNameForUserAgent = config.userAgent
		webView.allowsBackForwardNavigationGestures = config.allowsBackForward
		navigationItem.title = config.title
	}
}

// MARK: - WKNavigationDelegate
extension BudWebViewController: WKNavigationDelegate {
	public func webView(
		_ webView: WKWebView,
		didStartProvisionalNavigation navigation: WKNavigation!
	) {
		vm.status = .start
	}

	public func webView(
		_ webView: WKWebView,
		didFailProvisionalNavigation navigation: WKNavigation!,
		withError error: Error
	) {
		vm.status = .failed(error)
	}

	public func webView(
		_ webView: WKWebView,
		didFinish navigation: WKNavigation!
	) {
		vm.status = .finish
	}

	public func webView(
		_ webView: WKWebView,
		didFail navigation: WKNavigation!,
		withError error: Error
	) {
		vm.status = .failed(error)
	}
}

// MARK: - WKUIDelegate

extension BudWebViewController: WKUIDelegate {
	public func webView(
		_ webView: WKWebView,
		createWebViewWith configuration: WKWebViewConfiguration,
		for navigationAction: WKNavigationAction,
		windowFeatures: WKWindowFeatures
	) -> WKWebView? {
		if false == (navigationAction.targetFrame?.isMainFrame ?? false),
			let url = navigationAction.request.url
		{
			Logger.web.info("[WebView] createWebViewWith url: \(url)")

			webView.load(URLRequest(url: url))
		}
		return nil
	}
}
