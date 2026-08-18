import Foundation
import CoreMotion
import Combine

/// 曝光模式 (Exposure Program Mode)
public enum ExposureProgramMode: String, CaseIterable, Identifiable, Codable {
    case manual = "M - 手动曝光"
    case program = "P - 程序自动"
    case aperturePriority = "A - 光圈优先"
    case shutterPriority = "S - 快门优先"
    
    public var id: String { rawValue }
}

/// 电子水平仪真实传感器管理器 (CoreMotion Virtual Horizon)
public final class MotionManager: ObservableObject {
    public static let shared = MotionManager()
    
    private let motionManager = CMMotionManager()
    
    /// 当前设备倾斜角度 (度数, -180 ~ 180)
    @Published public var rollAngle: Double = 0.0
    /// 是否处于水平对齐状态 (±1.5度以内视为合平)
    @Published public var isLevel: Bool = true
    
    private var isUpdating = false
    
    private init() {
        startMotionUpdates()
    }
    
    public func startMotionUpdates() {
        guard motionManager.isDeviceMotionAvailable, !isUpdating else { return }
        isUpdating = true
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0 // 30Hz
        
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self = self, let motion = motion else { return }
            let attitude = motion.attitude
            let roll = attitude.roll * 180.0 / .pi
            self.rollAngle = roll
            self.isLevel = abs(roll) < 1.5 || abs(abs(roll) - 180.0) < 1.5
        }
    }
    
    public func stopMotionUpdates() {
        guard isUpdating else { return }
        isUpdating = false
        motionManager.stopDeviceMotionUpdates()
    }
}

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
    case s1_500  = "1/500s"
    case s1_250  = "1/250s"
    case s1_125  = "1/125s"
    case s1_60   = "1/60s"
    case s1_30   = "1/30s"
    case s1_15   = "1/15s"
    case s1_4    = "1/4s"
    case s1_1    = "1.0s"
    case s2_0    = "2.0s"
    case bulb    = "BULB"
    
    public var id: String { rawValue }
}

/// 曝光补偿 (EV)
public enum ExposureCompensationValue: String, CaseIterable, Identifiable, Codable {
    case minus3_0 = "-3.0"
    case minus2_0 = "-2.0"
    case minus1_0 = "-1.0"
    case zero     = "0.0"
    case plus1_0  = "+1.0"
    case plus2_0  = "+2.0"
    case plus3_0  = "+3.0"
    
    public var id: String { rawValue }
}

/// 对焦模式 (Focus Mode)
public enum FocusModeValue: String, CaseIterable, Identifiable, Codable {
    case afS = "单次自动对焦 (AF-S)"
    case afC = "连续自动对焦 (AF-C)"
    case afF = "全时自动对焦 (AF-F)"
    case mf  = "手动对焦 (MF)"
    
    public var id: String { rawValue }
}

/// 白平衡 (White Balance)
public enum WhiteBalanceValue: String, CaseIterable, Identifiable, Codable {
    case auto = "自动白平衡 (Auto)"
    case daylight = "晴天日光 (5200K)"
    case shade = "阴影 (7000K)"
    case cloudy = "阴天 (6000K)"
    case incandescent = "白炽灯 (3000K)"
    case fluorescent = "荧光灯 (4000K)"
    case flash = "闪光灯 (5400K)"
    case kelvin = "自定义 K 值"
    
    public var id: String { rawValue }
    public var icon: String {
        switch self {
        case .auto: return "wand.and.stars"
        case .daylight: return "sun.max.fill"
        case .shade: return "umbrella.fill"
        case .cloudy: return "cloud.fill"
        case .incandescent: return "lightbulb.fill"
        case .fluorescent: return "rectangle.fill"
        case .flash: return "bolt.fill"
        case .kelvin: return "thermometer.medium"
        }
    }
}

/// 测光模式 (Metering Mode)
public enum MeteringModeValue: String, CaseIterable, Identifiable, Codable {
    case matrix = "矩阵测光 (Matrix)"
    case centerWeighted = "中央重点测光 (Center)"
    case spot = "点测光 (Spot)"
    case highlightWeighted = "亮部重点测光 (Highlight)"
    
    public var id: String { rawValue }
    public var icon: String {
        switch self {
        case .matrix: return "grid.circle.fill"
        case .centerWeighted: return "circle.circle.fill"
        case .spot: return "smallcircle.filled.circle"
        case .highlightWeighted: return "sun.max.circle.fill"
        }
    }
}

/// HDR 高动态范围模式 (HDR Mode)
public enum HDRModeValue: String, CaseIterable, Identifiable, Codable {
    case off = "关闭 (HDR Off)"
    case low = "低 (Low 1.0EV)"
    case normal = "标准 (Normal 2.0EV)"
    case high = "高 (High 3.0EV)"
    case extraHigh = "极高 (Extra High)"
    case auto = "自动 (Auto)"
    
    public var id: String { rawValue }
}

/// 自动包围曝光配置 (AEB - Auto Exposure Bracketing)
public struct BracketingConfig: Identifiable, Codable, Hashable {
    public let id = UUID()
    public var numberOfShots: Int // 3 张 / 5 张 / 7 张
    public var evStep: Double     // 0.3, 0.7, 1.0, 2.0 EV
    
    public init(numberOfShots: Int = 3, evStep: Double = 1.0) {
        self.numberOfShots = numberOfShots
        self.evStep = evStep
    }
    
    public var description: String {
        return "\(numberOfShots) 张 · 步长 ±\(String(format: "%.1f", evStep)) EV"
    }
}

/// 快门驱动/释放模式 (Drive / Release Mode)
public enum DriveModeValue: String, CaseIterable, Identifiable, Codable {
    case single = "单张拍摄 (S)"
    case continuousLow = "低速连拍 (CL 1~5fps)"
    case continuousHigh = "高速连拍 (CH 12fps)"
    case continuousExtended = "高速连拍拓展 (CH+ 14fps)"
    case selfTimer2s = "自拍定时 (2 秒)"
    case selfTimer10s = "自拍定时 (10 秒)"
    case quiet = "静音快门 (Q)"
    
    public var id: String { rawValue }
    public var icon: String {
        switch self {
        case .single: return "camera"
        case .continuousLow: return "square.stack.3d.down.right"
        case .continuousHigh: return "bolt.square.stack"
        case .continuousExtended: return "bolt.square.stack.fill"
        case .selfTimer2s: return "timer"
        case .selfTimer10s: return "timer"
        case .quiet: return "speaker.slash"
        }
    }
    public var shortLabel: String {
        switch self {
        case .single: return "S"
        case .continuousLow: return "CL"
        case .continuousHigh: return "CH"
        case .continuousExtended: return "CH+"
        case .selfTimer2s: return "2s"
        case .selfTimer10s: return "10s"
        case .quiet: return "Q"
        }
    }
}

/// 镜头物理状态与支持特性 (LensInfoModel)
public struct LensInfoModel: Codable, Hashable {
    public var name: String                  // 镜头型号，如 "NIKKOR Z 24-70mm f/2.8 S"
    public var currentFocalLength: String     // 实时焦距，如 "50mm"
    public var focalLengthRange: String       // 焦段范围，如 "24-70mm"
    public var maxAperture: String            // 最大可用光圈，如 "f/2.8"
    public var minAperture: String            // 最小可用光圈，如 "f/22"
    public var supportedApertures: [String]   // 当前焦段下镜头支持的全部动态光圈列表
    public var focusDistance: String          // 对焦距离指示，如 "1.5m", "∞"
    
    public init(
        name: String = "NIKKOR Z 24-70mm f/2.8 S",
        currentFocalLength: String = "50mm",
        focalLengthRange: String = "24-70mm",
        maxAperture: String = "f/2.8",
        minAperture: String = "f/22",
        supportedApertures: [String] = ["f/2.8", "f/3.2", "f/3.5", "f/4.0", "f/4.5", "f/5.0", "f/5.6", "f/6.3", "f/7.1", "f/8.0", "f/9.0", "f/10", "f/11", "f/13", "f/14", "f/16", "f/18", "f/20", "f/22"],
        focusDistance: String = "1.8m"
    ) {
        self.name = name
        self.currentFocalLength = currentFocalLength
        self.focalLengthRange = focalLengthRange
        self.maxAperture = maxAperture
        self.minAperture = minAperture
        self.supportedApertures = supportedApertures
        self.focusDistance = focusDistance
    }
    
    public var summary: String {
        "\(name) @ \(currentFocalLength)"
    }
}

/// 相机状态聚合模型 (CameraStatusModel)
public struct CameraStatusModel: Codable {
    public var batteryLevel: Int
    public var sdCardInserted: Bool
    public var remainingShots: Int
    public var isLiveViewActive: Bool
    public var isCapturing: Bool
    
    public var currentISO: ISOMode
    public var currentAperture: ApertureValue
    public var currentShutterSpeed: ShutterSpeedValue
    public var currentEV: ExposureCompensationValue
    public var currentFocusMode: FocusModeValue
    public var currentWhiteBalance: WhiteBalanceValue
    public var currentMeteringMode: MeteringModeValue
    public var currentHDRMode: HDRModeValue
    public var currentDriveMode: DriveModeValue
    public var currentLens: LensInfoModel
    public var bracketingConfig: BracketingConfig
    public var exposureProgram: ExposureProgramMode
    
    public var selectedCameraModel: NikonCameraModel
    public var captureMode: CaptureMode
    public var isRecordingVideo: Bool
    public var recordingSeconds: Int
    public var isBracketingActive: Bool
    
    public init(
        batteryLevel: Int = 85,
        sdCardInserted: Bool = true,
        remainingShots: Int = 1248,
        isLiveViewActive: Bool = false,
        isCapturing: Bool = false,
        currentISO: ISOMode = .iso400,
        currentAperture: ApertureValue = .f2_8,
        currentShutterSpeed: ShutterSpeedValue = .s1_250,
        currentEV: ExposureCompensationValue = .zero,
        currentFocusMode: FocusModeValue = .afS,
        currentWhiteBalance: WhiteBalanceValue = .auto,
        currentMeteringMode: MeteringModeValue = .matrix,
        currentHDRMode: HDRModeValue = .off,
        currentDriveMode: DriveModeValue = .single,
        currentLens: LensInfoModel = LensInfoModel(),
        bracketingConfig: BracketingConfig = BracketingConfig(numberOfShots: 3, evStep: 1.0),
        exposureProgram: ExposureProgramMode = .manual,
        selectedCameraModel: NikonCameraModel = CameraModelRegistry.defaultModel,
        captureMode: CaptureMode = .photo,
        isRecordingVideo: Bool = false,
        recordingSeconds: Int = 0,
        isBracketingActive: Bool = false
    ) {
        self.batteryLevel = batteryLevel
        self.sdCardInserted = sdCardInserted
        self.remainingShots = remainingShots
        self.isLiveViewActive = isLiveViewActive
        self.isCapturing = isCapturing
        self.currentISO = currentISO
        self.currentAperture = currentAperture
        self.currentShutterSpeed = currentShutterSpeed
        self.currentEV = currentEV
        self.currentFocusMode = currentFocusMode
        self.currentWhiteBalance = currentWhiteBalance
        self.currentMeteringMode = currentMeteringMode
        self.currentHDRMode = currentHDRMode
        self.currentDriveMode = currentDriveMode
        self.currentLens = currentLens
        self.bracketingConfig = bracketingConfig
        self.exposureProgram = exposureProgram
        self.selectedCameraModel = selectedCameraModel
        self.captureMode = captureMode
        self.isRecordingVideo = isRecordingVideo
        self.recordingSeconds = recordingSeconds
        self.isBracketingActive = isBracketingActive
    }
}
