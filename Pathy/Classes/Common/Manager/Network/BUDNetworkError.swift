import Foundation

/// 网络错误类型
enum BUDNetworkError: Error {
    case invalidURL
    case noData
    case decodingError
    case serverError(code: Int, message: String)
    case networkError(Error)
    case downloadFailed
    case uploadFailed
    case uploadFileMissing
    case taskCancelled
    case backgroundTransferFailed(reason: String)
    
    var localizedDescription: String {
        switch self {
        case .invalidURL:
            return "无效的URL地址"
        case .noData:
            return "没有返回数据"
        case .decodingError:
            return "数据解析失败"
        case .serverError(_, let message):
            return message
        case .networkError(let error):
            return error.localizedDescription
        case .downloadFailed:
            return "下载失败"
        case .uploadFailed:
            return "上传失败"
        case .uploadFileMissing:
            return "上传文件不存在"
        case .taskCancelled:
            return "任务已取消"
        case .backgroundTransferFailed(let reason):
            return "后台传输失败: \(reason)"
        }
    }
}

/// 基础响应模型
struct BUDBaseResponse<T: Codable>: Codable {
    let code: Int
    let msg: String
    let data: T?
    
    var isSuccess: Bool {
        return code == 200
    }
    
    func toResult() -> Result<T, Error> {
        if isSuccess, let data = data {
            return .success(data)
        } else {
            return .failure(BUDNetworkError.serverError(code: code, message: msg))
        }
    }
}

struct BUDEmptyModel: Codable {
    
}
