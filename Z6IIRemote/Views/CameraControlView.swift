import SwiftUI

struct CameraControlView: View {
    @ObservedObject var viewModel: CameraViewModel
    
    @State private var selectedTab: ControlTab = .exposure
    @State private var showHistogram: Bool = true
    @State private var showLevelHorizon: Bool = true
    @State private var showIntervalometer: Bool = false
    @State private var showCameraModelPicker: Bool = false
    @State private var showCustomInputSheet: Bool = false
    @State private var showFullscreenMonitor: Bool = false
    @State private var isShutterPressed: Bool = false
    @State private var customParamInputType: CustomParameterInputSheet.CustomParamType = .iso
    
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    
    @ObservedObject private var cloudAuthService = NikonCloudAuthService.shared
    
    enum ControlTab: String, CaseIterable, Identifiable {
        case exposure = "曝光"
        case advanced = "高级/HDR"
        case recipe = "云创配方"
        case preset = "场景预设"
        case focus = "对焦"
        var id: String { rawValue }
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                VStack(spacing: 0) {
                    statusHUD
                    
                    ZStack {
                        liveViewArea
                        
                        // 快门白闪动画
                        if viewModel.showShutterFlash {
                            Color.white
                                .ignoresSafeArea()
                                .transition(.opacity)
                        }
                    }
                    .frame(maxHeight: 260)
                    
                    modeToolbar
                    
                    parameterPanel
                    
                    Spacer(minLength: 0)
                    
                    shutterBar
                        .padding(.bottom, 4)
                }
                
                // Toast 浮动提示
                if let toast = viewModel.toastMessage {
                    VStack {
                        Spacer()
                        Text(toast)
                            .font(.caption)
                            .fontWeight(.medium)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial)
                            .cornerRadius(20)
                            .padding(.bottom, 100)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    .animation(.spring(), value: viewModel.toastMessage)
                }
            }
            .background(Color.black)
            .navigationTitle(viewModel.cameraStatus.selectedCameraModel.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 12) {
                        Button {
                            showCameraModelPicker = true
                        } label: {
                            Image(systemName: "camera.badge.ellipsis")
                                .font(.subheadline)
                        }
                        
                        Button {
                            customParamInputType = .iso
                            showCustomInputSheet = true
                        } label: {
                            Image(systemName: "slider.horizontal.2.square")
                                .font(.subheadline)
                                .foregroundColor(.cyan)
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    connectionIndicator
                }
            }
            .sheet(isPresented: $showCustomInputSheet) {
                CustomParameterInputSheet(viewModel: viewModel, selectedParamType: $customParamInputType)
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
            .alert("提示", isPresented: $viewModel.showingErrorAlert) {
                Button("确定", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .fullScreenCover(isPresented: $showFullscreenMonitor) {
                FullscreenMonitorView(viewModel: viewModel)
            }
            .onChange(of: verticalSizeClass) { newValue in
                // 手机横过来时 verticalSizeClass 变为 .compact，自动进入全屏监看
                if newValue == .compact && viewModel.cameraStatus.isLiveViewActive {
                    showFullscreenMonitor = true
                }
                // 竖回来时自动退出
                if newValue == .regular {
                    showFullscreenMonitor = false
                }
            }
        }
    }
    
    // MARK: - 连接指示器
    private var connectionIndicator: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(viewModel.connectionState.isConnected ? Color.green : Color.red)
                .frame(width: 7, height: 7)
            Text(viewModel.connectionState.isConnected ? "已连接" : "离线")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - 状态 HUD
    private var statusHUD: some View {
        HStack(spacing: 12) {
            Label("\(viewModel.cameraStatus.batteryLevel)%", systemImage: batteryIcon)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(viewModel.cameraStatus.batteryLevel > 20 ? .green : .red)
            
            Label("\(viewModel.cameraStatus.remainingShots)", systemImage: "sdcard")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(.cyan)
            
            if viewModel.cameraStatus.currentHDRMode != .off {
                Text("HDR")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.purple.opacity(0.3))
                    .foregroundColor(.purple)
                    .cornerRadius(3)
            }
            
            Spacer()
            
            Text(viewModel.cameraStatus.captureMode.rawValue)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(viewModel.cameraStatus.captureMode == .movie ? Color.red.opacity(0.25) : Color.blue.opacity(0.2))
                .foregroundColor(viewModel.cameraStatus.captureMode == .movie ? .red : .cyan)
                .cornerRadius(4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color(white: 0.1))
    }
    
    private var batteryIcon: String {
        let level = viewModel.cameraStatus.batteryLevel
        if level > 75 { return "battery.100" }
        if level > 50 { return "battery.75" }
        if level > 25 { return "battery.50" }
        return "battery.25"
    }
    
    // MARK: - 取景框 (带真机流渲染与点按对焦)
    private var liveViewArea: some View {
        ZStack {
            Color.black
            
            if viewModel.cameraStatus.isLiveViewActive {
                GeometryReader { geo in
                    ZStack {
                        // 1. 真实视频帧流渲染
                        if let frame = viewModel.currentLiveViewFrame ?? viewModel.liveViewDecoder.currentFrame {
                            Image(uiImage: frame)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: geo.size.width, height: geo.size.height)
                        } else {
                            VStack(spacing: 8) {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .cyan))
                                    .scaleEffect(1.1)
                                Text("LiveView 信号采集中...")
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundColor(.cyan.opacity(0.8))
                            }
                        }
                        
                        // 2. 九宫格辅助线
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
                        .stroke(Color.white.opacity(0.15), lineWidth: 0.5)
                        
                        // 3. 电子水平仪 (Virtual Horizon — 接入真实 CoreMotion 传感器)
                        if showLevelHorizon {
                            HStack(spacing: 8) {
                                Rectangle()
                                    .fill(viewModel.isDeviceLevel ? Color.green : Color.yellow)
                                    .frame(width: 40, height: 2)
                                Circle()
                                    .stroke(viewModel.isDeviceLevel ? Color.green : Color.yellow, lineWidth: 1.5)
                                    .frame(width: 14, height: 14)
                                Rectangle()
                                    .fill(viewModel.isDeviceLevel ? Color.green : Color.yellow)
                                    .frame(width: 40, height: 2)
                            }
                            .shadow(color: .black, radius: 2)
                            .rotationEffect(.degrees(-viewModel.deviceRollAngle))
                            .animation(.easeOut(duration: 0.1), value: viewModel.deviceRollAngle)
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)
                        }
                        
                        // 4. 动态对焦点 (点按平移动画)
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(viewModel.isFocusing ? Color.yellow : Color.green, lineWidth: 1.5)
                            .frame(width: 44, height: 44)
                            .scaleEffect(viewModel.isFocusing ? 1.25 : 1.0)
                            .position(
                                x: viewModel.normalizedFocusPoint.x * geo.size.width,
                                y: viewModel.normalizedFocusPoint.y * geo.size.height
                            )
                            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: viewModel.normalizedFocusPoint)
                            .animation(.easeInOut(duration: 0.2), value: viewModel.isFocusing)
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onEnded { value in
                                let normX = value.location.x / geo.size.width
                                let normY = value.location.y / geo.size.height
                                viewModel.setFocusPoint(normalizedPoint: CGPoint(x: normX, y: normY))
                            }
                    )
                }
                
                // 直方图与 REC 录像计时指示 + 镜头信息胶囊
                VStack {
                    HStack(spacing: 6) {
                        if viewModel.cameraStatus.isRecordingVideo {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color.red)
                                    .frame(width: 8, height: 8)
                                Text("REC \(viewModel.formattedRecordingTime)")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.red.opacity(0.8))
                            .cornerRadius(4)
                            .padding(6)
                        } else {
                            // 镜头信息胶囊 (点击主动刷新镜头参数)
                            Button {
                                viewModel.refreshLensProperties()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "camera.aperture")
                                        .font(.system(size: 9))
                                    Text("\(viewModel.cameraStatus.currentLens.name) · \(viewModel.cameraStatus.currentLens.currentFocalLength)")
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.ultraThinMaterial)
                                .foregroundColor(.white)
                                .cornerRadius(4)
                                .padding(6)
                            }
                        }
                        
                        Spacer()
                        
                        if showHistogram {
                            HistogramView(data: viewModel.histogramData).padding(6)
                        }
                    }
                    Spacer()
                }
                
                // 底部曝光参数浮标 + 全屏监看入口
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        paramBadge(viewModel.cameraStatus.currentAperture.rawValue, color: .orange)
                        paramBadge(viewModel.cameraStatus.currentShutterSpeed.rawValue, color: .cyan)
                        paramBadge(viewModel.cameraStatus.currentISO.rawValue, color: .yellow)
                        paramBadge(viewModel.cameraStatus.currentEV.rawValue, color: .green)
                        paramBadge(viewModel.cameraStatus.currentDriveMode.shortLabel, isIcon: false, color: .purple)
                        paramBadge(viewModel.cameraStatus.currentLens.currentFocalLength, isIcon: false, color: .blue)
                        
                        Spacer()
                        
                        // 手动全屏监看按钮
                        Button {
                            showFullscreenMonitor = true
                        } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 12, weight: .bold))
                                .padding(6)
                                .background(Color.white.opacity(0.2))
                                .foregroundColor(.white)
                                .cornerRadius(5)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "video.slash.fill")
                        .font(.system(size: 36))
                        .foregroundColor(.gray.opacity(0.4))
                    Text("LiveView 未开启")
                        .font(.caption)
                        .foregroundColor(.gray.opacity(0.6))
                    Button("开启取景") {
                        viewModel.toggleLiveView()
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .tint(.cyan)
                }
            }
        }
    }
    
    private func paramBadge(_ text: String, isIcon: Bool = false, color: Color = .white) -> some View {
        Group {
            if isIcon {
                Image(systemName: text)
                    .font(.system(size: 10, weight: .bold))
            } else {
                Text(text)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(color.opacity(0.15))
        .foregroundColor(color)
        .cornerRadius(4)
    }
    
    // MARK: - 模式工具栏
    private var modeToolbar: some View {
        HStack(spacing: 0) {
            Button {
                HapticsManager.shared.playDialSelection()
                viewModel.toggleCaptureMode()
            } label: {
                Label(viewModel.cameraStatus.captureMode.rawValue, systemImage: viewModel.cameraStatus.captureMode.iconName)
                    .font(.caption)
                    .fontWeight(.semibold)
            }
            .foregroundColor(viewModel.cameraStatus.captureMode == .movie ? .red : .cyan)
            
            Spacer()
            
            HStack(spacing: 18) {
                Button {
                    HapticsManager.shared.playDialSelection()
                    showHistogram.toggle()
                } label: {
                    Image(systemName: "chart.bar.fill")
                        .foregroundColor(showHistogram ? .cyan : .gray.opacity(0.5))
                }
                
                Button {
                    HapticsManager.shared.playDialSelection()
                    showLevelHorizon.toggle()
                } label: {
                    Image(systemName: "gyroscope")
                        .foregroundColor(showLevelHorizon ? .green : .gray.opacity(0.5))
                }
                
                Button {
                    viewModel.toggleLiveView()
                } label: {
                    Image(systemName: viewModel.cameraStatus.isLiveViewActive ? "eye.fill" : "eye.slash")
                        .foregroundColor(viewModel.cameraStatus.isLiveViewActive ? .green : .gray.opacity(0.5))
                }
                
                Button {
                    HapticsManager.shared.playDialSelection()
                    showIntervalometer = true
                } label: {
                    Image(systemName: "timer")
                        .foregroundColor(.orange)
                }
            }
            .font(.subheadline)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(white: 0.1))
    }
    
    // MARK: - 参数主面板
    private var parameterPanel: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selectedTab) {
                ForEach(ControlTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.top, 8)
            
            ScrollView {
                VStack(spacing: 8) {
                    switch selectedTab {
                    case .exposure:
                        exposurePanel
                    case .advanced:
                        advancedPanel
                    case .recipe:
                        recipePanel
                    case .preset:
                        presetPanel
                    case .focus:
                        focusPanel
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
        }
        .background(Color(white: 0.08))
    }
    
    // MARK: - 曝光基础面板 (带行内自定义按钮)
    private var exposurePanel: some View {
        VStack(spacing: 8) {
            dialRow("ISO 感光度", value: viewModel.cameraStatus.currentISO.rawValue, items: ISOMode.allCases.map(\.rawValue), customAction: {
                customParamInputType = .iso
                showCustomInputSheet = true
            }) {
                if let v = ISOMode(rawValue: $0) { viewModel.setISO(v) }
            }
            
            dialRow("光圈 (F-Number)", value: viewModel.cameraStatus.currentAperture.rawValue, items: viewModel.availableApertures) {
                viewModel.setApertureWithString($0)
            }
            
            dialRow("快门速度", value: viewModel.cameraStatus.currentShutterSpeed.rawValue, items: ShutterSpeedValue.allCases.map(\.rawValue), customAction: {
                customParamInputType = .bulb
                showCustomInputSheet = true
            }) {
                if let v = ShutterSpeedValue(rawValue: $0) { viewModel.setShutterSpeed(v) }
            }
            
            dialRow("EV 曝光补偿", value: viewModel.cameraStatus.currentEV.rawValue, items: ExposureCompensationValue.allCases.map(\.rawValue), customAction: {
                customParamInputType = .ev
                showCustomInputSheet = true
            }) {
                if let v = ExposureCompensationValue(rawValue: $0) { viewModel.setEV(v) }
            }
        }
    }
    
    // MARK: - 高级控制面板 (快门驱动模式 / AEB 包围曝光 / HDR / 白平衡 / 测光)
    private var advancedPanel: some View {
        VStack(spacing: 12) {
            // 快门驱动释放模式转盘
            dialRow("快门驱动模式 (Drive Mode)", value: viewModel.cameraStatus.currentDriveMode.rawValue, items: DriveModeValue.allCases.map(\.rawValue)) {
                if let v = DriveModeValue(rawValue: $0) { viewModel.setDriveMode(v) }
            }
            
            // 自动包围曝光 (AEB) 卡片
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("自动包围曝光 (AEB Bracketing)", systemImage: "square.3.layers.3d.down.right")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundColor(.purple)
                    Spacer()
                    Text(viewModel.cameraStatus.bracketingConfig.description)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                
                HStack(spacing: 8) {
                    // 张数选择
                    ForEach([3, 5, 7], id: \.self) { count in
                        Button {
                            var cfg = viewModel.cameraStatus.bracketingConfig
                            cfg.numberOfShots = count
                            viewModel.setBracketingConfig(cfg)
                        } label: {
                            Text("\(count) 张")
                                .font(.system(size: 11, weight: viewModel.cameraStatus.bracketingConfig.numberOfShots == count ? .bold : .regular))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(viewModel.cameraStatus.bracketingConfig.numberOfShots == count ? Color.purple : Color(white: 0.15))
                                .foregroundColor(.white)
                                .cornerRadius(6)
                        }
                    }
                    
                    // 步长选择
                    ForEach([0.3, 0.7, 1.0, 2.0], id: \.self) { step in
                        Button {
                            var cfg = viewModel.cameraStatus.bracketingConfig
                            cfg.evStep = step
                            viewModel.setBracketingConfig(cfg)
                        } label: {
                            Text("±\(String(format: "%.1f", step))")
                                .font(.system(size: 11, weight: viewModel.cameraStatus.bracketingConfig.evStep == step ? .bold : .regular))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(viewModel.cameraStatus.bracketingConfig.evStep == step ? Color.purple : Color(white: 0.15))
                                .foregroundColor(.white)
                                .cornerRadius(6)
                        }
                    }
                }
                
                Button {
                    viewModel.triggerBracketingCapture()
                } label: {
                    HStack {
                        Spacer()
                        if viewModel.cameraStatus.isBracketingActive {
                            ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .white))
                            Text("正在进行包围连拍...")
                        } else {
                            Image(systemName: "bolt.horizontal.fill")
                            Text("开始 AEB 包围曝光连拍")
                                .fontWeight(.bold)
                        }
                        Spacer()
                    }
                    .font(.caption)
                    .padding(.vertical, 9)
                    .background(Color.purple.opacity(0.85))
                    .foregroundColor(.white)
                    .cornerRadius(8)
                }
                .disabled(viewModel.cameraStatus.isBracketingActive)
            }
            .padding(12)
            .background(Color(white: 0.12))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.purple.opacity(0.3), lineWidth: 1))
            .cornerRadius(10)
            
            // HDR 模式转盘
            dialRow("高动态范围 (HDR)", value: viewModel.cameraStatus.currentHDRMode.rawValue, items: HDRModeValue.allCases.map(\.rawValue)) {
                if let v = HDRModeValue(rawValue: $0) { viewModel.setHDRMode(v) }
            }
            
            // 白平衡转盘 (带色温自定义按钮)
            dialRow("白平衡 (White Balance)", value: viewModel.cameraStatus.currentWhiteBalance.rawValue, items: WhiteBalanceValue.allCases.map(\.rawValue), customAction: {
                customParamInputType = .kelvin
                showCustomInputSheet = true
            }) {
                if let v = WhiteBalanceValue(rawValue: $0) { viewModel.setWhiteBalance(v) }
            }
            
            // 测光模式转盘
            dialRow("测光模式 (Metering)", value: viewModel.cameraStatus.currentMeteringMode.rawValue, items: MeteringModeValue.allCases.map(\.rawValue)) {
                if let v = MeteringModeValue(rawValue: $0) { viewModel.setMeteringMode(v) }
            }
        }
    }
    
    // MARK: - 尼康云创色彩配方面板 (12 大师配方)
    private var recipePanel: some View {
        VStack(spacing: 12) {
            // 云创配方网关状态
            HStack {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 28, height: 28)
                    Image(systemName: "icloud.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.black)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("尼康云创 · 色彩同步网关")
                            .font(.caption)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                        
                        Text("已打通")
                            .font(.system(size: 8, weight: .bold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.2))
                            .foregroundColor(.green)
                            .cornerRadius(3)
                    }
                    Text("免登录直接一键下发大师云创胶片配方至 Z6 II 机身")
                        .font(.system(size: 9))
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Button {
                    Task { await cloudAuthService.syncCloudRecipes() }
                } label: {
                    HStack(spacing: 3) {
                        if cloudAuthService.isSyncing {
                            ProgressView().scaleEffect(0.6)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.caption2)
                        }
                        Text("刷新").font(.caption2).fontWeight(.bold)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.orange.opacity(0.2))
                    .foregroundColor(.orange)
                    .cornerRadius(6)
                }
            }
            .padding(10)
            .background(Color(white: 0.12))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.3), lineWidth: 1))
            .cornerRadius(8)
            
            HStack {
                Label("精选 12 款大师级云创胶片色彩", systemImage: "sparkles")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundColor(.orange)
                Spacer()
                Text("点击直接同步机身")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 4)
            
            ForEach(NikonImagingRecipeRegistry.recipes) { recipe in
                Button {
                    viewModel.applyImagingRecipe(recipe)
                } label: {
                    HStack(spacing: 12) {
                        // 配方三色色卡指示器
                        HStack(spacing: 2) {
                            ForEach(recipe.accentColors, id: \.self) { hex in
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 10, height: 10)
                            }
                        }
                        .padding(6)
                        .background(Color.black.opacity(0.4))
                        .cornerRadius(12)
                        
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(recipe.name)
                                    .font(.subheadline)
                                    .fontWeight(.bold)
                                    .foregroundColor(.white)
                                
                                Text(recipe.category)
                                    .font(.system(size: 9, weight: .semibold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.2))
                                    .foregroundColor(.orange)
                                    .cornerRadius(4)
                            }
                            
                            Text(recipe.description)
                                .font(.caption2)
                                .foregroundColor(.gray)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        
                        Spacer()
                        
                        if viewModel.activeRecipe?.id == recipe.id {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .foregroundColor(.orange)
                        } else {
                            Image(systemName: "arrow.down.circle")
                                .font(.title3)
                                .foregroundColor(.gray.opacity(0.5))
                        }
                    }
                    .padding(12)
                    .background(
                        viewModel.activeRecipe?.id == recipe.id
                            ? Color.orange.opacity(0.12)
                            : Color(white: 0.13)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(viewModel.activeRecipe?.id == recipe.id ? Color.orange : Color.clear, lineWidth: 1.2)
                    )
                    .cornerRadius(10)
                }
            }
        }
    }
    
    // MARK: - 场景预设面板 (含用户专属自定义预设与15大官方预设)
    private var presetPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 1. 保存当前设置为我的专属预设
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("我的专属自定义预设", systemImage: "person.crop.circle.badge.plus")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundColor(.yellow)
                    Spacer()
                    Text("共 \(viewModel.userCustomPresets.count) 个")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                
                Button {
                    customParamInputType = .newPreset
                    showCustomInputSheet = true
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("➕ 将当前相机全部参数保存为我的预设")
                            .fontWeight(.bold)
                    }
                    .font(.caption)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.yellow.opacity(0.2))
                    .foregroundColor(.yellow)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.yellow.opacity(0.4), lineWidth: 1))
                    .cornerRadius(8)
                }
                
                // 用户保存的预设卡片列表
                if !viewModel.userCustomPresets.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 105))], spacing: 8) {
                        ForEach(viewModel.userCustomPresets) { userPreset in
                            Button {
                                viewModel.applyPreset(userPreset)
                            } label: {
                                VStack(spacing: 5) {
                                    HStack {
                                        Text("自定义")
                                            .font(.system(size: 8, weight: .bold))
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 1)
                                            .background(Color.yellow.opacity(0.2))
                                            .foregroundColor(.yellow)
                                            .cornerRadius(3)
                                        Spacer()
                                        Button {
                                            viewModel.deleteUserPreset(id: userPreset.id)
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 9))
                                                .foregroundColor(.red.opacity(0.8))
                                        }
                                    }
                                    
                                    Image(systemName: userPreset.icon)
                                        .font(.system(size: 20))
                                        .foregroundColor(.yellow)
                                    
                                    Text(userPreset.name)
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    
                                    Text("\(userPreset.aperture.rawValue)  \(userPreset.shutterSpeed.rawValue)")
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundColor(.gray)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(8)
                                .background(Color(white: 0.16))
                                .cornerRadius(8)
                            }
                        }
                    }
                }
            }
            .padding(10)
            .background(Color(white: 0.12))
            .cornerRadius(10)
            
            // 2. 官方 15 大经典场景预设
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("官方大师场景预设 (15 款)", systemImage: "sparkles.square.filled.on.square")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundColor(.cyan)
                    Spacer()
                    Text("一键全参数自动设定")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 105))], spacing: 10) {
                    ForEach(ExposurePreset.presets) { preset in
                        Button {
                            viewModel.applyPreset(preset)
                        } label: {
                            VStack(spacing: 6) {
                                HStack {
                                    Text(preset.category)
                                        .font(.system(size: 8, weight: .bold))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Color.cyan.opacity(0.2))
                                        .foregroundColor(.cyan)
                                        .cornerRadius(3)
                                    Spacer()
                                }
                                
                                Image(systemName: preset.icon)
                                    .font(.system(size: 22))
                                    .foregroundColor(.cyan)
                                
                                Text(preset.name)
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundColor(.white)
                                
                                Text("\(preset.aperture.rawValue)  \(preset.shutterSpeed.rawValue)")
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundColor(.gray)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(10)
                            .background(Color(white: 0.14))
                            .cornerRadius(10)
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - 对焦面板
    private var focusPanel: some View {
        VStack(spacing: 6) {
            ForEach(FocusModeValue.allCases) { mode in
                Button {
                    viewModel.setFocusMode(mode)
                } label: {
                    HStack {
                        Text(mode.rawValue)
                            .foregroundColor(.white)
                        Spacer()
                        if viewModel.cameraStatus.currentFocusMode == mode {
                            Image(systemName: "checkmark")
                                .foregroundColor(.cyan)
                                .fontWeight(.bold)
                        }
                    }
                    .padding(12)
                    .background(
                        viewModel.cameraStatus.currentFocusMode == mode
                            ? Color.cyan.opacity(0.1)
                            : Color(white: 0.12)
                    )
                    .cornerRadius(10)
                }
            }
        }
    }
    
    // MARK: - 转盘选择器 (行内带自定义输入按钮)
    private func dialRow(
        _ title: String,
        value: String,
        items: [String],
        customAction: (() -> Void)? = nil,
        onSelect: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.gray)
                
                Spacer()
                
                if let action = customAction {
                    Button {
                        action()
                    } label: {
                        HStack(spacing: 2) {
                            Image(systemName: "pencil")
                            Text("自定义")
                        }
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.cyan.opacity(0.2))
                        .foregroundColor(.cyan)
                        .cornerRadius(4)
                    }
                }
                
                Text(value)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(.cyan)
                    .lineLimit(1)
            }
            
            ScrollViewReader { scrollProxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(items, id: \.self) { item in
                            Button {
                                onSelect(item)
                            } label: {
                                Text(item)
                                    .font(.system(size: 11, weight: item == value ? .bold : .regular, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(item == value ? Color.cyan : Color(white: 0.15))
                                    .foregroundColor(item == value ? .black : .white)
                                    .cornerRadius(6)
                            }
                            .id(item)
                        }
                    }
                }
                .onAppear {
                    withAnimation { scrollProxy.scrollTo(value, anchor: .center) }
                }
                .onChange(of: value) { newValue in
                    withAnimation(.easeInOut(duration: 0.3)) { scrollProxy.scrollTo(newValue, anchor: .center) }
                }
            }
        }
        .padding(10)
        .background(Color(white: 0.12))
        .cornerRadius(10)
    }
    
    // MARK: - 快门按钮
    private var shutterBar: some View {
        HStack(spacing: 36) {
            Button {
                viewModel.toggleLiveView()
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: viewModel.cameraStatus.isLiveViewActive ? "eye.fill" : "eye.slash")
                        .font(.title3)
                    Text("LV")
                        .font(.system(size: 9))
                }
                .foregroundColor(.cyan)
            }
            
            // 快门 / 录像按钮
            Button {
                if viewModel.connectionState.isConnected {
                    viewModel.handlePrimaryCaptureAction()
                } else {
                    viewModel.errorMessage = "请先连接相机"
                    viewModel.showingErrorAlert = true
                }
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color.gray.opacity(0.5), lineWidth: 3)
                        .frame(width: 70, height: 70)
                    
                    if viewModel.cameraStatus.captureMode == .movie {
                        if viewModel.cameraStatus.isRecordingVideo {
                            // 录像中：显示红色方块停止按钮
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.red)
                                .frame(width: 32, height: 32)
                        } else {
                            // 未录像：显示红底白圆心
                            Circle()
                                .fill(Color.red)
                                .frame(width: 58, height: 58)
                            Circle()
                                .fill(Color.white)
                                .frame(width: 22, height: 22)
                        }
                    } else {
                        // 拍照模式：经典白快门
                        Circle()
                            .fill(Color.white)
                            .frame(width: 58, height: 58)
                    }
                    
                    if viewModel.cameraStatus.isCapturing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .black))
                    }
                }
            }
            .opacity(viewModel.connectionState.isConnected ? 1.0 : 0.35)
            .scaleEffect(isShutterPressed ? 0.92 : (viewModel.cameraStatus.isCapturing || viewModel.cameraStatus.isRecordingVideo ? 0.95 : 1.0))
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        withAnimation(.interactiveSpring()) { isShutterPressed = true }
                    }
                    .onEnded { _ in
                        withAnimation(.interactiveSpring()) { isShutterPressed = false }
                    }
            )
            .animation(.easeInOut(duration: 0.15), value: viewModel.cameraStatus.isRecordingVideo)
            .overlay(
                viewModel.cameraStatus.isRecordingVideo ?
                    Circle()
                        .stroke(Color.red.opacity(0.6), lineWidth: 2)
                        .frame(width: 80, height: 80)
                        .scaleEffect(viewModel.cameraStatus.isRecordingVideo ? 1.2 : 1.0)
                        .opacity(viewModel.cameraStatus.isRecordingVideo ? 0 : 1)
                        .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: false), value: viewModel.cameraStatus.isRecordingVideo)
                    : nil
            )
            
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
        .padding(.vertical, 10)
    }
}
