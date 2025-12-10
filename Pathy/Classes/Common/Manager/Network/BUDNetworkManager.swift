import Foundation
import Alamofire
import Network
import Kingfisher

/// 后台传输任务类型
enum BUDBackgroundTransferType: String, Codable {
    case upload
    case download
}

/// 后台传输任务信息
struct BUDBackgroundTransferTask: Codable {
    let taskId: String
    let type: BUDBackgroundTransferType
    let url: String
    let destinationPath: String?
    let sourcePath: String?
    var resumeData: Data?
    let createdAt: Date
}

/// 网络请求管理类
class BUDNetworkManager: NSObject {
    
    // MARK: - Singleton
    
    static let shared = BUDNetworkManager()
    
    // MARK: - Properties
    
    private let session: Session = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 300
        return Session(configuration: configuration)
    }()
    
    private lazy var downloadSession: Session = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 0 // 不限制超时
        return Session(configuration: configuration)
    }()
    
    /// 后台下载会话标识符
    static let backgroundDownloadIdentifier = "com.selfie2pro.backgroundDownload"
    
    /// 后台上传会话标识符
    static let backgroundUploadIdentifier = "com.selfie2pro.backgroundUpload"
    
    /// 后台下载 URLSession
    private var backgroundDownloadSession: URLSession!
    
    /// 后台上传 URLSession
    private var backgroundUploadSession: URLSession!
    
    /// 后台下载会话完成处理器
    var backgroundDownloadCompletionHandler: (() -> Void)?
    
    /// 后台上传会话完成处理器
    var backgroundUploadCompletionHandler: (() -> Void)?
    
    /// 活跃的下载任务回调
    private var downloadTaskCallbacks: [Int: (progress: ((Double) -> Void)?, completion: (Result<URL, Error>) -> Void)] = [:]
    
    /// 活跃的上传任务回调
    private var uploadTaskCallbacks: [Int: (progress: ((Double) -> Void)?, completion: (Result<Data, Error>) -> Void)] = [:]
    
    /// 任务 ID 到 URLSessionTask ID 的映射
    private var taskIdMapping: [String: Int] = [:]
    
    /// 反向映射：URLSessionTask ID 到任务 ID
    private var reverseTaskIdMapping: [Int: String] = [:]
    
    /// 后台传输任务存储
    private var backgroundTasks: [String: BUDBackgroundTransferTask] = [:]
    
    /// 断点续传数据存储路径
    private let resumeDataStorageURL: URL = {
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NetworkResumeData")
    }()
    
    /// 后台任务信息存储路径
    private let backgroundTasksStorageURL: URL = {
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("background_transfer_tasks.json")
    }()
    
    private var networkMonitor: NWPathMonitor?
    private let monitorQueue = DispatchQueue(label: "com.selfie2pro.networkMonitor")
    private var isNetworkAvailable: Bool = false
    
    /// 线程安全锁
    private let lock = NSLock()
    
    // MARK: - Life Cycle
    
    private override init() {
        super.init()
        
        setupBackgroundSessions()
        createResumeDataDirectory()
        restoreBackgroundTasks()
        configImageCache()
    }
    
    /// 设置后台会话
    private func setupBackgroundSessions() {
        // 后台下载会话配置
        let downloadConfig = URLSessionConfiguration.background(withIdentifier: BUDNetworkManager.backgroundDownloadIdentifier)
        downloadConfig.isDiscretionary = false
        downloadConfig.sessionSendsLaunchEvents = true
        downloadConfig.shouldUseExtendedBackgroundIdleMode = true
        downloadConfig.timeoutIntervalForResource = 60 * 60 * 24 // 24小时超时
        
        backgroundDownloadSession = URLSession(
            configuration: downloadConfig,
            delegate: self,
            delegateQueue: nil
        )
        
        // 后台上传会话配置
        let uploadConfig = URLSessionConfiguration.background(withIdentifier: BUDNetworkManager.backgroundUploadIdentifier)
        uploadConfig.isDiscretionary = false
        uploadConfig.sessionSendsLaunchEvents = true
        uploadConfig.shouldUseExtendedBackgroundIdleMode = true
        uploadConfig.timeoutIntervalForResource = 60 * 60 * 24 // 24小时超时
        
        backgroundUploadSession = URLSession(
            configuration: uploadConfig,
            delegate: self,
            delegateQueue: nil
        )
    }
    
    /// 创建断点续传数据存储目录
    private func createResumeDataDirectory() {
        try? FileManager.default.createDirectory(
            at: resumeDataStorageURL,
            withIntermediateDirectories: true
        )
    }
    
    // MARK: - Network Monitoring
    
    /// 开始监控网络状态
    func startNetworkMonitoring() {
        networkMonitor = NWPathMonitor()
        networkMonitor?.pathUpdateHandler = { [weak self] path in
            self?.handleNetworkPathUpdate(path)
        }
        networkMonitor?.start(queue: monitorQueue)
    }
    
    /// 停止监控网络状态
    func stopNetworkMonitoring() {
        networkMonitor?.cancel()
        networkMonitor = nil
    }
    
    private func handleNetworkPathUpdate(_ path: NWPath) {
        let isAvailable = path.status == .satisfied
        isNetworkAvailable = isAvailable
        
        if isAvailable {
            BUDLog("Network is available")
            // 网络恢复时，尝试恢复暂停的后台任务
            resumePendingBackgroundTasks()
        } else {
            BUDLog("Network is not available")
        }
    }
    
    /// 判断网络是否可用
    /// - Returns: 当前网络是否可用
    func isNetworkReachable() -> Bool {
        guard networkMonitor != nil else {
            return false
        }
        return isNetworkAvailable
    }
    
    deinit {
        stopNetworkMonitoring()
    }
    
    // MARK: - Public Methods
    
    /// 发送网络请求 (async/await)
    /// - Parameters:
    ///   - url: 请求地址
    ///   - method: 请求方法
    ///   - parameters: 请求参数
    ///   - headers: 请求头
    /// - Returns: 解码后的响应数据
    func request<T: Codable>(
        _ url: String,
        method: HTTPMethod = .get,
        parameters: Parameters? = nil,
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders
    ) async throws -> T {
        return try await withCheckedThrowingContinuation { continuation in
            request(url,
                    method: method,
                    parameters: parameters,
                    headers: headers) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// 发送网络请求 (回调方式)
    /// - Parameters:
    ///   - url: 请求地址
    ///   - method: 请求方法
    ///   - parameters: 请求参数
    ///   - headers: 请求头
    ///   - completion: 完成回调
    func request<T: Codable>(
        _ url: String,
        method: HTTPMethod = .get,
        parameters: Parameters? = nil,
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        completion: @escaping (Result<T, Error>) -> Void
    ) {
        BUDLog("[🛜] request: \(method) \(url)")
        
        let encoding: ParameterEncoding = method == .get ? URLEncoding.default : JSONEncoding.default
        
        session.request(
            url,
            method: method,
            parameters: parameters,
            encoding: encoding,
            headers: headers
        )
        .validate()
        .responseDecodable(of: T.self) { response in
            switch response.result {
            case .success(let value):
                completion(.success(value))
                BUDLog("""
                [🛜] response:
                    url:        \(url)
                    headers:    \(headers.dictionary))
                    parameters: \(parameters ?? [:])
                    bodyHeader: \((response.response?.allHeaderFields as? [String: String]) ?? [:])
                    body:       \(value.toDictionary() ?? [:])\n
                """)
            case .failure(let error):
                completion(.failure(error))
                BUDLog("""
                [🛜] response:
                    url:        \(url)
                    headers:    \(headers.dictionary))
                    parameters: \(parameters ?? [:])
                    error:      \(error)\n
                """)
            }
        }
    }
    
    /// 上传文件 (async/await)
    /// - Parameters:
    ///   - url: 上传地址
    ///   - datas: 文件数据
    ///   - name: 文件参数名
    ///   - fileName: 文件名
    ///   - mimeType: 文件类型
    ///   - parameters: 附加参数
    ///   - headers: 请求头
    /// - Returns: 解码后的响应数据
    func upload<T: Codable>(
        _ url: String,
        method: HTTPMethod = .post,
        files: [BUDNetworkFilePayload],
        name: String,
        parameters: Parameters? = nil,
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        progress: ((Double) -> Void)? = nil
    ) async throws -> T {
        return try await withCheckedThrowingContinuation { continuation in
            upload(url,
                   method: method,
                   files: files,
                   name: name,
                   parameters: parameters,
                   headers: headers,
                   progress: progress) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// 上传文件 (回调方式)
    /// - Parameters:
    ///   - url: 上传地址
    ///   - datas: 文件数据数组
    ///   - name: 文件参数名
    ///   - fileName: 文件名
    ///   - mimeType: 文件类型
    ///   - parameters: 附加参数
    ///   - headers: 请求头
    ///   - completion: 完成回调
    func upload<T: Codable>(
        _ url: String,
        method: HTTPMethod = .post,
        files: [BUDNetworkFilePayload],
        name: String,
        parameters: Parameters? = nil,
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        progress: ((Double) -> Void)? = nil,
        completion: @escaping (Result<T, Error>) -> Void
    ) {
        BUDLog("[🛜] request: \(url)")
        
        AF.upload(
            multipartFormData: { multipartFormData in
                for file in files {
                    multipartFormData.append(
                        file.data,
                        withName: name,
                        fileName: file.fileName,
                        mimeType: file.mimeType
                    )
                }
                
                // 添加其他参数
                if let parameters = parameters {
                    for (key, value) in parameters {
                        if let data = "\(value)".data(using: .utf8) {
                            multipartFormData.append(data, withName: key)
                        }
                    }
                }
                BUDLog("multipartFormData: \(multipartFormData)")
            },
            to: url,
            method: method,
            headers: headers
        )
        .validate()
        .uploadProgress { progressModel in
            BUDLog("upload progress: \(progressModel.fractionCompleted)")
            progress?(progressModel.fractionCompleted)
        }
        .responseDecodable(of: T.self) { response in
            switch response.result {
            case .success(let value):
                completion(.success(value))
                BUDLog("""
                [🛜] response:
                url:        \(url)
                headers:    \(headers.dictionary))
                parameters: \(parameters ?? [:])
                bodyHeader: \((response.response?.allHeaderFields as? [String: String]) ?? [:])
                body:       \(value.toDictionary() ?? [:])\n
                """)
            case .failure(let error):
                completion(.failure(error))
                BUDLog("""
                [🛜] response:
                url:        \(url)
                headers:    \(headers.dictionary))
                parameters: \(parameters ?? [:])
                error:      \(error)\n
                """)
            }
        }
    }
    
    /// 下载文件 (async/await)
    /// - Parameters:
    ///   - url: 下载地址
    ///   - destination: 文件保存路径
    ///   - headers: 请求头
    ///   - progress: 进度回调
    /// - Returns: 下载文件的URL
    func download(
        _ url: String,
        destination: URL,
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        progress: ((Double) -> Void)? = nil
    ) async throws -> URL {
        return try await withCheckedThrowingContinuation { continuation in
            download(url,
                     destination: destination,
                     headers: headers,
                     progress: progress) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// 下载文件 (回调方式)
    /// - Parameters:
    ///   - url: 下载地址
    ///   - destination: 文件保存路径
    ///   - headers: 请求头
    ///   - progress: 下载进度回调
    ///   - completion: 完成回调
    func download(
        _ url: String,
        destination: URL,
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        progress: ((Double) -> Void)? = nil,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        let destination: DownloadRequest.Destination = { _, _ in
            return (destination, [.removePreviousFile, .createIntermediateDirectories])
        }
        
        downloadSession.download(
            url,
            method: .get,
            headers: headers,
            to: destination
        )
        .downloadProgress { progressModel in
            BUDLog("download progress: \(progressModel.fractionCompleted)")
            progress?(progressModel.fractionCompleted)
        }
        .response { response in
            BUDLog("""
            [🛜]download:
            url:        \(url)
            headers:    \(headers.dictionary)
            response:   \(String(describing: response))\n
            """)
            
            switch response.result {
            case .success(let url):
                if let url = url {
                    completion(.success(url))
                } else {
                    completion(.failure(BUDNetworkError.downloadFailed))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - Background Download (支持后台和断点续传)
    
    /// 后台下载文件 (async/await) - 支持断点续传
    /// - Parameters:
    ///   - url: 下载地址
    ///   - destination: 文件保存路径
    ///   - taskId: 任务ID，用于断点续传
    ///   - headers: 请求头
    ///   - progress: 进度回调
    /// - Returns: 下载文件的URL
    func backgroundDownload(
        _ url: String,
        destination: URL,
        taskId: String,
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        progress: ((Double) -> Void)? = nil
    ) async throws -> URL {
        return try await withCheckedThrowingContinuation { [weak self] continuation in
            self?.backgroundDownload(
                url,
                destination: destination,
                taskId: taskId,
                headers: headers,
                progress: progress
            ) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// 后台下载文件 (回调方式) - 支持断点续传
    /// - Parameters:
    ///   - url: 下载地址
    ///   - destination: 文件保存路径
    ///   - taskId: 任务ID，用于断点续传
    ///   - headers: 请求头
    ///   - progress: 下载进度回调
    ///   - completion: 完成回调
    func backgroundDownload(
        _ url: String,
        destination: URL,
        taskId: String,
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        progress: ((Double) -> Void)? = nil,
        completion: @escaping (Result<URL, Error>) -> Void
    ) {
        BUDLog("[🛜] background download start: \(url), taskId: \(taskId)")
        
        // 创建请求
        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = "GET"
        
        // 添加请求头
        for header in headers {
            request.setValue(header.value, forHTTPHeaderField: header.name)
        }
        
        var downloadTask: URLSessionDownloadTask
        
        // 检查是否有断点续传数据
        if let resumeData = loadResumeData(for: taskId) {
            BUDLog("[🛜] resuming download with saved data for taskId: \(taskId)")
            downloadTask = backgroundDownloadSession.downloadTask(withResumeData: resumeData)
        } else {
            downloadTask = backgroundDownloadSession.downloadTask(with: request)
        }
        
        // 保存任务信息
        let transferTask = BUDBackgroundTransferTask(
            taskId: taskId,
            type: .download,
            url: url,
            destinationPath: destination.path,
            sourcePath: nil,
            resumeData: nil,
            createdAt: Date()
        )
        
        lock.lock()
        backgroundTasks[taskId] = transferTask
        taskIdMapping[taskId] = downloadTask.taskIdentifier
        reverseTaskIdMapping[downloadTask.taskIdentifier] = taskId
        downloadTaskCallbacks[downloadTask.taskIdentifier] = (progress, completion)
        lock.unlock()
        
        // 保存任务信息到磁盘
        saveBackgroundTasks()
        
        downloadTask.resume()
    }
    
    /// 暂停后台下载并保存断点续传数据
    /// - Parameter taskId: 任务ID
    func pauseBackgroundDownload(taskId: String) {
        lock.lock()
        guard let sessionTaskId = taskIdMapping[taskId] else {
            lock.unlock()
            return
        }
        lock.unlock()
        
        backgroundDownloadSession.getTasksWithCompletionHandler { [weak self] _, _, downloadTasks in
            guard let self = self else { return }
            
            if let task = downloadTasks.first(where: { $0.taskIdentifier == sessionTaskId }) {
                task.cancel(byProducingResumeData: { resumeData in
                    if let resumeData = resumeData {
                        self.saveResumeData(resumeData, for: taskId)
                        BUDLog("[🛜] download paused and resume data saved for taskId: \(taskId)")
                    }
                })
            }
        }
    }
    
    /// 取消后台下载
    /// - Parameter taskId: 任务ID
    func cancelBackgroundDownload(taskId: String) {
        lock.lock()
        guard let sessionTaskId = taskIdMapping[taskId] else {
            lock.unlock()
            return
        }
        lock.unlock()
        
        backgroundDownloadSession.getTasksWithCompletionHandler { [weak self] _, _, downloadTasks in
            guard let self = self else { return }
            
            if let task = downloadTasks.first(where: { $0.taskIdentifier == sessionTaskId }) {
                task.cancel()
            }
            
            // 清理数据
            self.clearResumeData(for: taskId)
            self.cleanupTask(sessionTaskId: sessionTaskId, taskId: taskId)
        }
    }
    
    // MARK: - Background Upload (支持后台上传)
    
    /// 后台上传文件 (async/await)
    /// - Parameters:
    ///   - url: 上传地址
    ///   - fileURL: 本地文件路径
    ///   - taskId: 任务ID
    ///   - headers: 请求头
    ///   - progress: 进度回调
    /// - Returns: 响应数据
    func backgroundUpload(
        _ url: String,
        fileURL: URL,
        taskId: String,
        method: String = "PUT",
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        progress: ((Double) -> Void)? = nil
    ) async throws -> Data {
        return try await withCheckedThrowingContinuation { [weak self] continuation in
            self?.backgroundUpload(
                url,
                fileURL: fileURL,
                taskId: taskId,
                method: method,
                headers: headers,
                progress: progress
            ) { result in
                continuation.resume(with: result)
            }
        }
    }
    
    /// 后台上传文件 (回调方式)
    /// - Parameters:
    ///   - url: 上传地址
    ///   - fileURL: 本地文件路径
    ///   - taskId: 任务ID
    ///   - headers: 请求头
    ///   - progress: 进度回调
    ///   - completion: 完成回调
    func backgroundUpload(
        _ url: String,
        fileURL: URL,
        taskId: String,
        method: String = "PUT",
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        progress: ((Double) -> Void)? = nil,
        completion: @escaping (Result<Data, Error>) -> Void
    ) {
        BUDLog("[🛜] background upload start: \(url), taskId: \(taskId)")
        
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            completion(.failure(BUDNetworkError.uploadFileMissing))
            return
        }
        
        // 创建请求
        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = method
        
        // 添加请求头
        for header in headers {
            request.setValue(header.value, forHTTPHeaderField: header.name)
        }
        
        let uploadTask = backgroundUploadSession.uploadTask(with: request, fromFile: fileURL)
        
        // 保存任务信息
        let transferTask = BUDBackgroundTransferTask(
            taskId: taskId,
            type: .upload,
            url: url,
            destinationPath: nil,
            sourcePath: fileURL.path,
            resumeData: nil,
            createdAt: Date()
        )
        
        lock.lock()
        backgroundTasks[taskId] = transferTask
        taskIdMapping[taskId] = uploadTask.taskIdentifier
        reverseTaskIdMapping[uploadTask.taskIdentifier] = taskId
        uploadTaskCallbacks[uploadTask.taskIdentifier] = (progress, completion)
        lock.unlock()
        
        // 保存任务信息到磁盘
        saveBackgroundTasks()
        
        uploadTask.resume()
    }
    
    /// 后台上传 multipart 表单数据 (async/await)
    /// - Parameters:
    ///   - url: 上传地址
    ///   - files: 文件数据
    ///   - name: 文件参数名
    ///   - taskId: 任务ID
    ///   - parameters: 附加参数
    ///   - headers: 请求头
    ///   - progress: 进度回调
    /// - Returns: 响应数据
    func backgroundUploadMultipart<T: Codable>(
        _ url: String,
        files: [BUDNetworkFilePayload],
        name: String,
        taskId: String,
        parameters: Parameters? = nil,
        headers: HTTPHeaders = BUDNetworkConfig.defaultHeaders,
        progress: ((Double) -> Void)? = nil
    ) async throws -> T {
        // 先将 multipart 数据写入临时文件
        let tempFileURL = try createMultipartTempFile(
            files: files,
            name: name,
            parameters: parameters
        )
        
        // 构建请求头
        var uploadHeaders = headers
        let boundary = extractBoundary(from: tempFileURL)
        uploadHeaders.update(.contentType("multipart/form-data; boundary=\(boundary)"))
        
        let responseData = try await backgroundUpload(
            url,
            fileURL: tempFileURL,
            taskId: taskId,
            method: "POST",
            headers: uploadHeaders,
            progress: progress
        )
        
        // 清理临时文件
        try? FileManager.default.removeItem(at: tempFileURL)
        
        // 解码响应
        let decoder = JSONDecoder()
        return try decoder.decode(T.self, from: responseData)
    }
    
    /// 取消后台上传
    /// - Parameter taskId: 任务ID
    func cancelBackgroundUpload(taskId: String) {
        lock.lock()
        guard let sessionTaskId = taskIdMapping[taskId] else {
            lock.unlock()
            return
        }
        lock.unlock()
        
        backgroundUploadSession.getTasksWithCompletionHandler { [weak self] _, uploadTasks, _ in
            guard let self = self else { return }
            
            if let task = uploadTasks.first(where: { $0.taskIdentifier == sessionTaskId }) {
                task.cancel()
            }
            
            self.cleanupTask(sessionTaskId: sessionTaskId, taskId: taskId)
        }
    }
    
    // MARK: - Resume Data Management
    
    /// 保存断点续传数据到磁盘
    private func saveResumeData(_ data: Data, for taskId: String) {
        let fileURL = resumeDataStorageURL.appendingPathComponent("\(taskId).resumedata")
        try? data.write(to: fileURL)
        
        lock.lock()
        if var task = backgroundTasks[taskId] {
            task.resumeData = data
            backgroundTasks[taskId] = task
        }
        lock.unlock()
        
        saveBackgroundTasks()
    }
    
    /// 从磁盘加载断点续传数据
    func loadResumeData(for taskId: String) -> Data? {
        let fileURL = resumeDataStorageURL.appendingPathComponent("\(taskId).resumedata")
        return try? Data(contentsOf: fileURL)
    }
    
    /// 清理断点续传数据
    func clearResumeData(for taskId: String) {
        let fileURL = resumeDataStorageURL.appendingPathComponent("\(taskId).resumedata")
        try? FileManager.default.removeItem(at: fileURL)
        
        lock.lock()
        if var task = backgroundTasks[taskId] {
            task.resumeData = nil
            backgroundTasks[taskId] = task
        }
        lock.unlock()
    }
    
    /// 检查是否有断点续传数据
    func hasResumeData(for taskId: String) -> Bool {
        let fileURL = resumeDataStorageURL.appendingPathComponent("\(taskId).resumedata")
        return FileManager.default.fileExists(atPath: fileURL.path)
    }
    
    // MARK: - Background Tasks Persistence
    
    /// 保存后台任务信息到磁盘
    private func saveBackgroundTasks() {
        lock.lock()
        let tasksToSave = backgroundTasks
        lock.unlock()
        
        do {
            let data = try JSONEncoder().encode(tasksToSave)
            try data.write(to: backgroundTasksStorageURL)
        } catch {
            BUDLog("[🛜] save background tasks failed: \(error)")
        }
    }
    
    /// 从磁盘恢复后台任务信息
    private func restoreBackgroundTasks() {
        guard FileManager.default.fileExists(atPath: backgroundTasksStorageURL.path) else { return }
        
        do {
            let data = try Data(contentsOf: backgroundTasksStorageURL)
            let tasks = try JSONDecoder().decode([String: BUDBackgroundTransferTask].self, from: data)
            
            lock.lock()
            backgroundTasks = tasks
            lock.unlock()
            
            BUDLog("[🛜] restored \(tasks.count) background tasks")
        } catch {
            BUDLog("[🛜] restore background tasks failed: \(error)")
        }
    }
    
    /// 恢复待处理的后台任务
    private func resumePendingBackgroundTasks() {
        // 检查并恢复有断点续传数据的下载任务
        lock.lock()
        let pendingTasks = backgroundTasks.filter { hasResumeData(for: $0.key) }
        lock.unlock()
        
        for (taskId, task) in pendingTasks {
            if task.type == .download, let destinationPath = task.destinationPath {
                BUDLog("[🛜] resuming pending download task: \(taskId)")
                backgroundDownload(
                    task.url,
                    destination: URL(fileURLWithPath: destinationPath),
                    taskId: taskId
                ) { result in
                    switch result {
                    case .success:
                        BUDLog("[🛜] resumed download completed: \(taskId)")
                    case .failure(let error):
                        BUDLog("[🛜] resumed download failed: \(taskId), error: \(error)")
                    }
                }
            }
        }
    }
    
    // MARK: - Helper Methods
    
    /// 创建 multipart 临时文件
    private func createMultipartTempFile(
        files: [BUDNetworkFilePayload],
        name: String,
        parameters: Parameters?
    ) throws -> URL {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        
        // 添加文件数据
        for file in files {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(file.fileName)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: \(file.mimeType)\r\n\r\n".data(using: .utf8)!)
            body.append(file.data)
            body.append("\r\n".data(using: .utf8)!)
        }
        
        // 添加其他参数
        if let parameters = parameters {
            for (key, value) in parameters {
                body.append("--\(boundary)\r\n".data(using: .utf8)!)
                body.append("Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n".data(using: .utf8)!)
                body.append("\(value)\r\n".data(using: .utf8)!)
            }
        }
        
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        
        // 写入临时文件
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("upload_\(UUID().uuidString)_\(boundary).tmp")
        try body.write(to: tempURL)
        
        return tempURL
    }
    
    /// 从临时文件名中提取 boundary
    private func extractBoundary(from fileURL: URL) -> String {
        let fileName = fileURL.lastPathComponent
        if let range = fileName.range(of: "Boundary-"),
           let endRange = fileName.range(of: ".tmp") {
            return String(fileName[range.lowerBound..<endRange.lowerBound])
        }
        return "Boundary-\(UUID().uuidString)"
    }
    
    /// 清理任务数据
    private func cleanupTask(sessionTaskId: Int, taskId: String) {
        lock.lock()
        downloadTaskCallbacks.removeValue(forKey: sessionTaskId)
        uploadTaskCallbacks.removeValue(forKey: sessionTaskId)
        taskIdMapping.removeValue(forKey: taskId)
        reverseTaskIdMapping.removeValue(forKey: sessionTaskId)
        backgroundTasks.removeValue(forKey: taskId)
        lock.unlock()
        
        saveBackgroundTasks()
    }
    
    /// 获取后台任务状态
    func getBackgroundTaskStatus(taskId: String) -> BUDBackgroundTransferTask? {
        lock.lock()
        let task = backgroundTasks[taskId]
        lock.unlock()
        return task
    }
    
    /// 获取所有后台任务
    func getAllBackgroundTasks() -> [BUDBackgroundTransferTask] {
        lock.lock()
        let tasks = Array(backgroundTasks.values)
        lock.unlock()
        return tasks
    }
    
    // MARK: - Private Method
    
    /// 配置图片缓存
    private func configImageCache() {
        let cache = ImageCache.default
        
        // 设置内存缓存大小为 500 MB
        cache.memoryStorage.config.totalCostLimit = 500 * 1024 * 1024

        // 设置内存缓存最多存储 150 张图片
        cache.memoryStorage.config.countLimit = 150

        // 设置内存缓存过期时间为 1 天
        cache.memoryStorage.config.expiration = .days(1)

        // 设置磁盘缓存大小限制为 1 GB
        cache.diskStorage.config.sizeLimit = 1000 * 1024 * 1024

        // 设置磁盘缓存永不过期
        cache.diskStorage.config.expiration = .never
    }
    
}

// MARK: - URLSessionDelegate

extension BUDNetworkManager: URLSessionDelegate {
    
    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async { [weak self] in
            if session.configuration.identifier == BUDNetworkManager.backgroundDownloadIdentifier {
                self?.backgroundDownloadCompletionHandler?()
                self?.backgroundDownloadCompletionHandler = nil
            } else if session.configuration.identifier == BUDNetworkManager.backgroundUploadIdentifier {
                self?.backgroundUploadCompletionHandler?()
                self?.backgroundUploadCompletionHandler = nil
            }
        }
    }
}

// MARK: - URLSessionDownloadDelegate

extension BUDNetworkManager: URLSessionDownloadDelegate {
    
    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let taskIdentifier = downloadTask.taskIdentifier
        
        lock.lock()
        let taskId = reverseTaskIdMapping[taskIdentifier]
        let callback = downloadTaskCallbacks[taskIdentifier]
        let task = taskId.flatMap { backgroundTasks[$0] }
        lock.unlock()
        
        guard let destinationPath = task?.destinationPath else {
            callback?.completion(.failure(BUDNetworkError.downloadFailed))
            return
        }
        
        let destinationURL = URL(fileURLWithPath: destinationPath)
        
        do {
            // 确保目录存在
            try FileManager.default.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            
            // 如果目标文件已存在，先删除
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            
            // 移动文件
            try FileManager.default.moveItem(at: location, to: destinationURL)
            
            BUDLog("[🛜] background download completed: \(destinationURL.path)")
            
            DispatchQueue.main.async {
                callback?.completion(.success(destinationURL))
            }
            
            // 清理断点续传数据
            if let taskId = taskId {
                clearResumeData(for: taskId)
                cleanupTask(sessionTaskId: taskIdentifier, taskId: taskId)
            }
            
        } catch {
            BUDLog("[🛜] background download move file failed: \(error)")
            DispatchQueue.main.async {
                callback?.completion(.failure(error))
            }
        }
    }
    
    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let taskIdentifier = downloadTask.taskIdentifier
        
        lock.lock()
        let callback = downloadTaskCallbacks[taskIdentifier]
        lock.unlock()
        
        guard totalBytesExpectedToWrite > 0 else { return }
        
        let progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        BUDLog("[🛜] background download progress: \(progress)")
        
        DispatchQueue.main.async {
            callback?.progress?(progress)
        }
    }
    
    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didResumeAtOffset fileOffset: Int64,
        expectedTotalBytes: Int64
    ) {
        BUDLog("[🛜] download resumed at offset: \(fileOffset)")
    }
}

// MARK: - URLSessionTaskDelegate

extension BUDNetworkManager: URLSessionTaskDelegate {
    
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        let taskIdentifier = task.taskIdentifier
        
        lock.lock()
        let taskId = reverseTaskIdMapping[taskIdentifier]
        let downloadCallback = downloadTaskCallbacks[taskIdentifier]
        let uploadCallback = uploadTaskCallbacks[taskIdentifier]
        lock.unlock()
        
        if let error = error {
            // 检查是否可以恢复下载
            if let nsError = error as NSError?,
               nsError.domain == NSURLErrorDomain,
               let resumeData = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data,
               let taskId = taskId {
                saveResumeData(resumeData, for: taskId)
                BUDLog("[🛜] download interrupted, resume data saved for taskId: \(taskId)")
            }
            
            BUDLog("[🛜] background task failed: \(error)")
            
            DispatchQueue.main.async {
                downloadCallback?.completion(.failure(error))
                uploadCallback?.completion(.failure(error))
            }
        }
        
        // 清理上传回调（下载回调在 didFinishDownloadingTo 中处理）
        if uploadCallback != nil, let taskId = taskId {
            cleanupTask(sessionTaskId: taskIdentifier, taskId: taskId)
        }
    }
    
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        let taskIdentifier = task.taskIdentifier
        
        lock.lock()
        let callback = uploadTaskCallbacks[taskIdentifier]
        lock.unlock()
        
        guard totalBytesExpectedToSend > 0 else { return }
        
        let progress = Double(totalBytesSent) / Double(totalBytesExpectedToSend)
        BUDLog("[🛜] background upload progress: \(progress)")
        
        DispatchQueue.main.async {
            callback?.progress?(progress)
        }
    }
}

// MARK: - URLSessionDataDelegate

extension BUDNetworkManager: URLSessionDataDelegate {
    
    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive data: Data
    ) {
        let taskIdentifier = dataTask.taskIdentifier
        
        lock.lock()
        let callback = uploadTaskCallbacks[taskIdentifier]
        let taskId = reverseTaskIdMapping[taskIdentifier]
        lock.unlock()
        
        // 检查 HTTP 状态码
        let httpResponse = dataTask.response as? HTTPURLResponse
        let statusCode = httpResponse?.statusCode ?? 0
        
        BUDLog("[🛜] background upload response - statusCode: \(statusCode), data: \(data.count) bytes")
        
        // 判断是否成功（2xx 状态码表示成功）
        let isSuccess = statusCode == 200
        
        DispatchQueue.main.async { [weak self] in
            if isSuccess {
                callback?.completion(.success(data))
            } else {
                // 上传失败，根据状态码生成错误
                let errorMessage = HTTPURLResponse.localizedString(forStatusCode: statusCode)
                let error = BUDNetworkError.serverError(code: statusCode, message: errorMessage)
                callback?.completion(.failure(error))
                BUDLog("[🛜] background upload failed - statusCode: \(statusCode), message: \(errorMessage)")
            }
            
            if let taskId = taskId {
                self?.cleanupTask(sessionTaskId: taskIdentifier, taskId: taskId)
            }
        }
    }
}
