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
        guard payloadData.count > 32 else { return }
        
        decodeQueue.async { [weak self] in
            guard let self = self else { return }
            
            // 1. 方案 A：直接就是标准 JPEG (0xFF 0xD8 开头)
            if payloadData.count >= 2 && payloadData[payloadData.startIndex] == 0xFF && payloadData[payloadData.startIndex + 1] == 0xD8 {
                if let image = UIImage(data: payloadData) {
                    DispatchQueue.main.async {
                        self.currentFrame = image
                        self.updateFPS()
                    }
                    return
                }
            }
            
            // 2. 方案 B：尼康前导头元数据 (对焦框/曝光/缩放等)，扫描 JPEG 魔数 0xFF 0xD8 (SOI)
            let total = payloadData.count
            var jpegStartIndex: Int? = nil
            let searchLimit = min(total - 1, 8192)
            
            let start = payloadData.startIndex
            for i in 0..<searchLimit {
                if payloadData[start + i] == 0xFF && payloadData[start + i + 1] == 0xD8 {
                    jpegStartIndex = start + i
                    break
                }
            }
            
            if let jpegStart = jpegStartIndex {
                // 如果能找到 0xFF 0xD9 (EOI 结束符)，精确定位 JPEG 边界；否则取至末尾
                var jpegEnd = payloadData.endIndex
                for j in stride(from: payloadData.endIndex - 2, through: jpegStart, by: -1) {
                    if payloadData[j] == 0xFF && payloadData[j + 1] == 0xD9 {
                        jpegEnd = j + 2
                        break
                    }
                }
                
                let jpegData = payloadData.subdata(in: jpegStart..<jpegEnd)
                if let image = UIImage(data: jpegData) {
                    DispatchQueue.main.async {
                        self.currentFrame = image
                        self.updateFPS()
                    }
                } else {
                    AppLogger.shared.log("UIImage 解码 JPEG 失败 (字节数 \(jpegData.count))", tag: "LiveView", isError: true)
                }
            } else {
                AppLogger.shared.log("LiveView 报文中未找到 0xFF 0xD8 (总字节数 \(total))", tag: "LiveView", isError: true)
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
