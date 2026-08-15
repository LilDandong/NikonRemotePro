import Foundation
import Combine

/// 真实 Nikon 官方 SDK / PTP 协议适配层 (NikonSDKAdapter)
/// 预留接入点，当 Nikon SDK / PTP 协议动态库接入后，实现真正的真机通信能力
public class NikonSDKAdapter: CameraServiceProtocol {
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
        // 尚未接入真实 SDK，明确抛出错误说明
        throw CameraError.sdkNotIntegrated
    }
    
    public func disconnect() async {
        connectionStateSubject.send(.disconnected)
    }
    
    public func triggerShutter() async throws -> Bool {
        throw CameraError.sdkNotIntegrated
    }
    
    public func setISO(_ iso: ISOMode) async throws {
        throw CameraError.sdkNotIntegrated
    }
    
    public func setAperture(_ aperture: ApertureValue) async throws {
        throw CameraError.sdkNotIntegrated
    }
    
    public func setShutterSpeed(_ speed: ShutterSpeedValue) async throws {
        throw CameraError.sdkNotIntegrated
    }
    
    public func setEV(_ ev: ExposureCompensationValue) async throws {
        throw CameraError.sdkNotIntegrated
    }
    
    public func setFocusMode(_ mode: FocusModeValue) async throws {
        throw CameraError.sdkNotIntegrated
    }
    
    public func toggleLiveView(_ active: Bool) async throws {
        throw CameraError.sdkNotIntegrated
    }
}
