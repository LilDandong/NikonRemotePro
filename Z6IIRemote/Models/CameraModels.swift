import Foundation

/// 拍摄模式 (照片 vs 视频)
public enum CaptureMode: String, CaseIterable, Identifiable, Codable {
    case photo = "照片模式"
    case movie = "视频录像"
    
    public var id: String { rawValue }
    public var iconName: String {
        switch self {
        case .photo: return "camera.fill"
        case .movie: return "video.fill"
        }
    }
}

/// 相机连接模式
public enum ConnectionMode: String, Codable, CaseIterable, Identifiable {
    case mock = "Mock 开发者模式"
    case wifiBridge = "Wi-Fi Bridge 模式"
    case directSDK = "Nikon PTP 直连模式"
    
    public var id: String { rawValue }
    
    public var iconName: String {
        switch self {
        case .mock: return "testtube.2"
        case .wifiBridge: return "network"
        case .directSDK: return "camera.fill"
        }
    }
}

/// 相机连接状态定义
public enum ConnectionState: Equatable {
    case disconnected
    case discovering
    case connecting(deviceName: String)
    case connected(mode: ConnectionMode, deviceName: String)
    case error(message: String)
    
    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
    
    public var statusDescription: String {
        switch self {
        case .disconnected:
            return "未连接相机"
        case .discovering:
            return "正在搜寻 Bonjour / Wi-Fi..."
        case .connecting(let name):
            return "正在连接 \(name)..."
        case .connected(let mode, let name):
            return "已连接 [\(mode.rawValue)] - \(name)"
        case .error(let msg):
            return "连接异常: \(msg)"
        }
    }
}

/// 局域网中发现的设备元数据 (Bonjour / Bridge)
public struct DiscoveredDevice: Identifiable, Hashable {
    public let id: UUID
    public let name: String
    public let host: String
    public let port: Int
    public let serviceType: String
    public let isMock: Bool
    
    public init(id: UUID = UUID(), name: String, host: String, port: Int, serviceType: String = "_nikon-bridge._tcp", isMock: Bool = false) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.serviceType = serviceType
        self.isMock = isMock
    }
}

/// 曝光感光度 (ISO)
public enum ISOMode: String, CaseIterable, Identifiable, Codable {
    case auto = "ISO AUTO"
    case iso100 = "100"
    case iso200 = "200"
    case iso400 = "400"
    case iso800 = "800"
    case iso1600 = "1600"
    case iso3200 = "3200"
    case iso6400 = "6400"
    case iso12800 = "12800"
    case iso25600 = "25600"
    
    public var id: String { rawValue }
}

/// 光圈值 (Aperture)
public enum ApertureValue: String, CaseIterable, Identifiable, Codable {
    case f1_4 = "f/1.4"
    case f1_8 = "f/1.8"
    case f2_8 = "f/2.8"
    case f4_0 = "f/4.0"
    case f5_6 = "f/5.6"
    case f8_0 = "f/8.0"
    case f11_0 = "f/11"
    case f16_0 = "f/16"
    case f22_0 = "f/22"
    
    public var id: String { rawValue }
}

/// 快门速度 (Shutter Speed)
public enum ShutterSpeedValue: String, CaseIterable, Identifiable, Codable {
    case s1_8000 = "1/8000s"
    case s1_4000 = "1/4000s"
    case s1_2000 = "1/2000s"
    case s1_1000 = "1/1000s"
    case s1_500 = "1/500s"
    case s1_250 = "1/250s"
    case s1_125 = "1/125s"
    case s1_60 = "1/60s"
    case s1_30 = "1/30s"
    case s1_15 = "1/15s"
    case s1_4 = "1/4s"
    case s1_1 = "1.0s"
    case s2_0 = "2.0s"
    case bulb = "BULB"
    
    public var id: String { rawValue }
}

/// 曝光补偿 (EV)
public enum ExposureCompensationValue: String, CaseIterable, Identifiable, Codable {
    case minus3_0 = "-3.0 EV"
    case minus2_0 = "-2.0 EV"
    case minus1_0 = "-1.0 EV"
    case zero = "0.0 EV"
    case plus1_0 = "+1.0 EV"
    case plus2_0 = "+2.0 EV"
    case plus3_0 = "+3.0 EV"
    
    public var id: String { rawValue }
}

/// 对焦模式 (Focus Mode)
public enum FocusModeValue: String, CaseIterable, Identifiable, Codable {
    case afS = "AF-S (单次对焦)"
    case afC = "AF-C (连续对焦)"
    case afF = "AF-F (全时对焦)"
    case mf = "MF (手动对焦)"
    
    public var id: String { rawValue }
}

/// 实时相机的全面状态数据模型
public struct CameraStatusModel {
    public var selectedCameraModel: NikonCameraModel
    public var batteryLevel: Int
    public var remainingShots: Int
    public var sdCardInserted: Bool
    public var captureMode: CaptureMode
    public var isRecordingVideo: Bool
    public var recordingSeconds: Int
    public var currentISO: ISOMode
    public var currentAperture: ApertureValue
    public var currentShutterSpeed: ShutterSpeedValue
    public var currentEV: ExposureCompensationValue
    public var currentFocusMode: FocusModeValue
    public var isLiveViewActive: Bool
    public var isCapturing: Bool
    
    public init(
        selectedCameraModel: NikonCameraModel = CameraModelRegistry.defaultModel,
        batteryLevel: Int = 92,
        remainingShots: Int = 1860,
        sdCardInserted: Bool = true,
        captureMode: CaptureMode = .photo,
        isRecordingVideo: Bool = false,
        recordingSeconds: Int = 0,
        currentISO: ISOMode = .iso400,
        currentAperture: ApertureValue = .f2_8,
        currentShutterSpeed: ShutterSpeedValue = .s1_250,
        currentEV: ExposureCompensationValue = .zero,
        currentFocusMode: FocusModeValue = .afC,
        isLiveViewActive: Bool = false,
        isCapturing: Bool = false
    ) {
        self.selectedCameraModel = selectedCameraModel
        self.batteryLevel = batteryLevel
        self.remainingShots = remainingShots
        self.sdCardInserted = sdCardInserted
        self.captureMode = captureMode
        self.isRecordingVideo = isRecordingVideo
        self.recordingSeconds = recordingSeconds
        self.currentISO = currentISO
        self.currentAperture = currentAperture
        self.currentShutterSpeed = currentShutterSpeed
        self.currentEV = currentEV
        self.currentFocusMode = currentFocusMode
        self.isLiveViewActive = isLiveViewActive
        self.isCapturing = isCapturing
    }
}
