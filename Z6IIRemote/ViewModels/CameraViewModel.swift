import Foundation
import Combine
import SwiftUI

@MainActor
public class CameraViewModel: ObservableObject {
    @Published public private(set) var connectionState: ConnectionState = .disconnected
    @Published public private(set) var cameraStatus: CameraStatusModel = CameraStatusModel()
    @Published public var errorMessage: String? = nil
    @Published public var showingErrorAlert: Bool = false
    @Published public var galleryItems: [CameraMediaItem] = []
    
    public let discoveryService = BonjourDiscoveryService()
    public let hotspotManager = HotspotManager()
    
    private let nikonAdapter = NikonSDKAdapter()
    private var activeService: CameraServiceProtocol
    
    private var cancellables = Set<AnyCancellable>()
    
    public init() {
        self.activeService = nikonAdapter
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
    
    // MARK: - 连接管理
    
    public func startDiscovery() {
        discoveryService.startDiscovery()
    }
    
    public func stopDiscovery() {
        discoveryService.stopDiscovery()
    }
    
    public func connect(to device: DiscoveredDevice) {
        Task {
            do {
                try await activeService.connect(to: device)
                HapticsManager.shared.playSuccess()
            } catch {
                HapticsManager.shared.playError()
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
    
    public func disconnect() {
        Task {
            await activeService.disconnect()
        }
    }
    
    // MARK: - 拍摄控制
    
    public func triggerShutter() {
        HapticsManager.shared.playShutterImpact()
        Task {
            do {
                _ = try await activeService.triggerShutter()
                // 拍摄成功后自动添加到图库
                let shotNumber = galleryItems.count + 1
                let newItem = CameraMediaItem(
                    filename: String(format: "DSC_%04d.NEF", shotNumber),
                    fileType: "RAW (NEF)",
                    aperture: cameraStatus.currentAperture.rawValue,
                    iso: cameraStatus.currentISO.rawValue,
                    shutter: cameraStatus.currentShutterSpeed.rawValue,
                    fileSize: "\(Int.random(in: 38...52)).\(Int.random(in: 0...9)) MB",
                    captureDate: Date()
                )
                galleryItems.insert(newItem, at: 0)
                HapticsManager.shared.playSuccess()
            } catch {
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
    
    // MARK: - 图库管理
    
    public func deleteGalleryItem(_ item: CameraMediaItem) {
        galleryItems.removeAll { $0.id == item.id }
        HapticsManager.shared.playDialSelection()
    }
    
    public func deleteGalleryItems(at offsets: IndexSet) {
        galleryItems.remove(atOffsets: offsets)
        HapticsManager.shared.playDialSelection()
    }
    
    // MARK: - 机型与模式切换
    
    public func selectCameraModel(_ model: NikonCameraModel) {
        var status = cameraStatus
        status.selectedCameraModel = model
        self.cameraStatus = status
        HapticsManager.shared.playDialSelection()
    }
    
    public func toggleCaptureMode() {
        var status = cameraStatus
        status.captureMode = (status.captureMode == .photo) ? .movie : .photo
        self.cameraStatus = status
        HapticsManager.shared.playDialSelection()
    }
    
    // MARK: - 曝光参数
    
    public func setISO(_ iso: ISOMode) {
        HapticsManager.shared.playDialSelection()
        Task { try? await activeService.setISO(iso) }
    }
    
    public func setAperture(_ aperture: ApertureValue) {
        HapticsManager.shared.playDialSelection()
        Task { try? await activeService.setAperture(aperture) }
    }
    
    public func setShutterSpeed(_ speed: ShutterSpeedValue) {
        HapticsManager.shared.playDialSelection()
        Task { try? await activeService.setShutterSpeed(speed) }
    }
    
    public func setEV(_ ev: ExposureCompensationValue) {
        HapticsManager.shared.playDialSelection()
        Task { try? await activeService.setEV(ev) }
    }
    
    public func setFocusMode(_ mode: FocusModeValue) {
        HapticsManager.shared.playDialSelection()
        Task { try? await activeService.setFocusMode(mode) }
    }
    
    public func toggleLiveView() {
        HapticsManager.shared.playDialSelection()
        Task { try? await activeService.toggleLiveView(!cameraStatus.isLiveViewActive) }
    }
    
    // MARK: - App 内 Wi-Fi 连接
    
    public func connectHotspotAndCamera(ssid: String, passphrase: String? = nil) {
        Task {
            do {
                _ = try await hotspotManager.connectToCameraHotspot(ssid: ssid, passphrase: passphrase)
                let realDevice = DiscoveredDevice(
                    name: "\(cameraStatus.selectedCameraModel.name) (\(ssid))",
                    host: "192.168.1.1",
                    port: 15740,
                    isMock: false
                )
                try await activeService.connect(to: realDevice)
                HapticsManager.shared.playSuccess()
            } catch {
                HapticsManager.shared.playError()
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
}
