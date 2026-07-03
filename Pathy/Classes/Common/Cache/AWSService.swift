import AWSS3
import Foundation
import os

public class AWSService {
    private lazy var regionType = AWSRegionType.USWest1
    private lazy var poolID = {
        switch regionType {
        case .USWest1:
            return "us-west-1:1d4b51d3-3f5b-41a6-a335-18223545efce"
        case .APSoutheast1:
            return "ap-southeast-1:097a834a-994c-4cb6-a48b-7426691304c4"
        case .APNortheast1:
            return "ap-northeast-1:8ffaaee5-85be-44e0-ae47-490b4a4c4cf5"
        case .EUCentral1:
            return "eu-central-1:2fe5ff1e-67d6-4271-a80a-4318458f56fb"
        default:
            return "us-west-1:1c71bd11-c1f2-4907-ad0c-c21c128558ba"
        }
    }()
    private lazy var bucket = "ai-bud-bucket"
    private lazy var baseURL = URL(
        string: "https://ai-bud-bucket.s3-accelerate.amazonaws.com"
    )!
    private lazy var serviceKey =
        "\(Bundle.main.bundleIdentifier ?? "com.bud.service").customService"
    private lazy var service = AWSS3TransferUtility.s3TransferUtility(
        forKey: serviceKey
    )

    private let logger = os.Logger(subsystem: "AWSService", category: "API")

    public static let shared = AWSService()

    private init() {
        let provider = AWSCognitoCredentialsProvider(
            regionType: regionType,
            identityPoolId: poolID
        )
        guard
            let configuration = AWSServiceConfiguration(
                region: regionType,
                credentialsProvider: provider
            )
        else {
            fatalError("Unable config AWS service")
        }
        configuration.timeoutIntervalForResource = 10
        configuration.timeoutIntervalForRequest = 10

        let config = AWSS3TransferUtilityConfiguration()
        config.timeoutIntervalForResource = 10
        config.isAccelerateModeEnabled = true

        AWSS3TransferUtility.register(
            with: configuration,
            transferUtilityConfiguration: config,
            forKey: serviceKey
        )
//        AWSLogger.default().logLevel = .verbose
    }

}
extension AWSService {
    public enum FileType {
        case image(String)
        var key: String {
					let formatter = DateFormatter()
					formatter.dateFormat = "yyyyMMdd"
					let today = formatter.string(from: Date())
            let weekOfYear = Calendar.current.component(
                .weekOfYear,
                from: Date()
            )
            switch self {
            case .image(let string):
                return
                    "talkify/image/\(today)-\(weekOfYear)-\(UUID().uuidString).\(string)"
            }
        }
        var contentType: String {
            switch self {
            case .image(let string):
                return "image/\(string)"
            }
        }
    }

    public func upload(
        data: Data,
        type: FileType,
        customKey: String? = nil,
        onProgress: ((Double) -> Void)? = nil
    ) async throws -> String {
        let key = type.key
        let fileURL = baseURL.appendingPathComponent(key)

        return try await withCheckedThrowingContinuation { cont in
            // --- Expression & 进度 ---
            let expr = AWSS3TransferUtilityUploadExpression()
            if let onProgress {
                expr.progressBlock = { _, p in
                    onProgress(
                        Double(p.completedUnitCount)
                            / Double(p.totalUnitCount)
                    )
                }
            }
            // --- 发起上传 ---
            guard let service else {
                cont.resume(throwing: NSError(domain: "AWSService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Upload fails :("]))
                return
            }
            service.uploadData(
                data,
                bucket: bucket,
                key: key,
                contentType: type.contentType,
                expression: expr
            ) { task, err in
                if err != nil {  // ✔︎ 启动即失败
                    cont.resume(throwing: NSError(domain: "AWSService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Upload fails :("]))
                } else {
                    cont.resume(returning: fileURL.absoluteString)
                }
            }
        }
    }
}
