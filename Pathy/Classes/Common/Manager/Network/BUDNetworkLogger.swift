//
//  BUDNetworkLogger.swift
//  Selfie2pro
//
//  Created by Pan on 2025/5/21.
//

import Foundation
import Alamofire

struct BUDNetworkLogger {
    
    #if DEBUG
    static func print(_ message: String) {
        let formatted = "[🛜] \(message)"
//        Swift.print(formatted)
        BUDLog(formatted)
    }

    static func printJSON(_ data: Data) {
        if let json = try? JSONSerialization.jsonObject(with: data, options: []),
           let prettyData = try? JSONSerialization.data(withJSONObject: json, options: .prettyPrinted),
           let prettyString = String(data: prettyData, encoding: .utf8) {
            print("Response Body: \(prettyString)")
        } else if let raw = String(data: data, encoding: .utf8) {
            print(raw)
        } else {
            print("⚠️ 无法解析 JSON 数据")
        }
    }
    #else
    static func print(_ message: String) { }
    static func printJSON(_ data: Data) { }
    #endif
}

final class BUDAlamofireLogger: EventMonitor {
    let queue = DispatchQueue(label: "com.yourapp.networklogger")
    
    func requestDidResume(_ request: Request) {
        let method = request.request?.httpMethod ?? "unknown"
        let url = request.request?.url?.absoluteString ?? "unknown"

        BUDNetworkLogger.print("\(method) \(url)")

        if let headers = request.request?.allHTTPHeaderFields {
            BUDNetworkLogger.print("Headers:\n\(headers)")
        }
        let headers = request.request?.allHTTPHeaderFields ?? [:]

        var parameters: Any = ""
        if let request = request as? DataRequest {
            parameters = BUDAlamofireLogger.formatterParameters(from: request)
        }

        var httpBody = ""
        if let body = request.request?.httpBody,
           let json = try? JSONSerialization.jsonObject(with: body, options: []),
           let jsonData = try? JSONSerialization.data(withJSONObject: json, options: .prettyPrinted),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            BUDNetworkLogger.print("Body (raw httpBody):\n\(jsonString)")
            httpBody = jsonString
        }
        
        BUDNetworkLogger.print("""
            requset:
            url:        \(method) \(url)
            headers:    \(headers)
            parameters: \(parameters)
            httpBody:   \(httpBody)\n
        """)
    }

    func request<Value>(_ request: DataRequest,
                        didParseResponse response: DataResponse<Value, AFError>) {
        BUDNetworkLogger.print("Response from: \(request.request?.url?.absoluteString ?? "unknown")")

        if let data = response.data {
            BUDNetworkLogger.print("Response Body:")
            BUDNetworkLogger.printJSON(data)
        } else {
            BUDNetworkLogger.print("No response data.")
        }
    }
    
    private static func formatterParameters(from request: DataRequest) -> Any {
        guard let originalRequest = request.request else { return "" }

        // 打印 URL 参数
        if let url = originalRequest.url,
           let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let queryItems = components.queryItems, !queryItems.isEmpty {

            let paramsDict = queryItems.reduce(into: [String: String]()) {
                $0[$1.name] = $1.value ?? ""
            }
            return paramsDict
        }

        // 如果是 JSON 编码或 body 中有参数（但不是手动设置的 httpBody）
        if let bodyStream = originalRequest.httpBodyStream {
            bodyStream.open()
            defer { bodyStream.close() }

            let bufferSize = 1024
            var buffer = Data()
            var tempBuffer = [UInt8](repeating: 0, count: bufferSize)

            while bodyStream.hasBytesAvailable {
                let read = bodyStream.read(&tempBuffer, maxLength: bufferSize)
                if read > 0 {
                    buffer.append(tempBuffer, count: read)
                } else {
                    break
                }
            }

            if !buffer.isEmpty {
//                BUDNetworkLogger.print("Body Stream Parameters:")
//                BUDNetworkLogger.printJSON(buffer)
                let jsonString = formatterJSON(buffer)
                return jsonString
            }
        }
        
        return ""
    }
    
    private static func formatterJSON(_ data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data, options: []),
           let prettyData = try? JSONSerialization.data(withJSONObject: json, options: []),
           let prettyString = String(data: prettyData, encoding: .utf8) {
//            Swift.print(prettyString)
//            print("Response Body: \(prettyString)")
            return prettyString
        } else if let raw = String(data: data, encoding: .utf8) {
            return raw
        } else {
            return "⚠️ 无法解析 JSON 数据"
        }
    }
    
}
