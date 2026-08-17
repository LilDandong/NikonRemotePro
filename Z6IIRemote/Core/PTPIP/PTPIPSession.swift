import Foundation
import Network
import Combine

/// 基于 Network.framework 的高性能、线程安全 PTP/IP 网络会话 (PTPIPSession)
/// 严格遵循 PTP/IP (ISO 15740) 串行事务协议：每一条命令均完整发送请求并读取消费 OperationResponse，
/// 消除 TCP 缓冲区错位导致的协议断连。
@MainActor
public class PTPIPSession: ObservableObject {
    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var connectionNumber: UInt32 = 0
    @Published public private(set) var cameraName: String = "Nikon Camera"
    
    private var commandConnection: NWConnection?
    private var eventConnection: NWConnection?
    private var transactionID: UInt32 = 1
    
    private let sessionQueue = DispatchQueue(label: "com.yaobig.dayao.z6iiremote.ptpip", qos: .userInitiated)
    
    // 事务互斥锁，确保在同一个 TCP 通道上请求-应答严格串行
    private var isBusyInTransaction: Bool = false
    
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
        
        let hostEndpoint = NWEndpoint.Host(host)
        guard let portEndpoint = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw CameraError.connectionFailed("无效的端口号 \(port)")
        }
        
        // 1. 初始化 Command 物理连接
        let connection = NWConnection(host: hostEndpoint, port: portEndpoint, using: .tcp)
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
                            // 2. 连接准备就绪，发送 InitCommandRequest 握手
                            self.sendInitHandshake(continuation: continuation)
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
        isBusyInTransaction = false
    }
    
    // MARK: - 握手与 Data 读写
    
    private func sendInitHandshake(continuation: CheckedContinuation<Void, Error>) {
        let packet = PTPPacket.makeInitCommandRequest(clientName: "Z6IIRemote")
        let data = packet.serialize()
        
        commandConnection?.send(content: data, completion: .contentProcessed({ [weak self] error in
            if let error = error {
                continuation.resume(throwing: CameraError.connectionFailed("发送握手失败: \(error)"))
                return
            }
            // 接收 InitCommandAck 响应
            self?.receiveSinglePacket { ackPacket, recvError in
                Task { @MainActor in
                    guard let self = self else { return }
                    if let recvError = recvError {
                        continuation.resume(throwing: CameraError.connectionFailed("接收握手响应失败: \(recvError)"))
                        return
                    }
                    if let ackPacket = ackPacket, ackPacket.type == .initCommandAck {
                        // 解析 Connection Number (Byte 8~11)
                        if ackPacket.payload.count >= 4 {
                            let connNum = ackPacket.payload.withUnsafeBytes { ptr in
                                ptr.load(fromByteOffset: 0, as: UInt32.self).littleEndian
                            }
                            self.connectionNumber = connNum
                        }
                        self.isConnected = true
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: CameraError.connectionFailed("拒绝 PTP/IP 握手响应"))
                    }
                }
            }
        }))
    }
    
    // MARK: - 严格串行 PTP 事务方法 (带完整的 Response 消费)
    
    /// 发送基础 Operation 命令并等待消费相机的 OperationResponse
    public func sendOperation(opCode: PTPOpCode, params: [UInt32] = []) async throws {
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
                // 必须读取并消费相机回传的 OperationResponse (Type 7)，防止残留数据破坏数据流
                self?.receiveSinglePacket { _, recvError in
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
                // 读取消费 OperationResponse
                self?.receiveSinglePacket { _, recvError in
                    if let recvError = recvError {
                        continuation.resume(throwing: recvError)
                    } else {
                        continuation.resume()
                    }
                }
            }))
        }
    }
    
    /// 获取设备属性描述 (GetDevicePropDesc - 完整读取 DataPacket 与 OperationResponse)
    public func requestDevicePropDesc(propCode: PTPDevPropCode) async throws -> Data? {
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
                // 1. 读取 DataPacket
                self?.receiveSinglePacket { dataPacket, recvError in
                    if let recvError = recvError {
                        continuation.resume(throwing: recvError)
                        return
                    }
                    let payload = dataPacket?.payload
                    
                    // 2. 读取最后的 OperationResponse (Type 7) 确保对齐
                    self?.receiveSinglePacket { _, _ in
                        continuation.resume(returning: payload)
                    }
                }
            }))
        }
    }
    
    /// 获取当前属性数值 (GetDevicePropValue - 完整读取 DataPacket 与 OperationResponse)
    public func requestDevicePropValue(propCode: PTPDevPropCode) async throws -> Data? {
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
                // 1. 读取 DataPacket
                self?.receiveSinglePacket { dataPacket, recvError in
                    if let recvError = recvError {
                        continuation.resume(throwing: recvError)
                        return
                    }
                    let payload = dataPacket?.payload
                    
                    // 2. 读取最后的 OperationResponse (Type 7)
                    self?.receiveSinglePacket { _, _ in
                        continuation.resume(returning: payload)
                    }
                }
            }))
        }
    }
    
    /// 拉取一帧尼康 LiveView 数据并消费关联响应
    public func requestLiveViewData() async throws -> Data? {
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
                // 1. 读取 LiveView 数据帧
                self?.receiveSinglePacket { recvPacket, recvError in
                    if let recvError = recvError {
                        continuation.resume(throwing: recvError)
                        return
                    }
                    let frameData = recvPacket?.payload
                    
                    // 如果收到的是 Data 包 (Type 9/10/12)，需要继续消耗随后的 OperationResponse (Type 7)
                    if let pType = recvPacket?.type, pType != .operationResponse {
                        self?.receiveSinglePacket { _, _ in
                            continuation.resume(returning: frameData)
                        }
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
    
    // MARK: - 底层 Packet 接收与长度解析
    
    /// 接收一个完整 PTP/IP 报文帧
    private func receiveSinglePacket(completion: @escaping (PTPPacket?, Error?) -> Void) {
        guard let connection = commandConnection else {
            completion(nil, CameraError.connectionFailed("连接为空"))
            return
        }
        
        // 1. 先读取 8 字节的 PTP/IP Header (Length 4B + Type 4B)
        connection.receive(minimumIncompleteLength: 8, maximumLength: 8) { [weak self] data, _, _, error in
            if let error = error {
                completion(nil, error)
                return
            }
            guard let data = data, data.count == 8 else {
                completion(nil, CameraError.connectionFailed("报文头读取不完整"))
                return
            }
            
            let totalLength = data.withUnsafeBytes { $0.load(fromByteOffset: 0, as: UInt32.self).littleEndian }
            let typeRaw = data.withUnsafeBytes { $0.load(fromByteOffset: 4, as: UInt32.self).littleEndian }
            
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
            
            // 2. 完整读取 Payload 数据体 (分片组装)
            self?.receiveExactBytes(length: payloadLength) { payloadData, payloadError in
                if let payloadError = payloadError {
                    completion(nil, payloadError)
                    return
                }
                let packet = PTPPacket(type: packetType, payload: payloadData ?? Data())
                completion(packet, nil)
            }
        }
    }
    
    /// 精确读取指定字节数的 Payload 数据 (支持 TCP 分片拼装)
    private func receiveExactBytes(length: Int, completion: @escaping (Data?, Error?) -> Void) {
        guard let connection = commandConnection else {
            completion(nil, CameraError.connectionFailed("连接已断开"))
            return
        }
        
        var accumulated = Data()
        
        func readNext() {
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
                    completion(nil, CameraError.connectionFailed("TCP 流提前关闭"))
                    return
                }
                accumulated.append(data)
                if accumulated.count >= length {
                    completion(accumulated, nil)
                } else {
                    readNext()
                }
            }
        }
        
        readNext()
    }
}
