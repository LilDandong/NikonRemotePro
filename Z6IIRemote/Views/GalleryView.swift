import SwiftUI

/// 媒体照片实体
public struct CameraMediaItem: Identifiable, Hashable {
    public let id = UUID()
    public var handle: UInt32 = 0
    public let filename: String
    public let fileType: String
    public let aperture: String
    public let iso: String
    public let shutter: String
    public let fileSize: String
    public let captureDate: Date
    public var thumbnail: UIImage? = nil
    
    public var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd HH:mm:ss"
        return formatter.string(from: captureDate)
    }
}

/// 媒体库与相册视图 (GalleryView) — 支持删除照片
struct GalleryView: View {
    @ObservedObject var viewModel: CameraViewModel
    @State private var selectedItem: CameraMediaItem? = nil
    @State private var showingDeleteConfirm: Bool = false
    @State private var itemToDelete: CameraMediaItem? = nil
    @State private var isEditMode: Bool = false
    @State private var selectedItems: Set<UUID> = []
    @State private var zoomingItem: CameraMediaItem? = nil
    @State private var showBatchDeleteConfirm: Bool = false
    
    private let columns = [GridItem(.adaptive(minimum: 105, maximum: 150))]
    
    var body: some View {
        NavigationView {
            Group {
                if viewModel.galleryItems.isEmpty {
                    emptyStateView
                } else {
                    galleryGridView
                }
            }
            .navigationTitle("媒体库")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if !viewModel.galleryItems.isEmpty {
                        Button(isEditMode ? "完成" : "选择") {
                            withAnimation {
                                isEditMode.toggle()
                                if !isEditMode { selectedItems.removeAll() }
                            }
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if isEditMode {
                        Button {
                            if selectedItems.count == viewModel.galleryItems.count {
                                selectedItems.removeAll()
                            } else {
                                selectedItems = Set(viewModel.galleryItems.map { $0.id })
                            }
                        } label: {
                            Text(selectedItems.count == viewModel.galleryItems.count ? "取消全选" : "全选")
                                .font(.caption)
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if isEditMode && !selectedItems.isEmpty {
                        Button(role: .destructive) {
                            showBatchDeleteConfirm = true
                        } label: {
                            Label("删除 (\(selectedItems.count))", systemImage: "trash")
                                .foregroundColor(.red)
                        }
                    } else {
                        Text("\(viewModel.galleryItems.count) 张")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .sheet(item: $selectedItem) { item in
                photoDetailSheet(item)
            }
            .fullScreenCover(item: $zoomingItem) { item in
                PhotoZoomViewer(item: item)
            }
            .alert("确认删除", isPresented: $showingDeleteConfirm, presenting: itemToDelete) { item in
                Button("删除", role: .destructive) {
                    viewModel.deleteGalleryItem(item)
                }
                Button("取消", role: .cancel) {}
            } message: { item in
                Text("确定要删除 \(item.filename) 吗？此操作不可撤销。")
            }
            .alert("批量删除确认", isPresented: $showBatchDeleteConfirm) {
                Button("删除 \(selectedItems.count) 张", role: .destructive) {
                    deleteSelectedItems()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("确定要删除选中的 \(selectedItems.count) 张照片吗？此操作不可撤销。")
            }
            .onAppear {
                if viewModel.connectionState.isConnected && viewModel.galleryItems.isEmpty {
                    Task {
                        await viewModel.fetchGalleryItemsFromCamera()
                    }
                }
            }
        }
    }
    
    // MARK: - 空状态
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 64))
                .foregroundStyle(.quaternary)
            Text("媒体库暂无内容")
                .font(.title3)
                .fontWeight(.medium)
                .foregroundColor(.secondary)
            Text("连接相机后点击下方按钮即可拉取 SD 卡中的照片")
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
            
            if viewModel.connectionState.isConnected {
                Button {
                    Task {
                        await viewModel.fetchGalleryItemsFromCamera()
                    }
                } label: {
                    Label("同步相机 SD 卡照片", systemImage: "arrow.triangle.2.circlepath")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                }
            }
        }
        .padding(40)
    }
    
    // MARK: - 网格视图
    private var galleryGridView: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 3) {
                ForEach(viewModel.galleryItems) { item in
                    thumbnailCell(item)
                }
            }
            .padding(2)
        }
        .refreshable {
            await viewModel.fetchGalleryItemsFromCamera()
        }
    }
    
    // MARK: - 缩略图单元格
    private func thumbnailCell(_ item: CameraMediaItem) -> some View {
        ZStack(alignment: .topTrailing) {
            ZStack(alignment: .bottomLeading) {
                Rectangle()
                    .fill(Color(UIColor.tertiarySystemBackground))
                    .aspectRatio(1, contentMode: .fit)
                
                if let thumb = item.thumbnail {
                    Image(uiImage: thumb)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                        .clipped()
                } else {
                    Image(systemName: item.fileType.contains("RAW") ? "camera.aperture" : "photo")
                        .font(.system(size: 28))
                        .foregroundColor(.white.opacity(0.5))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                
                // 文件类型标签
                Text(item.fileType.contains("RAW") ? "RAW" : "JPG")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(item.fileType.contains("RAW") ? Color.orange : Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(3)
                    .padding(4)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if isEditMode {
                    toggleSelection(item)
                } else {
                    selectedItem = item
                }
            }
            .onLongPressGesture {
                itemToDelete = item
                showingDeleteConfirm = true
            }
            
            // 编辑模式选中标记
            if isEditMode {
                Image(systemName: selectedItems.contains(item.id) ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundColor(selectedItems.contains(item.id) ? .blue : .white.opacity(0.7))
                    .shadow(radius: 2)
                    .padding(5)
            }
        }
        .overlay(
            isEditMode && selectedItems.contains(item.id)
                ? RoundedRectangle(cornerRadius: 0).stroke(Color.blue, lineWidth: 3)
                : nil
        )
    }
    
    // MARK: - 详情页
    private func photoDetailSheet(_ item: CameraMediaItem) -> some View {
        NavigationView {
            VStack(spacing: 0) {
                // 照片预览区域 (支持点击全屏放大验焦)
                Button {
                    zoomingItem = item
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        if let thumb = item.thumbnail {
                            Image(uiImage: thumb)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: .infinity, maxHeight: 300)
                                .background(Color.black)
                        } else {
                            ZStack {
                                Color.black
                                Image(systemName: item.fileType.contains("RAW") ? "camera.aperture" : "photo.fill")
                                    .font(.system(size: 72))
                                    .foregroundColor(.white.opacity(0.3))
                            }
                            .frame(height: 280)
                        }
                        
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                            Text("轻按全屏放大验焦")
                        }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial)
                        .cornerRadius(12)
                        .padding(12)
                        .foregroundColor(.cyan)
                    }
                }
                
                List {
                    Section("拍摄参数") {
                        infoRow(icon: "camera.aperture", label: "光圈", value: item.aperture)
                        infoRow(icon: "speedometer", label: "ISO", value: item.iso)
                        infoRow(icon: "timer", label: "快门速度", value: item.shutter)
                    }
                    
                    Section("文件信息") {
                        infoRow(icon: "doc", label: "文件名", value: item.filename)
                        infoRow(icon: "doc.badge.gearshape", label: "格式", value: item.fileType)
                        infoRow(icon: "internaldrive", label: "大小", value: item.fileSize)
                        infoRow(icon: "clock", label: "拍摄时间", value: item.formattedDate)
                    }
                    
                    Section {
                        Button {
                            viewModel.exportPhotoItemToLibrary(item)
                        } label: {
                            HStack {
                                Spacer()
                                Label("保存到手机系统相册", systemImage: "square.and.arrow.down")
                                    .fontWeight(.medium)
                                Spacer()
                            }
                        }
                        .foregroundColor(.blue)
                        
                        ShareLink(item: "\(item.filename)\n\(item.fileType) | \(item.aperture) | \(item.iso) | \(item.shutter)") {
                            HStack {
                                Spacer()
                                Label("系统分享 / AirDrop 隔空投送", systemImage: "square.and.arrow.up")
                                    .fontWeight(.medium)
                                Spacer()
                            }
                        }
                        .foregroundColor(.green)
                        
                        Button(role: .destructive) {
                            itemToDelete = item
                            selectedItem = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                showingDeleteConfirm = true
                            }
                        } label: {
                            HStack {
                                Spacer()
                                Label("删除照片", systemImage: "trash")
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle(item.filename)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { selectedItem = nil }
                }
            }
        }
    }
    
    private func infoRow(icon: String, label: String, value: String) -> some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.blue)
                .frame(width: 24)
            Text(label)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - 选择管理
    private func toggleSelection(_ item: CameraMediaItem) {
        if selectedItems.contains(item.id) {
            selectedItems.remove(item.id)
        } else {
            selectedItems.insert(item.id)
        }
    }
    
    private func deleteSelectedItems() {
        viewModel.galleryItems.removeAll { selectedItems.contains($0.id) }
        selectedItems.removeAll()
        isEditMode = false
        HapticsManager.shared.playDialSelection()
    }
}
