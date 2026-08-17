import Foundation
import Combine
import UIKit

/// 统一日志模型
public struct LogEntry: Identifiable {
    public let id = UUID()
    public let timestamp: Date
    public let tag: String
    public let message: String
    public let isError: Bool
    
    public var formattedTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter.string(from: timestamp)
    }
}

/// App 内置实时日志引擎 (AppLogger)
/// 捕获全链路 PTP 握手、LiveView 流拉取、SD 卡回放等实时数据，支持 UI 实时滚动与一键导出
public class AppLogger: ObservableObject {
    public static let shared = AppLogger()
    
    @Published public private(set) var logs: [LogEntry] = []
    private let queue = DispatchQueue(label: "com.yaobig.dayao.logger", qos: .utility)
    private let maxLogCount = 500
    
    private init() {}
    
    public func log(_ message: String, tag: String = "PTP", isError: Bool = false) {
        let entry = LogEntry(timestamp: Date(), tag: tag, message: message, isError: isError)
        print("[\(entry.formattedTime)] [\(tag)] \(message)")
        
        DispatchQueue.main.async {
            self.logs.append(entry)
            if self.logs.count > self.maxLogCount {
                self.logs.removeFirst(self.logs.count - self.maxLogCount)
            }
        }
    }
    
    public func clear() {
        DispatchQueue.main.async {
            self.logs.removeAll()
        }
    }
    
    public func exportLogs() -> String {
        return logs.map { "[\($0.formattedTime)] [\($0.tag)] \($0.message)" }.joined(separator: "\n")
    }
}
