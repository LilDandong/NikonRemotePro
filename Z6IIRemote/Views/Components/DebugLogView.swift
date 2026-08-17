import SwiftUI

/// 实时调试日志控制台 (DebugLogView)
public struct DebugLogView: View {
    @ObservedObject private var logger = AppLogger.shared
    @State private var filterTag: String = "全部"
    @State private var autoScroll: Bool = true
    @State private var copiedToast: Bool = false
    
    private let tags = ["全部", "PTP", "LiveView", "SD Card", "Network"]
    
    public init() {}
    
    private var filteredLogs: [LogEntry] {
        if filterTag == "全部" {
            return logger.logs
        }
        return logger.logs.filter { $0.tag == filterTag }
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // 筛选工具栏
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tags, id: \.self) { tag in
                        Button {
                            filterTag = tag
                        } label: {
                            Text(tag)
                                .font(.system(size: 12, weight: filterTag == tag ? .bold : .regular))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(filterTag == tag ? Color.cyan : Color(white: 0.15))
                                .foregroundColor(filterTag == tag ? .black : .white)
                                .cornerRadius(8)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .background(Color(white: 0.08))
            
            // 日志流列表
            ScrollViewReader { scrollProxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(filteredLogs) { entry in
                            HStack(alignment: .top, spacing: 6) {
                                Text(entry.formattedTime)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.gray)
                                
                                Text("[\(entry.tag)]")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(entry.isError ? .red : tagColor(for: entry.tag))
                                
                                Text(entry.message)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(entry.isError ? .red : .white.opacity(0.9))
                                    .textSelection(.enabled)
                            }
                            .id(entry.id)
                            .padding(.horizontal, 12)
                        }
                    }
                    .padding(.vertical, 8)
                }
                .background(Color.black)
                .onChange(of: logger.logs.count) { _ in
                    if autoScroll, let last = filteredLogs.last {
                        withAnimation {
                            scrollProxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            
            // 底部操作栏
            HStack {
                Button {
                    logger.clear()
                } label: {
                    Label("清空", systemImage: "trash")
                        .font(.system(size: 13))
                        .foregroundColor(.red)
                }
                
                Spacer()
                
                Toggle(isOn: $autoScroll) {
                    Text("自动滚动")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                .toggleStyle(SwitchToggleStyle(tint: .cyan))
                .fixedSize()
                
                Spacer()
                
                Button {
                    UIPasteboard.general.string = logger.exportLogs()
                    copiedToast = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        copiedToast = false
                    }
                } label: {
                    Label(copiedToast ? "已复制" : "复制全部", systemImage: copiedToast ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.cyan)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(white: 0.08))
        }
        .navigationTitle("实时调试日志 (\(filteredLogs.count))")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private func tagColor(for tag: String) -> Color {
        switch tag {
        case "LiveView": return .green
        case "SD Card": return .orange
        case "Network": return .blue
        default: return .cyan
        }
    }
}
