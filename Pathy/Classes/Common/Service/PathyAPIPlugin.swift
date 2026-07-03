import BUDNetworking
import Defaults
import Foundation
import SVProgressHUD

/// 为每个请求注入 Voca 默认请求头：uid / token / version。
/// 已登录则附带 uid 与 token；version 始终附带（取自 Bundle short version）。
struct PathyAPIPlugin: RestAPIPlugin {

	func prepare(_ request: URLRequest, target: Request) -> URLRequest {
		SVProgressHUD.show()
		var request = request
		// 已有同名 header（API 自定义 headers 优先于插件兜底）则不覆盖
		if request.value(forHTTPHeaderField: "version") == nil {
			request.setValue(Self.appVersion, forHTTPHeaderField: "version")
		}
		if request.value(forHTTPHeaderField: "platform") == nil {
			request.setValue("ios", forHTTPHeaderField: "platform")
		}
		if let user = Defaults[.user] {
			if request.value(forHTTPHeaderField: "uid") == nil {
				request.setValue(user.id, forHTTPHeaderField: "uid")
			}
			if request.value(forHTTPHeaderField: "token") == nil {
				request.setValue(user.token, forHTTPHeaderField: "token")
			}
		}
		return request
	}

	func didReceive(
		_ result: Result<(Data, URLResponse), any Error>,
		target: any Request
	) {
		SVProgressHUD.dismiss()
	}
	private static let appVersion: String = {
		Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
			?? "1.0.0"
	}()
}
