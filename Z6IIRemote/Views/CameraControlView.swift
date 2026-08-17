import SwiftUI

struct CameraControlView: View {
    @ObservedObject var viewModel: CameraViewModel
    
    @State private var selectedTab: ControlTab = .exposure
    @State private var showHistogram: Bool = true
    @State private var showIntervalometer: Bool = false
    @State private var showCameraModelPicker: Bool = false
    
    enum ControlTab: String, CaseIterable, Identifiable {
        case exposure = "曝光"
        case focus = "对焦"
        case settings = "配置"
        var id: String { rawValue }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // 顶栏状态 HUD
                statusHUD
                
                // 取景框
                liveViewArea
                    .frame(maxHeight: 260)
                
                // 模式工具栏
                modeToolbar
                
                // 参数面板
                parameterPanel
                
                Spacer(minLength: 0)
                
                // 底部快门按钮
                shutterBar
                    .padding(.bottom, 4)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle(viewModel.cameraStatus.selectedCameraModel.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showCameraModelPicker = true
                    } label: {
                        Image(systemName: "camera.badge.ellipsis")
                            .font(.subheadline)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    connectionIndicator
                }
            }
            .sheet(isPresented: $showIntervalometer) {
                IntervalometerSheet {
                    viewModel.triggerShutter()
                }
            }
            .confirmationDialog("选择相机机型", isPresented: $showCameraModelPicker, titleVisibility: .visible) {
                ForEach(CameraModelRegistry.allModels.filter { $0.series != .mock }) { model in
                    Button(model.name) {
                        viewModel.selectCameraModel(model)
                    }
                }
            }
        }
    }
    
    // MARK: - 连接指示器
    private var connectionIndicator: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(viewModel.connectionState.isConnected ? Color.green : Color.red)
                .frame(width: 8, height: 8)
            Text(viewModel.connectionState.isConnected ? "已连接" : "离线")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - 状态 HUD
    private var statusHUD: some View {
        HStack(spacing: 16) {
            // 电池
            Label("\(viewModel.cameraStatus.batteryLevel)%", systemImage: batteryIcon)
                .font(.caption2)
                .foregroundColor(viewModel.cameraStatus.batteryLevel > 20 ? .green : .red)
            
            // 存储
            Label("\(viewModel.cameraStatus.remainingShots)", systemImage: "sdcard")
                .font(.caption2)
                .foregroundColor(.blue)
            
            Spacer()
            
            // 拍摄模式
            Text(viewModel.cameraStatus.captureMode.rawValue)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(viewModel.cameraStatus.captureMode == .movie ? Color.red.opacity(0.15) : Color.blue.opacity(0.12))
                .foregroundColor(viewModel.cameraStatus.captureMode == .movie ? .red : .blue)
                .cornerRadius(4)
            
            // 视频规格
            Text(viewModel.cameraStatus.selectedCameraModel.maxVideoResolution)
                .font(.system(size: 9, design: .monospaced))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color(UIColor.secondarySystemGroupedBackground))
    }
    
    private var batteryIcon: String {
        let level = viewModel.cameraStatus.batteryLevel
        if level > 75 { return "battery.100" }
        if level > 50 { return "battery.75" }
        if level > 25 { return "battery.50" }
        return "battery.25"
    }
    
    // MARK: - 取景框
    private var liveViewArea: some View {
        ZStack {
            Color.black
            
            if viewModel.cameraStatus.isLiveViewActive {
                // 九宫格
                GeometryReader { geo in
                    Path { path in
                        let w = geo.size.width, h = geo.size.height
                        for i in 1...2 {
                            let x = w * CGFloat(i) / 3
                            path.move(to: CGPoint(x: x, y: 0))
                            path.addLine(to: CGPoint(x: x, y: h))
                            let y = h * CGFloat(i) / 3
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: w, y: y))
                        }
                    }
                    .stroke(Color.white.opacity(0.18), lineWidth: 0.8)
                }
                
                // 中心对焦框
                Rectangle()
                    .stroke(Color.green, lineWidth: 1.5)
                    .frame(width: 42, height: 42)
                
                // 直方图
                if showHistogram {
                    VStack {
                        HStack {
                            Spacer()
                            HistogramView()
                                .padding(6)
                        }
                        Spacer()
                    }
                }
                
                // 曝光三角信息
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        paramBadge(viewModel.cameraStatus.currentAperture.rawValue)
                        paramBadge(viewModel.cameraStatus.currentShutterSpeed.rawValue)
                        paramBadge(viewModel.cameraStatus.currentISO.rawValue)
                        paramBadge(viewModel.cameraStatus.currentEV.rawValue)
                    }
                    .padding(.bottom, 8)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "video.slash.fill")
                        .font(.system(size: 36))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("LiveView 未开启")
                        .font(.caption)
                        .foregroundColor(.gray)
                    Button("开启取景") {
                        viewModel.toggleLiveView()
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .tint(.blue)
                }
            }
        }
    }
    
    private func paramBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.6))
            .foregroundColor(.white)
            .cornerRadius(4)
    }
    
    // MARK: - 模式工具栏
    private var modeToolbar: some View {
        HStack(spacing: 0) {
            Button {
                viewModel.toggleCaptureMode()
            } label: {
                Label(viewModel.cameraStatus.captureMode.rawValue, systemImage: viewModel.cameraStatus.captureMode.iconName)
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .foregroundColor(viewModel.cameraStatus.captureMode == .movie ? .red : .blue)
            
            Spacer()
            
            Button {
                showHistogram.toggle()
            } label: {
                Image(systemName: "chart.bar.fill")
                    .font(.subheadline)
                    .foregroundColor(showHistogram ? .blue : .gray)
            }
            .padding(.trailing, 16)
            
            Button {
                viewModel.toggleLiveView()
            } label: {
                Image(systemName: viewModel.cameraStatus.isLiveViewActive ? "eye.fill" : "eye.slash")
                    .font(.subheadline)
                    .foregroundColor(viewModel.cameraStatus.isLiveViewActive ? .green : .gray)
            }
            .padding(.trailing, 16)
            
            Button {
                showIntervalometer = true
            } label: {
                Image(systemName: "timer")
                    .font(.subheadline)
                    .foregroundColor(.orange)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(UIColor.secondarySystemGroupedBackground))
    }
    
    // MARK: - 参数面板
    private var parameterPanel: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selectedTab) {
                ForEach(ControlTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.top, 10)
            
            ScrollView {
                VStack(spacing: 10) {
                    switch selectedTab {
                    case .exposure:
                        exposurePanel
                    case .focus:
                        focusPanel
                    case .settings:
                        quickSettingsPanel
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
            }
        }
    }
    
    private var exposurePanel: some View {
        VStack(spacing: 10) {
            dialRow("ISO", value: viewModel.cameraStatus.currentISO.rawValue, items: ISOMode.allCases.map(\.rawValue)) {
                if let v = ISOMode(rawValue: $0) { viewModel.setISO(v) }
            }
            dialRow("光圈", value: viewModel.cameraStatus.currentAperture.rawValue, items: ApertureValue.allCases.map(\.rawValue)) {
                if let v = ApertureValue(rawValue: $0) { viewModel.setAperture(v) }
            }
            dialRow("快门", value: viewModel.cameraStatus.currentShutterSpeed.rawValue, items: ShutterSpeedValue.allCases.map(\.rawValue)) {
                if let v = ShutterSpeedValue(rawValue: $0) { viewModel.setShutterSpeed(v) }
            }
            dialRow("EV", value: viewModel.cameraStatus.currentEV.rawValue, items: ExposureCompensationValue.allCases.map(\.rawValue)) {
                if let v = ExposureCompensationValue(rawValue: $0) { viewModel.setEV(v) }
            }
        }
    }
    
    private var focusPanel: some View {
        VStack(spacing: 6) {
            ForEach(FocusModeValue.allCases) { mode in
                Button {
                    viewModel.setFocusMode(mode)
                } label: {
                    HStack {
                        Text(mode.rawValue)
                            .foregroundColor(.primary)
                        Spacer()
                        if viewModel.cameraStatus.currentFocusMode == mode {
                            Image(systemName: "checkmark")
                                .foregroundColor(.blue)
                                .fontWeight(.bold)
                        }
                    }
                    .padding(12)
                    .background(
                        viewModel.cameraStatus.currentFocusMode == mode
                            ? Color.blue.opacity(0.08)
                            : Color(UIColor.secondarySystemGroupedBackground)
                    )
                    .cornerRadius(10)
                }
            }
        }
    }
    
    private var quickSettingsPanel: some View {
        VStack(spacing: 10) {
            HStack {
                Text("机型")
                Spacer()
                Text(viewModel.cameraStatus.selectedCameraModel.name)
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .background(Color(UIColor.secondarySystemGroupedBackground))
            .cornerRadius(10)
            
            HStack {
                Text("卡槽")
                Spacer()
                Text(viewModel.cameraStatus.selectedCameraModel.cardType)
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .background(Color(UIColor.secondarySystemGroupedBackground))
            .cornerRadius(10)
            
            HStack {
                Text("最高视频")
                Spacer()
                Text(viewModel.cameraStatus.selectedCameraModel.maxVideoResolution)
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .background(Color(UIColor.secondarySystemGroupedBackground))
            .cornerRadius(10)
        }
    }
    
    // MARK: - 通用横向转盘选择器
    private func dialRow(_ title: String, value: String, items: [String], onSelect: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text(value)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(.blue)
            }
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(items, id: \.self) { item in
                        Button {
                            onSelect(item)
                        } label: {
                            Text(item)
                                .font(.system(size: 12, weight: item == value ? .bold : .regular))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(item == value ? Color.blue : Color(UIColor.tertiarySystemGroupedBackground))
                                .foregroundColor(item == value ? .white : .primary)
                                .cornerRadius(6)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .cornerRadius(10)
    }
    
    // MARK: - 快门按钮
    private var shutterBar: some View {
        HStack(spacing: 36) {
            // LiveView
            Button {
                viewModel.toggleLiveView()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: viewModel.cameraStatus.isLiveViewActive ? "eye.fill" : "eye.slash")
                        .font(.title3)
                    Text("LV")
                        .font(.system(size: 9))
                }
                .foregroundColor(.blue)
            }
            
            // 快门
            Button {
                if viewModel.connectionState.isConnected {
                    viewModel.triggerShutter()
                } else {
                    viewModel.errorMessage = "请先连接相机"
                    viewModel.showingErrorAlert = true
                }
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color.gray.opacity(0.4), lineWidth: 4)
                        .frame(width: 68, height: 68)
                    Circle()
                        .fill(viewModel.cameraStatus.captureMode == .movie
                              ? Color.red
                              : (viewModel.cameraStatus.isCapturing ? Color.red : Color.white))
                        .frame(width: 56, height: 56)
                        .shadow(color: .black.opacity(0.15), radius: 3)
                    if viewModel.cameraStatus.isCapturing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    }
                }
            }
            .opacity(viewModel.connectionState.isConnected ? 1.0 : 0.4)
            
            // 延时
            Button {
                showIntervalometer = true
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "timer")
                        .font(.title3)
                    Text("延时")
                        .font(.system(size: 9))
                }
                .foregroundColor(.orange)
            }
        }
        .padding(.vertical, 8)
    }
}
