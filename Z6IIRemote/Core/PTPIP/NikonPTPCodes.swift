import Foundation

/// PTP/IP 报文类型代码 (PTP/IP Packet Types)
public enum PTPIPType: UInt32 {
    case initCommandRequest = 1
    case initCommandAck = 2
    case initEventRequest = 3
    case initEventAck = 4
    case operationRequest = 6
    case operationResponse = 7
    case event = 8
    case startDataPacket = 9
    case dataPacket = 10
    case endDataPacket = 12
    case ping = 13
    case pong = 14
}

/// PTP/IP 命令操作码 (OpCodes)
public enum PTPOpCode: UInt16 {
    case getDeviceInfo = 0x1001
    case openSession = 0x1002
    case closeSession = 0x1003
    case getStorageIDs = 0x1004
    case getStorageInfo = 0x1005
    case getNumObjects = 0x1006
    case getObjectHandles = 0x1007
    case getObjectInfo = 0x1008
    case getObject = 0x1009
    case getThumb = 0x100A
    case getDevicePropDesc = 0x1014
    case getDevicePropValue = 0x1015
    case setDevicePropValue = 0x1016
    case initiateCapture = 0x100E
    
    // Nikon 专属 Vendor 拓展 OpCode (严格对照 Nikon Z Remote SDK v2.00 规范)
    case nikonGetPreviewImg = 0x9200
    case nikonStartLiveView = 0x9201           // 开启取景 (6.2.2.26)
    case nikonEndLiveView = 0x9202             // 关闭取景 (6.2.2.27)
    case nikonGetLiveViewImage = 0x9203        // 传统取景图像 (6.2.2.28)
    case nikonChangeAfArea = 0x9205            // 变更对焦区域中心 (6.2.2.31, params: [X, Y])
    case nikonAfDriveCancel = 0x9206           // 取消 AF 驱动 (6.2.2.23)
    case nikonInitiateCaptureRecInMedia = 0x9207
    case nikonGetEvent = 0x90C7                // 获取相机异步事件列表 (6.2.2.3)
    case nikonDeviceReady = 0x90C8             // 检查激活型指令就绪状态 (6.2.2.2 DeviceReady)
    case nikonGetLiveViewCompressedSize = 0x9423
    case nikonGetLiveViewImageEx = 0x9428      // Z 系列微单官方推荐取景图像流 (6.2.2.29)
    case nikonChangeApplicationMode = 0x9435   // 激活应用控制模式 (6.2.2.6)
}

/// PTP 设备属性代码 (Device Property Codes)
public enum PTPDevPropCode: UInt16 {
    case batteryLevel = 0x5001
    case functionalMode = 0x5002
    case imageSize = 0x5003
    case iso = 0x500F
    case aperture = 0x5007
    case focalLength = 0x5008
    case focusDistance = 0x5009
    case focusMode = 0x500A
    case shutterSpeed = 0x500D
    case exposureProgramMode = 0x500E
    case exposureCompensation = 0x5010
    case driveMode = 0x5013
    
    // Nikon Vendor 专属属性
    case nikonBatteryLevel = 0xD1A0
    case nikonBatteryPercent = 0xD1A2
    case nikonBatteryStatus = 0xD084
    case nikonLensID = 0xD01F
    case nikonMaxApertureAtMinFocal = 0xD020
    case nikonMaxApertureAtMaxFocal = 0xD021
}

/// PTP 属性值转换辅助
public struct NikonPTPValueConverter {
    
    /// ISO 模式转 PTP 数值
    public static func isoToPTP(_ iso: ISOMode) -> UInt16 {
        switch iso {
        case .auto: return 0x0000
        case .iso100: return 100
        case .iso200: return 200
        case .iso400: return 400
        case .iso800: return 800
        case .iso1600: return 1600
        case .iso3200: return 3200
        case .iso6400: return 6400
        case .iso12800: return 12800
        case .iso25600: return 25600
        }
    }
    
    /// 光圈值转 PTP 数值 (F-Number * 100)
    public static func apertureToPTP(_ aperture: ApertureValue) -> UInt16 {
        switch aperture {
        case .f1_4: return 140
        case .f1_8: return 180
        case .f2_8: return 280
        case .f4_0: return 400
        case .f5_6: return 560
        case .f8_0: return 800
        case .f11_0: return 1100
        case .f16_0: return 1600
        case .f22_0: return 2200
        }
    }
    
    /// PTP 光圈原始数值 (F-Number * 100) 转人类可读字符串 (如 280 -> "f/2.8")
    public static func ptpToApertureString(_ ptpValue: UInt16) -> String {
        let val = Double(ptpValue) / 100.0
        if val.truncatingRemainder(dividingBy: 1.0) == 0 {
            return String(format: "f/%.0f", val)
        } else {
            return String(format: "f/%.1f", val)
        }
    }
    
    /// PTP 焦距原始数值 (mm * 100) 转人类可读字符串 (如 5000 -> "50mm")
    public static func ptpToFocalLengthString(_ ptpValue: UInt32) -> String {
        let mm = Double(ptpValue) / 100.0
        if mm.truncatingRemainder(dividingBy: 1.0) == 0 {
            return String(format: "%.0fmm", mm)
        } else {
            return String(format: "%.1fmm", mm)
        }
    }
    
    /// 快门速度转 PTP 编码 (四字节 APEX / 倒数格式)
    public static func shutterSpeedToPTP(_ speed: ShutterSpeedValue) -> UInt32 {
        switch speed {
        case .s1_8000: return 0x00011F40 // 1/8000
        case .s1_4000: return 0x00010FA0
        case .s1_2000: return 0x000107D0
        case .s1_1000: return 0x000103E8
        case .s1_500:  return 0x000101F4
        case .s1_250:  return 0x000100FA
        case .s1_125:  return 0x0001007D
        case .s1_60:   return 0x0001003C
        case .s1_30:   return 0x0001001E
        case .s1_15:   return 0x0001000F
        case .s1_4:    return 0x00010004
        case .s1_1:    return 0x0000000A // 1.0s
        case .s2_0:    return 0x00000014 // 2.0s
        case .bulb:    return 0xFFFFFFFF
        }
    }
    
    /// EV 曝光补偿转 PTP 编码
    public static func evToPTP(_ ev: ExposureCompensationValue) -> Int16 {
        switch ev {
        case .minus3_0: return -3000
        case .minus2_0: return -2000
        case .minus1_0: return -1000
        case .zero:     return 0
        case .plus1_0:  return 1000
        case .plus2_0:  return 2000
        case .plus3_0:  return 3000
        }
    }
    
    /// PTP EV 原始数值转 ExposureCompensationValue
    public static func ptpToEV(_ ptpValue: Int16) -> ExposureCompensationValue {
        if ptpValue <= -2500 { return .minus3_0 }
        if ptpValue <= -1500 { return .minus2_0 }
        if ptpValue <= -500  { return .minus1_0 }
        if ptpValue < 500    { return .zero }
        if ptpValue < 1500   { return .plus1_0 }
        if ptpValue < 2500   { return .plus2_0 }
        return .plus3_0
    }
    
    /// PTP ISO 原始数值转 ISOMode
    public static func ptpToISO(_ ptpValue: UInt16) -> ISOMode {
        switch ptpValue {
        case 0: return .auto
        case 100: return .iso100
        case 200: return .iso200
        case 400: return .iso400
        case 800: return .iso800
        case 1600: return .iso1600
        case 3200: return .iso3200
        case 6400: return .iso6400
        case 12800: return .iso12800
        case 25600: return .iso25600
        default:
            // 模糊匹配最近档位
            if ptpValue < 150 { return .iso100 }
            if ptpValue < 300 { return .iso200 }
            if ptpValue < 600 { return .iso400 }
            if ptpValue < 1200 { return .iso800 }
            if ptpValue < 2400 { return .iso1600 }
            if ptpValue < 4800 { return .iso3200 }
            if ptpValue < 9600 { return .iso6400 }
            if ptpValue < 19200 { return .iso12800 }
            return .iso25600
        }
    }
    
    /// PTP 快门速度原始数值转 ShutterSpeedValue
    public static func ptpToShutterSpeed(_ ptpValue: UInt32) -> ShutterSpeedValue {
        switch ptpValue {
        case 0x00011F40: return .s1_8000
        case 0x00010FA0: return .s1_4000
        case 0x000107D0: return .s1_2000
        case 0x000103E8: return .s1_1000
        case 0x000101F4: return .s1_500
        case 0x000100FA: return .s1_250
        case 0x0001007D: return .s1_125
        case 0x0001003C: return .s1_60
        case 0x0001001E: return .s1_30
        case 0x0001000F: return .s1_15
        case 0x00010004: return .s1_4
        case 0x0000000A: return .s1_1
        case 0x00000014: return .s2_0
        case 0xFFFFFFFF: return .bulb
        default:
            // 如果是倒数格式 (高 16 位为 1)
            let high = ptpValue >> 16
            let low = ptpValue & 0xFFFF
            if high == 1 && low > 0 {
                let denom = low
                if denom >= 6000 { return .s1_8000 }
                if denom >= 3000 { return .s1_4000 }
                if denom >= 1500 { return .s1_2000 }
                if denom >= 750  { return .s1_1000 }
                if denom >= 350  { return .s1_500 }
                if denom >= 180  { return .s1_250 }
                if denom >= 90   { return .s1_125 }
                if denom >= 45   { return .s1_60 }
                if denom >= 20   { return .s1_30 }
                if denom >= 10   { return .s1_15 }
                return .s1_4
            }
            return .s1_125
        }
    }
    
    /// PTP 对焦模式转 FocusModeValue
    public static func ptpToFocusMode(_ ptpValue: UInt16) -> FocusModeValue {
        switch ptpValue {
        case 0x0001: return .mf
        case 0x0002: return .afS
        case 0x0003: return .afC
        case 0x0005: return .afF
        default: return .afS
        }
    }
    
    /// 快门释放驱动模式转 PTP 代码
    public static func driveModeToPTP(_ mode: DriveModeValue) -> UInt16 {
        switch mode {
        case .single: return 0x0001
        case .continuousLow: return 0x0002
        case .continuousHigh: return 0x0003
        case .continuousExtended: return 0x0004
        case .selfTimer2s: return 0x8001
        case .selfTimer10s: return 0x8002
        case .quiet: return 0x8004
        }
    }
}

/// 官方标准 PTP ObjectInfo 数据集 (GetObjectInfo 0x1008 返回)
public struct PTPObjectInfo {
    public let storageID: UInt32
    public let objectFormat: UInt16
    public let compressedSize: UInt32
    public let thumbFormat: UInt16
    public let thumbCompressedSize: UInt32
    public let imagePixWidth: UInt32
    public let imagePixHeight: UInt32
    public let filename: String
    public let captureDate: Date?
    
    public var formattedSize: String {
        let mb = Double(compressedSize) / (1024.0 * 1024.0)
        if mb >= 1.0 {
            return String(format: "%.1f MB", mb)
        } else {
            let kb = Double(compressedSize) / 1024.0
            return String(format: "%.0f KB", kb)
        }
    }
    
    public var fileTypeDescription: String {
        switch objectFormat {
        case 0x3801: return "EXIF JPEG"
        case 0x3800, 0xB101: return "RAW (NEF)"
        case 0x3009, 0xB982: return "MOV / MP4 视频"
        case 0x3808: return "TIFF 原图"
        default:
            if filename.uppercased().hasSuffix(".NEF") { return "RAW (NEF)" }
            if filename.uppercased().hasSuffix(".JPG") || filename.uppercased().hasSuffix(".JPEG") { return "EXIF JPEG" }
            if filename.uppercased().hasSuffix(".MOV") || filename.uppercased().hasSuffix(".MP4") { return "4K 视频" }
            return "JPEG 图像"
        }
    }
    
    /// 从原始二进制数据流中反序列化 ObjectInfo 数据集
    public static func parse(from data: Data) -> PTPObjectInfo? {
        guard data.count >= 52 else { return nil }
        
        let storageID = data.safeReadUInt32LE(at: 0) ?? 0
        let objectFormat = data.safeReadUInt16LE(at: 4) ?? 0
        let compressedSize = data.safeReadUInt32LE(at: 8) ?? 0
        let thumbFormat = data.safeReadUInt16LE(at: 12) ?? 0
        let thumbCompressedSize = data.safeReadUInt32LE(at: 14) ?? 0
        let imagePixWidth = data.safeReadUInt32LE(at: 26) ?? 0
        let imagePixHeight = data.safeReadUInt32LE(at: 30) ?? 0
        
        // 解析 PTPString (从 offset 52 开始)
        var offset = 52
        let filename = readPTPString(from: data, offset: &offset) ?? "DSC_UNKNOWN.JPG"
        let dateString = readPTPString(from: data, offset: &offset)
        
        var captureDate: Date? = nil
        if let ds = dateString, !ds.isEmpty {
            // ISO 8601 格式解析 (如 20260817T225134)
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd'T'HHmmss"
            captureDate = formatter.date(from: ds)
        }
        
        return PTPObjectInfo(
            storageID: storageID,
            objectFormat: objectFormat,
            compressedSize: compressedSize,
            thumbFormat: thumbFormat,
            thumbCompressedSize: thumbCompressedSize,
            imagePixWidth: imagePixWidth,
            imagePixHeight: imagePixHeight,
            filename: filename,
            captureDate: captureDate
        )
    }
    
    private static func readPTPString(from data: Data, offset: inout Int) -> String? {
        guard offset < data.count else { return nil }
        let numChars = Int(data[data.startIndex + offset])
        offset += 1
        guard numChars > 0 else { return "" }
        
        let byteLen = (numChars - 1) * 2
        guard offset + byteLen <= data.count else { return nil }
        
        let strData = data.subdata(in: (data.startIndex + offset)..<(data.startIndex + offset + byteLen))
        offset += numChars * 2 // 包含结尾 null
        return String(data: strData, encoding: .utf16LittleEndian)
    }
}

/// 针对网络数据包的内存安全读取扩展 (完全免疫 ARM64 未对齐崩溃 Fatal error: load from misaligned raw pointer)
public extension Data {
    func safeReadUInt16LE(at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= count else { return nil }
        let b0 = UInt16(self[self.startIndex + offset])
        let b1 = UInt16(self[self.startIndex + offset + 1])
        return b0 | (b1 << 8)
    }
    
    func safeReadUInt32LE(at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= count else { return nil }
        let b0 = UInt32(self[self.startIndex + offset])
        let b1 = UInt32(self[self.startIndex + offset + 1])
        let b2 = UInt32(self[self.startIndex + offset + 2])
        let b3 = UInt32(self[self.startIndex + offset + 3])
        return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
    }
    
    func safeReadInt16LE(at offset: Int) -> Int16? {
        guard let u16 = safeReadUInt16LE(at: offset) else { return nil }
        return Int16(bitPattern: u16)
    }
}
