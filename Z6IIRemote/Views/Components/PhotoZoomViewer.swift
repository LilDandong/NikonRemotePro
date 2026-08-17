import SwiftUI

/// 沉浸式全屏照片查看与双指放大验焦视图 (Pinch-to-Zoom Inspector)
struct PhotoZoomViewer: View {
    let item: CameraMediaItem
    @Environment(\.dismiss) private var dismiss
    
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var showExifHUD: Bool = true
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            // 图像与双指放大缩放区域
            GeometryReader { geo in
                ZStack {
                    if let thumb = item.thumbnail {
                        Image(uiImage: thumb)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: geo.size.width, maxHeight: geo.size.height)
                    } else {
                        VStack(spacing: 16) {
                            Image(systemName: item.fileType.contains("RAW") ? "camera.aperture" : "photo.fill")
                                .font(.system(size: 80))
                                .foregroundColor(.white.opacity(0.2))
                            Text(item.filename)
                                .font(.system(size: 20, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                        }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .scaleEffect(scale)
                .offset(offset)
                .gesture(
                    MagnificationGesture()
                        .onChanged { val in
                            let delta = val / lastScale
                            lastScale = val
                            scale = min(max(scale * delta, 1.0), 5.0)
                        }
                        .onEnded { _ in
                            lastScale = 1.0
                            if scale < 1.0 {
                                withAnimation(.spring()) {
                                    scale = 1.0
                                    offset = .zero
                                }
                            }
                        }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { val in
                            if scale > 1.0 {
                                offset = CGSize(
                                    width: lastOffset.width + val.translation.width,
                                    height: lastOffset.height + val.translation.height
                                )
                            }
                        }
                        .onEnded { _ in
                            lastOffset = offset
                        }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring()) {
                        if scale > 1.5 {
                            scale = 1.0
                            offset = .zero
                            lastOffset = .zero
                        } else {
                            scale = 2.5 // 双击快速 100% 放大验焦
                            HapticsManager.shared.playDialSelection()
                        }
                    }
                }
                .onTapGesture(count: 1) {
                    withAnimation { showExifHUD.toggle() }
                }
            }
            
            // 顶部悬浮控制栏
            if showExifHUD {
                VStack {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title)
                                .foregroundColor(.white.opacity(0.8))
                        }
                        
                        Spacer()
                        
                        Text("\(Int(scale * 100))%")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.2))
                            .cornerRadius(6)
                            .foregroundColor(.white)
                    }
                    .padding()
                    
                    Spacer()
                    
                    // 底部 Exif 参数胶囊
                    HStack(spacing: 14) {
                        Label(item.aperture, systemImage: "camera.aperture").foregroundColor(.orange)
                        Label(item.shutter, systemImage: "timer").foregroundColor(.cyan)
                        Label(item.iso, systemImage: "speedometer").foregroundColor(.yellow)
                        Label(item.fileSize, systemImage: "internaldrive").foregroundColor(.green)
                    }
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial)
                    .cornerRadius(20)
                    .padding(.bottom, 24)
                }
                .transition(.opacity)
            }
        }
    }
}
