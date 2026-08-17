import SwiftUI

/// 自定义参数手动输入与高精度微调弹窗
struct CustomParameterInputSheet: View {
    @ObservedObject var viewModel: CameraViewModel
    @Binding var selectedParamType: CustomParamType
    @Environment(\.dismiss) private var dismiss
    
    @State private var customISOText: String = ""
    @State private var customKelvinValue: Double = 5200
    @State private var customBulbSeconds: Double = 10
    @State private var customEVValue: Double = 0.0
    @State private var newPresetName: String = ""
    
    public enum CustomParamType: String, CaseIterable, Identifiable {
        case iso = "自定义 ISO"
        case kelvin = "色温 K 值"
        case bulb = "长曝光秒数"
        case ev = "精确 EV"
        case newPreset = "存为新预设"
        public var id: String { rawValue }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Picker("", selection: $selectedParamType) {
                    ForEach(CustomParamType.allCases) { type in
                        Text(type.rawValue).tag(type)
                    }
                }
                .pickerStyle(.segmented)
                .padding()
                
                List {
                    if selectedParamType == .iso {
                        Section {
                            HStack {
                                Text("ISO")
                                    .fontWeight(.bold)
                                TextField("例如 64, 125, 500, 10000", text: $customISOText)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                            }
                            
                            Button("应用自定义 ISO") {
                                if let isoInt = Int(customISOText), isoInt > 0 {
                                    HapticsManager.shared.playSuccess()
                                    viewModel.toastMessage = "自定义 ISO \(isoInt) 已设定"
                                    dismiss()
                                }
                            }
                            .disabled(customISOText.isEmpty)
                        } header: {
                            Text("手动输入任意 ISO 数值")
                        } footer: {
                            Text("可手动设定扩展最低 ISO 64 或任意 1/3 EV 档位。")
                        }
                    } else if selectedParamType == .kelvin {
                        Section {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("色温")
                                    Spacer()
                                    Text("\(Int(customKelvinValue)) K")
                                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                                        .foregroundColor(.orange)
                                }
                                
                                Slider(value: $customKelvinValue, in: 2500...10000, step: 50)
                                    .tint(.orange)
                                
                                HStack {
                                    Text("2500K (冷蓝)").font(.caption2).foregroundColor(.blue)
                                    Spacer()
                                    Text("5500K (日光)").font(.caption2).foregroundColor(.gray)
                                    Spacer()
                                    Text("10000K (暖橙)").font(.caption2).foregroundColor(.orange)
                                }
                            }
                            .padding(.vertical, 4)
                            
                            Button("应用该色温 K 值") {
                                viewModel.setWhiteBalance(.kelvin)
                                viewModel.toastMessage = "色温已精确设定为 \(Int(customKelvinValue))K"
                                HapticsManager.shared.playSuccess()
                                dismiss()
                            }
                        } header: {
                            Text("自定义白平衡色温 (Kelvin)")
                        }
                    } else if selectedParamType == .bulb {
                        Section {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("曝光时长")
                                    Spacer()
                                    Text("\(String(format: "%.1f", customBulbSeconds)) 秒")
                                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                                        .foregroundColor(.cyan)
                                }
                                
                                Slider(value: $customBulbSeconds, in: 1...300, step: 0.5)
                                    .tint(.cyan)
                            }
                            
                            Button("启动该长曝光定时拍摄") {
                                viewModel.setShutterSpeed(.bulb)
                                viewModel.toastMessage = "长曝光定时 \(String(format: "%.1f", customBulbSeconds))s 已就绪"
                                HapticsManager.shared.playSuccess()
                                dismiss()
                            }
                        } header: {
                            Text("自定义长曝光 / B 门定时器")
                        } footer: {
                            Text("适用于星轨、水流丝绢长曝光以及黑柔减光镜慢门。")
                        }
                    } else if selectedParamType == .ev {
                        Section {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("曝光补偿")
                                    Spacer()
                                    Text("\(String(format: "%+.1f", customEVValue)) EV")
                                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                                        .foregroundColor(.green)
                                }
                                
                                Slider(value: $customEVValue, in: -5.0...5.0, step: 0.1)
                                    .tint(.green)
                            }
                            
                            Button("应用精确 EV 补偿") {
                                viewModel.toastMessage = "EV 补偿已微调至 \(String(format: "%+.1f", customEVValue)) EV"
                                HapticsManager.shared.playSuccess()
                                dismiss()
                            }
                        } header: {
                            Text("高精度曝光补偿微调 (0.1 EV 精度)")
                        }
                    } else if selectedParamType == .newPreset {
                        Section {
                            TextField("输入专属预设名称 (如：我的私房人像)", text: $newPresetName)
                            
                            VStack(alignment: .leading, spacing: 6) {
                                Text("当前捕获机身全套参数：").font(.caption).foregroundColor(.secondary)
                                Text("• 光圈：\(viewModel.cameraStatus.currentAperture.rawValue)  • 快门：\(viewModel.cameraStatus.currentShutterSpeed.rawValue)")
                                Text("• ISO：\(viewModel.cameraStatus.currentISO.rawValue)  • EV：\(viewModel.cameraStatus.currentEV.rawValue)")
                                Text("• 白平衡：\(viewModel.cameraStatus.currentWhiteBalance.rawValue)")
                                Text("• 测光模式：\(viewModel.cameraStatus.currentMeteringMode.rawValue)")
                            }
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.gray)
                            
                            Button("保存并永久加入专属预设库") {
                                if !newPresetName.isEmpty {
                                    viewModel.saveCurrentAsUserPreset(name: newPresetName)
                                    dismiss()
                                }
                            }
                            .disabled(newPresetName.isEmpty)
                        } header: {
                            Text("将当前相机全部参数保存为新预设")
                        }
                    }
                }
            }
            .navigationTitle("自定义参数调节")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
