import Foundation
import UIKit
import Combine

/// 尼康 LiveView 图像流解码与帧缓冲器 (LiveViewStreamDecoder)
/// 负责解析尼康相机 0x9202 (nikonGetLiveViewImage) 返回的二进制数据包，
/// 自动剥离前导元数据 Header，提取并高效渲染 JPEG 图片帧 (0xFFD8...0xFFD9)
public class LiveViewStreamDecoder: ObservableObject {
    @Published public private(set) var currentFrame: UIImage? = nil
    @Published public private(set) var frameRate: Int = 0
    
    private var frameCount: Int = 0
    private var lastFpsCalculationTime = Date()
    private let decodeQueue = DispatchQueue(label: "com.yaobig.dayao.liveview.decode", qos: .userInteractive)
    
    public init() {}
    
    /// 从 PTP Payload 数据包中剥离并解码 JPEG 图像
    public func decodeFrame(from payloadData: Data) {
        guard payloadData.count > 64 else { return }
        
        decodeQueue.async { [weak self] in
            guard let self = self else { return }
            
            // 方案 1：如果数据本身就是标准 JPEG 格式 (以 0xFF 0xD8 开头)，直接解码
            if payloadData[0] == 0xFF && payloadData[1] == 0xD8 {
                if let image = UIImage(data: payloadData) {
                    DispatchQueue.main.async {
                        self.currentFrame = image
                        self.updateFPS()
                    }
                    return
                }
            }
            
            // 方案 2：尼康带头元数据结构 (前 64~512 字节为对焦与缩放数据)
            // 查找 JPEG 开始魔数 0xFF 0xD8 (SOI)
            var jpegStartIndex: Int? = nil
            let total = payloadData.count
            
            payloadData.withUnsafeBytes { ptr in
                guard let base = ptr.bindMemory(to: UInt8.self).baseAddress else { return }
                let searchLimit = min(1024, total - 1)
                for i in 0..<searchLimit {
                    if base[i] == 0xFF && base[i + 1] == 0xD8 {
                        jpegStartIndex = i
                        break
                    }
                }
            }
            
            if let start = jpegStartIndex {
                let jpegData = payloadData.subdata(in: start..<total)
                if let image = UIImage(data: jpegData) {
                    DispatchQueue.main.async {
                        self.currentFrame = image
                        self.updateFPS()
                    }
                }
            }
        }
    }
    
    /// 清除当前帧
    public func reset() {
        DispatchQueue.main.async {
            self.currentFrame = nil
            self.frameRate = 0
        }
    }
    
    private func updateFPS() {
        frameCount += 1
        let now = Date()
        let interval = now.timeIntervalSince(lastFpsCalculationTime)
        if interval >= 1.0 {
            frameRate = Int(Double(frameCount) / interval)
            frameCount = 0
            lastFpsCalculationTime = now
        }
    }
}
