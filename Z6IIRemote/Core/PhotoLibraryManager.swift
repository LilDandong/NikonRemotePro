import Foundation
import UIKit
import Photos

/// 系统相册保存与导出管理器 (PhotoLibraryManager)
@MainActor
public class PhotoLibraryManager {
    public static let shared = PhotoLibraryManager()
    
    private init() {}
    
    /// 保存 UIImage 到 iPhone 系统相册
    public func saveImageToPhotoLibrary(_ image: UIImage) async throws -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw CameraError.connectionFailed("未获得访问 iPhone 相册的权限，请在手机【设置 -> 尼康极控 Pro】中开启相册写入权限")
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { success, error in
                if success {
                    continuation.resume(returning: true)
                } else {
                    continuation.resume(throwing: CameraError.connectionFailed(error?.localizedDescription ?? "保存相册失败"))
                }
            }
        }
    }
    
    /// 保存原始文件数据 (RAW / JPEG / MOV) 到 iPhone 系统相册
    public func saveDataToPhotoLibrary(data: Data, isVideo: Bool = false) async throws -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw CameraError.connectionFailed("未获得访问 iPhone 相册的权限，请在设置中开启")
        }
        
        // 写入临时文件然后导入 PhotoKit
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + (isVideo ? ".mov" : ".jpg"))
        try data.write(to: tempURL)
        
        return try await withCheckedThrowingContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                if isVideo {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: tempURL)
                } else {
                    PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: tempURL)
                }
            }) { success, error in
                try? FileManager.default.removeItem(at: tempURL)
                if success {
                    continuation.resume(returning: true)
                } else {
                    continuation.resume(throwing: CameraError.connectionFailed(error?.localizedDescription ?? "保存相册失败"))
                }
            }
        }
    }
}
