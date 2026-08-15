# Z6 II Remote - iOS 远程控制应用 (第一阶段)

Z6II Remote 是一款为 **Nikon Z6 II** 相机设计的原生 iOS (SwiftUI) 远程遥控与参数调控应用。

---

## 目录结构 (Project Architecture)

```
Z6IIRemote/
├── App/
│   ├── Z6IIRemoteApp.swift      # App 主程序入口 (@main)
│   └── ContentView.swift         # 根 TabView 视图容器
├── Core/
│   ├── CameraService.swift       # 相机抽象服务协议 (CameraServiceProtocol)
│   ├── BonjourDiscoveryService.swift # Bonjour / Wi-Fi Bridge 局域网搜寻服务
│   ├── MockCameraAdapter.swift   # 明确标注的 Mock 开发者模拟适配层
│   └── NikonAdapter.swift        # 真实 Nikon SDK / PTP 接口适配层扩展
├── Models/
│   └── CameraModels.swift        # 曝光参数(ISO/光圈/快门/EV/AF)、连接状态与设备元数据
├── ViewModels/
│   └── CameraViewModel.swift     # 状态管理与响应式数据绑定中心
└── Views/
    ├── ConnectionView.swift      # Bonjour 设备列表与 Wi-Fi Bridge 连接界面
    ├── CameraControlView.swift   # 产品化相机操控主界面 (含 HUD、LiveView 与快捷轮盘)
    └── SettingsView.swift        # 系统配置与模式切换
```

---

## 阶段一特性 (Phase 1 Features)

- **原生 SwiftUI 产品化界面**：包含专业级 HUD 顶栏、 LiveView 取景九宫格、对焦点浮层、曝光参数快捷轮播调整面板及模拟大快门按键。
- **相机连接抽象层**：采用 `CameraServiceProtocol` 解耦视图与协议处理，支持随时切换 Mock / 物理 Adapter。
- **Bonjour 与 Wi-Fi Bridge 发现**：基于 `Network.framework` 实现 `_nikon-bridge._tcp` 和 `_http._tcp` 局域网服务动态探查。
- **明确的 Mock 模拟层**：绝不伪装已连接真实 Z6 II 相机，在界面中清晰标示 `[Mock 模式]`，支持模拟曝光参数联动、慢速快门触发及 60fps 取景框模拟。
- **打包与签名说明**：提供标准的 Xcode 15+ 项目工程文件 (`Z6IIRemote.xcodeproj`) 及完整的 IPA 签名导出指南 ([BUILD_IPA_GUIDE.md](file:///Users/dayaok/projects/test/nikonApp/BUILD_IPA_GUIDE.md))。

---

## 打开与运行

在搭载 macOS 且安装有 Xcode 的设备上直接双击打开项目：
```bash
open Z6IIRemote.xcodeproj
```
选择目标模拟器或 iPhone 真机，按下 `Cmd + R` 即可直接编译运行。
