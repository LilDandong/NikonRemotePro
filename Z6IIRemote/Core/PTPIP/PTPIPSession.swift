import Foundation
import Network
import Combine

/// 异步串行互斥锁，确保同一 TCP socket 上的 PTP 事务严格单任务串行执行，避免数据分包竞争
private actor AsyncSerialLock {
    private var isLocked: Bool = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    
    func lock() async {
        if !isLocked {
            isLocked = true
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }
    
    func unlock() {
        if !waiters.isEmpty {
            let next = waiters.removeFirst()
            next.resume()
        } else {
            isLocked = false
        }
    }
}

/// 基于 Network.framework 的双通道高性能、线程安全 PTP/IP 网络会话 (PTPIPSession)
/// 严格遵循 PTP/IP (ISO 15740 & Nikon Vendor) 规范：
/// 1. 完整实现 Command 通道 + Event 通道双向握手；
/// 2. 完整实现 Data Phase 事务收集器 (StartData -> Data -> EndData -> OperationResponse)，精准提取几十 KB 级的完整 LiveView JPEG 与属性描述；
/// 3. 使用 AsyncSerialLock 保证串行无冲突。
@MainActor
public class PTPIPSession: ObservableObject {
    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var connectionNumber: UInt32 = 0
    @Published public private(set) var cameraName: String = "Nikon Camera"
    
    private var commandConnection: NWConnection?
    private var eventConnection: NWConnection?
    private var transactionID: UInt32 = 1
    
    private let sessionQueue = DispatchQueue(label: "com.yaobig.dayao.z6iiremote.ptpip", qos: .userInitiated)
    private let transactionLock = AsyncSerialLock()
    
    private var hostEndpoint: NWEndpoint.Host?
    private var portEndpoint: NWEndpoint.Port?
    
    public init() {}
    
    /// 递增获取 Transaction ID
    public func nextTransactionID() -> UInt32 {
        let current = transactionID
        transactionID += 1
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
        
        // 1. 初始化 Command 物理连接
        let connection = NWConnection(host: hEndpoint, port: pEndpoint, using: .tcp)
        self.commandConnection = connection
        
        return try await withCheckedThrowingContinuation { continuation in
            var continuationResponded = false
            
            connection.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self = self else { return }
                    switch state {
                    case .ready:
                        if !continuationResponded {
                            continuationResponded = true
                            // 2. Command 连接准备就绪，发送 InitCommandRequest 握手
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
        isConnected = false
        transactionID = 1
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
                Task { @MainActor in
                    guard let self = self else { return }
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
                    if ackPacket.payload.count >= 4 {
                        connNum = ackPacket.payload.withUnsafeBytes { ptr in
                            ptr.load(fromByteOffset: 0, as: UInt32.self).littleEndian
                        }
                        self.connectionNumber = connNum
                    }
                    
                    // 第二步：立刻建立 Event 通道连接握手 (必须完成，否则相机会下发 TCP RST)
                    self.sendInitEventHandshake(connectionNumber: connNum, continuation: continuation)
                }
            }
        }))
    }
    
    /// 第二步：Event 通道握手与保活
    private func sendInitEventHandshake(connectionNumber: UInt32, continuation: CheckedContinuation<Void, Error>) {
        guard let host = hostEndpoint, let port = portEndpoint else {
            continuation.resume(throwing: CameraError.connectionFailed("缺少端点信息"))
            return
        }
        
        let eConn = NWConnection(host: host, port: port, using: .tcp)
        self.eventConnection = eConn
        
        var eventResponded = false
        
        eConn.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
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
                                Task { @MainActor in
                                    if let recvError = recvError {
                                        continuation.resume(throwing: CameraError.connectionFailed("接收 Event 握手失败: \(recvError)"))
                                        return
                                    }
                                    guard let ackPacket = ackPacket, ackPacket.type == .initEventAck else {
                                        continuation.resume(throwing: CameraError.connectionFailed("拒绝 Event 通道握手"))
                                        return
                                    }
                                    
                                    // 双通道握手全部完成
                                    self.isConnected = true
                                    self.startEventChannelListening()
                                    continuation.resume()
                                }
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
        }
        
        eConn.start(queue: self.sessionQueue)
    }
    
    /// 持续在 Event 通道上监听相机的异步事件
    private func startEventChannelListening() {
        guard let eConn = eventConnection else { return }
        
        func listenNext() {
            guard self.isConnected, self.eventConnection != nil else { return }
            self.receiveSinglePacket(from: eConn) { [weak self] eventPacket, error in
                guard let self = self, self.isConnected else { return }
                if error == nil {
                    listenNext()
                }
            }
        }
        
        listenNext()
    }
    
    // MARK: - 严格串行 PTP 事务方法 (带锁保护)
    
    /// 发送基础 Operation 命令并等待消费相机的 OperationResponse
    public func sendOperation(opCode: PTPOpCode, params: [UInt32] = []) async throws {
        await transactionLock.lock()
        defer { Task { await transactionLock.unlock() } }
        
        guard isConnected, let connection = commandConnection else {
            throw CameraError.connectionFailed("TCP 连接未就绪")
        }
        
        let tID = nextTransactionID()
        let packet = PTPPacket.makeOperationRequest(opCode: opCode, transactionID: tID, params: params)
        let data = packet.serialize()
        
        return try await withCheckedThrowingContinuation { continuation in
            connection.send(content: data, completion: .contentProcessed({ [weak self] error in
                if let error = error {
                    continuation.resume(throwing: CameraError.connectionFailed("命令发送失败: \(error)"))
                    return
                }
                // 读取消费 OperationResponse (Type 7)
                self?.receiveSinglePacket(from: self?.commandConnection) { _, recvError in
                    if let recvError = recvError {
                        continuation.resume(throwing: recvError)
                    } else {
                        continuation.resume()
                    }
                }
            }))
        }
    }
    
    /// 发送属性变更报文并等待消费 OperationResponse
    public func sendSetProperty(propCode: PTPDevPropCode, valueData: Data) async throws {
        await transactionLock.lock()
        defer { Task { await transactionLock.unlock() } }
        
        guard isConnected, let connection = commandConnection else {
            throw CameraError.connectionFailed("TCP 连接未就绪")
        }
        
        let tID = nextTransactionID()
        let packet = PTPPacket.makeSetPropValuePacket(propCode: propCode, transactionID: tID, valueData: valueData)
        let data = packet.serialize()
        
        return try await withCheckedThrowingContinuation { continuation in
            connection.send(content: data, completion: .contentProcessed({ [weak self] error in
                if let error = error {
                    continuation.resume(throwing: CameraError.connectionFailed("属性参数修改失败: \(error)"))
                    return
                }
                self?.receiveSinglePacket(from: self?.commandConnection) { _, recvError in
                    if let recvError = recvError {
                        continuation.resume(throwing: recvError)
                    } else {
                        continuation.resume()
                    }
                }
            }))
        }
    }
    
    /// 获取设备属性描述 (GetDevicePropDesc - 完整读取 Data Phase 与 OperationResponse)
    public func requestDevicePropDesc(propCode: PTPDevPropCode) async throws -> Data? {
        await transactionLock.lock()
        defer { Task { await transactionLock.unlock() } }
        
        guard isConnected, let connection = commandConnection else { return nil }
        
        let tID = nextTransactionID()
        let packet = PTPPacket.makeOperationRequest(opCode: .getDevicePropDesc, transactionID: tID, params: [UInt32(propCode.rawValue)])
        let sendData = packet.serialize()
        
        return try await withCheckedThrowingContinuation { continuation in
            connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                // 使用通用的 Data Phase 完整事务收集器
                self?.receiveFullDataTransaction(from: self?.commandConnection) { payloadData, txError in
                    if let txError = txError {
                        continuation.resume(throwing: txError)
                    } else {
                        continuation.resume(returning: payloadData)
                    }
                }
            }))
        }
    }
    
    /// 获取当前属性数值 (GetDevicePropValue - 完整读取 Data Phase 与 OperationResponse)
    public func requestDevicePropValue(propCode: PTPDevPropCode) async throws -> Data? {
        await transactionLock.lock()
        defer { Task { await transactionLock.unlock() } }
        
        guard isConnected, let connection = commandConnection else { return nil }
        
        let tID = nextTransactionID()
        let packet = PTPPacket.makeOperationRequest(opCode: .getDevicePropValue, transactionID: tID, params: [UInt32(propCode.rawValue)])
        let sendData = packet.serialize()
        
        return try await withCheckedThrowingContinuation { continuation in
            connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                self?.receiveFullDataTransaction(from: self?.commandConnection) { payloadData, txError in
                    if let txError = txError {
                        continuation.resume(throwing: txError)
                    } else {
                        continuation.resume(returning: payloadData)
                    }
                }
            }))
        }
    }
    
    /// 拉取一帧尼康 LiveView 数据并消费关联响应
    public func requestLiveViewData() async throws -> Data? {
        await transactionLock.lock()
        defer { Task { await transactionLock.unlock() } }
        
        guard isConnected, let connection = commandConnection else { return nil }
        
        let tID = nextTransactionID()
        let packet = PTPPacket.makeOperationRequest(opCode: .nikonGetLiveViewImage, transactionID: tID, params: [0])
        let sendData = packet.serialize()
        
        return try await withCheckedThrowingContinuation { continuation in
            connection.send(content: sendData, completion: .contentProcessed({ [weak self] error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                // 通过完整 Data Phase 收集器提取几万字节的完整 JPEG 图像
                self?.receiveFullDataTransaction(from: self?.commandConnection) { frameData, txError in
                    if let txError = txError {
                        continuation.resume(throwing: txError)
                    } else {
                        continuation.resume(returning: frameData)
                    }
                }
            }))
        }
    }
    
    /// 发送对焦点坐标 (归一化 0.0~1.0 转换为相机像素坐标)
    public func sendAFPosition(xRatio: Float, yRatio: Float) async throws {
        guard isConnected else { return }
        let normX = UInt32(min(max(xRatio, 0.0), 1.0) * 1000.0)
        let normY = UInt32(min(max(yRatio, 0.0), 1.0) * 1000.0)
        try await sendOperation(opCode: .nikonEndLiveView, params: [normX, normY])
    }
    
    // MARK: - Data Phase 完整事务收集器 (StartData -> Data -> EndData -> OperationResponse)
    
    /// 循环收集整个 Data Phase 数据流，直到收到最后的 OperationResponse (Type 7) 并排空缓冲
    private func receiveFullDataTransaction(from connection: NWConnection?, completion: @escaping (Data?, Error?) -> Void) {
        var accumulatedData = Data()
        
        func fetchNextPacket() {
            receiveSinglePacket(from: connection) { packet, error in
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
                    // StartData 包含 TransactionID(4B) + TotalLength(8B)，记录后继续等待真正的 DataPacket
                    fetchNextPacket()
                    
                case .dataPacket, .endDataPacket:
                    // Data/EndData 包含 TransactionID(4B) + 真正的 Payload 数据体
                    if packet.payload.count > 4 {
                        let actualPayload = packet.payload.subdata(in: 4..<packet.payload.count)
                        accumulatedData.append(actualPayload)
                    } else {
                        accumulatedData.append(packet.payload)
                    }
                    
                    if packet.type == .endDataPacket {
                        // 读完 EndData 后，还必须读取随后的 OperationResponse (Type 7)
                        fetchNextPacket()
                    } else {
                        fetchNextPacket()
                    }
                    
                case .operationResponse:
                    // 事务圆满结束！返回累加的所有数据体
                    completion(accumulatedData.isEmpty ? packet.payload : accumulatedData, nil)
                    
                default:
                    // 其他未知包，返回已有数据
                    completion(accumulatedData.isEmpty ? packet.payload : accumulatedData, nil)
                }
            }
        }
        
        fetchNextPacket()
    }
    
    // MARK: - 底层 Packet 精确累加接收 (完全免疫 TCP 分片)
    
    /// 从指定连接接收一个完整 PTP/IP 报文帧 (头部与体部均精确累加)
    private func receiveSinglePacket(from connection: NWConnection?, completion: @escaping (PTPPacket?, Error?) -> Void) {
        guard let connection = connection else {
            completion(nil, CameraError.connectionFailed("连接为空"))
            return
        }
        
        // 1. 先精确读取整整 8 字节的 PTP/IP Header (Length 4B + Type 4B)，支持网络分片累加
        receiveExactBytes(from: connection, length: 8) { [weak self] headerData, headerError in
            if let headerError = headerError {
                completion(nil, headerError)
                return
            }
            guard let headerData = headerData, headerData.count == 8 else {
                completion(nil, CameraError.connectionFailed("报文头读取不完整"))
                return
            }
            
            let totalLength = headerData.withUnsafeBytes { $0.load(fromByteOffset: 0, as: UInt32.self).littleEndian }
            let typeRaw = headerData.withUnsafeBytes { $0.load(fromByteOffset: 4, as: UInt32.self).littleEndian }
            
            guard let packetType = PTPIPType(rawValue: typeRaw) else {
                completion(nil, CameraError.connectionFailed("未知报文类型 \(typeRaw)"))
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
    
    /// 从指定连接精确读取指定字节数的 Data (支持 TCP 分片多次回调累加，直到凑齐 target length)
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
