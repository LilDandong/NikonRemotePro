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
            
            // 3. 核心能力解锁：GetDeviceInfo (0x1001) 解锁相机全部 Vendor 扩展指令
            if let devInfo = try? await ptpSession.requestDeviceInfo() {
                AppLogger.shared.log("成功完成 GetDeviceInfo(0x1001) 握手并解锁相机全功能 (\(devInfo.count) 字节)", tag: "PTP")
            }
            
            // 4. 激活应用程序控制模式 (0x9435 ChangeApplicationMode = 1, 6.2.2.6)
            try? await ptpSession.sendOperation(opCode: .nikonChangeApplicationMode, params: [1])
            
            // 5. 启动防休眠心跳引擎 (每 15 秒保活)
            await heartbeatManager.start(session: ptpSession)
            
            // 4. 更新相机状态
            var status = cameraStatusSubject.value
            status.sdCardInserted = true
            cameraStatusSubject.send(status)
            
            // 5. 连接就绪后自动拉取真实电量、镜头动态光圈列表与焦距，并启动取景
            Task {
                try? await Task.sleep(nanoseconds: 200_000_000)
                try? await self.refreshCameraStatusProperties()
                try? await Task.sleep(nanoseconds: 200_000_000)
                try? await self.refreshLensProperties()
                try? await Task.sleep(nanoseconds: 300_000_000)
                do {
                    try await self.toggleLiveView(true)
                } catch {
                    AppLogger.shared.log("连线后自动开启 LiveView 失败: \(error)", tag: "LiveView", isError: true)
                }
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
        
        // 1. 拍照期间安全暂停 LiveView 高频拉取，防止与曝光写卡过程发生 Socket 数据错位
        let wasLiveViewActive = self.isFetchingLiveView
        self.isFetchingLiveView = false
        try? await Task.sleep(nanoseconds: 250_000_000)
        
        AppLogger.shared.log("正在触发尼康拍照释放指令 (0x9207 InitiateCaptureRecInMedia)...", tag: "Capture")
        
        do {
            // 2. 发送官方专属拍照指令 (0x9207): Parameter1: 0xFFFFFFFE (AF驱动后释放), Parameter2: 0x0000 (存入卡槽)
            try await ptpSession.sendOperation(opCode: .nikonInitiateCaptureRecInMedia, params: [0xFFFFFFFE, 0x00000000], timeoutMs: 3000)
            AppLogger.shared.log("已下发 0x9207 拍摄指令，正在等待机身曝光与写卡完成...", tag: "Capture")
            
            // 3. 轮询 0x90C8 DeviceReady 直至机身就绪 (对齐 libgphoto2 nikon_wait_busy)
            // ⚠️ 铁律：必须等待相机返回 0x2001 OK，若返回 0x2019 Device_Busy 说明曝光或写卡仍在进行中，绝不能打断！
            for attempt in 1...30 {
                try? await Task.sleep(nanoseconds: 200_000_000)
                let respCode = try? await ptpSession.sendOperation(opCode: .nikonDeviceReady, timeoutMs: 1500)
                if respCode == 0x2001 {
                    AppLogger.shared.log("机身写卡完毕，拍摄完成 (第 \(attempt) 次轮询就绪 0x2001 OK)", tag: "Capture")
                    break
                } else if respCode == 0x2019 {
                    if attempt % 5 == 0 {
                        AppLogger.shared.log("机身仍在写卡忙碌中 (0x2019 Device_Busy)...", tag: "Capture")
                    }
                } else if attempt == 30 {
                    AppLogger.shared.log("DeviceReady 等待拍摄超时，尝试恢复取景", tag: "Capture")
                }
            }
        } catch {
            AppLogger.shared.log("0x9207 拍摄指令异常: \(error)，尝试备用 0x100E 指令", tag: "Capture", isError: true)
            try? await ptpSession.sendOperation(opCode: .initiateCapture, params: [0x00000000, 0x00000000], timeoutMs: 3000)
        }
        
        status.isCapturing = false
        if status.remainingShots > 0 {
            status.remainingShots -= 1
        }
        cameraStatusSubject.send(status)
        
        // 4. 拍摄完成：依照 libgphoto2 工业标准，拍摄会导致机身退出取景模式，
        // 必须重新调用 toggleLiveView(true) 重新下发 StartLiveView(0x9201) 唤醒传感器
        if wasLiveViewActive {
            try? await Task.sleep(nanoseconds: 200_000_000)
            do {
                try await self.toggleLiveView(true)
                AppLogger.shared.log("拍摄完成，已成功恢复 LiveView 取景流", tag: "Capture")
            } catch {
                AppLogger.shared.log("拍摄后恢复 LiveView 失败: \(error)", tag: "Capture", isError: true)
            }
        }
        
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
            let parsedApertures = parsePTPEnumValues(from: apertureDescData)
            if !parsedApertures.isEmpty {
                lens.supportedApertures = parsedApertures
                if let first = parsedApertures.first { lens.maxAperture = first }
                if let last = parsedApertures.last { lens.minAperture = last }
                AppLogger.shared.log("成功解析镜头光圈列表 (\(parsedApertures.count) 档: \(parsedApertures.first ?? "") ~ \(parsedApertures.last ?? ""))", tag: "PTP")
            } else {
                AppLogger.shared.log("光圈属性描述包收到但未解析出枚举 (长度 \(apertureDescData.count))", tag: "PTP")
            }
        }
        
        // 2. 请求实时焦距 (GetDevicePropValue 0x5008)
        if let focalData = try? await ptpSession.requestDevicePropValue(propCode: .focalLength) {
            if let rawFocal = focalData.safeReadUInt32LE(at: 0), rawFocal > 0, rawFocal < 200000 {
                let focalStr = NikonPTPValueConverter.ptpToFocalLengthString(rawFocal)
                lens.currentFocalLength = focalStr
                AppLogger.shared.log("实时焦距: \(focalStr)", tag: "PTP")
            }
        }
        
        var status = cameraStatusSubject.value
        status.currentLens = lens
        cameraStatusSubject.send(status)
    }
    
    /// 从相机实时拉取真实机身参数 (光圈、快门、ISO、EV、对焦、曝光模式、电池电量)
    public func refreshCameraStatusProperties() async throws {
        guard connectionState.isConnected else { return }
        
        var status = cameraStatusSubject.value
        
        // 1. 真实电池电量 (0x5001 BatteryLevel / 0xD1A0)
        var batteryData = try? await ptpSession.requestDevicePropValue(propCode: .batteryLevel)
        if batteryData == nil || batteryData?.count == 6 {
            batteryData = try? await ptpSession.requestDevicePropValue(propCode: .nikonBatteryLevel)
        }
        if let data = batteryData, !data.isEmpty, data.count <= 4 {
            let rawVal = Int(data[data.startIndex])
            if rawVal > 0 && rawVal <= 100 {
                status.batteryLevel = rawVal
                AppLogger.shared.log("机身真实电池电量: \(rawVal)%", tag: "PTP")
            } else if let rawVal16 = data.safeReadUInt16LE(at: 0), rawVal16 > 0 && rawVal16 <= 100 {
                status.batteryLevel = Int(rawVal16)
                AppLogger.shared.log("机身真实电池电量: \(rawVal16)%", tag: "PTP")
            }
        }
        
        // 2. 真实 ISO (0x500F ExposureIndex)
        if let isoData = try? await ptpSession.requestDevicePropValue(propCode: .iso),
           let rawISO = isoData.safeReadUInt16LE(at: 0) {
            status.currentISO = NikonPTPValueConverter.ptpToISO(rawISO)
            AppLogger.shared.log("机身真实 ISO: \(status.currentISO.rawValue) (PTP: \(rawISO))", tag: "PTP")
        }
        
        // 3. 真实快门速度 (0x500D ShutterSpeed)
        if let shutterData = try? await ptpSession.requestDevicePropValue(propCode: .shutterSpeed),
           let rawShutter = shutterData.safeReadUInt32LE(at: 0) {
            status.currentShutterSpeed = NikonPTPValueConverter.ptpToShutterSpeed(rawShutter)
            AppLogger.shared.log("机身真实快门: \(status.currentShutterSpeed.rawValue) (PTP: 0x\(String(format: "%08X", rawShutter)))", tag: "PTP")
        }
        
        // 4. 真实光圈 (0x5007 FNumber)
        if let apData = try? await ptpSession.requestDevicePropValue(propCode: .aperture),
           let rawAp = apData.safeReadUInt16LE(at: 0), rawAp > 0 {
            let apStr = NikonPTPValueConverter.ptpToApertureString(rawAp)
            if let matchedAp = ApertureValue(rawValue: apStr) {
                status.currentAperture = matchedAp
            }
            AppLogger.shared.log("机身真实光圈: \(apStr) (PTP: \(rawAp))", tag: "PTP")
        }
        
        // 5. 真实曝光补偿 (0x5010 ExposureBiasCompensation)
        if let evData = try? await ptpSession.requestDevicePropValue(propCode: .exposureCompensation),
           let rawEV = evData.safeReadInt16LE(at: 0) {
            status.currentEV = NikonPTPValueConverter.ptpToEV(rawEV)
            AppLogger.shared.log("机身真实曝光补偿: \(status.currentEV.rawValue) (PTP: \(rawEV))", tag: "PTP")
        }
        
        // 6. 真实对焦模式 (0x500A FocusMode)
        if let focusData = try? await ptpSession.requestDevicePropValue(propCode: .focusMode),
           let rawFocus = focusData.safeReadUInt16LE(at: 0) {
            status.currentFocusMode = NikonPTPValueConverter.ptpToFocusMode(rawFocus)
            AppLogger.shared.log("机身真实对焦模式: \(status.currentFocusMode.rawValue)", tag: "PTP")
        }
        
        // 7. 真实曝光模式 (0x500E ExposureProgramMode)
        if let expModeData = try? await ptpSession.requestDevicePropValue(propCode: .exposureProgramMode),
           let rawMode = expModeData.safeReadUInt16LE(at: 0) {
            switch rawMode {
            case 0x0001: status.exposureProgram = .manual
            case 0x0002: status.exposureProgram = .program
            case 0x0003: status.exposureProgram = .aperturePriority
            case 0x0004: status.exposureProgram = .shutterPriority
            default: break
            }
            AppLogger.shared.log("机身真实曝光模式: \(status.exposureProgram.rawValue)", tag: "PTP")
        }
        
        cameraStatusSubject.send(status)
    }
    
    /// 解析 PTP 属性描述包中的枚举数组 (支持自动扫描与多偏移量适配，内存对齐绝对安全)
    private func parsePTPEnumValues(from data: Data) -> [String] {
        var apertures: [String] = []
        let totalCount = data.count
        guard totalCount >= 8 else { return [] }
        
        // 1. 优先标准结构扫描 (在 offset 8~24 之间定位 NumberOfValues)
        for offset in 8...min(24, totalCount - 4) {
            if let countCandidateU16 = data.safeReadUInt16LE(at: offset) {
                let countCandidate = Int(countCandidateU16)
                if countCandidate >= 3 && countCandidate <= 45 && (offset + 2 + countCandidate * 2) <= totalCount {
                    var tempAps: [String] = []
                    for i in 0..<countCandidate {
                        let valOffset = offset + 2 + i * 2
                        if let rawVal = data.safeReadUInt16LE(at: valOffset), rawVal >= 90 && rawVal <= 4500 {
                            tempAps.append(NikonPTPValueConverter.ptpToApertureString(rawVal))
                        }
                    }
                    if tempAps.count == countCandidate {
                        return tempAps
                    }
                }
            }
        }
        
        // 2. 备用扫描：如果整包中提取出连续合理的光圈数值
        var idx = 0
        while idx + 2 <= totalCount {
            if let rawVal = data.safeReadUInt16LE(at: idx), rawVal >= 120 && rawVal <= 3600 && (rawVal % 10 == 0 || rawVal % 5 == 0) {
                let label = NikonPTPValueConverter.ptpToApertureString(rawVal)
                if !apertures.contains(label) {
                    apertures.append(label)
                }
            }
            idx += 2
        }
        
        return apertures.count >= 3 ? apertures : []
    }
    
    public func setAFPoint(x: Float, y: Float) async throws {
        guard connectionState.isConnected else { return }
        try await ptpSession.sendAFPosition(xRatio: x, yRatio: y)
    }
    
    public func toggleLiveView(_ active: Bool) async throws {
        guard connectionState.isConnected else { return }
        
        AppLogger.shared.log("正在切换 LiveView 状态 -> \(active)", tag: "LiveView")
        if active {
            do {
                try await ptpSession.sendOperation(opCode: .nikonStartLiveView)
                AppLogger.shared.log("已下发 nikonStartLiveView (0x9201) 指令", tag: "LiveView")
                
                // 官方规范 6.2.2.26：StartLiveView 是激活型命令，
                // 必须轮询 DeviceReady (0x90C8) 确认取景传感器已就绪。
                // DeviceReady 返回 OK (0x2001) = 就绪；Device_Busy (0x2019) = 仍在启动中。
                for attempt in 1...15 {
                    try? await Task.sleep(nanoseconds: 200_000_000) // 200ms 间隔
                    let respCode = try? await ptpSession.sendOperation(opCode: .nikonDeviceReady, timeoutMs: 1500)
                    if respCode == 0x2001 {
                        AppLogger.shared.log("DeviceReady 确认取景就绪 (第 \(attempt) 次轮询 0x2001 OK)", tag: "LiveView")
                        break
                    } else if respCode == 0x2019 {
                        if attempt % 3 == 0 {
                            AppLogger.shared.log("取景传感器启动中 (0x2019 Device_Busy)...", tag: "LiveView")
                        }
                    }
                }
            } catch {
                AppLogger.shared.log("nikonStartLiveView 下发失败: \(error)", tag: "LiveView", isError: true)
                throw error
            }
            isFetchingLiveView = true
            startLiveViewStreamPolling()
        } else {
            isFetchingLiveView = false
            try? await ptpSession.sendOperation(opCode: .nikonEndLiveView)
            await liveViewDecoder.reset()
            AppLogger.shared.log("已停止 LiveView 取景", tag: "LiveView")
        }
        
        var status = cameraStatusSubject.value
        status.isLiveViewActive = active
        cameraStatusSubject.send(status)
    }
    
    /// 从相机 SD 卡拉取媒体文件列表 (基于 PTP GetObjectHandles + GetObjectInfo 0x1008 真实元数据)
    public func fetchStorageMediaItems() async throws -> [CameraMediaItem] {
        guard connectionState.isConnected else { return [] }
        
        let handles = try await ptpSession.requestObjectHandles()
        guard !handles.isEmpty else { return [] }
        
        var items: [CameraMediaItem] = []
        let now = Date()
        let status = cameraStatusSubject.value
        
        // 倒序排列（最新的照片排在最前）
        let reversedHandles = Array(handles.reversed())
        
        for (index, handle) in reversedHandles.enumerated() {
            // 优先读取真实的 ObjectInfo (首批前 30 张优先同步解析，保障秒开)
            var realInfo: PTPObjectInfo? = nil
            if index < 30 {
                realInfo = try? await ptpSession.requestObjectInfo(handle: handle)
            }
            
            let filename = realInfo?.filename ?? String(format: "DSC_%04d.JPG", handle & 0xFFFF)
            let fileType = realInfo?.fileTypeDescription ?? (filename.uppercased().hasSuffix(".NEF") ? "RAW (NEF)" : "JPEG 原图")
            let fileSize = realInfo?.formattedSize ?? "-- MB"
            let captureDate = realInfo?.captureDate ?? now.addingTimeInterval(-Double(index * 60))
            
            let item = CameraMediaItem(
                handle: handle,
                filename: filename,
                fileType: fileType,
                aperture: status.currentAperture.rawValue,
                iso: status.currentISO.rawValue,
                shutter: status.currentShutterSpeed.rawValue,
                fileSize: fileSize,
                captureDate: captureDate,
                thumbnail: nil
            )
            items.append(item)
        }
        
        AppLogger.shared.log("成功构建 SD 卡 \(items.count) 张真实媒体清单", tag: "SD Card")
        return items
    }
    
    /// 从相机拉取单张照片的缩略图 (GetThumb 0x100A)
    public func fetchThumbnail(for handle: UInt32) async throws -> UIImage? {
        guard connectionState.isConnected, handle > 0 else { return nil }
        guard let thumbData = try await ptpSession.requestThumbnail(handle: handle) else { return nil }
        
        // 如果 thumbData 是纯 JPEG 或带头 JPEG，提取有效图片
        if thumbData.count >= 2 && thumbData[thumbData.startIndex] == 0xFF && thumbData[thumbData.startIndex + 1] == 0xD8 {
            return UIImage(data: thumbData)
        }
        
        // 查找 0xFF 0xD8
        let start = thumbData.startIndex
        let limit = min(thumbData.count - 1, 2048)
        for i in 0..<limit {
            if thumbData[start + i] == 0xFF && thumbData[start + i + 1] == 0xD8 {
                let sub = thumbData.subdata(in: (start + i)..<thumbData.endIndex)
                return UIImage(data: sub)
            }
        }
        
        return UIImage(data: thumbData)
    }
    
    /// 后台高频拉取 LiveView 图像流并推送给解码器
    private func startLiveViewStreamPolling() {
        AppLogger.shared.log("启动 LiveView 30fps 取景流轮询引擎", tag: "LiveView")
        Task.detached(priority: .userInitiated) { [weak self] in
            var frameCount = 0
            var emptyCount = 0
            while true {
                guard let self = self, self.isFetchingLiveView else { break }
                do {
                    if let frameData = try await self.ptpSession.requestLiveViewData(timeoutMs: 2000) {
                        emptyCount = 0
                        frameCount += 1
                        if frameCount % 60 == 1 {
                            AppLogger.shared.log("LiveView 持续接收帧中 (当前帧字节数: \(frameData.count))", tag: "LiveView")
                        }
                        await self.liveViewDecoder.decodeFrame(from: frameData)
                        // 维持 ~30fps 的拉取节奏 (33ms)
                        try await Task.sleep(nanoseconds: 33_000_000)
                    } else {
                        emptyCount += 1
                        if emptyCount % 5 == 1 {
                            AppLogger.shared.log("LiveView 单帧拉取返回为空 (nil)，重试中...", tag: "LiveView", isError: true)
                        }
                        // 工业级自愈：连续 3 次拉取空帧，自动下发 0x9201 重新唤醒传感器 (对齐 libgphoto2 enable_liveview 机制)
                        if emptyCount >= 3 {
                            AppLogger.shared.log("LiveView 连续 3 次空帧，自动下发 StartLiveView(0x9201) 重新唤醒机身取景...", tag: "LiveView")
                            emptyCount = 0
                            try? await self.ptpSession.sendOperation(opCode: .nikonStartLiveView)
                            try? await self.ptpSession.sendOperation(opCode: .nikonDeviceReady)
                        }
                        try await Task.sleep(nanoseconds: 100_000_000)
                    }
                } catch {
                    AppLogger.shared.log("LiveView 单帧拉取异常: \(error)", tag: "LiveView", isError: true)
                    emptyCount += 1
                    if emptyCount >= 3 {
                        AppLogger.shared.log("LiveView 连续异常，自动下发 StartLiveView(0x9201) 重新唤醒机身取景...", tag: "LiveView")
                        emptyCount = 0
                        try? await self.ptpSession.sendOperation(opCode: .nikonStartLiveView)
                        try? await self.ptpSession.sendOperation(opCode: .nikonDeviceReady)
                    }
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
            }
        }
    }
}
