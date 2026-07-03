//
//  BUDBaseWebViewController.swift
//  Selfie2pro
//
//  Created by Pan on 2025/4/8.
//

import UIKit
import WebKit

protocol WebViewEventDelegate: NSObjectProtocol {
    
    func webViewController(_ viewController: BaseWebViewController, didReceiveEvent name: String)
}

class BaseWebViewController: BaseViewController {
    
    // MARK: - Properties
    
    /// 要添加的事件名
    public var eventsName: [String] = []
    /// 点击事件的回调
    public weak var eventDelegate: WebViewEventDelegate?
    
    var navTitle: String
    var url: String
    
    // MARK: - Life Cycle
    
    init(title: String, url: String) {
        self.navTitle = title
        self.url = url
        super.init(nibName: nil, bundle: nil)
    }
    
    @MainActor required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
			
			navBar.setBackAction { [weak self] in
				self?.navigationController?.dismiss(animated: true)
				self?.dismiss(animated: true)
				self?.navigationController?.popViewController(animated: true)
			}
        view.addSubview(webView)
        webView.snp.makeConstraints { make in
					make.top.left.right.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalToSuperview()
        }
        
        // 配置缓存，指定缓存大小
        let cacheSizeMemory = 50 * 1024 * 1024 // 20MB
        let cacheSizeDisk = 100 * 1024 * 1024 // 100MB
        let urlCache = URLCache(memoryCapacity: cacheSizeMemory, diskCapacity: cacheSizeDisk, diskPath: "webviewCache")
        URLCache.shared = urlCache
        
        navBar.setTitle(navTitle)
			setNavigationBackground(.white)
        loadUrl(url)
    }
    
    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
    }
    
    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
    }
    
    deinit {
        eventsName.forEach({webView.configuration.userContentController.removeScriptMessageHandler(forName: $0)})
    }
    
    // MARK: - Method
    
    public func loadUrl(_ urlString: String) {
        loadUrl(urlString, isLoadCache: false)
    }
    
    public func loadUrl(_ urlString: String, isLoadCache: Bool = false) {
        if let url = URL(string: urlString) {
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            if isLoadCache {
                request.cachePolicy = .returnCacheDataElseLoad
            }
            webView.load(request)
        }
    }
    
    private lazy var webView: WKWebView = {
        let userContentController = WKUserContentController()
        eventsName.forEach({userContentController.add(self, name: $0)})
        
        let webConfiguration = WKWebViewConfiguration()
        webConfiguration.userContentController = userContentController

        let webView = WKWebView(frame: .zero, configuration: webConfiguration)
        if #available(iOS 16.4, *) {
            webView.isInspectable = true
        }
        return webView
    }()
    
    override func handleBack() {
        dismiss(animated: true)
    }
    
}

extension BaseWebViewController: WKScriptMessageHandler {
    
    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        eventDelegate?.webViewController(self, didReceiveEvent: message.name)
    }
    
}
