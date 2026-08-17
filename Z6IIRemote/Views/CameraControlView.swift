import SwiftUI

struct CameraControlView: View {
    @ObservedObject var viewModel: CameraViewModel
    
    @State private var selectedTabSegment: ControlTab = .exposure
    @State private var showingHistogram: Bool = true
    @State private var showingIntervalometer: Bool = false
    @State private var showingCameraModelPicker: Bool = false
    
    enum ControlTab: String, CaseIterable, Identifiable {
        case exposure = "曝光参数"
        case focus = "对焦/测光"
        case quickSettings = "快捷配置"
        var id: String { rawValue }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // 1. 机身顶栏 HUD 状态 (Dark Studio)
                hudHeaderView
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color(UIColor.secondarySystemBackground))
                
                // 2. LiveView 实时取景窗口 (含直方图与高光警告)
                liveViewFrame
                    .frame(height: 240)
                    .background(Color.black)
                
                // 3. 模式控制栏 (照片/视频 REC 模式 + 延时摄影)
                modeSelectorBar
                    .padding(.vertical, 6)
                    .background(Color(UIColor.tertiarySystemBackground))
                
                // 4. 曝光控制面板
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
                    
                    Spacer(minLength: 4)
                    
                    // 5. 底栏快门/录像拍摄控制
                    shutterControlBar
                        .padding(.vertical, 10)
                        .background(Color(UIColor.systemBackground))
                }
            }
            .navigationTitle(viewModel.cameraStatus.selectedCameraModel.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        showingCameraModelPicker = true
                    }) {
                        Label("切换机型", systemImage: "camera.trianglebadge.exclamationmark")
                            .font(.caption)
                    }
                }
            }
            .sheet(isPresented: $showingIntervalometer) {
                IntervalometerSheet {
                    viewModel.triggerShutter()
                }
            }
            .confirmationDialog("选择相连接的尼康相机机型", isPresented: $showingCameraModelPicker, titleVisibility: .visible) {
                ForEach(CameraModelRegistry.allModels) { model in
                    Button(model.name) {
                        viewModel.selectCameraModel(model)
                    }
                }
            }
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
            
            // 卡槽与存量
            HStack(spacing: 4) {
                Image(systemName: "sdcard.fill")
                    .foregroundColor(.blue)
                Text("\(viewModel.cameraStatus.remainingShots) 张 (\(viewModel.cameraStatus.selectedCameraModel.cardType))")
                    .font(.caption)
                    .bold()
            }
            
            Spacer()
            
            // 模式状态指示
            HStack(spacing: 4) {
                if case .connected(let mode, _) = viewModel.connectionState {
                    Image(systemName: mode.iconName)
                        .foregroundColor(mode == .mock ? .orange : .green)
                    Text(mode == .mock ? "MOCK" : "PTP LIVE")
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
                // 模拟 LiveView
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        VStack(spacing: 6) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            Text("[ LiveView 实时传输中 60fps ]")
                                .font(.caption2)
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
                        path.move(to: CGPoint(x: w / 3, y: 0)); path.addLine(to: CGPoint(x: w / 3, y: h))
                        path.move(to: CGPoint(x: w * 2 / 3, y: 0)); path.addLine(to: CGPoint(x: w * 2 / 3, y: h))
                        path.move(to: CGPoint(x: 0, y: h / 3)); path.addLine(to: CGPoint(x: w, y: h / 3))
                        path.move(to: CGPoint(x: 0, y: h * 2 / 3)); path.addLine(to: CGPoint(x: w, y: h * 2 / 3))
                    }
                    .stroke(Color.white.opacity(0.25), lineWidth: 1)
                }
                
                // 模拟对焦点框
                Rectangle()
                    .stroke(Color.green, lineWidth: 1.5)
                    .frame(width: 44, height: 44)
                
                // 浮动 RGB 直方图 Overlay
                if showingHistogram {
                    VStack {
                        HStack {
                            Spacer()
                            HistogramView()
                                .padding(8)
                        }
                        Spacer()
                    }
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "video.slash")
                        .font(.system(size: 40))
                        .foregroundColor(.gray)
                    Text("LiveView 实时取景未开启")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                    Button(action: {
                        viewModel.toggleLiveView()
                    }) {
                        Text("开启实时取景")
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
    
    // MARK: - 模式控制条 (照片 / 视频 / 延时摄影)
    private var modeSelectorBar: some View {
        HStack(spacing: 16) {
            // 照片 / 视频 模式切换
            Button(action: {
                viewModel.toggleCaptureMode()
            }) {
                HStack(spacing: 4) {
                    Image(systemName: viewModel.cameraStatus.captureMode.iconName)
                    Text(viewModel.cameraStatus.captureMode.rawValue)
                        .font(.caption)
                        .bold()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(viewModel.cameraStatus.captureMode == .movie ? Color.red.opacity(0.2) : Color.blue.opacity(0.2))
                .foregroundColor(viewModel.cameraStatus.captureMode == .movie ? .red : .blue)
                .cornerRadius(12)
            }
            
            Spacer()
            
            // 直方图开关
            Button(action: {
                showingHistogram.toggle()
            }) {
                Label("直方图", systemImage: "chart.bar.fill")
                    .font(.caption)
                    .foregroundColor(showingHistogram ? .blue : .gray)
            }
            
            // 延时摄影弹窗
            Button(action: {
                showingIntervalometer = true
            }) {
                Label("延时连拍", systemImage: "timer")
                    .font(.caption)
                    .foregroundColor(.orange)
            }
        }
        .padding(.horizontal)
    }
    
    // MARK: - 曝光参数面板
    private var exposureControlPanel: some View {
        VStack(spacing: 12) {
            paramPickerRow(
                title: "ISO 感光度 (Max \(viewModel.cameraStatus.selectedCameraModel.maxISO))",
                selectedValue: viewModel.cameraStatus.currentISO.rawValue,
                items: ISOMode.allCases.map { $0.rawValue }
            ) { newValue in
                if let iso = ISOMode(rawValue: newValue) {
                    viewModel.setISO(iso)
                }
            }
            
            paramPickerRow(
                title: "光圈 (Aperture)",
                selectedValue: viewModel.cameraStatus.currentAperture.rawValue,
                items: ApertureValue.allCases.map { $0.rawValue }
            ) { newValue in
                if let aperture = ApertureValue(rawValue: newValue) {
                    viewModel.setAperture(aperture)
                }
            }
            
            paramPickerRow(
                title: "快门速度 (Shutter)",
                selectedValue: viewModel.cameraStatus.currentShutterSpeed.rawValue,
                items: ShutterSpeedValue.allCases.map { $0.rawValue }
            ) { newValue in
                if let shutter = ShutterSpeedValue(rawValue: newValue) {
                    viewModel.setShutterSpeed(shutter)
                }
            }
            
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
                Text("最高视频规格")
                Spacer()
                Text(viewModel.cameraStatus.selectedCameraModel.maxVideoResolution)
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
    
    // MARK: - 底部大圆形快门/录像按钮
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
            
            // 快门/REC 大按键
            Button(action: {
                if viewModel.connectionState.isConnected {
                    viewModel.triggerShutter()
                } else {
                    viewModel.errorMessage = "相机未连接，请前往【设备连接】选项卡搜索网络设备或开启 Mock 模拟器。"
                    viewModel.showingErrorAlert = true
                }
            }) {
                ZStack {
                    Circle()
                        .stroke(Color.gray.opacity(0.5), lineWidth: 4)
                        .frame(width: 72, height: 72)
                    
                    Circle()
                        .fill(viewModel.cameraStatus.captureMode == .movie ? Color.red : (viewModel.cameraStatus.isCapturing ? Color.red : Color.white))
                        .frame(width: 60, height: 60)
                        .shadow(radius: 4)
                    
                    if viewModel.cameraStatus.isCapturing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    }
                }
            }
            .opacity(viewModel.connectionState.isConnected ? 1.0 : 0.5)
            
            Button(action: {
                showingIntervalometer = true
            }) {
                VStack(spacing: 4) {
                    Image(systemName: "timer")
                    Text("延时")
                        .font(.caption2)
                }
                .foregroundColor(.orange)
            }
        }
    }
}
