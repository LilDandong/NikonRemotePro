import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: CameraViewModel
    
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
                            NikonCloudAuthService.shared.disconnectNikonCloud()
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
                        viewModel.disconnect()
                        viewModel.stopDiscovery()
                        viewModel.startDiscovery()
                    } label: {
                        Label("重置连接", systemImage: "arrow.counterclockwise")
                            .foregroundColor(.red)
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
            .navigationTitle("设置")
        }
    }
}
