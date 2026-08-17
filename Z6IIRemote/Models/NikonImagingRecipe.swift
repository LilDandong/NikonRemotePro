import Foundation
import SwiftUI

/// 尼康色彩基底模式
public enum PictureControlBase: String, CaseIterable, Identifiable, Codable {
    case standard = "标准 (Standard)"
    case neutral = "自然 (Neutral)"
    case vivid = "鲜艳 (Vivid)"
    case monochrome = "单色 (Monochrome)"
    case portrait = "人像 (Portrait)"
    case landscape = "风景 (Landscape)"
    case flat = "平面 (Flat)"
    case creative = "创意 (Creative)"
    
    public var id: String { rawValue }
}

/// 尼康云创色彩配方 (Nikon Imaging Recipe)
public struct NikonImagingRecipe: Identifiable, Hashable, Codable {
    public let id: String
    public let name: String
    public let englishName: String
    public let category: String
    public let description: String
    public let baseControl: PictureControlBase
    public let sharpening: Double    // 清晰度 (-3.0 ~ +3.0)
    public let contrast: Double      // 对比度 (-3.0 ~ +3.0)
    public let highlight: Double     // 高光保护 (-3.0 ~ +3.0)
    public let shadow: Double        // 暗部提亮 (-3.0 ~ +3.0)
    public let saturation: Double    // 饱和度 (-3.0 ~ +3.0)
    public let hue: Double           // 色相偏移 (-3.0 ~ +3.0)
    public let accentColors: [String] // 视觉配色预览色块 (十六进制颜色)
    
    public init(
        id: String,
        name: String,
        englishName: String,
        category: String,
        description: String,
        baseControl: PictureControlBase,
        sharpening: Double = 0.0,
        contrast: Double = 0.0,
        highlight: Double = 0.0,
        shadow: Double = 0.0,
        saturation: Double = 0.0,
        hue: Double = 0.0,
        accentColors: [String] = ["#D9822B", "#2B6CB0", "#E2E8F0"]
    ) {
        self.id = id
        self.name = name
        self.englishName = englishName
        self.category = category
        self.description = description
        self.baseControl = baseControl
        self.sharpening = sharpening
        self.contrast = contrast
        self.highlight = highlight
        self.shadow = shadow
        self.saturation = saturation
        self.hue = hue
        self.accentColors = accentColors
    }
}

/// 尼康云创配方精选库 (Nikon Imaging Cloud Recipe Library)
public struct NikonImagingRecipeRegistry {
    public static let recipes: [NikonImagingRecipe] = [
        NikonImagingRecipe(
            id: "kodachrome_64",
            name: "经典柯达 64",
            englishName: "Kodachrome 64 Vintage",
            category: "复古胶片",
            description: "经典胶片暖黄色调，红黄饱和微提，高光温暖，适合街拍与人文纪实。",
            baseControl: .standard,
            sharpening: 1.5,
            contrast: 0.8,
            highlight: -0.5,
            shadow: 0.5,
            saturation: 0.6,
            hue: 0.2,
            accentColors: ["#E07A5F", "#F2CC8F", "#81B29A"]
        ),
        NikonImagingRecipe(
            id: "classic_chrome",
            name: "经典正片胶片",
            englishName: "Classic Chrome Film",
            category: "复古胶片",
            description: "低饱和高反差，天空微偏青灰，极具纪实故事感与杂志摄影风格。",
            baseControl: .neutral,
            sharpening: 1.2,
            contrast: 1.0,
            highlight: -0.8,
            shadow: -0.5,
            saturation: -0.8,
            hue: -0.1,
            accentColors: ["#5D6D7E", "#A04000", "#D5D8DC"]
        ),
        NikonImagingRecipe(
            id: "classic_negative",
            name: "经典彩色负片",
            englishName: "Classic Negative NC",
            category: "复古胶片",
            description: "硬朗阴影与青绿暗部，浓烈红色与复古暖调，胶片颗粒感十足。",
            baseControl: .standard,
            sharpening: 1.8,
            contrast: 1.6,
            highlight: 0.5,
            shadow: -1.2,
            saturation: 0.4,
            hue: 0.3,
            accentColors: ["#C0392B", "#1E8449", "#F39C12"]
        ),
        NikonImagingRecipe(
            id: "teal_orange_cinema",
            name: "好莱坞青橙",
            englishName: "Teal & Orange Cinema",
            category: "电影感",
            description: "好莱坞高对比青橙色调，暗部冷青，亮部暖橙肤色，极强视觉冲击力。",
            baseControl: .flat,
            sharpening: 2.0,
            contrast: 1.5,
            highlight: -1.0,
            shadow: -0.5,
            saturation: 1.0,
            hue: -0.3,
            accentColors: ["#008080", "#FF7F50", "#2F4F4F"]
        ),
        NikonImagingRecipe(
            id: "leica_m_mono",
            name: "徕卡德味单色",
            englishName: "Leica Monochrome M",
            category: "黑白大师",
            description: "油润厚重的德味黑白，层次过渡绵密，极深沉的暗部与高光反差。",
            baseControl: .monochrome,
            sharpening: 2.2,
            contrast: 1.8,
            highlight: 0.3,
            shadow: -0.8,
            saturation: 0.0,
            hue: 0.0,
            accentColors: ["#111111", "#555555", "#CCCCCC"]
        ),
        NikonImagingRecipe(
            id: "leica_summicron",
            name: "徕卡浓郁色彩",
            englishName: "Leica Vivid Color",
            category: "大师色彩",
            description: "深邃的色彩厚重感与红蓝微偏暗调，油画般的立体空气感。",
            baseControl: .neutral,
            sharpening: 1.8,
            contrast: 1.2,
            highlight: -0.5,
            shadow: -0.3,
            saturation: 0.8,
            hue: 0.1,
            accentColors: ["#900C3F", "#1B4F72", "#F4D03F"]
        ),
        NikonImagingRecipe(
            id: "japanese_airy",
            name: "日系清透粉润",
            englishName: "Japanese Airy Soft",
            category: "人像清新",
            description: "柔和明亮高调风格，低对比度，暗部通透微偏青蓝，肤色粉嫩自然。",
            baseControl: .neutral,
            sharpening: 0.5,
            contrast: -1.2,
            highlight: 0.5,
            shadow: 1.2,
            saturation: -0.4,
            hue: 0.1,
            accentColors: ["#BEE3F8", "#FED7D7", "#EDF2F7"]
        ),
        NikonImagingRecipe(
            id: "national_vivid",
            name: "国家地理风光",
            englishName: "National Geo Landscape",
            category: "风光自然",
            description: "增强蓝天与植被绿意，清晰度拉满，高光压暗保留云层丰富细节。",
            baseControl: .vivid,
            sharpening: 2.5,
            contrast: 1.2,
            highlight: -1.5,
            shadow: 0.8,
            saturation: 1.5,
            hue: 0.0,
            accentColors: ["#2B6CB0", "#2F855A", "#ECC94B"]
        ),
        NikonImagingRecipe(
            id: "golden_sunset",
            name: "暖阳落日时刻",
            englishName: "Golden Hour Glow",
            category: "风光自然",
            description: "夕阳斜射时的金色漫反射氛围，暖调拉满，阴影透出柔和琥珀光泽。",
            baseControl: .standard,
            sharpening: 1.0,
            contrast: 0.8,
            highlight: -0.5,
            shadow: 0.5,
            saturation: 1.2,
            hue: 0.4,
            accentColors: ["#D35400", "#F39C12", "#7D6608"]
        ),
        NikonImagingRecipe(
            id: "cyberpunk_neon",
            name: "赛博朋克夜色",
            englishName: "Cyberpunk Neon Night",
            category: "城市夜景",
            description: "极度增强霓虹紫、品红与电光蓝，暗部压实，适合繁华都市雨夜街景。",
            baseControl: .vivid,
            sharpening: 2.0,
            contrast: 1.6,
            highlight: -1.2,
            shadow: -1.0,
            saturation: 1.8,
            hue: -0.5,
            accentColors: ["#8E44AD", "#3498DB", "#E74C3C"]
        ),
        NikonImagingRecipe(
            id: "nordic_moody",
            name: "北欧暗调极简",
            englishName: "Nordic Moody Dark",
            category: "静物氛围",
            description: "低饱和冷暗调氛围，微哑光质感，适合阴天、极简建筑与空间美学。",
            baseControl: .flat,
            sharpening: 1.0,
            contrast: 0.5,
            highlight: -2.0,
            shadow: -1.2,
            saturation: -1.0,
            hue: -0.2,
            accentColors: ["#4A5568", "#718096", "#CBD5E0"]
        ),
        NikonImagingRecipe(
            id: "dreamy_glow",
            name: "柔光仙境人像",
            englishName: "Dreamy Glow Portrait",
            category: "人像清新",
            description: "模拟黑柔滤镜高光漫射感，肤质柔化通透，高光带有一层梦幻光晕。",
            baseControl: .portrait,
            sharpening: -0.8,
            contrast: -0.8,
            highlight: 0.8,
            shadow: 1.0,
            saturation: 0.2,
            hue: 0.1,
            accentColors: ["#FADBD8", "#D4EFDF", "#FCF3CF"]
        )
    ]
}

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
