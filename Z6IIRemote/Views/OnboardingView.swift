import SwiftUI

/// 首次启动引导页
struct OnboardingView: View {
    @Binding var hasCompletedOnboarding: Bool
    @State private var currentPage: Int = 0
    
    private let pages: [(icon: String, title: String, desc: String)] = [
        ("camera.aperture", "尼康极控 Pro", "支持尼康全系 Z/D 系列相机的\n专业无线遥控应用"),
        ("wifi.circle.fill", "App 内一键连接", "无需退出 App，直接弹出系统 Wi-Fi 对话框\n即刻连接相机热点"),
        ("slider.horizontal.3", "专业曝光控制", "ISO · 光圈 · 快门 · EV · 对焦模式\n内置人像/风光/夜景等一键预设"),
        ("timer", "延时摄影", "内置 Intervalometer 定时器\n轻松拍摄星空与延时风光")
    ]
    
    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $currentPage) {
                ForEach(0..<pages.count, id: \.self) { index in
                    VStack(spacing: 24) {
                        Spacer()
                        
                        Image(systemName: pages[index].icon)
                            .font(.system(size: 72))
                            .foregroundStyle(.blue)
                            .symbolEffect(.pulse)
                        
                        Text(pages[index].title)
                            .font(.title)
                            .fontWeight(.bold)
                        
                        Text(pages[index].desc)
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                        
                        Spacer()
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            
            Button {
                if currentPage < pages.count - 1 {
                    withAnimation { currentPage += 1 }
                } else {
                    hasCompletedOnboarding = true
                }
            } label: {
                Text(currentPage < pages.count - 1 ? "继续" : "开始使用")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(14)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
            
            if currentPage < pages.count - 1 {
                Button("跳过") {
                    hasCompletedOnboarding = true
                }
                .font(.subheadline)
                .foregroundColor(.secondary)
                .padding(.bottom, 16)
            }
        }
    }
}
