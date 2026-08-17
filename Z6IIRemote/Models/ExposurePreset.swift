import Foundation

/// 曝光预设 — 一键套用常用拍摄场景的参数组合
public struct ExposurePreset: Identifiable {
    public let id: String
    public let name: String
    public let icon: String
    public let iso: ISOMode
    public let aperture: ApertureValue
    public let shutterSpeed: ShutterSpeedValue
    public let ev: ExposureCompensationValue
    public let focusMode: FocusModeValue
    
    public static let presets: [ExposurePreset] = [
        ExposurePreset(
            id: "portrait",
            name: "人像",
            icon: "person.fill",
            iso: .iso200,
            aperture: .f1_8,
            shutterSpeed: .s1_250,
            ev: .zero,
            focusMode: .afS
        ),
        ExposurePreset(
            id: "landscape",
            name: "风光",
            icon: "mountain.2.fill",
            iso: .iso100,
            aperture: .f8_0,
            shutterSpeed: .s1_125,
            ev: .zero,
            focusMode: .afS
        ),
        ExposurePreset(
            id: "night",
            name: "夜景",
            icon: "moon.stars.fill",
            iso: .iso3200,
            aperture: .f2_8,
            shutterSpeed: .s1_30,
            ev: .plus1_0,
            focusMode: .mf
        ),
        ExposurePreset(
            id: "sports",
            name: "运动",
            icon: "figure.run",
            iso: .iso800,
            aperture: .f4_0,
            shutterSpeed: .s1_2000,
            ev: .zero,
            focusMode: .afC
        ),
        ExposurePreset(
            id: "starry",
            name: "星空",
            icon: "sparkles",
            iso: .iso6400,
            aperture: .f1_4,
            shutterSpeed: .s2_0,
            ev: .zero,
            focusMode: .mf
        ),
        ExposurePreset(
            id: "macro",
            name: "微距",
            icon: "leaf.fill",
            iso: .iso400,
            aperture: .f5_6,
            shutterSpeed: .s1_60,
            ev: .zero,
            focusMode: .afS
        )
    ]
}
