import Foundation
import UIKit
import Combine

/// 尼康 LiveView 图像流解码与帧缓冲器 (LiveViewStreamDecoder)
/// 负责解析尼康相机 0x9202 (nikonGetLiveViewImage) 返回的二进制数据包，
/// 自动剥离前导元数据 Header，提取完整的 JPEG 图片帧 (0xFFD8...0xFFD9)
public class LiveViewStreamDecoder: ObservableObject {
    @Published public private(set) var currentFrame: UIImage? = nil
    @Published public private(set) var frameRate: Int = 0
    
    private var frameCount: Int = 0
    private var lastFpsCalculationTime = Date()
    private let decodeQueue = DispatchQueue(label: "com.yaobig.dayao.liveview.decode", qos: .userInteractive)
    
    public init() {}
    
    /// 从 PTP Payload 数据包中剥离并解码 JPEG 图像
    public func decodeFrame(from payloadData: Data) {
        guard payloadData.count > 384 else { return }
        
        decodeQueue.async { [weak self] in
            guard let self = self else { return }
            
            // 尼康 LiveView 数据结构：
            // 前 128~384 字节为对焦框、缩放比例等元数据，紧随其后为标准的 JPEG 二进制数据
            // 我们通过定位 JPEG 头部魔数 0xFF 0xD8 与尾部魔数 0xFF 0xD9 进行安全切片
            var jpegStartIndex: Int? = nil
            var jpegEndIndex: Int? = nil
            
            payloadData.withUnsafeBytes { ptr in
                guard let base = ptr.bindMemory(to: UInt8.self).baseAddress else { return }
                let total = payloadData.count
                
                // 1. 查找 0xFF 0xD8 (SOI)
                for i in 0..<(min(512, total - 1)) {
                    if base[i] == 0xFF && base[i + 1] == 0xD8 {
                        jpegStartIndex = i
                        break
                    }
                }
                
                // 2. 查找 0xFF 0xD9 (EOI)
                if jpegStartIndex != nil {
                    for i in stride(from: total - 2, through: total - 256, by: -1) {
                        if base[i] == 0xFF && base[i + 1] == 0xD9 {
                            jpegEndIndex = i + 2
                            break
                        }
                    }
                }
            }
            
            if let start = jpegStartIndex {
                let end = jpegEndIndex ?? payloadData.count
                if end > start {
                    let jpegData = payloadData.subdata(in: start..<end)
                    if let image = UIImage(data: jpegData) {
                        DispatchQueue.main.async {
                            self.currentFrame = image
                            self.updateFPS()
                        }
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
