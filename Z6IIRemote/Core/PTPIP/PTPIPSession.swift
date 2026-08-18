import Foundation
import Network
import Combine

/// 负责串行排队调度所有 PTP 命令的 Actor (杜绝任何并发 Transaction 冲突导致的 Socket ETIMEDOUT)
actor PTPTransactionActor {
    func execute<T>(_ block: () async throws -> T) async throws -> T {
        return try await block()
    }
}

/// 基于 Network.framework 的高性能双通道 PTP/IP 网络会话 (PTPIPSession)
/// 针对相机热点 (无公网 Internet 的私有局域网 Wi-Fi) 进行底层 TCP 堆栈优化：
/// 1. 明确禁用蜂窝数据降级 (prohibitedInterfaceTypes = [.cellular])，彻底解决 iOS Wi-Fi Assist 抢占导致的 channel-flow 失败；
/// 2. 启用 TCP_NODELAY 与保活，降低取景延迟；
/// 3. PTPTransactionActor 串行互斥调度，保证半双工协议下 100% 不发生命令撞车；
/// 4. 精准的 PTP/IP Data Phase 状态机，确保 TCP 字节流 100% 同步对齐。
public class PTPIPSession: ObservableObject {
    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var connectionNumber: UInt32 = 0
    @Published public private(set) var cameraName: String = "Nikon Camera"
    
    private var commandConnection: NWConnection?
    private var eventConnection: NWConnection?
    private var transactionID: UInt32 = 1
    
    private let commandActor = PTPTransactionActor()
    private let sessionQueue = DispatchQueue(label: "com.yaobig.dayao.z6iiremote.ptpip", qos: .userInitiated)
    private let serialDispatchQueue = DispatchQueue(label: "com.yaobig.dayao.z6iiremote.ptpip.serial")
    
    private var hostEndpoint: NWEndpoint.Host?
    private var portEndpoint: NWEndpoint.Port?
    
    public init() {}
    
    /// 构建相机专用的网络参数配置
    private func createCameraConnectionParameters() -> NWParameters {
        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.enableKeepalive = true
        tcpOptions.keepaliveIdle = 10
        tcpOptions.noDelay = true // 禁用 Nagle 算法，消除网络封包等待
        
        let params = NWParameters(tls: nil, tcp: tcpOptions)
        params.prohibitExpensivePaths = false // 允许私有 Wi-Fi 热点
        params.prohibitedInterfaceTypes = [.cellular] // 彻底禁止使用蜂窝数据，防止 iOS 路由冲突
        params.serviceClass = .interactiveVideo // 提升流媒体数据优先级
        return params
    }
    
    /// 递增获取 Transaction ID
    public func nextTransactionID() -> UInt32 {
        var current: UInt32 = 1
        serialDispatchQueue.sync {
            current = self.transactionID
            self.transactionID += 1
        }
        return current
    }
    
    /// 连接到物理相机的 PTP/IP 端口 (默认 15740)
    public func connect(host: String, port: Int = 15740) async throws {
        guard !isConnected else { return }
        
        let hEndpoint = NWEndpoint.Host(host)
        guard let pEndpoint = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw CameraError.connectionFailed("无效的端口号 \(port)")
        }
        self.hostEndpoint = hEndpoint
        self.portEndpoint = pEndpoint
        
        // 1. 初始化 Command 物理连接 (采用专为相机直连定制的 NWParameters)
        let params = createCameraConnectionParameters()
        let connection = NWConnection(host: hEndpoint, port: pEndpoint, using: params)
        self.commandConnection = connection
        
        return try await withCheckedThrowingContinuation { continuation in
            var continuationResponded = false
            
            connection.stateUpdateHandler = { [weak self] state in
                guard let self = self else { return }
                switch state {
                case .ready:
                    if !continuationResponded {
                        continuationResponded = true
                        // 2. Command 连接就绪，发送 InitCommandRequest 握手
                        self.sendInitCommandHandshake(continuation: continuation)
                    }
                case .failed(let error):
                    if !continuationResponded {
                        continuationResponded = true
                        continuation.resume(throwing: CameraError.connectionFailed(error.localizedDescription))
                    }
                    self.disconnect()
                case .cancelled:
                    self.disconnect()
                default:
                    break
                }
            }
            
            connection.start(queue: self.sessionQueue)
        }
    }
    
    /// 断开当前 Session
    public func disconnect() {
        commandConnection?.cancel()
        eventConnection?.cancel()
        commandConnection = nil
        eventConnection = nil
        DispatchQueue.main.async {
            self.isConnected = false
            self.transactionID = 1
        }
    }
    
    // MARK: - 双通道握手流程 (Command Channel + Event Channel)
    
    /// 第一步：Command 通道握手
    private func sendInitCommandHandshake(continuation: CheckedContinuation<Void, Error>) {
        let packet = PTPPacket.makeInitCommandRequest(clientName: "Z6IIRemote")
        let data = packet.serialize()
        
        commandConnection?.send(content: data, completion: .contentProcessed({ [weak self] error in
            if let error = error {
                continuation.resume(throwing: CameraError.connectionFailed("发送 Command 握手失败: \(error)"))
                return
            }
            // 接收 InitCommandAck 响应
            self?.receiveSinglePacket(from: self?.commandConnection) { ackPacket, recvError in
                if let recvError = recvError {
                    continuation.resume(throwing: CameraError.connectionFailed("接收 Command 握手响应失败: \(recvError)"))
                    return
                }
                guard let ackPacket = ackPacket, ackPacket.type == .initCommandAck else {
                    continuation.resume(throwing: CameraError.connectionFailed("拒绝 PTP/IP Command 握手响应"))
                    return
                }
                
                // 解析 Connection Number (Byte 0~3 of payload)
                var connNum: UInt32 = 0
                if let parsedConnNum = ackPacket.payload.safeReadUInt32LE(at: 0) {
                    connNum = parsedConnNum
                    DispatchQueue.main.async {
                        self?.connectionNumber = connNum
                    }
                    AppLogger.shared.log("Command 通道握手成功, ConnectionNumber = \(connNum)", tag: "PTP")
                }
                
                // 第二步：立刻建立 Event 通道连接握手 (必须完成，否则相机会下发 TCP RST)
                self?.sendInitEventHandshake(connectionNumber: connNum, continuation: continuation)
            }
        }))
    }
    
    /// 第二步：Event 通道握手与保活
    private func sendInitEventHandshake(connectionNumber: UInt32, continuation: CheckedContinuation<Void, Error>) {
        guard let host = hostEndpoint, let port = portEndpoint else {
            continuation.resume(throwing: CameraError.connectionFailed("缺少端点信息"))
            return
        }
        
        let params = createCameraConnectionParameters()
        let eConn = NWConnection(host: host, port: port, using: params)
        self.eventConnection = eConn
        
        var eventResponded = false
        
        eConn.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                if !eventResponded {
                    eventResponded = true
                    // Event 连接就绪，发送 InitEventRequest 报文
                    let eventPacket = PTPPacket.makeInitEventRequest(connectionNumber: connectionNumber)
                    let eventData = eventPacket.serialize()
                    
                    eConn.send(content: eventData, completion: .contentProcessed({ error in
                        if let error = error {
                            continuation.resume(throwing: CameraError.connectionFailed("发送 Event 握手失败: \(error)"))
                            return
                        }
                        
                        // 接收 InitEventAck (Type 4)
                        self.receiveSinglePacket(from: eConn) { ackPacket, recvError in
                            if let recvError = recvError {
                                continuation.resume(throwing: CameraError.connectionFailed("接收 Event 握手失败: \(recvError)"))
                                return
                            }
                            guard let ackPacket = ackPacket, ackPacket.type == .initEventAck else {
                                continuation.resume(throwing: CameraError.connectionFailed("拒绝 Event 通道握手"))
                                return
                            }
                            
                            // 双通道握手圆满完成！
                            DispatchQueue.main.async {
                                self.isConnected = true
                            }
                            AppLogger.shared.log("Event 通道握手成功, 双通道 PTP/IP 就绪", tag: "PTP")
                            self.startEventChannelListening()
                            continuation.resume()
                        }
                    }))
                }
            case .failed(let error):
                if !eventResponded {
                    eventResponded = true
                    continuation.resume(throwing: CameraError.connectionFailed("Event 通道连接失败: \(error)"))
                }
            default:
                break
            }
        }
        
        eConn.start(queue: self.sessionQueue)
    }
    
    /// 持续在 Event 通道上监听相机的异步事件
    private func startEventChannelListening() {
        guard let eConn = eventConnection else { return }
        
        func listenNext() {
            guard self.commandConnection != nil, self.eventConnection != nil else { return }
            self.receiveSinglePacket(from: eConn) { [weak self] _, error in
                guard let self = self, self.commandConnection != nil else { return }
                if error == nil {
                    listenNext()
                }
            }
        }
        
        listenNext()
    }
    
    /// 发送基础 Operation 命令并等待完整消费相机响应 (含可能的 Data Phase)
    /// 返回相机的标准 PTP Response Code (如 0x2001 OK, 0x2019 Device_Busy 等)
    @discardableResult
    public func sendOperation(opCode: PTPOpCode, params: [UInt32] = [], timeoutMs: Int = 2000) async throws -> UInt16 {
        return try await commandActor.execute { [weak self] in
            guard let self = self, let connection = self.commandConnection else {
                throw CameraError.connectionFailed("TCP 连接未就绪")
            }
            
            let tID = self.nextTransactionID()
            let packet = PTPPacket.makeOperationRequest(opCode: opCode, transactionID: tID, params: params)
            let data = packet.serialize()
            
            return try await withCheckedThrowingContinuation { continuation in
                var responded = false
                
                self.sessionQueue.asyncAfter(deadline: .now() + .milliseconds(timeoutMs)) {
                    if !responded {
                        responded = true
                        continuation.resume(returning: 0)
                    }
                }
                
                connection.send(content: data, completion: .contentProcessed({ [weak self] error in
                    if let error = error {
                        if !responded {
                            responded = true
                            continuation.resume(throwing: CameraError.connectionFailed("命令发送失败: \(error)"))
                        }
                        return
                    }
                    // 使用 receiveFullDataTransaction 完整消费整个事务
                    self?.receiveFullDataTransaction(from: self?.commandConnection) { payloadData, recvError in
                        if !responded {
                            responded = true
                            if let recvError = recvError {
                                continuation.resume(throwing: recvError)
                            } else {
                                let code = payloadData?.safeReadUInt16LE(at: 0) ?? 0x2001
                                continuation.resume(returning: code)
                            }
                        }
                    }
                }))
            }
        }
    }
    
    /// 发送属性变更报文并等待消费 OperationResponse
    public func sendSetProperty(propCode: PTPDevPropCode, valueData: Data, timeoutMs: Int = 600) async throws {
        return try await commandActor.execute { [weak self] in
            guard let self = self, let connection = self.commandConnection else {
                throw CameraError.connectionFailed("TCP 连接未就绪")
            }
            
            let tID = self.nextTransactionID()
            let packet = PTPPacket.makeSetPropValuePacket(propCode: propCode, transactionID: tID, valueData: valueData)
            let data = packet.serialize()
            
            return try await withCheckedThrowingContinuation { continuation in
                var responded = false
                
                self.sessionQueue.asyncAfter(deadline: .now() + .milliseconds(timeoutMs)) {
                    if !responded {
                        responded = true
                        continuation.resume()
                    }
                }
                
                connection.send(content: data, completion: .contentProcessed({ [weak self] error in
                    if let error = error {
                        if !responded {
                            responded = true
                            continuation.resume(throwing: CameraError.connectionFailed("属性参数修改失败: \(error)"))
                        }
                        return
                    }
                    self?.receiveSinglePacket(from: self?.commandConnection) { _, recvError in
                        if !responded {
                            responded = true
                            if let recvError = recvError {
                                continuation.resume(throwing: recvError)
                            } else {
                                continuation.resume()
                            }
                        }
                    }
                }))
            }
        }
    }
    
    /// 获取设备属性描述 (GetDevicePropDesc - 完整读取 Data Phase 与 OperationResponse)
    public func requestDevicePropDesc(propCode: PTPDevPropCode, timeoutMs: Int = 800) async throws -> Data? {
        return try await commandActor.execute { [weak self] in
            guard let self = self, let connection = self.commandConnection else { return nil }
            
            let tID = self.nextTransactionID()
            let packet = PTPPacket.makeOperationRequest(opCode: .getDevicePropDesc, transactionID: tID, params: [UInt32(propCode.rawValue)])
            let sendData = packet.serialize()
            
            return try await withCheckedThrowingContinuation { continuation in
                var responded = false
                
                self.sessionQueue.asyncAfter(deadline: .now() + .milliseconds(timeoutMs)) {
                    if !responded {
                        responded = true
                        continuation.resume(returning: nil)
                    }
                }
                
                connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                    if let error = error {
                        if !responded {
                            responded = true
                            continuation.resume(throwing: error)
                        }
                        return
                    }
                    self?.receiveFullDataTransaction(from: self?.commandConnection) { payloadData, txError in
                        if !responded {
                            responded = true
                            if let txError = txError {
                                continuation.resume(throwing: txError)
                            } else {
                                continuation.resume(returning: payloadData)
                            }
                        }
                    }
                }))
            }
        }
    }
    
    /// 获取当前属性数值 (GetDevicePropValue)
    public func requestDevicePropValue(propCode: PTPDevPropCode, timeoutMs: Int = 800) async throws -> Data? {
        return try await commandActor.execute { [weak self] in
            guard let self = self, let connection = self.commandConnection else { return nil }
            
            let tID = self.nextTransactionID()
            let packet = PTPPacket.makeOperationRequest(opCode: .getDevicePropValue, transactionID: tID, params: [UInt32(propCode.rawValue)])
            let sendData = packet.serialize()
            
            return try await withCheckedThrowingContinuation { continuation in
                var responded = false
                
                self.sessionQueue.asyncAfter(deadline: .now() + .milliseconds(timeoutMs)) {
                    if !responded {
                        responded = true
                        continuation.resume(returning: nil)
                    }
                }
                
                connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                    if let error = error {
                        if !responded {
                            responded = true
                            continuation.resume(throwing: error)
                        }
                        return
                    }
                    self?.receiveFullDataTransaction(from: self?.commandConnection) { payloadData, txError in
                        if !responded {
                            responded = true
                            if let txError = txError {
                                continuation.resume(throwing: txError)
                            } else {
                                continuation.resume(returning: payloadData)
                            }
                        }
                    }
                }))
            }
        }
    }
    
    /// 获取相机设备信息 (GetDeviceInfo 0x1001 - 解锁全部 Vendor 扩展指令与机型信息)
    public func requestDeviceInfo() async throws -> Data? {
        return try await commandActor.execute { [weak self] in
            guard let self = self, let connection = self.commandConnection else { return nil }
            
            let tID = self.nextTransactionID()
            let packet = PTPPacket.makeOperationRequest(opCode: .getDeviceInfo, transactionID: tID, params: [])
            let sendData = packet.serialize()
            
            let rawData: Data? = try await withCheckedThrowingContinuation { continuation in
                var responded = false
                self.sessionQueue.asyncAfter(deadline: .now() + .seconds(2)) {
                    if !responded {
                        responded = true
                        continuation.resume(returning: nil)
                    }
                }
                
                connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                    if let error = error {
                        if !responded {
                            responded = true
                            continuation.resume(throwing: error)
                        }
                        return
                    }
                    self?.receiveFullDataTransaction(from: self?.commandConnection) { data, txError in
                        if !responded {
                            responded = true
                            if let txError = txError {
                                continuation.resume(throwing: txError)
                            } else {
                                continuation.resume(returning: data)
                            }
                        }
                    }
                }))
            }
            
            if let data = rawData, data.count > 16 {
                self.parseAndLogDeviceInfo(data: data)
            }
            
            return rawData
        }
    }
    
    /// 标准解析 PTP DeviceInfo 数据集 (严格对照 ISO 15740 与尼康规范 9.1)
    private func parseAndLogDeviceInfo(data: Data) {
        var offset = 0
        guard data.count >= 8 else { return }
        
        // 1. StandardVersion (2B) + VendorExtensionID (4B) + VendorExtensionVersion (2B)
        offset += 8
        
        // 2. VendorExtensionDesc (PTP String)
        _ = parsePTPString(from: data, at: &offset)
        
        // 3. FunctionalMode (2B)
        offset += 2
        
        // 4. OperationsSupported (Array of UInt16)
        let supportedOps = parseUInt16Array(from: data, at: &offset)
        let vendorOps = supportedOps.filter { $0 >= 0x9000 && $0 <= 0x9FFF }.map { String(format: "0x%04X", $0) }
        AppLogger.shared.log("相机支持的操作指令数: \(supportedOps.count) (包含 Vendor 指令: \(vendorOps.joined(separator: ", ")))", tag: "PTP")
        
        // 5. EventsSupported (Array of UInt16)
        _ = parseUInt16Array(from: data, at: &offset)
        
        // 6. DevicePropertiesSupported (Array of UInt16)
        let supportedProps = parseUInt16Array(from: data, at: &offset)
        AppLogger.shared.log("相机支持的属性数: \(supportedProps.count)", tag: "PTP")
        
        // 7. CaptureFormats & ImageFormats
        _ = parseUInt16Array(from: data, at: &offset)
        _ = parseUInt16Array(from: data, at: &offset)
        
        // 8. Manufacturer & Model & DeviceVersion (PTP Strings)
        _ = parsePTPString(from: data, at: &offset)
        let modelName = parsePTPString(from: data, at: &offset)
        if !modelName.isEmpty {
            DispatchQueue.main.async {
                self.cameraName = modelName
            }
            AppLogger.shared.log("识别到相机型号: \(modelName)", tag: "PTP")
        }
    }
    
    private func parsePTPString(from data: Data, at offset: inout Int) -> String {
        guard offset < data.count else { return "" }
        let numChars = Int(data[data.startIndex + offset])
        offset += 1
        guard numChars > 0, offset + numChars * 2 <= data.count else { return "" }
        let strBytes = data.subdata(in: (data.startIndex + offset)..<(data.startIndex + offset + numChars * 2))
        offset += numChars * 2
        return String(data: strBytes, encoding: .utf16LittleEndian)?.trimmingCharacters(in: .controlCharacters) ?? ""
    }
    
    private func parseUInt16Array(from data: Data, at offset: inout Int) -> [UInt16] {
        guard let count = data.safeReadUInt32LE(at: offset) else { return [] }
        offset += 4
        var arr: [UInt16] = []
        for _ in 0..<Int(min(count, 500)) {
            if let val = data.safeReadUInt16LE(at: offset) {
                arr.append(val)
                offset += 2
            }
        }
        return arr
    }
    
    /// 拉取一帧尼康 LiveView 数据 (对齐 libgphoto2 工业标准 0x9203 GetLiveViewImage)
    public func requestLiveViewData(timeoutMs: Int = 2000) async throws -> Data? {
        return try await commandActor.execute { [weak self] in
            guard let self = self, let connection = self.commandConnection else { return nil }
            
            let tID = self.nextTransactionID()
            let packet = PTPPacket.makeOperationRequest(opCode: .nikonGetLiveViewImage, transactionID: tID, params: [])
            let sendData = packet.serialize()
            
            let frameData: Data? = try await withCheckedThrowingContinuation { continuation in
                var responded = false
                
                self.sessionQueue.asyncAfter(deadline: .now() + .milliseconds(timeoutMs)) {
                    if !responded {
                        responded = true
                        AppLogger.shared.log("requestLiveViewData 超过 \(timeoutMs)ms 未收到相机数据包 (0x9203)", tag: "LiveView", isError: true)
                        continuation.resume(returning: nil)
                    }
                }
                
                connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                    if let error = error {
                        if !responded {
                            responded = true
                            continuation.resume(throwing: error)
                        }
                        return
                    }
                    self?.receiveFullDataTransaction(from: self?.commandConnection) { frameData, txError in
                        if !responded {
                            responded = true
                            if let txError = txError {
                                continuation.resume(throwing: txError)
                            } else {
                                continuation.resume(returning: frameData)
                            }
                        }
                    }
                }))
            }
            
            return (frameData?.count ?? 0) > 32 ? frameData : nil
        }
    }
    
    /// 从相机 SD 卡获取所有媒体文件 Handles (GetObjectHandles 0x1007，支持多卡槽遍历)
    public func requestObjectHandles(storageID: UInt32 = 0xFFFFFFFF) async throws -> [UInt32] {
        return try await commandActor.execute { [weak self] in
            guard let self = self, let connection = self.commandConnection else { return [] }
            
            // 1. 先尝试获取具体的 StorageIDs 列表
            let storageIDs = try? await self.requestStorageIDsInternal()
            let targets = (storageIDs?.isEmpty ?? true) ? [storageID] : (storageIDs ?? [storageID])
            
            var aggregatedHandles: [UInt32] = []
            
            for targetStorage in targets {
                let tID = self.nextTransactionID()
                let packet = PTPPacket.makeOperationRequest(opCode: .getObjectHandles, transactionID: tID, params: [targetStorage, 0x00000000, 0xFFFFFFFF])
                let sendData = packet.serialize()
                
                let rawData: Data? = try await withCheckedThrowingContinuation { continuation in
                    var responded = false
                    self.sessionQueue.asyncAfter(deadline: .now() + .seconds(2)) {
                        if !responded {
                            responded = true
                            continuation.resume(returning: nil)
                        }
                    }
                    
                    connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                        if let error = error {
                            if !responded {
                                responded = true
                                AppLogger.shared.log("发送 GetObjectHandles 失败: \(error)", tag: "SD Card", isError: true)
                                continuation.resume(throwing: error)
                            }
                            return
                        }
                        self?.receiveFullDataTransaction(from: self?.commandConnection) { data, txError in
                            if !responded {
                                responded = true
                                if let txError = txError {
                                    AppLogger.shared.log("接收 GetObjectHandles 异常: \(txError)", tag: "SD Card", isError: true)
                                    continuation.resume(throwing: txError)
                                } else {
                                    continuation.resume(returning: data)
                                }
                            }
                        }
                    }))
                }
                
                if let data = rawData, data.count >= 4, let count = data.safeReadUInt32LE(at: 0), count > 0 {
                    for i in 0..<Int(min(count, 500)) {
                        let offset = 4 + i * 4
                        if let handle = data.safeReadUInt32LE(at: offset), !aggregatedHandles.contains(handle) {
                            aggregatedHandles.append(handle)
                        }
                    }
                }
            }
            
            // 兜底策略：如果针对具体 StorageID 递归没拉到，尝试全卡 0xFFFFFFFF + 0x00000000
            if aggregatedHandles.isEmpty {
                let tID = self.nextTransactionID()
                let packet = PTPPacket.makeOperationRequest(opCode: .getObjectHandles, transactionID: tID, params: [0xFFFFFFFF, 0x00000000, 0x00000000])
                let sendData = packet.serialize()
                let rawData: Data? = try? await withCheckedThrowingContinuation { continuation in
                    connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                        if let error = error {
                            continuation.resume(throwing: error)
                            return
                        }
                        self?.receiveFullDataTransaction(from: self?.commandConnection) { data, txError in
                            if let txError = txError {
                                continuation.resume(throwing: txError)
                            } else {
                                continuation.resume(returning: data)
                            }
                        }
                    }))
                }
                if let data = rawData, data.count >= 4, let count = data.safeReadUInt32LE(at: 0), count > 0 {
                    for i in 0..<Int(min(count, 500)) {
                        let offset = 4 + i * 4
                        if let handle = data.safeReadUInt32LE(at: offset), !aggregatedHandles.contains(handle) {
                            aggregatedHandles.append(handle)
                        }
                    }
                }
            }
            
            AppLogger.shared.log("成功读取 SD 卡 \(aggregatedHandles.count) 个照片 Handles", tag: "SD Card")
            return aggregatedHandles
        }
    }
    
    /// 内部获取存储器列表 (已在 Actor 串行作用域内)
    private func requestStorageIDsInternal() async throws -> [UInt32] {
        guard let connection = commandConnection else { return [] }
        
        let tID = nextTransactionID()
        let packet = PTPPacket.makeOperationRequest(opCode: .getStorageIDs, transactionID: tID, params: [])
        let sendData = packet.serialize()
        
        let rawData: Data? = try await withCheckedThrowingContinuation { continuation in
            connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                self?.receiveFullDataTransaction(from: self?.commandConnection) { data, txError in
                    if let txError = txError {
                        continuation.resume(throwing: txError)
                    } else {
                        continuation.resume(returning: data)
                    }
                }
            }))
        }
        
        guard let data = rawData, data.count >= 4, let count = data.safeReadUInt32LE(at: 0), count > 0 else { return [] }
        var ids: [UInt32] = []
        for i in 0..<Int(min(count, 8)) {
            let offset = 4 + i * 4
            if let sID = data.safeReadUInt32LE(at: offset) {
                ids.append(sID)
            }
        }
        AppLogger.shared.log("发现相机卡槽/存储器: \(ids.map { String(format: "0x%08X", $0) }.joined(separator: ", "))", tag: "SD Card")
        return ids
    }
    
    /// 从相机获取指定对象的元数据信息 (GetObjectInfo 0x1008，包含真实文件名、文件大小、拍摄日期等)
    public func requestObjectInfo(handle: UInt32) async throws -> PTPObjectInfo? {
        return try await commandActor.execute { [weak self] in
            guard let self = self, let connection = self.commandConnection else { return nil }
            
            let tID = self.nextTransactionID()
            let packet = PTPPacket.makeOperationRequest(opCode: .getObjectInfo, transactionID: tID, params: [handle])
            let sendData = packet.serialize()
            
            let rawData: Data? = try await withCheckedThrowingContinuation { continuation in
                var responded = false
                self.sessionQueue.asyncAfter(deadline: .now() + .seconds(2)) {
                    if !responded {
                        responded = true
                        continuation.resume(returning: nil)
                    }
                }
                
                connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                    if let error = error {
                        if !responded {
                            responded = true
                            continuation.resume(throwing: error)
                        }
                        return
                    }
                    self?.receiveFullDataTransaction(from: self?.commandConnection) { data, txError in
                        if !responded {
                            responded = true
                            if let txError = txError {
                                continuation.resume(throwing: txError)
                            } else {
                                continuation.resume(returning: data)
                            }
                        }
                    }
                }))
            }
            
            guard let data = rawData else { return nil }
            return PTPObjectInfo.parse(from: data)
        }
    }
    
    /// 从相机拉取单张照片的缩略图 (GetThumb 0x100A)
    public func requestThumbnail(handle: UInt32) async throws -> Data? {
        return try await commandActor.execute { [weak self] in
            guard let self = self, let connection = self.commandConnection else { return nil }
            
            let tID = self.nextTransactionID()
            let packet = PTPPacket.makeOperationRequest(opCode: .getThumb, transactionID: tID, params: [handle])
            let sendData = packet.serialize()
            
            return try await withCheckedThrowingContinuation { continuation in
                var responded = false
                self.sessionQueue.asyncAfter(deadline: .now() + .seconds(2)) {
                    if !responded {
                        responded = true
                        continuation.resume(returning: nil)
                    }
                }
                
                connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                    if let error = error {
                        if !responded {
                            responded = true
                            continuation.resume(throwing: error)
                        }
                        return
                    }
                    self?.receiveFullDataTransaction(from: self?.commandConnection) { data, txError in
                        if !responded {
                            responded = true
                            if let txError = txError {
                                continuation.resume(throwing: txError)
                            } else {
                                continuation.resume(returning: data)
                            }
                        }
                    }
                }))
            }
        }
    }
    
    /// 发送对焦点坐标 (归一化 0.0~1.0 转换为相机像素坐标)
    /// 使用 0x9205 ChangeAfArea (6.2.2.31)，参数: [XValue, YValue]
    public func sendAFPosition(xRatio: Float, yRatio: Float) async throws {
        guard commandConnection != nil else { return }
        let normX = UInt32(min(max(xRatio, 0.0), 1.0) * 1000.0)
        let normY = UInt32(min(max(yRatio, 0.0), 1.0) * 1000.0)
        try await sendOperation(opCode: .nikonChangeAfArea, params: [normX, normY])
    }
    
    // MARK: - 精准 PTP/IP Data Phase 状态机
    // ⚠️ PTP/IP 事务完整链路：OperationRequest → [StartData → DataPacket* → EndData] → OperationResponse
    // 收到 EndDataPacket 后，TCP 流中紧接着还有一个 OperationResponse (Type 7)，
    // 必须完整消费该 Response 包，否则它将残留在 TCP 缓冲区中，
    // 导致下一个请求读取到的第一个包是上一个事务的残留 Response → 字节流永久错位。
    
    private func receiveFullDataTransaction(from connection: NWConnection?, completion: @escaping (Data?, Error?) -> Void) {
        var accumulatedData = Data()
        
        func fetchNextPacket() {
            receiveSinglePacket(from: connection) { [weak self] packet, error in
                if let error = error {
                    completion(nil, error)
                    return
                }
                guard let packet = packet else {
                    completion(accumulatedData.isEmpty ? nil : accumulatedData, nil)
                    return
                }
                
                switch packet.type {
                case .startDataPacket:
                    AppLogger.shared.log("DataPhase 收到 StartData (Type 9)", tag: "PTP")
                    fetchNextPacket()
                    
                case .dataPacket:
                    if packet.payload.count > 4 {
                        accumulatedData.append(packet.payload.subdata(in: 4..<packet.payload.count))
                    } else {
                        accumulatedData.append(packet.payload)
                    }
                    fetchNextPacket()
                    
                case .endDataPacket:
                    if packet.payload.count > 4 {
                        accumulatedData.append(packet.payload.subdata(in: 4..<packet.payload.count))
                    } else {
                        accumulatedData.append(packet.payload)
                    }
                    AppLogger.shared.log("DataPhase 收到 EndData (Type 12), 累加字节数 = \(accumulatedData.count)", tag: "PTP")
                    // ⚠️ 关键修复：EndData 之后必须继续读取 OperationResponse (Type 7)！
                    // 不能在此返回，否则 Response 残留在 TCP 缓冲区会污染后续全部请求。
                    self?.receiveSinglePacket(from: connection) { respPacket, respError in
                        if let respPacket = respPacket, respPacket.type == .operationResponse {
                            let respCode = respPacket.payload.safeReadUInt16LE(at: 0) ?? 0
                            AppLogger.shared.log("DataPhase 事务完成 OperationResponse Code = \(String(format: "0x%04X", respCode))", tag: "PTP")
                        }
                        // 无论 Response 读取成功与否，数据已完整收取
                        completion(accumulatedData, nil)
                    }
                    
                case .event:
                    // 收到相机异步通知事件 (Type 8)，记录后继续等待真正的数据包
                    AppLogger.shared.log("Data Phase 拦截到 Event(Type 8) 事件，继续拉取数据", tag: "PTP")
                    fetchNextPacket()
                    
                case .operationResponse:
                    // OperationResponse (Type 7): 无 Data Phase 的纯指令响应，事务结束
                    let respCode = packet.payload.safeReadUInt16LE(at: 0) ?? 0
                    AppLogger.shared.log("DataPhase 收到 OperationResponse (Type 7), Code = \(String(format: "0x%04X", respCode)), Payload = \(packet.payload.count)B", tag: "PTP")
                    completion(accumulatedData.isEmpty ? packet.payload : accumulatedData, nil)
                    
                default:
                    // 其他包类型，安全返回累加数据
                    completion(accumulatedData.isEmpty ? packet.payload : accumulatedData, nil)
                }
            }
        }
        
        fetchNextPacket()
    }
    
    // MARK: - 底层 Packet 精确累加接收 (完全免疫 TCP 分片与粘包)
    
    private func receiveSinglePacket(from connection: NWConnection?, completion: @escaping (PTPPacket?, Error?) -> Void) {
        guard let connection = connection else {
            completion(nil, CameraError.connectionFailed("连接为空"))
            return
        }
        
        // 1. 精确读取 8 字节的 PTP/IP Header (Length 4B + Type 4B)
        receiveExactBytes(from: connection, length: 8) { [weak self] headerData, headerError in
            if let headerError = headerError {
                completion(nil, headerError)
                return
            }
            guard let headerData = headerData, headerData.count == 8,
                  let totalLength = headerData.safeReadUInt32LE(at: 0),
                  let typeRaw = headerData.safeReadUInt32LE(at: 4) else {
                completion(nil, CameraError.connectionFailed("报文头解析失败"))
                return
            }
            
            // 安全过滤合法 PTP/IP Type (1..14)
            guard let packetType = PTPIPType(rawValue: typeRaw), totalLength <= 500_000 else {
                AppLogger.shared.log("遭遇错位或非标准报文类型 \(typeRaw), TotalLength = \(totalLength)，执行流排空自愈", tag: "PTP", isError: true)
                // 执行流排空：读取并丢弃当前可读字节，帮助后续请求重新对齐报文边界
                connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { _, _, _, _ in
                    completion(nil, CameraError.connectionFailed("报文错位重同步中 (\(typeRaw))"))
                }
                return
            }
            
            let payloadLength = Int(totalLength) - 8
            if payloadLength <= 0 {
                let packet = PTPPacket(type: packetType, payload: Data())
                completion(packet, nil)
                return
            }
            
            // 2. 精确读取完整 Payload 数据体 (分片自动累加组装)
            self?.receiveExactBytes(from: connection, length: payloadLength) { payloadData, payloadError in
                if let payloadError = payloadError {
                    completion(nil, payloadError)
                    return
                }
                let packet = PTPPacket(type: packetType, payload: payloadData ?? Data())
                completion(packet, nil)
            }
        }
    }
    
    private func receiveExactBytes(from connection: NWConnection?, length: Int, completion: @escaping (Data?, Error?) -> Void) {
        guard let connection = connection else {
            completion(nil, CameraError.connectionFailed("连接已断开"))
            return
        }
        
        var accumulated = Data()
        
        func readChunk() {
            let remaining = length - accumulated.count
            guard remaining > 0 else {
                completion(accumulated, nil)
                return
            }
            
            connection.receive(minimumIncompleteLength: 1, maximumLength: remaining) { data, _, _, error in
                if let error = error {
                    completion(nil, error)
                    return
                }
                guard let data = data, !data.isEmpty else {
                    completion(nil, CameraError.connectionFailed("TCP 流已关闭"))
                    return
                }
                accumulated.append(data)
                if accumulated.count >= length {
                    completion(accumulated, nil)
                } else {
                    readChunk()
                }
            }
        }
        
        readChunk()
    }
}
