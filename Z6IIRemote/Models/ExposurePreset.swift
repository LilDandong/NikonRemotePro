import Foundation

/// 曝光预设 — 一键套用常用拍摄场景的专业参数组合
public struct ExposurePreset: Identifiable, Codable, Hashable {
    public let id: String
    public let name: String
    public let category: String
    public let icon: String
    public let iso: ISOMode
    public let aperture: ApertureValue
    public let shutterSpeed: ShutterSpeedValue
    public let ev: ExposureCompensationValue
    public let focusMode: FocusModeValue
    public let whiteBalance: WhiteBalanceValue
    public let meteringMode: MeteringModeValue
    
    public init(
        id: String,
        name: String,
        category: String = "通用",
        icon: String,
        iso: ISOMode,
        aperture: ApertureValue,
        shutterSpeed: ShutterSpeedValue,
        ev: ExposureCompensationValue = .zero,
        focusMode: FocusModeValue = .afS,
        whiteBalance: WhiteBalanceValue = .auto,
        meteringMode: MeteringModeValue = .matrix
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.icon = icon
        self.iso = iso
        self.aperture = aperture
        self.shutterSpeed = shutterSpeed
        self.ev = ev
        self.focusMode = focusMode
        self.whiteBalance = whiteBalance
        self.meteringMode = meteringMode
    }
    
    public static let presets: [ExposurePreset] = [
        ExposurePreset(
            id: "portrait",
            name: "人像虚化",
            category: "人像",
            icon: "person.fill",
            iso: .iso200,
            aperture: .f1_8,
            shutterSpeed: .s1_250,
            ev: .plus1_0,
            focusMode: .afC,
            whiteBalance: .auto,
            meteringMode: .matrix
        ),
        ExposurePreset(
            id: "landscape",
            name: "壮丽风光",
            category: "风光",
            icon: "mountain.2.fill",
            iso: .iso100,
            aperture: .f8_0,
            shutterSpeed: .s1_125,
            ev: .zero,
            focusMode: .afS,
            whiteBalance: .daylight,
            meteringMode: .matrix
        ),
        ExposurePreset(
            id: "night",
            name: "城市夜景",
            category: "夜拍",
            icon: "moon.stars.fill",
            iso: .iso3200,
            aperture: .f2_8,
            shutterSpeed: .s1_30,
            ev: .minus1_0,
            focusMode: .mf,
            whiteBalance: .incandescent,
            meteringMode: .highlightWeighted
        ),
        ExposurePreset(
            id: "sports",
            name: "运动定格",
            category: "动态",
            icon: "figure.run",
            iso: .iso800,
            aperture: .f4_0,
            shutterSpeed: .s1_2000,
            ev: .zero,
            focusMode: .afC,
            whiteBalance: .auto,
            meteringMode: .matrix
        ),
        ExposurePreset(
            id: "starry",
            name: "深空银河",
            category: "夜拍",
            icon: "sparkles",
            iso: .iso6400,
            aperture: .f1_4,
            shutterSpeed: .s2_0,
            ev: .zero,
            focusMode: .mf,
            whiteBalance: .shade,
            meteringMode: .matrix
        ),
        ExposurePreset(
            id: "macro",
            name: "微距花草",
            category: "特写",
            icon: "leaf.fill",
            iso: .iso400,
            aperture: .f5_6,
            shutterSpeed: .s1_60,
            ev: .zero,
            focusMode: .afS,
            whiteBalance: .daylight,
            meteringMode: .spot
        ),
        ExposurePreset(
            id: "street",
            name: "街头纪实",
            category: "人文",
            icon: "camera.viewfinder",
            iso: .iso400,
            aperture: .f5_6,
            shutterSpeed: .s1_500,
            ev: .minus1_0,
            focusMode: .afC,
            whiteBalance: .auto,
            meteringMode: .centerWeighted
        ),
        ExposurePreset(
            id: "sunset",
            name: "落日金辉",
            category: "风光",
            icon: "sunset.fill",
            iso: .iso100,
            aperture: .f8_0,
            shutterSpeed: .s1_250,
            ev: .minus1_0,
            focusMode: .afS,
            whiteBalance: .cloudy,
            meteringMode: .highlightWeighted
        ),
        ExposurePreset(
            id: "snow",
            name: "高调雪景",
            category: "风光",
            icon: "snowflake",
            iso: .iso100,
            aperture: .f8_0,
            shutterSpeed: .s1_500,
            ev: .plus1_0,
            focusMode: .afS,
            whiteBalance: .daylight,
            meteringMode: .matrix
        ),
        ExposurePreset(
            id: "waterfall",
            name: "流水慢门",
            category: "风光",
            icon: "water.waves",
            iso: .iso100,
            aperture: .f16_0,
            shutterSpeed: .s1_1,
            ev: .zero,
            focusMode: .mf,
            whiteBalance: .daylight,
            meteringMode: .matrix
        ),
        ExposurePreset(
            id: "concert",
            name: "舞台演出",
            category: "室内",
            icon: "music.note.tv.fill",
            iso: .iso3200,
            aperture: .f2_8,
            shutterSpeed: .s1_500,
            ev: .minus1_0,
            focusMode: .afC,
            whiteBalance: .fluorescent,
            meteringMode: .spot
        ),
        ExposurePreset(
            id: "fireworks",
            name: "璀璨烟花",
            category: "夜拍",
            icon: "burst.fill",
            iso: .iso100,
            aperture: .f11_0,
            shutterSpeed: .s2_0,
            ev: .zero,
            focusMode: .mf,
            whiteBalance: .daylight,
            meteringMode: .matrix
        ),
        ExposurePreset(
            id: "architecture",
            name: "几何建筑",
            category: "风光",
            icon: "building.2.fill",
            iso: .iso100,
            aperture: .f8_0,
            shutterSpeed: .s1_125,
            ev: .zero,
            focusMode: .afS,
            whiteBalance: .auto,
            meteringMode: .matrix
        ),
        ExposurePreset(
            id: "food",
            name: "美食静物",
            category: "特写",
            icon: "fork.knife",
            iso: .iso400,
            aperture: .f2_8,
            shutterSpeed: .s1_125,
            ev: .plus1_0,
            focusMode: .afS,
            whiteBalance: .incandescent,
            meteringMode: .centerWeighted
        ),
        ExposurePreset(
            id: "birding",
            name: "飞羽打鸟",
            category: "生态",
            icon: "bird.fill",
            iso: .iso1600,
            aperture: .f5_6,
            shutterSpeed: .s1_4000,
            ev: .zero,
            focusMode: .afC,
            whiteBalance: .auto,
            meteringMode: .centerWeighted
        )
    ]
}
