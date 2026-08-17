import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: CameraViewModel
    
    @AppStorage("keepScreenAwake") private var keepScreenAwake: Bool = true
    @AppStorage("enableHaptics") private var enableHaptics: Bool = true
    @AppStorage("autoSaveToLibrary") private var autoSaveToLibrary: Bool = false
    @State private var showLogoutConfirm: Bool = false
    @State private var showResetConfirm: Bool = false
    
    var body: some View {
        NavigationView {
            List {
                Section("相机") {
                    HStack {
                        Label("当前机型", systemImage: "camera")
                        Spacer()
                        Text(viewModel.cameraStatus.selectedCameraModel.name)
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Label("卡槽类型", systemImage: "sdcard")
                        Spacer()
                        Text(viewModel.cameraStatus.selectedCameraModel.cardType)
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Label("最高 ISO", systemImage: "sun.max")
                        Spacer()
                        Text("\(viewModel.cameraStatus.selectedCameraModel.maxISO)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Label("最高视频", systemImage: "video")
                        Spacer()
                        Text(viewModel.cameraStatus.selectedCameraModel.maxVideoResolution)
                            .foregroundColor(.secondary)
                    }
                }
                
                Section("尼康云创 (Nikon Imaging Cloud)") {
                    if NikonCloudAuthService.shared.isConnectedNikonCloud {
                        HStack {
                            Label("Nikon ID 账号", systemImage: "person.crop.circle.fill")
                            Spacer()
                            Text(NikonCloudAuthService.shared.userNikonID ?? "")
                                .foregroundColor(.secondary)
                        }
                        
                        Button {
                            showLogoutConfirm = true
                        } label: {
                            Label("退出尼康云创登录", systemImage: "rectangle.portrait.and.arrow.right")
                                .foregroundColor(.red)
                        }
                    } else {
                        Button {
                            Task {
                                try? await NikonCloudAuthService.shared.connectNikonCloud()
                            }
                        } label: {
                            Label("登录与绑定 Nikon ID", systemImage: "icloud.and.arrow.up")
                                .foregroundColor(.orange)
                        }
                    }
                }
                
                Section("网络") {
                    HStack {
                        Label("连接状态", systemImage: "wifi")
                        Spacer()
                        HStack(spacing: 6) {
                            Circle()
                                .fill(viewModel.connectionState.isConnected ? Color.green : Color.red)
                                .frame(width: 8, height: 8)
                            Text(viewModel.connectionState.isConnected ? "已连接" : "未连接")
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    Button {
                        showResetConfirm = true
                    } label: {
                        Label("重置连接", systemImage: "arrow.counterclockwise")
                            .foregroundColor(.red)
                    }
                }
                
                Section("偏好设置") {
                    Toggle(isOn: $keepScreenAwake) {
                        Label("保持屏幕常亮", systemImage: "sun.max.fill")
                    }
                    .onChange(of: keepScreenAwake) { newValue in
                        UIApplication.shared.isIdleTimerDisabled = newValue
                    }
                    
                    Toggle(isOn: $enableHaptics) {
                        Label("触觉反馈", systemImage: "iphone.radiowaves.left.and.right")
                    }
                    
                    Toggle(isOn: $autoSaveToLibrary) {
                        Label("拍摄后自动保存到相册", systemImage: "square.and.arrow.down.on.square")
                    }
                }
                
                Section("支持机型") {
                    ForEach(CameraSeries.allCases.filter { $0 != .mock }) { series in
                        let models = CameraModelRegistry.allModels.filter { $0.series == series }
                        if !models.isEmpty {
                            DisclosureGroup(series.rawValue) {
                                ForEach(models) { model in
                                    HStack {
                                        Text(model.name)
                                            .font(.subheadline)
                                        Spacer()
                                        Text(model.maxVideoResolution)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                
                Section("开发者与诊断") {
                    NavigationLink {
                        DebugLogView()
                    } label: {
                        Label("实时调试日志", systemImage: "terminal.fill")
                    }
                }
                
                Section("关于") {
                    HStack {
                        Text("应用名称")
                        Spacer()
                        Text("尼康极控 Pro")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("版本")
                        Spacer()
                        Text("v2.0.0")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("协议")
                        Spacer()
                        Text("PTP/IP over Wi-Fi")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .alert("退出确认", isPresented: $showLogoutConfirm) {
                Button("退出", role: .destructive) {
                    NikonCloudAuthService.shared.disconnectNikonCloud()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("退出后将无法同步云创色彩配方，确定退出？")
            }
            .alert("重置确认", isPresented: $showResetConfirm) {
                Button("重置", role: .destructive) {
                    viewModel.disconnect()
                    viewModel.stopDiscovery()
                    viewModel.startDiscovery()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将断开当前连接并重新搜索设备，确定重置？")
            }
            .navigationTitle("设置")
        }
    }
}
