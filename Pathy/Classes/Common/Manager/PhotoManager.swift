import UIKit
import Photos
import PhotosUI

/// 照片管理类
class PhotoManager {
    
    // MARK: - Types
    
    enum PhotoError: Error {
        case permissionDenied
        case saveFailed
        case fetchFailed
        case delectFailed
        
        var errorMessage: String {
            switch self {
            case .permissionDenied:
                return "Photo access permission is required to use this feature"
            case .fetchFailed:
                return "Failed to retrieve photo, please try again later"
            case .saveFailed:
                return "Save failed, please try again later"
            case .delectFailed:
                return "Delect failed, please try again later"
            }
        }
    }
    
    // MARK: - Properties
    
    static let shared = PhotoManager()
    
    /// 权限状态
    var status: PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }
    
    /// 是否有权限
    var hasPermission: Bool {
        status == .authorized || status == .limited
    }
    
    /// 私密访问照片回调
    private var privateAccessPhotosCompletion: ((Result<[UIImage], PhotoError>) -> Void)?
    
    // MARK: - Life Cycle
    
    private init() {}
    
    // MARK: - Public Methods
    
    /// 检查相册权限（回调版本）
    func checkPhotoLibraryPermission(completion: @escaping (Bool) -> Void) {
        let status = PHPhotoLibrary.authorizationStatus()
        
        switch status {
        case .authorized, .limited:
            completion(true)
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization { status in
                DispatchQueue.main.async {
                    completion(status == .authorized || status == .limited)
                }
            }
        default:
            completion(false)
        }
    }
    
    /// 检查相册权限（async/await版本）
    func checkPhotoLibraryPermission() async -> Bool {
        let status = PHPhotoLibrary.authorizationStatus()
        
        switch status {
        case .authorized, .limited:
            return true
        case .notDetermined:
            let newStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            return newStatus == .authorized || newStatus == .limited
        default:
            return false
        }
    }
    
    /// 保存图片到相册
    func savePhoto(_ image: UIImage, completion: @escaping (Result<String, PhotoError>) -> Void) {
        checkPhotoLibraryPermission { [weak self] hasPermission in
            if hasPermission {
                self?.saveImageToPhotoLibrary(image, completion: completion)
            } else {
                completion(.failure(.permissionDenied))
            }
        }
    }
    
    /// 保存视频到相册
    func saveVideo(_ url: URL, completion: @escaping (Result<String, PhotoError>) -> Void) {
        checkPhotoLibraryPermission { [weak self] hasPermission in
            if hasPermission {
                self?.saveVideoToPhotoLibrary(url, completion: completion)
            } else {
                completion(.failure(.permissionDenied))
            }
        }
    }
    
    /// 删除图片根据localId——注意：会给用户进行系统级弹窗询问用户是否删除
    func removeLocalImage(with identifiers: [String]) async throws {
        // 校验权限
        let hasPermission = await PhotoManager.shared.checkPhotoLibraryPermission()
        guard hasPermission else {
            throw PhotoManager.PhotoError.permissionDenied
        }
        
        // 获取对应的 PHAsset
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        
        guard assets.count > 0 else {
            throw PhotoManager.PhotoError.delectFailed
        }
        
        var assetsArray: [PHAsset] = []
        assets.enumerateObjects { asset, _, _ in
            assetsArray.append(asset)
        }
        
        try await withCheckedThrowingContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(assetsArray as NSArray)
            }) { success, error in
                if success {
                    BUDLog("✅ 图片删除成功")
                    continuation.resume()
                } else {
                    BUDLog("❌ 删除失败: \(error?.localizedDescription ?? "未知错误")")
                    continuation.resume(throwing: error ?? PhotoManager.PhotoError.delectFailed)
                }
            }
        }
    }
    
    /// 删除相册
    func removeAlbum(with identifiers: [String]) async throws {
        let hasPermission = await PhotoManager.shared.checkPhotoLibraryPermission()
        guard hasPermission else {
            throw PhotoManager.PhotoError.permissionDenied
        }
        
        // 获取指定的相册
        let collections = PHAssetCollection.fetchAssetCollections(
            withLocalIdentifiers: identifiers,
            options: nil
        )
        
        guard collections.count > 0 else {
            throw PhotoManager.PhotoError.delectFailed
        }
        
        var collectionArray: [PHAssetCollection] = []
        collections.enumerateObjects { collection, _, _ in
            collectionArray.append(collection)
        }
        
        try await withCheckedThrowingContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                PHAssetCollectionChangeRequest.deleteAssetCollections(collectionArray as NSArray)
            }) { success, error in
                if success {
                    BUDLog("✅ 图片删除成功")
                    continuation.resume()
                } else {
                    BUDLog("❌ 删除失败: \(error?.localizedDescription ?? "未知错误")")
                    continuation.resume(throwing: error ?? PhotoManager.PhotoError.delectFailed)
                }
            }
        }
    }
    
    /// 获取相册中的图片
    func fetchPhotos(completion: @escaping (Result<[UIImage], PhotoError>) -> Void) {
        checkPhotoLibraryPermission { [weak self] hasPermission in
            if hasPermission {
                self?.fetchImagesFromPhotoLibrary(completion: completion)
            } else {
                completion(.failure(.permissionDenied))
            }
        }
    }
    
    /// 私密访问照片
    /// - Parameters:
    ///   - controller: 来源控制器
    ///   - selectionLimit: 可选照片数量
    ///   - completion: 完成回调
    func privateAccessPhotos(from controller: UIViewController,
                             selectionLimit: Int = 1,
                             completion: @escaping (Result<[UIImage], PhotoError>) -> Void) {
        var config = PHPickerConfiguration()
        config.selectionLimit = 1   // 可选照片数量
        config.filter = .images     // 只选择图片

        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        
        privateAccessPhotosCompletion = completion
        controller.present(picker, animated: true)
    }
    
    // MARK: - 相册相关
    
    /// 获取系统相册
    func fetchUserAlbums() -> [PHAssetCollection] {
        // 获取所有用户创建的相册
        let userAlbums = PHAssetCollection.fetchAssetCollections(
            with: .album,
            subtype: .albumRegular,
            options: nil
        )
        
        var collections: [PHAssetCollection] = []
        userAlbums.enumerateObjects { collection, _, _ in
            collections.append(collection)
        }
        
        return collections
    }
    
    /// 获取资源属于哪些相册
    func fetchAssetBelonging(containing asset: PHAsset) -> [PHAssetCollection] {
        // 获取“用户相册”
        let userAlbums = PHAssetCollection.fetchAssetCollectionsContaining(
            asset,
            with: .album,
            options: nil
        )
        
        var collections: [PHAssetCollection] = []
        userAlbums.enumerateObjects { collection, _, _ in
            collections.append(collection)
        }
        
        return collections
    }
    
    /// 将资源放到指定相册
    func addAsset(_ asset: PHAsset, to album: PHAssetCollection) async throws {
        try await withCheckedThrowingContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                // 创建相册变更请求
                let addAssetRequest = PHAssetCollectionChangeRequest(for: album)
                addAssetRequest?.addAssets([asset] as NSArray)
            }) { success, error in
                if success {
                    BUDLog("✅ 成功将资源加入相册：\(album.localizedTitle ?? "未命名相册")")
                    continuation.resume()
                } else {
                    BUDLog("❌ 添加失败：\(error?.localizedDescription ?? "未知错误")")
                    continuation.resume(throwing: error ?? PhotoError.saveFailed)
                }
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func saveImageToPhotoLibrary(_ image: UIImage, completion: @escaping (Result<String, PhotoError>) -> Void) {
        var assetIdentifier: String?
        PHPhotoLibrary.shared().performChanges({
            let request = PHAssetChangeRequest.creationRequestForAsset(from: image)
            assetIdentifier = request.placeholderForCreatedAsset?.localIdentifier
        }) { success, error in
            DispatchQueue.main.async {
                if success, let identifier = assetIdentifier {
                    completion(.success(identifier))
                } else {
                    completion(.failure(.saveFailed))
                }
            }
        }
    }
    
    private func saveVideoToPhotoLibrary(_ url: URL, completion: @escaping (Result<String, PhotoError>) -> Void) {
        var assetIdentifier: String?
        PHPhotoLibrary.shared().performChanges({
            let request = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            assetIdentifier = request?.placeholderForCreatedAsset?.localIdentifier
        }) { success, error in
            DispatchQueue.main.async {
                if success, let identifier = assetIdentifier {
                    completion(.success(identifier))
                } else {
                    completion(.failure(.saveFailed))
                }
            }
        }
    }
    
    private func fetchImagesFromPhotoLibrary(completion: @escaping (Result<[UIImage], PhotoError>) -> Void) {
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        
        let fetchResult = PHAsset.fetchAssets(with: .image, options: fetchOptions)
        var images: [UIImage] = []
        let imageManager = PHImageManager.default()
        let requestOptions = PHImageRequestOptions()
        requestOptions.isSynchronous = true
        requestOptions.deliveryMode = .highQualityFormat
        
        fetchResult.enumerateObjects { (asset, _, _) in
            imageManager.requestImage(for: asset,
                                    targetSize: CGSize(width: 800, height: 800),
                                    contentMode: .aspectFill,
                                    options: requestOptions) { image, _ in
                if let image = image {
                    images.append(image)
                }
            }
        }
        
        DispatchQueue.main.async {
            if !images.isEmpty {
                completion(.success(images))
            } else {
                completion(.failure(.fetchFailed))
            }
        }
    }
}

// MARK: - System Protocol (PHPickerViewControllerDelegate)

extension PhotoManager: PHPickerViewControllerDelegate {
    
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        Task {
            do {
                let images = try await loadImages(from: results)
                if images.isEmpty {
                    privateAccessPhotosCompletion?(.failure(.fetchFailed))
                } else {
                    privateAccessPhotosCompletion?(.success(images))
                }
            } catch {
                privateAccessPhotosCompletion?(.failure(.fetchFailed))
            }
            
            picker.dismiss(animated: true)
        }
    }
    
    private func loadImages(from results: [PHPickerResult]) async throws -> [UIImage] {
        var images: [UIImage] = []

        for result in results {
            if result.itemProvider.canLoadObject(ofClass: UIImage.self) {
                do {
                    let image = try await result.itemProvider.loadImage()
                    images.append(image)
                } catch {
                    // 单个失败可以选择忽略或抛出错误
                    BUDLog("Failed to load image: \(error)")
                }
            }
        }

        return images
    }

}

private extension NSItemProvider {
    func loadImage() async throws -> UIImage {
        try await withCheckedThrowingContinuation { continuation in
            self.loadObject(ofClass: UIImage.self) { object, error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else if let image = object as? UIImage {
                    continuation.resume(returning: image)
                } else {
                    continuation.resume(throwing: NSError(domain: "InvalidImage", code: -1, userInfo: nil))
                }
            }
        }
    }
}
