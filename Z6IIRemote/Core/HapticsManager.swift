import Foundation
import UIKit

/// 触感微震反馈管理器 (HapticsManager)
@MainActor
public class HapticsManager {
    public static let shared = HapticsManager()
    
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let impactFeedbackLight = UIImpactFeedbackGenerator(style: .light)
    private let impactFeedbackMedium = UIImpactFeedbackGenerator(style: .medium)
    private let notificationFeedback = UINotificationFeedbackGenerator()
    
    private init() {
        selectionFeedback.prepare()
        impactFeedbackLight.prepare()
        impactFeedbackMedium.prepare()
    }
    
    /// 滑动轮盘切换参数时的精细微震 (如机械齿轮感)
    public func playDialSelection() {
        selectionFeedback.selectionChanged()
    }
    
    /// 快门触发按压触感
    public func playShutterImpact() {
        impactFeedbackMedium.impactOccurred()
    }
    
    /// 轻度碰撞反馈 (断开、切换等)
    public func playImpact() {
        impactFeedbackLight.impactOccurred()
    }
    
    /// 成功通知提示
    public func playSuccess() {
        notificationFeedback.notificationOccurred(.success)
    }
    
    /// 警告/失败提示
    public func playError() {
        notificationFeedback.notificationOccurred(.error)
    }
}
