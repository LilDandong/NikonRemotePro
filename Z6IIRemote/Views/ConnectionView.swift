import SwiftUI

struct ConnectionView: View {
    @ObservedObject var viewModel: CameraViewModel
    @State private var wifiSSID: String = "Z6II_Camera"
    @State private var wifiPassword: String = ""
    @State private var showingWiFiConfig: Bool = false
    
    var body: some View {
        NavigationView {
            List {
                // 连接状态卡片
                Section {
                    connectionStatusCard
                }
                
                // 一键连接
                Section("快速连接") {
                    // App 内 Wi-Fi 弹窗
                    Button(action: {
                        viewModel.connectHotspotAndCamera(ssid: wifiSSID, passphrase: wifiPassword.isEmpty ? nil : wifiPassword)
                    }) {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(Color.blue.opacity(0.12))
                                    .frame(width: 42, height: 42)
                                Image(systemName: "wifi.circle.fill")
                                    .font(.title2)
                                    .foregroundColor(.blue)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("连接相机 Wi-Fi")
                                    .font(.body)
                                    .fontWeight(.medium)
                                Text("在 App 内弹出系统 Wi-Fi 对话框直接加入")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if viewModel.hotspotManager.isConnectingHotspot {
                                ProgressView()
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .disabled(viewModel.connectionState.isConnected || viewModel.hotspotManager.isConnectingHotspot)
                    
                    // 已在相机 Wi-Fi 下的一键直连
                    Button(action: {
                        let device = DiscoveredDevice(
                            name: "\(viewModel.cameraStatus.selectedCameraModel.name)",
                            host: "192.168.1.1",
                            port: 15740,
                            serviceType: "_nikon-ptp._tcp",
                            isMock: false
                        )
                        viewModel.connect(to: device)
                    }) {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(Color.green.opacity(0.12))
                                    .frame(width: 42, height: 42)
                                Image(systemName: "bolt.horizontal.circle.fill")
                                    .font(.title2)
                                    .foregroundColor(.green)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("已连 Wi-Fi，直接握手")
                                    .font(.body)
                                    .fontWeight(.medium)
                                Text("已手动加入相机热点后，直接建立 PTP 连接")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        .padding(.vertical, 4)
                    }
                    .disabled(viewModel.connectionState.isConnected)
                }
                
                // Wi-Fi 配置
                Section("Wi-Fi 热点配置") {
                    HStack {
                        Image(systemName: "wifi")
                            .foregroundColor(.blue)
                        TextField("相机 Wi-Fi 名称 (SSID)", text: $wifiSSID)
                    }
                    HStack {
                        Image(systemName: "lock")
                            .foregroundColor(.orange)
                        SecureField("密码 (无密码可留空)", text: $wifiPassword)
                    }
                }
                
                // 局域网设备搜索
                Section {
                    if viewModel.discoveryService.discoveredDevices.isEmpty {
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.secondary)
                            Text("正在扫描局域网...")
                                .foregroundColor(.secondary)
                                .font(.subheadline)
                        }
                    } else {
                        ForEach(viewModel.discoveryService.discoveredDevices) { device in
                            Button(action: {
                                viewModel.connect(to: device)
                            }) {
                                HStack(spacing: 12) {
                                    Image(systemName: "camera.fill")
                                        .foregroundColor(.blue)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.name)
                                            .font(.subheadline)
                                            .fontWeight(.medium)
                                            .foregroundColor(.primary)
                                        Text("\(device.host):\(device.port)")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if viewModel.connectionState.isConnected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.green)
                                    }
                                }
                            }
                            .disabled(viewModel.connectionState.isConnected)
                        }
                    }
                } header: {
                    HStack {
                        Text("局域网设备")
                        Spacer()
                        if viewModel.discoveryService.isSearching {
                            ProgressView()
                                .scaleEffect(0.7)
                        }
                    }
                }
            }
            .navigationTitle("连接")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        viewModel.startDiscovery()
                    }) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .onAppear {
                viewModel.startDiscovery()
            }
            .alert("操作提示", isPresented: $viewModel.showingErrorAlert) {
                if viewModel.errorMessage?.contains("设置") == true {
                    Button("前往系统设置") {
                        viewModel.hotspotManager.openSystemSettings()
                    }
                }
                Button("好的", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }
    
    // MARK: - 连接状态卡片
    private var connectionStatusCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(viewModel.connectionState.isConnected ? Color.green.opacity(0.15) : Color.gray.opacity(0.1))
                    .frame(width: 52, height: 52)
                Image(systemName: viewModel.connectionState.isConnected ? "camera.circle.fill" : "camera.circle")
                    .font(.system(size: 26))
                    .foregroundColor(viewModel.connectionState.isConnected ? .green : .gray)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.connectionState.isConnected ? "已连接" : "未连接")
                    .font(.headline)
                
                Text(viewModel.connectionState.statusDescription)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }
            
            Spacer()
            
            if viewModel.connectionState.isConnected {
                Button("断开") {
                    viewModel.disconnect()
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.small)
            } else if case .connecting = viewModel.connectionState {
                ProgressView()
            }
        }
        .padding(.vertical, 4)
    }
}
