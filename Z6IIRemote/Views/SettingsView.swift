import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: CameraViewModel
    @State private var useMockAdapter: Bool = true
    @State private var enableBonjourAutoScan: Bool = true
    @State private var bridgePortText: String = "8080"
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("适配器与测试模式 (Adapter Mode)")) {
                    Toggle("开启 Mock 模拟适配器", isOn: $useMockAdapter)
                        .onChange(of: useMockAdapter) { _, newValue in
                            viewModel.setAdapter(useMock: newValue)
                        }
                    
                    if useMockAdapter {
                        Text("Mock 模式下将不会进行实际 Wi-Fi 与真机交互，适用于 UI 与全流程控制链调试。")
                            .font(.caption)
                            .foregroundColor(.orange)
                    } else {
                        Text("原生 SDK 模式已启用，待连接真实 Nikon SDK / PTP Wi-Fi Bridge 设备。")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                }
                
                Section(header: Text("网络与 Bonjour 配置")) {
                    Toggle("自动扫描 Bonjour 广播", isOn: $enableBonjourAutoScan)
                    
                    HStack {
                        Text("Default Bridge Port")
                        Spacer()
                        TextField("Port", text: $bridgePortText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                }
                
                Section(header: Text("调试与日志")) {
                    Button("重置连接与搜索缓存") {
                        viewModel.disconnect()
                        viewModel.stopDiscovery()
                        viewModel.startDiscovery()
                    }
                    .foregroundColor(.red)
                    
                    HStack {
                        Text("日志级别")
                        Spacer()
                        Text("DEBUG / Verbose")
                            .foregroundColor(.secondary)
                    }
                }
                
                Section(header: Text("关于 Z6II Remote")) {
                    HStack {
                        Text("软件版本")
                        Spacer()
                        Text("v1.0.0 (Phase 1)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("适配机型")
                        Spacer()
                        Text("Nikon Z6 II (Z Series)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("GitHub 仓库")
                        Spacer()
                        Text("yaobig/dayao")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("系统配置")
        }
    }
}
