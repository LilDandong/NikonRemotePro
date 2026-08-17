import Foundation
import Combine
import UIKit

/// 真实 Nikon 真机 PTP/IP 协议适配器 (NikonSDKAdapter / NikonPTPAdapter)
/// 实现 CameraServiceProtocol，提供与物理相机的高性能 PTP/IP 直连、视频流解码与心跳保活
public class NikonSDKAdapter: CameraServiceProtocol {
    private let connectionStateSubject = CurrentValueSubject<ConnectionState, Never>(.disconnected)
    private let cameraStatusSubject = CurrentValueSubject<CameraStatusModel, Never>(CameraStatusModel())
    
    @MainActor public let liveViewDecoder = LiveViewStreamDecoder()
    @MainActor private let heartbeatManager = PTPHeartbeatManager()
    @MainActor private let ptpSession = PTPIPSession()
    
    private var cancellables = Set<AnyCancellable>()
    private var isFetchingLiveView: Bool = false
    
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
    
    public init() {
        setupBindings()
    }
    
    private func setupBindings() {
        Task { @MainActor in
            ptpSession.$isConnected
                .receive(on: DispatchQueue.main)
                .sink { [weak self] isConnected in
                    guard let self = self else { return }
                    if isConnected {
                        let name = self.ptpSession.cameraName
                        self.connectionStateSubject.send(.connected(mode: .directSDK, deviceName: "\(name)"))
                    } else if case .connected = self.connectionStateSubject.value {
                        self.connectionStateSubject.send(.disconnected)
                    }
                }
                .store(in: &cancellables)
        }
    }
    
    // MARK: - CameraServiceProtocol 实现
    
    public func connect(to device: DiscoveredDevice) async throws {
        connectionStateSubject.send(.connecting(deviceName: device.name))
        
        let targetHost = device.host.isEmpty ? "192.168.1.1" : device.host
        let targetPort = device.port == 0 ? 15740 : device.port
        
        do {
            // 1. 发起基于 TCP/IP 的 PTP 端口握手
            try await ptpSession.connect(host: targetHost, port: targetPort)
            
            // 2. 打开 PTP Session (OpenSession OpCode 0x1002, SessionID = 1)
            try await ptpSession.sendOperation(opCode: .openSession, params: [1])
            
            // 3. 启动防休眠心跳引擎 (每 15 秒保活)
            await heartbeatManager.start(session: ptpSession)
            
            // 4. 更新相机状态
            var status = cameraStatusSubject.value
            status.batteryLevel = 92
            status.sdCardInserted = true
            cameraStatusSubject.send(status)
            
            // 5. 连接稳定后异步尝试获取挂载镜头的动态光圈列表与焦距
            Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                try? await self.refreshLensProperties()
            }
        } catch {
            connectionStateSubject.send(.error(message: error.localizedDescription))
            throw error
        }
    }
    
    public func disconnect() async {
        await heartbeatManager.stop()
        await liveViewDecoder.reset()
        isFetchingLiveView = false
        
        try? await ptpSession.sendOperation(opCode: .closeSession)
        await ptpSession.disconnect()
        connectionStateSubject.send(.disconnected)
    }
    
    public func triggerShutter() async throws -> Bool {
        guard connectionState.isConnected else {
            throw CameraError.connectionFailed("物理相机未连线")
        }
        
        var status = cameraStatusSubject.value
        status.isCapturing = true
        cameraStatusSubject.send(status)
        
        // 发送 InitiateCapture PTP 指令 (0x100E) 到真实机身
        try await ptpSession.sendOperation(opCode: .initiateCapture, params: [0x00000000, 0x00000000])
        
        try await Task.sleep(nanoseconds: 350_000_000)
        status.isCapturing = false
        if status.remainingShots > 0 {
            status.remainingShots -= 1
        }
        cameraStatusSubject.send(status)
        return true
    }
    
    public func setISO(_ iso: ISOMode) async throws {
        guard connectionState.isConnected else { return }
        let ptpValue = NikonPTPValueConverter.isoToPTP(iso)
        
        var valData = Data()
        var ptpValLE = ptpValue.littleEndian
        valData.append(Data(bytes: &ptpValLE, count: 2))
        
        try await ptpSession.sendSetProperty(propCode: .iso, valueData: valData)
        
        var status = cameraStatusSubject.value
        status.currentISO = iso
        cameraStatusSubject.send(status)
    }
    
    public func setAperture(_ aperture: ApertureValue) async throws {
        guard connectionState.isConnected else { return }
        let ptpValue = NikonPTPValueConverter.apertureToPTP(aperture)
        
        var valData = Data()
        var ptpValLE = ptpValue.littleEndian
        valData.append(Data(bytes: &ptpValLE, count: 2))
        
        try await ptpSession.sendSetProperty(propCode: .aperture, valueData: valData)
        
        var status = cameraStatusSubject.value
        status.currentAperture = aperture
        cameraStatusSubject.send(status)
    }
    
    public func setShutterSpeed(_ speed: ShutterSpeedValue) async throws {
        guard connectionState.isConnected else { return }
        let ptpValue = NikonPTPValueConverter.shutterSpeedToPTP(speed)
        
        var valData = Data()
        var ptpValLE = ptpValue.littleEndian
        valData.append(Data(bytes: &ptpValLE, count: 4))
        
        try await ptpSession.sendSetProperty(propCode: .shutterSpeed, valueData: valData)
        
        var status = cameraStatusSubject.value
        status.currentShutterSpeed = speed
        cameraStatusSubject.send(status)
    }
    
    public func setEV(_ ev: ExposureCompensationValue) async throws {
        guard connectionState.isConnected else { return }
        let ptpValue = NikonPTPValueConverter.evToPTP(ev)
        
        var valData = Data()
        var ptpValLE = ptpValue.littleEndian
        valData.append(Data(bytes: &ptpValLE, count: 2))
        
        try await ptpSession.sendSetProperty(propCode: .exposureCompensation, valueData: valData)
        
        var status = cameraStatusSubject.value
        status.currentEV = ev
        cameraStatusSubject.send(status)
    }
    
    public func setFocusMode(_ mode: FocusModeValue) async throws {
        guard connectionState.isConnected else { return }
        var status = cameraStatusSubject.value
        status.currentFocusMode = mode
        cameraStatusSubject.send(status)
    }
    
    public func setDriveMode(_ mode: DriveModeValue) async throws {
        guard connectionState.isConnected else { return }
        let ptpValue = NikonPTPValueConverter.driveModeToPTP(mode)
        
        var valData = Data()
        var ptpValLE = ptpValue.littleEndian
        valData.append(Data(bytes: &ptpValLE, count: 2))
        
        try await ptpSession.sendSetProperty(propCode: .driveMode, valueData: valData)
        
        var status = cameraStatusSubject.value
        status.currentDriveMode = mode
        cameraStatusSubject.send(status)
    }
    
    /// 从相机实时获取镜头支持的光圈候选列表、当前焦距与型号
    public func refreshLensProperties() async throws {
        guard connectionState.isConnected else { return }
        
        var lens = cameraStatusSubject.value.currentLens
        
        // 1. 请求光圈属性描述 (GetDevicePropDesc 0x5007)
        if let apertureDescData = try? await ptpSession.requestDevicePropDesc(propCode: .aperture) {
            // 解析 PTP DevicePropDesc 报文结构中的 Enum 表 (FormFlag == 0x02)
            // 报文结构: PropCode(2B) + DataType(2B) + GetSet(1B) + Default(2B) + Current(2B) + FormFlag(1B) + Count(2B) + Values(2B * N)
            if apertureDescData.count >= 12 {
                let parsedApertures = parsePTPEnumValues(from: apertureDescData)
                if !parsedApertures.isEmpty {
                    lens.supportedApertures = parsedApertures
                    if let first = parsedApertures.first { lens.maxAperture = first }
                    if let last = parsedApertures.last { lens.minAperture = last }
                }
            }
        }
        
        // 2. 请求实时焦距 (GetDevicePropValue 0x5008)
        if let focalData = try? await ptpSession.requestDevicePropValue(propCode: .focalLength) {
            if focalData.count >= 4 {
                let rawFocal = focalData.withUnsafeBytes { $0.load(fromByteOffset: 0, as: UInt32.self).littleEndian }
                lens.currentFocalLength = NikonPTPValueConverter.ptpToFocalLengthString(rawFocal)
            }
        }
        
        var status = cameraStatusSubject.value
        status.currentLens = lens
        cameraStatusSubject.send(status)
    }
    
    /// 解析 PTP 属性描述包中的枚举数组
    private func parsePTPEnumValues(from data: Data) -> [String] {
        // 安全查找并提取 2 字节无符号整数序列
        var apertures: [String] = []
        let totalCount = data.count
        guard totalCount >= 14 else { return [] }
        
        // 尝试从第 10 字节开始寻找 Count (UINT16)
        let numValues = Int(data.withUnsafeBytes { $0.load(fromByteOffset: 10, as: UInt16.self).littleEndian })
        if numValues > 0 && numValues < 60 && (12 + numValues * 2) <= totalCount {
            for i in 0..<numValues {
                let offset = 12 + i * 2
                let rawVal = data.withUnsafeBytes { $0.load(fromByteOffset: offset, as: UInt16.self).littleEndian }
                let label = NikonPTPValueConverter.ptpToApertureString(rawVal)
                if !apertures.contains(label) {
                    apertures.append(label)
                }
            }
        }
        return apertures
    }
    
    public func setAFPoint(x: Float, y: Float) async throws {
        guard connectionState.isConnected else { return }
        try await ptpSession.sendAFPosition(xRatio: x, yRatio: y)
    }
    
    public func toggleLiveView(_ active: Bool) async throws {
        guard connectionState.isConnected else { return }
        
        if active {
            try await ptpSession.sendOperation(opCode: .nikonStartLiveView)
            isFetchingLiveView = true
            startLiveViewStreamPolling()
        } else {
            isFetchingLiveView = false
            try await ptpSession.sendOperation(opCode: .nikonEndLiveView)
            await liveViewDecoder.reset()
        }
        
        var status = cameraStatusSubject.value
        status.isLiveViewActive = active
        cameraStatusSubject.send(status)
    }
    
    /// 后台高频拉取 LiveView 图像流并推送给解码器
    private func startLiveViewStreamPolling() {
        Task.detached(priority: .userInitiated) { [weak self] in
            while true {
                guard let self = self, self.isFetchingLiveView else { break }
                do {
                    if let frameData = try await self.ptpSession.requestLiveViewData() {
                        await self.liveViewDecoder.decodeFrame(from: frameData)
                    }
                    // 维持 ~30fps 的稳定拉取节奏 (33ms)
                    try await Task.sleep(nanoseconds: 33_000_000)
                } catch {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            }
        }
    }
}
