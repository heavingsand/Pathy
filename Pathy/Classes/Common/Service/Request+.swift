import BUDNetworking
import Foundation

extension Request {
	var baseURL: String {
		#if DEBUG
//		"http://10.10.0.65:9000"
		 "pathy.joinbudapp.com"
		#else
		"pathy.joinbudapp.com"
		#endif
	}
	var plugins: [any RestAPIPlugin] {
		#if DEBUG
			return [PathyAPIPlugin(), RestAPIDebugLogger()]
		#else
			return [PathyAPIPlugin()]
		#endif
	}
}
