import Foundation
import Combine

/// 明确声明的 Mock 相机适配器 (MockCameraAdapter)
/// 用于在 Nikon SDK / 官方 PTP 协议尚未集成时进行产品 UI 与业务逻辑全流程测试
public class MockCameraAdapter: CameraServiceProtocol {
    private let connectionStateSubject = CurrentValueSubject<ConnectionState, Never>(.disconnected)
    private let cameraStatusSubject = CurrentValueSubject<CameraStatusModel, Never>(CameraStatusModel())
    
    public var connectionStatePublisher: AnyPublisher<ConnectionState, Never> {
        connectionStateSubject.eraseToAnyPublisher()
    }
    
    public var cameraStatusPublisher: AnyPublisher<CameraStatusModel, Never> {
        cameraStatusSubject.eraseToAnyPublisher()
    }
    
    public var connectionState: ConnectionState {
        connectionStateSubject.value
    }
    
    public var cameraStatus: CameraStatusModel {
        cameraStatusSubject.value
    }
    
    public init() {}
    
    public func connect(to device: DiscoveredDevice) async throws {
        // 更新为正在连接
        connectionStateSubject.send(.connecting(deviceName: device.name))
        
        // 模拟网络握手延迟 0.8s
        try await Task.sleep(nanoseconds: 800_000_000)
        
        let mode: ConnectionMode = device.isMock ? .mock : .wifiBridge
        let mockName = device.isMock ? "\(device.name) [Mock 模拟机]" : device.name
        
        connectionStateSubject.send(.connected(mode: mode, deviceName: mockName))
    }
    
    public func disconnect() async {
        connectionStateSubject.send(.disconnected)
        var status = cameraStatusSubject.value
        status.isLiveViewActive = false
        cameraStatusSubject.send(status)
    }
    
    public func triggerShutter() async throws -> Bool {
        guard connectionState.isConnected else {
            throw CameraError.connectionFailed("相机未连接，无法拍照")
        }
        
        var status = cameraStatusSubject.value
        status.isCapturing = true
        cameraStatusSubject.send(status)
        
        // 模拟快门声与曝光拍摄延迟 0.3s
        try await Task.sleep(nanoseconds: 300_000_000)
        
        status.isCapturing = false
        if status.remainingShots > 0 {
            status.remainingShots -= 1
        }
        cameraStatusSubject.send(status)
        
        return true
    }
    
    public func setISO(_ iso: ISOMode) async throws {
        var status = cameraStatusSubject.value
        status.currentISO = iso
        cameraStatusSubject.send(status)
    }
    
    public func setAperture(_ aperture: ApertureValue) async throws {
        var status = cameraStatusSubject.value
        status.currentAperture = aperture
        cameraStatusSubject.send(status)
    }
    
    public func setShutterSpeed(_ speed: ShutterSpeedValue) async throws {
        var status = cameraStatusSubject.value
        status.currentShutterSpeed = speed
        cameraStatusSubject.send(status)
    }
    
    public func setEV(_ ev: ExposureCompensationValue) async throws {
        var status = cameraStatusSubject.value
        status.currentEV = ev
        cameraStatusSubject.send(status)
    }
    
    public func setFocusMode(_ mode: FocusModeValue) async throws {
        var status = cameraStatusSubject.value
        status.currentFocusMode = mode
        cameraStatusSubject.send(status)
    }
    
    public func toggleLiveView(_ active: Bool) async throws {
        var status = cameraStatusSubject.value
        status.isLiveViewActive = active
        cameraStatusSubject.send(status)
    }
}
