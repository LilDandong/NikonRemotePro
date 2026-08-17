import Foundation
import NetworkExtension

/// iOS 应用内原生 Wi-Fi 热点连接管理器 (NEHotspotConfigurationManager)
/// 允许用户在不离开 App 的情况下，弹出 iOS 原生系统弹窗直接加入相机的 Wi-Fi 热点
@MainActor
public class HotspotManager: ObservableObject {
    @Published public private(set) var isConnectingHotspot: Bool = false
    @Published public var hotspotError: String? = nil
    
    public init() {}
    
    /// 在 App 内部发起加入相机 Wi-Fi 热点的请求 (触发系统原生 [加入 Wi-Fi] 弹窗)
    public func connectToCameraHotspot(ssid: String = "Z6II_Camera", passphrase: String? = nil) async throws -> Bool {
        #if os(iOS)
        isConnectingHotspot = true
        hotspotError = nil
        
        let configuration: NEHotspotConfiguration
        if let passphrase = passphrase, !passphrase.isEmpty {
            configuration = NEHotspotConfiguration(ssid: ssid, passphrase: passphrase, isWEP: false)
        } else {
            configuration = NEHotspotConfiguration(ssid: ssid)
        }
        
        configuration.joinOnce = false
        
        return try await withCheckedThrowingContinuation { continuation in
            NEHotspotConfigurationManager.shared.apply(configuration) { error in
                Task { @MainActor in
                    self.isConnectingHotspot = false
                    if let error = error {
                        self.hotspotError = error.localizedDescription
                        continuation.resume(throwing: CameraError.connectionFailed(error.localizedDescription))
                    } else {
                        // 成功加入 Wi-Fi 热点
                        continuation.resume(returning: true)
                    }
                }
            }
        }
        #else
        // macOS 上提示
        throw CameraError.connectionFailed("App 内原生系统 Wi-Fi 弹窗为 iOS 专属功能")
        #endif
    }
}
