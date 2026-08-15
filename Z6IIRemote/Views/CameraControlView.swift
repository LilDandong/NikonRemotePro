import SwiftUI

struct CameraControlView: View {
    @ObservedObject var viewModel: CameraViewModel
    @State private var selectedTabSegment: ControlTab = .exposure
    
    enum ControlTab: String, CaseIterable, Identifiable {
        case exposure = "曝光参数"
        case focus = "对焦/测光"
        case quickSettings = "快捷配置"
        var id: String { rawValue }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // 1. 机身顶栏 HUD 状态
                hudHeaderView
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color(UIColor.secondarySystemBackground))
                
                // 2. LiveView 实时取景窗口
                liveViewFrame
                    .frame(height: 240)
                    .background(Color.black)
                
                // 3. 曝光控制快捷面板
                VStack(spacing: 12) {
                    Picker("控制切页", selection: $selectedTabSegment) {
                        ForEach(ControlTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.top, 8)
                    
                    ScrollView {
                        VStack(spacing: 16) {
                            if selectedTabSegment == .exposure {
                                exposureControlPanel
                            } else if selectedTabSegment == .focus {
                                focusControlPanel
                            } else {
                                quickSettingsPanel
                            }
                        }
                        .padding(.horizontal)
                    }
                    
                    Spacer(minLength: 8)
                    
                    // 4. 底栏快门拍摄控制
                    shutterControlBar
                        .padding(.vertical, 12)
                        .background(Color(UIColor.systemBackground))
                }
            }
            .navigationTitle("Z6 II 远程遥控")
            .navigationBarTitleDisplayMode(.inline)
            .alert("操作提示", isPresented: $viewModel.showingErrorAlert, actions: {
                Button("确定", role: .cancel) {}
            }, message: {
                Text(viewModel.errorMessage ?? "未知错误")
            })
        }
    }
    
    // MARK: - 顶栏 HUD 视图
    private var hudHeaderView: some View {
        HStack {
            // 电池电量
            HStack(spacing: 4) {
                Image(systemName: "battery.100.bolt")
                    .foregroundColor(.green)
                Text("\(viewModel.cameraStatus.batteryLevel)%")
                    .font(.caption)
                    .bold()
            }
            
            Spacer()
            
            // SD 卡剩余张数
            HStack(spacing: 4) {
                Image(systemName: "sdcard.fill")
                    .foregroundColor(.blue)
                Text("\(viewModel.cameraStatus.remainingShots) 张")
                    .font(.caption)
                    .bold()
            }
            
            Spacer()
            
            // 模式状态指示
            HStack(spacing: 4) {
                if case .connected(let mode, _) = viewModel.connectionState {
                    Image(systemName: mode.iconName)
                        .foregroundColor(mode == .mock ? .orange : .green)
                    Text(mode == .mock ? "MOCK 模式" : "LIVE")
                        .font(.caption2)
                        .bold()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(mode == .mock ? Color.orange.opacity(0.2) : Color.green.opacity(0.2))
                        .foregroundColor(mode == .mock ? .orange : .green)
                        .cornerRadius(4)
                } else {
                    Text("未连线")
                        .font(.caption)
                        .foregroundColor(.gray)
                }
            }
        }
    }
    
    // MARK: - LiveView 取景框
    private var liveViewFrame: some View {
        ZStack {
            if viewModel.cameraStatus.isLiveViewActive {
                // 模拟画面闪烁与网格线
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        VStack(spacing: 8) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            Text("[ 模拟 LiveView 画面 60fps ]")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.8))
                        }
                        Spacer()
                    }
                    Spacer()
                }
                
                // 对焦点九宫格网格线
                GeometryReader { geo in
                    Path { path in
                        let w = geo.size.width
                        let h = geo.size.height
                        // 竖线
                        path.move(to: CGPoint(x: w / 3, y: 0))
                        path.addLine(to: CGPoint(x: w / 3, y: h))
                        path.move(to: CGPoint(x: w * 2 / 3, y: 0))
                        path.addLine(to: CGPoint(x: w * 2 / 3, y: h))
                        // 横线
                        path.move(to: CGPoint(x: 0, y: h / 3))
                        path.addLine(to: CGPoint(x: w, y: h / 3))
                        path.move(to: CGPoint(x: 0, y: h * 2 / 3))
                        path.addLine(to: CGPoint(x: w, y: h * 2 / 3))
                    }
                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
                }
                
                // 模拟绿框对焦点
                Rectangle()
                    .stroke(Color.green, lineWidth: 1.5)
                    .frame(width: 44, height: 44)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "video.slash")
                        .font(.system(size: 40))
                        .foregroundColor(.gray)
                    Text("LiveView 已关闭")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                    Button(action: {
                        viewModel.toggleLiveView()
                    }) {
                        Text("开启取景")
                            .font(.caption)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(16)
                    }
                }
            }
        }
    }
    
    // MARK: - 曝光参数面板
    private var exposureControlPanel: some View {
        VStack(spacing: 12) {
            // ISO 轮播/选择
            paramPickerRow(
                title: "ISO 感光度",
                selectedValue: viewModel.cameraStatus.currentISO.rawValue,
                items: ISOMode.allCases.map { $0.rawValue }
            ) { newValue in
                if let iso = ISOMode(rawValue: newValue) {
                    viewModel.setISO(iso)
                }
            }
            
            // 光圈
            paramPickerRow(
                title: "光圈 (Aperture)",
                selectedValue: viewModel.cameraStatus.currentAperture.rawValue,
                items: ApertureValue.allCases.map { $0.rawValue }
            ) { newValue in
                if let aperture = ApertureValue(rawValue: newValue) {
                    viewModel.setAperture(aperture)
                }
            }
            
            // 快门速度
            paramPickerRow(
                title: "快门速度 (Shutter)",
                selectedValue: viewModel.cameraStatus.currentShutterSpeed.rawValue,
                items: ShutterSpeedValue.allCases.map { $0.rawValue }
            ) { newValue in
                if let shutter = ShutterSpeedValue(rawValue: newValue) {
                    viewModel.setShutterSpeed(shutter)
                }
            }
            
            // EV 补偿
            paramPickerRow(
                title: "曝光补偿 (EV)",
                selectedValue: viewModel.cameraStatus.currentEV.rawValue,
                items: ExposureCompensationValue.allCases.map { $0.rawValue }
            ) { newValue in
                if let ev = ExposureCompensationValue(rawValue: newValue) {
                    viewModel.setEV(ev)
                }
            }
        }
    }
    
    // MARK: - 对焦控制面板
    private var focusControlPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("对焦模式 (AF Mode)")
                .font(.subheadline)
                .bold()
            
            ForEach(FocusModeValue.allCases) { mode in
                Button(action: {
                    viewModel.setFocusMode(mode)
                }) {
                    HStack {
                        Text(mode.rawValue)
                            .foregroundColor(.primary)
                        Spacer()
                        if viewModel.cameraStatus.currentFocusMode == mode {
                            Image(systemName: "checkmark")
                                .foregroundColor(.blue)
                        }
                    }
                    .padding()
                    .background(Color(UIColor.secondarySystemBackground))
                    .cornerRadius(8)
                }
            }
        }
    }
    
    // MARK: - 快捷配置
    private var quickSettingsPanel: some View {
        VStack(spacing: 12) {
            Toggle("LiveView 实时传输", isOn: Binding(
                get: { viewModel.cameraStatus.isLiveViewActive },
                set: { _ in viewModel.toggleLiveView() }
            ))
            .padding()
            .background(Color(UIColor.secondarySystemBackground))
            .cornerRadius(8)
            
            HStack {
                Text("照片存储路径")
                Spacer()
                Text("SD 卡 1 (RAW + FINE)")
                    .foregroundColor(.secondary)
            }
            .padding()
            .background(Color(UIColor.secondarySystemBackground))
            .cornerRadius(8)
        }
    }
    
    // MARK: - 通用横向参数选择器组件
    private func paramPickerRow(title: String, selectedValue: String, items: [String], onSelect: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text(selectedValue)
                    .font(.caption)
                    .bold()
                    .foregroundColor(.blue)
            }
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items, id: \.self) { item in
                        Button(action: {
                            onSelect(item)
                        }) {
                            Text(item)
                                .font(.caption)
                                .fontWeight(item == selectedValue ? .bold : .regular)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(item == selectedValue ? Color.blue : Color(UIColor.tertiarySystemBackground))
                                .foregroundColor(item == selectedValue ? .white : .primary)
                                .cornerRadius(6)
                        }
                    }
                }
            }
        }
        .padding(8)
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(8)
    }
    
    // MARK: - 底部大圆形快门按钮
    private var shutterControlBar: some View {
        HStack(spacing: 32) {
            Button(action: {
                viewModel.toggleLiveView()
            }) {
                VStack(spacing: 4) {
                    Image(systemName: viewModel.cameraStatus.isLiveViewActive ? "eye.fill" : "eye.slash")
                    Text(viewModel.cameraStatus.isLiveViewActive ? "隐藏LV" : "显示LV")
                        .font(.caption2)
                }
                .foregroundColor(.blue)
            }
            
            // 快门大按键
            Button(action: {
                if viewModel.connectionState.isConnected {
                    viewModel.triggerShutter()
                } else {
                    viewModel.errorMessage = "相机未连接，请前往【设备连接】选项卡搜索 Bonjour 网络设备或开启 Mock 模拟器。"
                    viewModel.showingErrorAlert = true
                }
            }) {
                ZStack {
                    Circle()
                        .stroke(Color.gray.opacity(0.5), lineWidth: 4)
                        .frame(width: 72, height: 72)
                    
                    Circle()
                        .fill(viewModel.cameraStatus.isCapturing ? Color.red : Color.white)
                        .frame(width: 60, height: 60)
                        .shadow(radius: 4)
                    
                    if viewModel.cameraStatus.isCapturing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    }
                }
            }
            .opacity(viewModel.connectionState.isConnected ? 1.0 : 0.5)
            
            Button(action: {}) {
                VStack(spacing: 4) {
                    Image(systemName: "waveform")
                    Text("直方图")
                        .font(.caption2)
                }
                .foregroundColor(.gray)
            }
        }
    }
}
