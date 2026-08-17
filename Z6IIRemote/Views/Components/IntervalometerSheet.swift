import SwiftUI

/// 延时摄影与定时连拍控制器 (IntervalometerSheet)
struct IntervalometerSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    @State private var intervalSeconds: Int = 3
    @State private var totalShots: Int = 60
    @State private var delaySeconds: Int = 2
    @State private var isTimerActive: Bool = false
    @State private var currentShotCount: Int = 0
    
    var onTriggerShutter: () -> Void
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("延时摄影参数配置")) {
                    Stepper("拍摄间隔: \(intervalSeconds) 秒", value: $intervalSeconds, in: 1...60)
                    Stepper("目标拍摄张数: \(totalShots) 张", value: $totalShots, in: 5...999)
                    Stepper("倒计时开始: \(delaySeconds) 秒", value: $delaySeconds, in: 0...10)
                }
                
                Section(header: Text("任务预计算")) {
                    HStack {
                        Text("预计拍摄时长")
                        Spacer()
                        Text("\(estimatedDurationString)")
                            .foregroundColor(.secondary)
                    }
                }
                
                Section {
                    if isTimerActive {
                        VStack(spacing: 8) {
                            Text("延时连拍进行中... (\(currentShotCount) / \(totalShots))")
                                .font(.headline)
                                .foregroundColor(.blue)
                            
                            ProgressView(value: Double(currentShotCount), total: Double(totalShots))
                            
                            Button("停止延时任务", role: .destructive) {
                                isTimerActive = false
                            }
                            .buttonStyle(.borderedProminent)
                            .padding(.top, 8)
                        }
                        .padding(.vertical, 4)
                    } else {
                        Button("开启延时定时拍摄") {
                            startIntervalometerTask()
                        }
                        .foregroundColor(.blue)
                        .font(.headline)
                    }
                }
            }
            .navigationTitle("延时摄影 Intervalometer")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
    
    private var estimatedDurationString: String {
        let totalSeconds = intervalSeconds * totalShots + delaySeconds
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return "\(minutes) 分 \(seconds) 秒"
    }
    
    private func startIntervalometerTask() {
        isTimerActive = true
        currentShotCount = 0
        
        Task {
            if delaySeconds > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delaySeconds) * 1_000_000_000)
            }
            
            for i in 1...totalShots {
                guard isTimerActive else { break }
                currentShotCount = i
                onTriggerShutter()
                try? await Task.sleep(nanoseconds: UInt64(intervalSeconds) * 1_000_000_000)
            }
            
            isTimerActive = false
        }
    }
}
