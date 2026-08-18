import SwiftUI

/// 横屏全屏沉浸式监看视图 (Landscape Fullscreen Monitor)
/// 当用户将手机横过来时自动触发，或在取景框上轻按全屏按钮进入
struct FullscreenMonitorView: View {
    @ObservedObject var viewModel: CameraViewModel
    @Environment(\.dismiss) private var dismiss
    
    @State private var showOverlay: Bool = true
    @State private var showGrid: Bool = true
    @State private var showHorizon: Bool = true
    @State private var showHistogram: Bool = true
    @State private var hideTimer: Timer? = nil
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            // 全屏 LiveView 画面
            GeometryReader { geo in
                ZStack {
                    // 1. 真实视频帧
                    if let frame = viewModel.currentLiveViewFrame ?? viewModel.liveViewDecoder.currentFrame {
                        Image(uiImage: frame)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: geo.size.width, height: geo.size.height)
                    } else {
                        // 信号采集中清晰指示
                        VStack(spacing: 12) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .cyan))
                                .scaleEffect(1.4)
                            Text("LiveView 信号采集中...")
                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                                .foregroundColor(.cyan)
                            Text("点击任意位置唤出退出按钮")
                                .font(.caption2)
                                .foregroundColor(.gray)
                        }
                    }
                    
                    // 2. 三等分构图九宫格辅助线
                    if showGrid {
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
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
                    }
                    
                    // 3. 电子水平仪 (接入真实 CoreMotion 传感器)
                    if showHorizon {
                        HStack(spacing: 10) {
                            Rectangle().fill(viewModel.isDeviceLevel ? Color.green : Color.yellow).frame(width: 60, height: 2)
                            Circle().stroke(viewModel.isDeviceLevel ? Color.green : Color.yellow, lineWidth: 1.5).frame(width: 16, height: 16)
                            Rectangle().fill(viewModel.isDeviceLevel ? Color.green : Color.yellow).frame(width: 60, height: 2)
                        }
                        .shadow(color: .black.opacity(0.6), radius: 3)
                        .rotationEffect(.degrees(-viewModel.deviceRollAngle))
                        .animation(.easeOut(duration: 0.1), value: viewModel.deviceRollAngle)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    }
                    
                    // 4. 对焦点
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(viewModel.isFocusing ? Color.yellow : Color.green, lineWidth: 2)
                        .frame(width: 56, height: 56)
                        .scaleEffect(viewModel.isFocusing ? 1.2 : 1.0)
                        .position(
                            x: viewModel.normalizedFocusPoint.x * geo.size.width,
                            y: viewModel.normalizedFocusPoint.y * geo.size.height
                        )
                        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: viewModel.normalizedFocusPoint)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showOverlay.toggle()
                    }
                    scheduleAutoHide()
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onEnded { value in
                            let normX = value.location.x / geo.size.width
                            let normY = value.location.y / geo.size.height
                            viewModel.setFocusPoint(normalizedPoint: CGPoint(x: normX, y: normY))
                        }
                )
            }
            
            // 5. 悬浮覆盖层 HUD (轻按屏幕显示/隐藏)
            if showOverlay {
                // 顶部信息条
                VStack {
                    HStack(spacing: 14) {
                        // 关闭按钮
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(.white.opacity(0.8))
                        }
                        
                        // 机型名
                        Text(viewModel.cameraStatus.selectedCameraModel.name)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                        
                        // 镜头型号与焦距
                        HStack(spacing: 4) {
                            Image(systemName: "camera.aperture")
                                .font(.system(size: 10))
                            Text("\(viewModel.cameraStatus.currentLens.name) · \(viewModel.cameraStatus.currentLens.currentFocalLength)")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.15))
                        .foregroundColor(.white)
                        .cornerRadius(4)
                        
                        // 电池
                        Label("\(viewModel.cameraStatus.batteryLevel)%", systemImage: "battery.75")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(viewModel.cameraStatus.batteryLevel > 20 ? .green : .red)
                        
                        // HDR 标记
                        if viewModel.cameraStatus.currentHDRMode != .off {
                            Text("HDR")
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.purple.opacity(0.5))
                                .foregroundColor(.white)
                                .cornerRadius(4)
                        }
                        
                        // REC 录像指示器
                        if viewModel.cameraStatus.isRecordingVideo {
                            HStack(spacing: 4) {
                                Circle().fill(Color.red).frame(width: 8, height: 8)
                                Text("REC \(viewModel.formattedRecordingTime)")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.red.opacity(0.8))
                            .foregroundColor(.white)
                            .cornerRadius(4)
                        }
                        
                        Spacer()
                        
                        // 辅助功能开关
                        HStack(spacing: 16) {
                            Button {
                                HapticsManager.shared.playDialSelection()
                                showGrid.toggle()
                            } label: {
                                Image(systemName: "grid")
                                    .foregroundColor(showGrid ? .cyan : .gray)
                            }
                            Button {
                                HapticsManager.shared.playDialSelection()
                                showHorizon.toggle()
                            } label: {
                                Image(systemName: "gyroscope")
                                    .foregroundColor(showHorizon ? .green : .gray)
                            }
                            Button {
                                HapticsManager.shared.playDialSelection()
                                showHistogram.toggle()
                            } label: {
                                Image(systemName: "chart.bar.fill")
                                    .foregroundColor(showHistogram ? .cyan : .gray)
                            }
                        }
                        .font(.system(size: 16))
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(
                        LinearGradient(colors: [Color.black.opacity(0.7), Color.clear], startPoint: .top, endPoint: .bottom)
                    )
                    
                    Spacer()
                }
                
                // 右上角直方图
                if showHistogram {
                    VStack {
                        HStack {
                            Spacer()
                            HistogramView(data: viewModel.histogramData)
                                .padding(.top, 50)
                                .padding(.trailing, 16)
                        }
                        Spacer()
                    }
                }
                
                // 底部曝光参数条 + 快门按钮
                VStack {
                    Spacer()
                    
                    HStack(spacing: 0) {
                        // 左侧曝光参数胶囊
                        HStack(spacing: 8) {
                            monitorBadge(viewModel.cameraStatus.currentAperture.rawValue, color: .orange)
                            monitorBadge(viewModel.cameraStatus.currentShutterSpeed.rawValue, color: .cyan)
                            monitorBadge(viewModel.cameraStatus.currentISO.rawValue, color: .yellow)
                            monitorBadge(viewModel.cameraStatus.currentEV.rawValue, color: .green)
                            monitorBadge(viewModel.cameraStatus.currentDriveMode.shortLabel, color: .purple)
                            monitorBadge(viewModel.cameraStatus.currentLens.currentFocalLength, color: .blue)
                        }
                        .padding(.leading, 20)
                        
                        Spacer()
                        
                        // 右侧快门按钮 (横版缩小)
                        Button {
                            if viewModel.connectionState.isConnected {
                                viewModel.handlePrimaryCaptureAction()
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .stroke(Color.gray.opacity(0.6), lineWidth: 2.5)
                                    .frame(width: 52, height: 52)
                                
                                if viewModel.cameraStatus.captureMode == .movie {
                                    if viewModel.cameraStatus.isRecordingVideo {
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(Color.red)
                                            .frame(width: 22, height: 22)
                                    } else {
                                        Circle().fill(Color.red).frame(width: 42, height: 42)
                                        Circle().fill(Color.white).frame(width: 16, height: 16)
                                    }
                                } else {
                                    Circle().fill(Color.white).frame(width: 42, height: 42)
                                }
                            }
                        }
                        .padding(.trailing, 20)
                    }
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(colors: [Color.clear, Color.black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                    )
                }
            }
        }
        .statusBarHidden(true)
        .onAppear {
            scheduleAutoHide()
        }
        .onDisappear {
            hideTimer?.invalidate()
        }
    }
    
    private func scheduleAutoHide() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: false) { _ in
            Task { @MainActor in
                withAnimation(.easeOut(duration: 0.3)) {
                    showOverlay = false
                }
            }
        }
    }
    
    private func monitorBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .bold, design: .monospaced))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.2))
            .foregroundColor(color)
            .cornerRadius(6)
    }
}
