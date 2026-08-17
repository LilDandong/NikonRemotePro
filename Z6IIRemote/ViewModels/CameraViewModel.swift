import Foundation
import Combine
import SwiftUI

@MainActor
public class CameraViewModel: ObservableObject {
    @Published public private(set) var connectionState: ConnectionState = .disconnected
    @Published public private(set) var cameraStatus: CameraStatusModel = CameraStatusModel()
    @Published public var errorMessage: String? = nil
    @Published public var showingErrorAlert: Bool = false
    
    public let discoveryService = BonjourDiscoveryService()
    public let hotspotManager = HotspotManager()
    
    private var activeService: CameraServiceProtocol
    private let mockAdapter = MockCameraAdapter()
    private let nikonAdapter = NikonSDKAdapter()
    
    private var cancellables = Set<AnyCancellable>()
    
    public init(useMock: Bool = true) {
        self.activeService = useMock ? mockAdapter : nikonAdapter
        setupBindings()
    }
    
    private func setupBindings() {
        cancellables.removeAll()
        
        activeService.connectionStatePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.connectionState = state
            }
            .store(in: &cancellables)
            
        activeService.cameraStatusPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                self?.cameraStatus = status
            }
            .store(in: &cancellables)
    }
    
    /// 切换底层 Adapter (Mock vs SDK)
    public func setAdapter(useMock: Bool) {
        Task {
            await activeService.disconnect()
            activeService = useMock ? mockAdapter : nikonAdapter
            setupBindings()
        }
    }
    
    /// 开始扫描 Bonjour / Wi-Fi Bridge
    public func startDiscovery() {
        discoveryService.startDiscovery(includeMock: true)
    }
    
    /// 停止扫描
    public func stopDiscovery() {
        discoveryService.stopDiscovery()
    }
    
    /// 连接设备
    public func connect(to device: DiscoveredDevice) {
        Task {
            do {
                try await activeService.connect(to: device)
            } catch {
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
    
    /// 断开连接
    public func disconnect() {
        Task {
            await activeService.disconnect()
        }
    }
    
    /// 拍照快门
    public func triggerShutter() {
        HapticsManager.shared.playShutterImpact()
        Task {
            do {
                _ = try await activeService.triggerShutter()
            } catch {
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
    
    /// 切换相机机型
    public func selectCameraModel(_ model: NikonCameraModel) {
        var status = cameraStatus
        status.selectedCameraModel = model
        self.cameraStatus = status
        HapticsManager.shared.playDialSelection()
    }
    
    /// 切换照片 / 视频录像模式
    public func toggleCaptureMode() {
        var status = cameraStatus
        status.captureMode = (status.captureMode == .photo) ? .movie : .photo
        self.cameraStatus = status
        HapticsManager.shared.playDialSelection()
    }
    
    /// 参数更新方法
    public func setISO(_ iso: ISOMode) {
        HapticsManager.shared.playDialSelection()
        Task {
            try? await activeService.setISO(iso)
        }
    }
    
    public func setAperture(_ aperture: ApertureValue) {
        HapticsManager.shared.playDialSelection()
        Task {
            try? await activeService.setAperture(aperture)
        }
    }
    
    public func setShutterSpeed(_ speed: ShutterSpeedValue) {
        HapticsManager.shared.playDialSelection()
        Task {
            try? await activeService.setShutterSpeed(speed)
        }
    }
    
    public func setEV(_ ev: ExposureCompensationValue) {
        HapticsManager.shared.playDialSelection()
        Task {
            try? await activeService.setEV(ev)
        }
    }
    
    public func setFocusMode(_ mode: FocusModeValue) {
        HapticsManager.shared.playDialSelection()
        Task {
            try? await activeService.setFocusMode(mode)
        }
    }
    
    public func toggleLiveView() {
        HapticsManager.shared.playDialSelection()
        Task {
            try? await activeService.toggleLiveView(!cameraStatus.isLiveViewActive)
        }
    }
    
    /// 在 App 内部触发 iOS 系统 [加入 Wi-Fi] 原生弹窗，加入后自动与相机握手
    public func connectHotspotAndCamera(ssid: String = "Z6II_Camera", passphrase: String? = nil) {
        Task {
            do {
                _ = try await hotspotManager.connectToCameraHotspot(ssid: ssid, passphrase: passphrase)
                // 挂载网络成功，连接默认相机 IP 192.168.1.1 端口 15740
                let realDevice = DiscoveredDevice(
                    name: "Nikon Z6 II (\(ssid))",
                    host: "192.168.1.1",
                    port: 15740,
                    isMock: false
                )
                try await activeService.connect(to: realDevice)
            } catch {
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
}
