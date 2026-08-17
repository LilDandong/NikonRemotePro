import SwiftUI

struct ConnectionView: View {
    @ObservedObject var viewModel: CameraViewModel
    @State private var customIP: String = "192.168.1.10"
    @State private var customPort: String = "8080"
    @State private var showingManualSheet: Bool = false
    
    var body: some View {
        NavigationView {
            List {
                // 当前状态面板
                Section(header: Text("当前设备状态")) {
                    HStack(spacing: 12) {
                        Image(systemName: viewModel.connectionState.isConnected ? "camera.circle.fill" : "camera.circle")
                            .font(.system(size: 32))
                            .foregroundColor(viewModel.connectionState.isConnected ? .green : .gray)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text(viewModel.connectionState.statusDescription)
                                .font(.headline)
                            
                            if case .connected(let mode, _) = viewModel.connectionState {
                                Text("模式: \(mode.rawValue)")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            } else {
                                Text("请搜寻局域网 Bonjour 节点或选择 Mock 设备")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Spacer()
                        
                        if viewModel.connectionState.isConnected {
                            Button("断开") {
                                viewModel.disconnect()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                        }
                    }
                    .padding(.vertical, 4)
                }
                
                // Bonjour & Bridge 设备搜索
                Section(header: HStack {
                    Text("发现的设备 (Bonjour / Wi-Fi Bridge)")
                    Spacer()
                    if viewModel.discoveryService.isSearching {
                        ProgressView()
                    }
                }) {
                    if viewModel.discoveryService.discoveredDevices.isEmpty {
                        Text("未搜寻到可用局域网设备，轻按右上角【扫描】搜索...")
                            .foregroundColor(.secondary)
                            .font(.subheadline)
                    } else {
                        ForEach(viewModel.discoveryService.discoveredDevices) { device in
                            HStack {
                                Image(systemName: device.isMock ? "testtube.2" : "network")
                                    .foregroundColor(device.isMock ? .orange : .blue)
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(device.name)
                                            .font(.body)
                                            .fontWeight(.medium)
                                        
                                        if device.isMock {
                                            Text("Mock")
                                                .font(.caption2)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.orange.opacity(0.2))
                                                .foregroundColor(.orange)
                                                .cornerRadius(4)
                                        }
                                    }
                                    
                                    Text("\(device.host):\(device.port) (\(device.serviceType))")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                
                                Spacer()
                                
                                Button("连接") {
                                    viewModel.connect(to: device)
                                }
                                .buttonStyle(.bordered)
                                .disabled(viewModel.connectionState.isConnected)
                            }
                        }
                    }
                }
                
                // 快捷极速直连选项
                Section(header: Text("App 内免跳转极速识别与直连")) {
                    Button(action: {
                        viewModel.connectHotspotAndCamera(ssid: "Z6II_Camera")
                    }) {
                        HStack {
                            Image(systemName: "sparkles.tv.fill")
                                .font(.title2)
                                .foregroundColor(.purple)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("App 内识别并弹出加入相机 Wi-Fi")
                                    .font(.headline)
                                    .foregroundColor(.purple)
                                Text("不跳出 App，直接弹出 iOS 原生系统弹窗连接相网热点")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if viewModel.hotspotManager.isConnectingHotspot {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(viewModel.connectionState.isConnected || viewModel.hotspotManager.isConnectingHotspot)
                    
                    Button(action: {
                        let realDevice = DiscoveredDevice(
                            name: "Nikon Z6 II 相机 (Wi-Fi 直连)",
                            host: "192.168.1.1",
                            port: 15740,
                            serviceType: "_nikon-ptp._tcp",
                            isMock: false
                        )
                        viewModel.connect(to: realDevice)
                    }) {
                        HStack {
                            Image(systemName: "wifi.circle.fill")
                                .font(.title2)
                                .foregroundColor(.blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("一键直连已挂载 Wi-Fi 相机")
                                    .font(.headline)
                                    .foregroundColor(.blue)
                                Text("自动连接已加入的 Z6 II 相机热点 (192.168.1.1)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                    }
                    .disabled(viewModel.connectionState.isConnected)
                }
                
                // 开发者 / 测试选项
                Section(header: Text("开发者与测试选项")) {
                    Button(action: {
                        let mockDevice = DiscoveredDevice(
                            name: "Z6 II Mock Simulator",
                            host: "127.0.0.1",
                            port: 5353,
                            isMock: true
                        )
                        viewModel.connect(to: mockDevice)
                    }) {
                        Label("一键连接到 Z6 II Mock 模拟器", systemImage: "play.circle.fill")
                            .foregroundColor(.orange)
                    }
                    
                    Button(action: {
                        showingManualSheet = true
                    }) {
                        Label("手动配置 Bridge IP 与端口...", systemImage: "slider.horizontal.3")
                    }
                }
            }
            .navigationTitle("相机连接")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        viewModel.startDiscovery()
                    }) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .sheet(isPresented: $showingManualSheet) {
                NavigationView {
                    Form {
                        Section(header: Text("Wi-Fi Bridge 网络配置")) {
                            TextField("IP 地址", text: $customIP)
                                .keyboardType(.decimalPad)
                            TextField("端口号", text: $customPort)
                                .keyboardType(.numberPad)
                        }
                    }
                    .navigationTitle("手动连接")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("取消") { showingManualSheet = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("连接") {
                                showingManualSheet = false
                                if let portInt = Int(customPort) {
                                    let dev = DiscoveredDevice(
                                        name: "Wi-Fi Bridge (\(customIP))",
                                        host: customIP,
                                        port: portInt,
                                        isMock: false
                                    )
                                    viewModel.connect(to: dev)
                                }
                            }
                        }
                    }
                }
            }
            .onAppear {
                viewModel.startDiscovery()
            }
        }
    }
}
