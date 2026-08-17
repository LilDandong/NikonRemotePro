import Foundation
import NetworkExtension
import UIKit

/// iOS 应用内原生 Wi-Fi 热点连接管理器 (NEHotspotConfigurationManager)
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
                        let nsError = error as NSError
                        // 判断是否为个人免费证书受限的 nehelper 错误 (Code 8 / Connection invalid)
                        if nsError.domain == NEHotspotConfigurationErrorDomain && (nsError.code == 8 || nsError.code == 1) {
                            let msg = "iOS 限制了个人免费证书的弹窗 API。请在手机【设置 -> Wi-Fi】连接相机热点后，轻按下方绿色的【已连 Wi-Fi，直接握手】即可控制！"
                            self.hotspotError = msg
                            continuation.resume(throwing: CameraError.connectionFailed(msg))
                        } else {
                            self.hotspotError = error.localizedDescription
                            continuation.resume(throwing: CameraError.connectionFailed(error.localizedDescription))
                        }
                    } else {
                        continuation.resume(returning: true)
                    }
                }
            }
        }
        #else
        throw CameraError.connectionFailed("App 内原生系统 Wi-Fi 弹窗为 iOS 专属功能")
        #endif
    }
    
    /// 辅助方法：一键直达系统设置页面
    public func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        }
    }
}
