import WebKit
import os

public protocol BudURLScehemeHandler: WKURLSchemeHandler {}

/// extension to add a default HTTPURLResponse in case of error to be used by concrete types
extension BudURLScehemeHandler {
    static func responseError(forUrl url: URL?, message: String) -> (HTTPURLResponse, Data) {
        let responseUrl = url ?? URL(string: "error://error")!
        let response = HTTPURLResponse(url: responseUrl,
                                       mimeType: nil,
                                       expectedContentLength: message.count,
                                       textEncodingName: "utf-8")
        let data = message.data(using: .utf8) ?? Data()
        return (response, data)
    }
}

//struct SchemeHandlerEntry {
//    var schemeHandler: BudURLScehemeHandler
//    var urlScheme: String
//}
//
//class YoutubeSchemeHandler: NSObject, BudURLScehemeHandler {
//    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
//        guard let url = urlSchemeTask.request.url else { return }
//        
//        if UIApplication.shared.canOpenURL(url) {
//            Logger
//                .web.info(
//                    "[WebView] YoutubeSchemeHandler start urlSchemeTask url: \(url)"
//                )
//            UIApplication.shared.open(url)
//            webView.reloadFromOrigin()
//        }
//        
//        let urlResponse = URLResponse(url: url,
//                                      mimeType: nil,
//                                      expectedContentLength: -1,
//                                      textEncodingName: nil)
//        
//        urlSchemeTask.didReceive(urlResponse)
//        urlSchemeTask.didFinish()
//    }
//    
//    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
//        Logger
//            .web.info("[WebView] YoutubeSchemeHandler stop urlSchemeTask")
//    }
//}
