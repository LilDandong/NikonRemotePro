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
}
