# 尼康极控 Pro (NikonRemote Pro) 📷

面向尼康全系无反与单反相机的 iOS 专业级无线远程控摄与图库工作流应用。

---

## 🌟 核心功能特性

- 🌐 **免跳设置系统级 Wi-Fi 直连**：通过 iOS `NEHotspotConfigurationManager` 在 App 内部直接弹出加入相机热点对话框，无需跳出应用。
- ⚡️ **真实 PTP/IP 协议栈**：基于 Apple `Network.framework` 实现低延迟二进制 PTP/IP 握手、指令下发与 LiveView 实时取景。
- 📸 **全系多机型兼容矩阵**：
  - 旗舰无反：Nikon Z9 / Nikon Z8
  - 全画幅无反：Nikon Z7 II / Z7 / Z6 III / Z6 II / Z6 / Zf / Z5
  - DX 截幅无反：Nikon Zfc / Z50 / Z30
  - 专业单反：Nikon D850 / D780
- 📊 **实时 RGB 直方图 Overlay**：在 LiveView 取景框上实时绘制三原色与亮度波形直方图。
- 🎬 **照片 / 视频 REC 双模式**：
  - 照片模式：支持曝光参数（ISO、光圈、快门速度、EV、对焦模式）实时调节，配合**快门白闪曝光动画**与**机械触感微震**。
  - 视频模式：提供红色 **`● REC 00:00:00`** 录像时间码计时与停止按键。
- ⏱️ **延时摄影与定时连拍器 (Intervalometer)**：内置风光、星空连拍定时器，自动计算预估拍摄时长。
- 🎨 **6 大经典场景曝光预设**：一键套用人像、风光、夜景、运动、星空、微距参数。
- 🖼️ **完整媒体库与 Exif 查看**：支持长按删除、批量多选删除以及照片详细参数查看。
- 🌙 **暗房级 Studio 深色模式**：避免夜拍与暗光环境下的屏幕光污染。

---

## 🛠️ 技术栈与依赖

- **平台**：iOS 17.0+ / iPadOS 17.0+
- **语言**：Swift 5.9+ / Swift 6 并发模型 (`@MainActor`, `async/await`, Combine)
- **UI 框架**：SwiftUI
- **底层网络**：`Network.framework` (`NWConnection`), `NetworkExtension` (`NEHotspotConfigurationManager`)
- **协议**：PTP/IP (Picture Transfer Protocol over TCP/IP, Port 15740)

---

## 🚀 快速开始

1. 使用 Xcode 15+ 打开项目：
   ```bash
   open Z6IIRemote.xcodeproj
   ```
2. 在 **Signing & Capabilities** 中选择您的开发团队（Personal Team）。
3. 用数据线将 iPhone 连接至 Mac，在目标设备中选择您的 iPhone，按下快捷键 **`Cmd + R`** 即可直接编译安装。

---

## 📄 开源许可证

本项目基于 MIT License 开源。
