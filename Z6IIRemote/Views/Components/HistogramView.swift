import SwiftUI

/// 动态 RGB / 亮度直方图绘制组件 (HistogramView)
struct HistogramView: View {
    public var data: HistogramData = HistogramData()
    
    private var redValues: [CGFloat] { data.redValues }
    private var greenValues: [CGFloat] { data.greenValues }
    private var blueValues: [CGFloat] { data.blueValues }
    private var luminanceValues: [CGFloat] { data.luminanceValues }
    
    var body: some View {
        ZStack {
            // 背景与半透明遮罩
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.black.opacity(0.65))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.gray.opacity(0.4), lineWidth: 0.8)
                )
            
            VStack(spacing: 0) {
                HStack {
                    Text("RGB Histogram")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.top, 4)
                
                GeometryReader { geo in
                    ZStack {
                        // 1. Red 波形
                        histogramPath(values: redValues, in: geo.size)
                            .fill(LinearGradient(gradient: Gradient(colors: [Color.red.opacity(0.6), Color.clear]), startPoint: .top, endPoint: .bottom))
                        
                        // 2. Green 波形
                        histogramPath(values: greenValues, in: geo.size)
                            .fill(LinearGradient(gradient: Gradient(colors: [Color.green.opacity(0.5), Color.clear]), startPoint: .top, endPoint: .bottom))
                        
                        // 3. Blue 波形
                        histogramPath(values: blueValues, in: geo.size)
                            .fill(LinearGradient(gradient: Gradient(colors: [Color.blue.opacity(0.5), Color.clear]), startPoint: .top, endPoint: .bottom))
                        
                        // 4. 亮度白色折线
                        histogramLinePath(values: luminanceValues, in: geo.size)
                            .stroke(Color.white.opacity(0.9), lineWidth: 1.2)
                    }
                }
                .padding(4)
            }
        }
        .frame(width: 140, height: 80)
    }
    
    private func histogramPath(values: [CGFloat], in size: CGSize) -> Path {
        var path = Path()
        guard !values.isEmpty else { return path }
        
        let stepX = size.width / CGFloat(values.count - 1)
        path.move(to: CGPoint(x: 0, y: size.height))
        
        for i in 0..<values.count {
            let x = CGFloat(i) * stepX
            let val = min(max(values[i], 0), 1)
            let y = size.height * (1.0 - val)
            path.addLine(to: CGPoint(x: x, y: y))
        }
        
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }
    
    private func histogramLinePath(values: [CGFloat], in size: CGSize) -> Path {
        var path = Path()
        guard !values.isEmpty else { return path }
        let stepX = size.width / CGFloat(values.count - 1)
        
        for i in 0..<values.count {
            let x = CGFloat(i) * stepX
            let val = min(max(values[i], 0), 1)
            let y = size.height * (1.0 - val)
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }
}
