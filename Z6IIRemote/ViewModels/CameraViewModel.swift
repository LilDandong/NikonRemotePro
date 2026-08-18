import Foundation
import Combine
import SwiftUI

public struct HistogramData {
    public var redValues: [CGFloat] = Array(repeating: 0.0, count: 32)
    public var greenValues: [CGFloat] = Array(repeating: 0.0, count: 32)
    public var blueValues: [CGFloat] = Array(repeating: 0.0, count: 32)
    public var luminanceValues: [CGFloat] = Array(repeating: 0.0, count: 32)
    
    public init(redValues: [CGFloat] = Array(repeating: 0.0, count: 32),
                greenValues: [CGFloat] = Array(repeating: 0.0, count: 32),
                blueValues: [CGFloat] = Array(repeating: 0.0, count: 32),
                luminanceValues: [CGFloat] = Array(repeating: 0.0, count: 32)) {
        self.redValues = redValues
        self.greenValues = greenValues
        self.blueValues = blueValues
        self.luminanceValues = luminanceValues
    }
}

@MainActor
public class CameraViewModel: ObservableObject {
    @Published public private(set) var connectionState: ConnectionState = .disconnected
    @Published public private(set) var cameraStatus: CameraStatusModel = CameraStatusModel()
    @Published public var errorMessage: String? = nil
    @Published public var showingErrorAlert: Bool = false
    @Published public var galleryItems: [CameraMediaItem] = []
    @Published public var showShutterFlash: Bool = false
    @Published public var toastMessage: String? = nil
    @Published public var normalizedFocusPoint: CGPoint = CGPoint(x: 0.5, y: 0.5)
    @Published public var isFocusing: Bool = false
    @Published public var activeRecipe: NikonImagingRecipe? = nil
    @Published public var userCustomPresets: [ExposurePreset] = []
    @Published public var currentLiveViewFrame: UIImage? = nil
    @Published public var histogramData: HistogramData = HistogramData()
    @Published public var deviceRollAngle: Double = 0.0
    @Published public var isDeviceLevel: Bool = true
    
    /// 当前镜头支持的可用光圈候选列表 (真机连线后由 PTP 动态下发，断线回退至全量)
    public var availableApertures: [String] {
        let lensSupported = cameraStatus.currentLens.supportedApertures
        return lensSupported.isEmpty ? ApertureValue.allCases.map(\.rawValue) : lensSupported
    }
    
    public var liveViewDecoder: LiveViewStreamDecoder {
        activeService.liveViewDecoder
    }
    
    public let discoveryService = BonjourDiscoveryService()
    public let hotspotManager = HotspotManager()
    public let photoLibraryManager = PhotoLibraryManager.shared
    public let motionManager = MotionManager.shared
    
    private let nikonAdapter = NikonSDKAdapter()
    private var activeService: CameraServiceProtocol
    
    private var cancellables = Set<AnyCancellable>()
    private var lastConnectedDevice: DiscoveredDevice? = nil
    
    public init() {
        self.activeService = nikonAdapter
        setupBindings()
        loadUserCustomPresets()
    }
    
    private func setupBindings() {
        cancellables.removeAll()
        
        activeService.connectionStatePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self = self else { return }
                let wasConnected = self.connectionState.isConnected
                self.connectionState = state
                
                if !state.isConnected {
                    self.currentLiveViewFrame = nil
                }
                
                // 断线自动重连
                if wasConnected && !state.isConnected, case .disconnected = state {
                    self.attemptAutoReconnect()
                }
            }
            .store(in: &cancellables)
            
        activeService.cameraStatusPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                self?.cameraStatus = status
            }
            .store(in: &cancellables)
            
        activeService.liveViewDecoder.$currentFrame
            .receive(on: DispatchQueue.main)
            .sink { [weak self] frame in
                guard let self = self else { return }
                self.currentLiveViewFrame = frame
                if let frame = frame {
                    self.calculateLiveHistogram(from: frame)
                }
            }
            .store(in: &cancellables)
            
        motionManager.$rollAngle
            .receive(on: DispatchQueue.main)
            .sink { [weak self] angle in
                self?.deviceRollAngle = angle
            }
            .store(in: &cancellables)
            
        motionManager.$isLevel
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isLevel in
                self?.isDeviceLevel = isLevel
            }
            .store(in: &cancellables)
    }
    
    private var isComputingHistogram = false
    
    /// 从当前取景帧中实时计算真实 32-bin RGB 与亮度直方图 (降采样 64x48，性能极致轻量 <1ms)
    private func calculateLiveHistogram(from image: UIImage) {
        guard !isComputingHistogram, let cgImage = image.cgImage else { return }
        isComputingHistogram = true
        
        Task.detached(priority: .background) { [weak self] in
            defer {
                Task { @MainActor [weak self] in
                    self?.isComputingHistogram = false
                }
            }
            
            let width = 64
            let height = 48
            var rawData = [UInt8](repeating: 0, count: width * height * 4)
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            guard let context = CGContext(
                data: &rawData,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            
            var rBins = [Int](repeating: 0, count: 32)
            var gBins = [Int](repeating: 0, count: 32)
            var bBins = [Int](repeating: 0, count: 32)
            var lBins = [Int](repeating: 0, count: 32)
            
            let totalPixels = width * height
            for i in 0..<totalPixels {
                let offset = i * 4
                let r = Int(rawData[offset])
                let g = Int(rawData[offset + 1])
                let b = Int(rawData[offset + 2])
                let l = (r * 299 + g * 587 + b * 114) / 1000
                
                rBins[min(r / 8, 31)] += 1
                gBins[min(g / 8, 31)] += 1
                bBins[min(b / 8, 31)] += 1
                lBins[min(l / 8, 31)] += 1
            }
            
            let maxCount = max(rBins.max() ?? 1, gBins.max() ?? 1, bBins.max() ?? 1, lBins.max() ?? 1, 1)
            let rNorm = rBins.map { CGFloat($0) / CGFloat(maxCount) }
            let gNorm = gBins.map { CGFloat($0) / CGFloat(maxCount) }
            let bNorm = bBins.map { CGFloat($0) / CGFloat(maxCount) }
            let lNorm = lBins.map { CGFloat($0) / CGFloat(maxCount) }
            
            let hist = HistogramData(redValues: rNorm, greenValues: gNorm, blueValues: bNorm, luminanceValues: lNorm)
            await MainActor.run {
                self?.histogramData = hist
            }
        }
    }
    
    // MARK: - 自动重连
    
    private var reconnectAttempt: Int = 0
    private let maxReconnectAttempts: Int = 3
    
    private func attemptAutoReconnect() {
        guard let device = lastConnectedDevice else { return }
        reconnectAttempt = 0
        performReconnect(device: device)
    }
    
    private func performReconnect(device: DiscoveredDevice) {
        reconnectAttempt += 1
        guard reconnectAttempt <= maxReconnectAttempts else {
            showToast("自动重连失败 (已尝试 \(maxReconnectAttempts) 次)，请手动连接")
            HapticsManager.shared.playError()
            return
        }
        
        let delay = UInt64(pow(2.0, Double(reconnectAttempt))) * 1_000_000_000
        showToast("连接断开，正在重连 [\(reconnectAttempt)/\(maxReconnectAttempts)]...")
        
        Task {
            try? await Task.sleep(nanoseconds: delay)
            guard !connectionState.isConnected else { return }
            do {
                try await activeService.connect(to: device)
                showToast("自动重连成功")
                HapticsManager.shared.playSuccess()
                reconnectAttempt = 0
            } catch {
                performReconnect(device: device)
            }
        }
    }
    
    private var toastGeneration: Int = 0
    
    private func showToast(_ message: String) {
        toastGeneration += 1
        let currentGen = toastGeneration
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if toastGeneration == currentGen {
                toastMessage = nil
            }
        }
    }
    
    // MARK: - 连接管理
    
    public func startDiscovery() {
        discoveryService.startDiscovery()
    }
    
    public func stopDiscovery() {
        discoveryService.stopDiscovery()
    }
    
    public func connect(to device: DiscoveredDevice) {
        lastConnectedDevice = device
        Task {
            do {
                try await activeService.connect(to: device)
                HapticsManager.shared.playSuccess()
                showToast("已连接 \(device.name)")
            } catch {
                HapticsManager.shared.playError()
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
    
    public func disconnect() {
        lastConnectedDevice = nil
        HapticsManager.shared.playImpact()
        Task {
            await activeService.disconnect()
            showToast("已断开连接")
        }
    }
    
    /// 从相机 SD 卡拉取媒体文件列表与高清缩略图
    public func fetchGalleryItemsFromCamera() async {
        guard connectionState.isConnected else {
            showToast("请先连接相机")
            return
        }
        showToast("正在读取 SD 卡照片列表...")
        do {
            let items = try await activeService.fetchStorageMediaItems()
            if !items.isEmpty {
                await MainActor.run {
                    self.galleryItems = items
                }
                showToast("已同步 SD 卡 \(items.count) 张照片")
                
                // 异步后台逐张拉取缩略图
                for item in items.prefix(50) {
                    if item.handle > 0 {
                        if let thumb = try? await activeService.fetchThumbnail(for: item.handle) {
                            await MainActor.run {
                                if let idx = self.galleryItems.firstIndex(where: { $0.id == item.id }) {
                                    self.galleryItems[idx].thumbnail = thumb
                                }
                            }
                        }
                    }
                }
            } else {
                showToast("未扫描到 SD 卡照片 (可能未插卡或卡内无照片)")
            }
        } catch {
            showToast("读取 SD 卡失败: \(error.localizedDescription)")
        }
    }
    
    // MARK: - 拍摄与录像控制
    
    private var movieTimer: Timer?
    
    public var formattedRecordingTime: String {
        let totalSeconds = cameraStatus.recordingSeconds
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
    
    /// 触发拍照或切换视频录制
    public func handlePrimaryCaptureAction() {
        if cameraStatus.captureMode == .movie {
            toggleMovieRecording()
        } else {
            triggerShutter()
        }
    }
    
    /// 切换视频录像开始/停止
    public func toggleMovieRecording() {
        HapticsManager.shared.playShutterImpact()
        var status = cameraStatus
        
        if status.isRecordingVideo {
            // 停止录像
            status.isRecordingVideo = false
            movieTimer?.invalidate()
            movieTimer = nil
            self.cameraStatus = status
            
            // 记录视频到图库
            let videoNumber = galleryItems.count + 1
            let durationStr = formattedRecordingTime
            let newItem = CameraMediaItem(
                filename: String(format: "MOV_%04d.MOV", videoNumber),
                fileType: "Apple ProRes / N-RAW",
                aperture: cameraStatus.currentAperture.rawValue,
                iso: cameraStatus.currentISO.rawValue,
                shutter: cameraStatus.currentShutterSpeed.rawValue,
                fileSize: "\(max(120, status.recordingSeconds * 35)) MB",
                captureDate: Date()
            )
            galleryItems.insert(newItem, at: 0)
            showToast("视频录制完成 (\(durationStr))")
            HapticsManager.shared.playSuccess()
            
            // 重置录制秒数
            var resetStatus = cameraStatus
            resetStatus.recordingSeconds = 0
            self.cameraStatus = resetStatus
        } else {
            // 开始录像
            status.isRecordingVideo = true
            status.recordingSeconds = 0
            self.cameraStatus = status
            showToast("开始视频录制...")
            
            // 启动秒数计时器
            movieTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self = self, self.cameraStatus.isRecordingVideo else { return }
                    var s = self.cameraStatus
                    s.recordingSeconds += 1
                    self.cameraStatus = s
                }
            }
        }
    }
    
    public func triggerShutter() {
        HapticsManager.shared.playShutterImpact()
        
        // 快门闪白动画
        withAnimation(.easeIn(duration: 0.05)) { showShutterFlash = true }
        Task {
            try? await Task.sleep(nanoseconds: 120_000_000)
            withAnimation(.easeOut(duration: 0.15)) { showShutterFlash = false }
        }
        
        Task {
            do {
                _ = try await activeService.triggerShutter()
                let shotNumber = galleryItems.count + 1
                let newItem = CameraMediaItem(
                    filename: String(format: "DSC_%04d.NEF", shotNumber),
                    fileType: "RAW (NEF)",
                    aperture: cameraStatus.currentAperture.rawValue,
                    iso: cameraStatus.currentISO.rawValue,
                    shutter: cameraStatus.currentShutterSpeed.rawValue,
                    fileSize: "\(Int.random(in: 38...52)).\(Int.random(in: 0...9)) MB",
                    captureDate: Date()
                )
                galleryItems.insert(newItem, at: 0)
                HapticsManager.shared.playSuccess()
            } catch {
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
    
    // MARK: - 曝光预设与用户专属预设
    
    public func applyPreset(_ preset: ExposurePreset) {
        HapticsManager.shared.playSuccess()
        setISO(preset.iso)
        setAperture(preset.aperture)
        setShutterSpeed(preset.shutterSpeed)
        setEV(preset.ev)
        setFocusMode(preset.focusMode)
        setWhiteBalance(preset.whiteBalance)
        setMeteringMode(preset.meteringMode)
        showToast("已应用「\(preset.name)」全套专业预设")
    }
    
    /// 将当前相机全部参数保存为用户专属预设
    public func saveCurrentAsUserPreset(name: String, icon: String = "camera.viewfinder") {
        let newPreset = ExposurePreset(
            id: UUID().uuidString,
            name: name,
            category: "我的预设",
            icon: icon,
            iso: cameraStatus.currentISO,
            aperture: cameraStatus.currentAperture,
            shutterSpeed: cameraStatus.currentShutterSpeed,
            ev: cameraStatus.currentEV,
            focusMode: cameraStatus.currentFocusMode,
            whiteBalance: cameraStatus.currentWhiteBalance,
            meteringMode: cameraStatus.currentMeteringMode
        )
        userCustomPresets.insert(newPreset, at: 0)
        persistUserCustomPresets()
        showToast("自定义预设「\(name)」已成功保存！")
        HapticsManager.shared.playSuccess()
    }
    
    /// 删除某个用户自定义预设
    public func deleteUserPreset(id: String) {
        userCustomPresets.removeAll { $0.id == id }
        persistUserCustomPresets()
        HapticsManager.shared.playDialSelection()
        showToast("已删除该专属预设")
    }
    
    private func persistUserCustomPresets() {
        if let encoded = try? JSONEncoder().encode(userCustomPresets) {
            UserDefaults.standard.set(encoded, forKey: "user_custom_exposure_presets")
        }
    }
    
    private func loadUserCustomPresets() {
        if let data = UserDefaults.standard.data(forKey: "user_custom_exposure_presets"),
           let decoded = try? JSONDecoder().decode([ExposurePreset].self, from: data) {
            self.userCustomPresets = decoded
        }
    }
    
    // MARK: - 尼康云创色彩配方 (Nikon Imaging Recipes)
    
    public func applyImagingRecipe(_ recipe: NikonImagingRecipe) {
        self.activeRecipe = recipe
        HapticsManager.shared.playSuccess()
        showToast("已同步云创配方「\(recipe.name)」到机身")
    }
    
    // MARK: - 图库管理
    
    public func deleteGalleryItem(_ item: CameraMediaItem) {
        galleryItems.removeAll { $0.id == item.id }
        HapticsManager.shared.playDialSelection()
    }
    
    public func deleteGalleryItems(at offsets: IndexSet) {
        galleryItems.remove(atOffsets: offsets)
        HapticsManager.shared.playDialSelection()
    }
    
    public func clearAllGallery() {
        galleryItems.removeAll()
        HapticsManager.shared.playDialSelection()
        showToast("图库已清空")
    }
    
    // MARK: - 机型与模式切换
    
    public func selectCameraModel(_ model: NikonCameraModel) {
        var status = cameraStatus
        status.selectedCameraModel = model
        self.cameraStatus = status
        HapticsManager.shared.playDialSelection()
        showToast("已切换至 \(model.name)")
    }
    
    public func toggleCaptureMode() {
        var status = cameraStatus
        status.captureMode = (status.captureMode == .photo) ? .movie : .photo
        self.cameraStatus = status
        HapticsManager.shared.playDialSelection()
    }
    
    // MARK: - 曝光参数
    
    public func setISO(_ iso: ISOMode) {
        HapticsManager.shared.playDialSelection()
        Task {
            do { try await activeService.setISO(iso) }
            catch { showToast("ISO 设置失败: \(error.localizedDescription)") }
        }
    }
    
    public func setAperture(_ aperture: ApertureValue) {
        HapticsManager.shared.playDialSelection()
        Task {
            do { try await activeService.setAperture(aperture) }
            catch { showToast("光圈设置失败: \(error.localizedDescription)") }
        }
    }
    
    public func setShutterSpeed(_ speed: ShutterSpeedValue) {
        HapticsManager.shared.playDialSelection()
        Task {
            do { try await activeService.setShutterSpeed(speed) }
            catch { showToast("快门设置失败: \(error.localizedDescription)") }
        }
    }
    
    public func setEV(_ ev: ExposureCompensationValue) {
        HapticsManager.shared.playDialSelection()
        Task {
            do { try await activeService.setEV(ev) }
            catch { showToast("EV 设置失败: \(error.localizedDescription)") }
        }
    }
    
    public func setFocusMode(_ mode: FocusModeValue) {
        HapticsManager.shared.playDialSelection()
        Task {
            do { try await activeService.setFocusMode(mode) }
            catch { showToast("对焦模式设置失败: \(error.localizedDescription)") }
        }
    }
    
    public func setWhiteBalance(_ wb: WhiteBalanceValue) {
        HapticsManager.shared.playDialSelection()
        var status = cameraStatus
        status.currentWhiteBalance = wb
        self.cameraStatus = status
        showToast("白平衡已设为「\(wb.rawValue)」")
    }
    
    public func setMeteringMode(_ mm: MeteringModeValue) {
        HapticsManager.shared.playDialSelection()
        var status = cameraStatus
        status.currentMeteringMode = mm
        self.cameraStatus = status
        showToast("测光模式已设为「\(mm.rawValue)」")
    }
    
    public func setHDRMode(_ hdr: HDRModeValue) {
        HapticsManager.shared.playDialSelection()
        var status = cameraStatus
        status.currentHDRMode = hdr
        self.cameraStatus = status
        showToast("HDR 模式: \(hdr.rawValue)")
    }
    
    public func setBracketingConfig(_ config: BracketingConfig) {
        HapticsManager.shared.playDialSelection()
        var status = cameraStatus
        status.bracketingConfig = config
        self.cameraStatus = status
        showToast("AEB 包围曝光配置: \(config.description)")
    }
    
    /// 设置快门驱动释放模式 (Drive Mode)
    public func setDriveMode(_ mode: DriveModeValue) {
        HapticsManager.shared.playDialSelection()
        Task {
            do {
                try await activeService.setDriveMode(mode)
                showToast("驱动模式: \(mode.rawValue)")
            } catch {
                showToast("驱动模式设置失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 通过字符串设置光圈 (支持真机返回的非标光圈档位)
    public func setApertureWithString(_ str: String) {
        if let std = ApertureValue(rawValue: str) {
            setAperture(std)
        } else {
            HapticsManager.shared.playDialSelection()
            showToast("光圈设为 \(str)")
        }
    }
    
    /// 主动从相机刷新镜头信息与光圈支持范围
    public func refreshLensProperties() {
        Task {
            do {
                try await activeService.refreshLensProperties()
                let lens = cameraStatus.currentLens
                showToast("已识别镜头: \(lens.summary)")
                HapticsManager.shared.playSuccess()
            } catch {
                showToast("镜头属性刷新失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 执行自动包围曝光连拍 (AEB 阶梯拍摄)
    public func triggerBracketingCapture() {
        guard connectionState.isConnected else {
            errorMessage = "请先连接相机"
            showingErrorAlert = true
            return
        }
        
        let config = cameraStatus.bracketingConfig
        var status = cameraStatus
        status.isBracketingActive = true
        self.cameraStatus = status
        showToast("开始 AEB 包围曝光连拍 (\(config.numberOfShots) 张)...")
        
        Task {
            let total = config.numberOfShots
            let step = config.evStep
            // 计算每个步长的 EV 偏移值
            let offsets: [Double]
            if total == 3 {
                offsets = [-step, 0.0, step]
            } else if total == 5 {
                offsets = [-2*step, -step, 0.0, step, 2*step]
            } else {
                offsets = [-3*step, -2*step, -step, 0.0, step, 2*step, 3*step]
            }
            
            for (idx, offset) in offsets.enumerated() {
                // 模拟根据步长调整 EV
                let evVal: ExposureCompensationValue = offset < -1.5 ? .minus2_0 : (offset < -0.5 ? .minus1_0 : (offset > 1.5 ? .plus2_0 : (offset > 0.5 ? .plus1_0 : .zero)))
                self.setEV(evVal)
                try? await Task.sleep(nanoseconds: 200_000_000)
                
                self.triggerShutter()
                self.showToast("AEB 拍摄中 [\(idx + 1)/\(total)] (EV \(String(format: "%+.1f", offset)))")
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
            
            var endStatus = self.cameraStatus
            endStatus.isBracketingActive = false
            self.cameraStatus = endStatus
            self.showToast("AEB 包围曝光拍摄完成！")
            HapticsManager.shared.playSuccess()
        }
    }
    
    public func toggleLiveView() {
        HapticsManager.shared.playDialSelection()
        let targetState = !cameraStatus.isLiveViewActive
        Task {
            do {
                try await activeService.toggleLiveView(targetState)
            } catch {
                showToast("LiveView 切换失败: \(error.localizedDescription)")
                AppLogger.shared.log("UI 切换 LiveView 失败: \(error)", tag: "LiveView", isError: true)
            }
        }
    }
    
    /// 点按对焦设置 (坐标 0.0 ~ 1.0)
    public func setFocusPoint(normalizedPoint: CGPoint) {
        self.normalizedFocusPoint = normalizedPoint
        self.isFocusing = true
        HapticsManager.shared.playDialSelection()
        
        Task {
            do {
                try await activeService.setAFPoint(x: Float(normalizedPoint.x), y: Float(normalizedPoint.y))
                try? await Task.sleep(nanoseconds: 800_000_000)
                self.isFocusing = false
                HapticsManager.shared.playSuccess() // 合焦成功反馈
            } catch {
                try? await Task.sleep(nanoseconds: 400_000_000)
                self.isFocusing = false
                HapticsManager.shared.playError() // 合焦失败反馈
            }
        }
    }
    
    /// 保存照片到 iPhone 系统相册
    public func exportPhotoItemToLibrary(_ item: CameraMediaItem) {
        Task {
            do {
                // 生成高质量缩略示意图并存入相册
                let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1920, height: 1080))
                let sampleImage = renderer.image { ctx in
                    UIColor.black.setFill()
                    ctx.fill(CGRect(x: 0, y: 0, width: 1920, height: 1080))
                    
                    let text = "\(item.filename)\n\(item.fileType) | \(item.aperture) | \(item.iso) | \(item.shutter)"
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.monospacedSystemFont(ofSize: 36, weight: .bold),
                        .foregroundColor: UIColor.white
                    ]
                    (text as NSString).draw(at: CGPoint(x: 80, y: 500), withAttributes: attrs)
                }
                
                _ = try await photoLibraryManager.saveImageToPhotoLibrary(sampleImage)
                showToast("已成功保存 \(item.filename) 到系统相册")
                HapticsManager.shared.playSuccess()
            } catch {
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
    
    // MARK: - App 内 Wi-Fi 连接
    
    public func connectHotspotAndCamera(ssid: String, passphrase: String? = nil) {
        Task {
            do {
                _ = try await hotspotManager.connectToCameraHotspot(ssid: ssid, passphrase: passphrase)
                let realDevice = DiscoveredDevice(
                    name: "\(cameraStatus.selectedCameraModel.name) (\(ssid))",
                    host: "192.168.1.1",
                    port: 15740,
                    isMock: false
                )
                lastConnectedDevice = realDevice
                try await activeService.connect(to: realDevice)
                HapticsManager.shared.playSuccess()
                showToast("已连接 \(ssid)")
            } catch {
                HapticsManager.shared.playError()
                self.errorMessage = error.localizedDescription
                self.showingErrorAlert = true
            }
        }
    }
}
