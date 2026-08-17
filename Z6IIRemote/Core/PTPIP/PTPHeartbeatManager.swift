import Foundation

/// PTP 相机防休眠定时心跳保活管理器 (PTPHeartbeatManager)
/// 尼康无反/单反相机在无任何指令通信 30 秒后会自动熄屏或待机断开。
/// 心跳引擎在连线期间每隔 15 秒发送轻量级的状态查询，保持相机持续唤醒。
@MainActor
public class PTPHeartbeatManager {
    private var heartbeatTimer: Timer?
    private weak var session: PTPIPSession?
    
    public init() {}
    
    /// 启动心跳定时器
    public func start(session: PTPIPSession) {
        self.session = session
        stop()
        
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, let session = self.session, session.isConnected else {
                    self?.stop()
                    return
                }
                // 发送轻量级的 DevicePropDesc 询问 (0x1014) 或 Ping (0x9207 / 0x1001)
                try? await session.sendOperation(opCode: .getDeviceInfo)
            }
        }
    }
    
    /// 停止心跳定时器
    public func stop() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
    }
}
