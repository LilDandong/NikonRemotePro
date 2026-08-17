import Foundation
import UIKit
import Combine

/// 相机错误类型
public enum CameraError: LocalizedError {
    case connectionFailed(String)
    case deviceNotFound
    case timeout
    case sdkNotIntegrated
    case captureFailed
    
    public var errorDescription: String? {
        switch self {
        case .connectionFailed(let reason):
            return "连接失败: \(reason)"
        case .deviceNotFound:
            return "未在局域网或网桥中找到相机设备"
        case .timeout:
            return "相机响应超时"
        case .sdkNotIntegrated:
            return "Nikon 官方 SDK 尚未接入，请在 Mock 模式下进行开发测试"
        case .captureFailed:
            return "快门触发失败，请检查机身卡槽与状态"
        }
    }
}

/// 相机服务统一抽象协议 (CameraServiceProtocol)
public protocol CameraServiceProtocol: AnyObject {
    /// 相机当前连接状态发布器
    var connectionStatePublisher: AnyPublisher<ConnectionState, Never> { get }
    
    /// 相机状态与参数发布器
    var cameraStatusPublisher: AnyPublisher<CameraStatusModel, Never> { get }
    
    /// 当前连接状态
    var connectionState: ConnectionState { get }
    
    /// 当前相机状态数据
    var cameraStatus: CameraStatusModel { get }
    
    /// 连接到指定的相机或网桥设备
    func connect(to device: DiscoveredDevice) async throws
    
    /// 断开当前连接
    func disconnect() async
    
    /// 触发快门拍摄
    func triggerShutter() async throws -> Bool
    
    /// 设置 ISO
    func setISO(_ iso: ISOMode) async throws
    
    /// 设置光圈
    func setAperture(_ aperture: ApertureValue) async throws
    
    /// 设置快门速度
    func setShutterSpeed(_ speed: ShutterSpeedValue) async throws
    
    /// 设置曝光补偿
    func setEV(_ ev: ExposureCompensationValue) async throws
    
    /// 设置对焦模式
    func setFocusMode(_ mode: FocusModeValue) async throws
    
    /// 开启/关闭 LiveView
    func toggleLiveView(_ active: Bool) async throws
    
    /// 点按设置对焦点 (0.0~1.0 比例坐标)
    func setAFPoint(x: Float, y: Float) async throws
    
    /// 设置快门驱动释放模式
    func setDriveMode(_ mode: DriveModeValue) async throws
    
    /// 刷新镜头物理属性与支持列表 (焦距、光圈范围等)
    func refreshLensProperties() async throws
    
    /// 从相机 SD 卡拉取媒体文件列表
    func fetchStorageMediaItems() async throws -> [CameraMediaItem]
    
    /// 从相机拉取单张照片的缩略图
    func fetchThumbnail(for handle: UInt32) async throws -> UIImage?
    
    /// LiveView 图像流解码器
    var liveViewDecoder: LiveViewStreamDecoder { get }
}
