import Foundation

/// PTP/IP 报文结构体与序列化工具
public struct PTPPacket {
    public let type: PTPIPType
    public let payload: Data
    
    public init(type: PTPIPType, payload: Data) {
        self.type = type
        self.payload = payload
    }
    
    /// 将 PTPPacket 序列化为标准的网络 Little-Endian Data 帧 (4-byte length + 4-byte type + payload)
    public func serialize() -> Data {
        var data = Data()
        var totalLength = UInt32(8 + payload.count).littleEndian
        var typeRaw = type.rawValue.littleEndian
        
        data.append(Data(bytes: &totalLength, count: 4))
        data.append(Data(bytes: &typeRaw, count: 4))
        data.append(payload)
        return data
    }
    
    // MARK: - 常用报文工厂构造函数
    
    /// 构建 InitCommandRequest 握手报文 (Type = 1)
    /// 包含 16 字节 GUID、字符串 App 名称与协议版本 (0x00010000)
    public static func makeInitCommandRequest(guid: UUID = UUID(), clientName: String = "Z6IIRemote") -> PTPPacket {
        var payload = Data()
        
        // 1. GUID (16-bytes)
        var uuidBytes = guid.uuid
        withUnsafeBytes(of: &uuidBytes) { ptr in
            payload.append(contentsOf: ptr)
        }
        
        // 2. Client Name (UTF-16LE 零结尾字符串)
        if let nameData = clientName.data(using: .utf16LittleEndian) {
            payload.append(nameData)
        }
        payload.append(contentsOf: [0x00, 0x00]) // null-terminator
        
        // 3. Protocol Version (0x00010000 -> 1.0)
        var version: UInt32 = UInt32(0x00010000).littleEndian
        payload.append(Data(bytes: &version, count: 4))
        
        return PTPPacket(type: .initCommandRequest, payload: payload)
    }
    
    /// 构建 InitEventRequest 事件通道握手报文 (Type = 3)
    public static func makeInitEventRequest(connectionNumber: UInt32) -> PTPPacket {
        var payload = Data()
        var connNumLE = connectionNumber.littleEndian
        payload.append(Data(bytes: &connNumLE, count: 4))
        return PTPPacket(type: .initEventRequest, payload: payload)
    }
    
    /// 构建 OperationRequest 命令报文 (Type = 6)
    /// 包含 Data Phase Identifier(4B), OpCode(2B), Transaction ID(4B) 与 最多 5 个 4B 参数
    public static func makeOperationRequest(
        opCode: PTPOpCode,
        transactionID: UInt32,
        params: [UInt32] = [],
        dataPhase: UInt32 = 1 // 1 = Command Phase (no data)
    ) -> PTPPacket {
        var payload = Data()
        
        var dataPhaseLE = dataPhase.littleEndian
        var opCodeLE = opCode.rawValue.littleEndian
        var transIDLE = transactionID.littleEndian
        
        payload.append(Data(bytes: &dataPhaseLE, count: 4))
        payload.append(Data(bytes: &opCodeLE, count: 2))
        payload.append(Data(bytes: &transIDLE, count: 4))
        
        for param in params {
            var paramLE = param.littleEndian
            payload.append(Data(bytes: &paramLE, count: 4))
        }
        
        return PTPPacket(type: .operationRequest, payload: payload)
    }
    
    /// 构建 SetDevicePropValue 数据准备与发送包
    public static func makeSetPropValuePacket(
        propCode: PTPDevPropCode,
        transactionID: UInt32,
        valueData: Data
    ) -> PTPPacket {
        var payload = Data()
        var dataPhaseLE = UInt32(2).littleEndian // 2 = Data Out
        var opCodeLE = PTPOpCode.setDevicePropValue.rawValue.littleEndian
        var transIDLE = transactionID.littleEndian
        var propCodeLE = propCode.rawValue.littleEndian
        
        payload.append(Data(bytes: &dataPhaseLE, count: 4))
        payload.append(Data(bytes: &opCodeLE, count: 2))
        payload.append(Data(bytes: &transIDLE, count: 4))
        payload.append(Data(bytes: &propCodeLE, count: 2))
        payload.append(valueData)
        
        return PTPPacket(type: .operationRequest, payload: payload)
    }
}
