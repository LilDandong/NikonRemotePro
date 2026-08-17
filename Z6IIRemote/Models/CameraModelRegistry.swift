import Foundation

/// 尼康相机分类
public enum CameraSeries: String, CaseIterable, Identifiable, Codable {
    case zFlagship = "Z 旗舰系列 (Z9 / Z8)"
    case zFullFrame = "Z 全画幅无反 (Z7 / Z6 / Z5 / Zf)"
    case zAPS = "Z 截幅无反 (Z50 / Z30 / Zfc)"
    case dSLR = "D 数码单反 (D850 / D780)"
    case mock = "开发者模拟器"
    
    public var id: String { rawValue }
}

/// 支持的尼康全系相机机型模型
public struct NikonCameraModel: Identifiable, Hashable, Codable {
    public let id: String
    public let name: String
    public let series: CameraSeries
    public let maxISO: Int
    public let supportsDualCardSlots: Bool
    public let cardType: String
    public let maxVideoResolution: String
    
    public init(id: String, name: String, series: CameraSeries, maxISO: Int = 25600, supportsDualCardSlots: Bool = true, cardType: String = "CFexpress / SD", maxVideoResolution: String = "4K 60p") {
        self.id = id
        self.name = name
        self.series = series
        self.maxISO = maxISO
        self.supportsDualCardSlots = supportsDualCardSlots
        self.cardType = cardType
        self.maxVideoResolution = maxVideoResolution
    }
}

/// 尼康机型全集注册中心 (CameraModelRegistry)
public struct CameraModelRegistry {
    public static let allModels: [NikonCameraModel] = [
        // Z 旗舰系列
        NikonCameraModel(id: "z9", name: "Nikon Z9", series: .zFlagship, maxISO: 102400, cardType: "Dual CFexpress Type B", maxVideoResolution: "8K 60p N-RAW"),
        NikonCameraModel(id: "z8", name: "Nikon Z8", series: .zFlagship, maxISO: 102400, cardType: "CFexpress + SD", maxVideoResolution: "8K 30p / 4K 120p"),
        
        // Z 全画幅无反
        NikonCameraModel(id: "z7ii", name: "Nikon Z7 II", series: .zFullFrame, maxISO: 25600, cardType: "CFexpress + SD", maxVideoResolution: "4K 60p"),
        NikonCameraModel(id: "z7", name: "Nikon Z7", series: .zFullFrame, maxISO: 25600, cardType: "Single XQD/CFexpress", maxVideoResolution: "4K 30p"),
        NikonCameraModel(id: "z6iii", name: "Nikon Z6 III", series: .zFullFrame, maxISO: 64000, cardType: "CFexpress + SD", maxVideoResolution: "6K 60p RAW"),
        NikonCameraModel(id: "z6ii", name: "Nikon Z6 II", series: .zFullFrame, maxISO: 51200, cardType: "CFexpress + SD", maxVideoResolution: "4K 60p"),
        NikonCameraModel(id: "z6", name: "Nikon Z6", series: .zFullFrame, maxISO: 51200, cardType: "Single XQD/CFexpress", maxVideoResolution: "4K 30p"),
        NikonCameraModel(id: "zf", name: "Nikon Zf", series: .zFullFrame, maxISO: 64000, cardType: "SD + MicroSD", maxVideoResolution: "4K 60p"),
        NikonCameraModel(id: "z5", name: "Nikon Z5", series: .zFullFrame, maxISO: 51200, cardType: "Dual SD", maxVideoResolution: "4K 30p"),
        
        // Z DX 截幅无反
        NikonCameraModel(id: "zfc", name: "Nikon Zfc", series: .zAPS, maxISO: 51200, cardType: "Single SD", maxVideoResolution: "4K 30p"),
        NikonCameraModel(id: "z50", name: "Nikon Z50", series: .zAPS, maxISO: 51200, cardType: "Single SD", maxVideoResolution: "4K 30p"),
        NikonCameraModel(id: "z30", name: "Nikon Z30", series: .zAPS, maxISO: 51200, cardType: "Single SD", maxVideoResolution: "4K 30p"),
        
        // D 单反系列
        NikonCameraModel(id: "d850", name: "Nikon D850", series: .dSLR, maxISO: 25600, cardType: "XQD + SD", maxVideoResolution: "4K 30p"),
        NikonCameraModel(id: "d780", name: "Nikon D780", series: .dSLR, maxISO: 51200, cardType: "Dual SD", maxVideoResolution: "4K 30p"),
        
        // Mock 模拟
        NikonCameraModel(id: "mock", name: "Mock 模拟器机型", series: .mock, maxISO: 25600, cardType: "Virtual SD", maxVideoResolution: "4K 60p")
    ]
    
    public static var defaultModel: NikonCameraModel {
        allModels.first { $0.id == "z6ii" } ?? allModels[0]
    }
}
