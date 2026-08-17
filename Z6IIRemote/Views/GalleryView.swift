import SwiftUI

/// 媒体照片实体
struct CameraMediaItem: Identifiable, Hashable {
    let id = UUID()
    let filename: String
    let fileType: String // RAW / FINE
    let aperture: String
    let iso: String
    let shutter: String
    let fileSize: String
    let imageName: String
}

/// 媒体库与相册回传视图 (GalleryView)
struct GalleryView: View {
    @ObservedObject var viewModel: CameraViewModel
    
    @State private var sampleItems: [CameraMediaItem] = [
        CameraMediaItem(filename: "DSC_0001.NEF", fileType: "RAW (NEF)", aperture: "f/2.8", iso: "ISO 400", shutter: "1/250s", fileSize: "45.2 MB", imageName: "photo"),
        CameraMediaItem(filename: "DSC_0002.JPG", fileType: "JPEG Fine", aperture: "f/1.8", iso: "ISO 200", shutter: "1/1000s", fileSize: "12.4 MB", imageName: "photo.fill"),
        CameraMediaItem(filename: "DSC_0003.NEF", fileType: "RAW (NEF)", aperture: "f/4.0", iso: "ISO 800", shutter: "1/60s", fileSize: "48.1 MB", imageName: "photo")
    ]
    
    @State private var selectedItem: CameraMediaItem? = nil
    
    var body: some View {
        NavigationView {
            VStack {
                if sampleItems.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 48))
                            .foregroundColor(.gray)
                        Text("相册为空，触发快门后照片将在此显示")
                            .foregroundColor(.secondary)
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100, maximum: 140))], spacing: 12) {
                            ForEach(sampleItems) { item in
                                VStack(alignment: .leading, spacing: 4) {
                                    ZStack {
                                        Rectangle()
                                            .fill(Color(UIColor.secondarySystemBackground))
                                            .aspectRatio(1, contentMode: .fit)
                                            .cornerRadius(8)
                                        
                                        Image(systemName: item.imageName)
                                            .font(.system(size: 32))
                                            .foregroundColor(.blue.opacity(0.8))
                                        
                                        VStack {
                                            Spacer()
                                            HStack {
                                                Text(item.fileType)
                                                    .font(.system(size: 9, weight: .bold))
                                                    .padding(.horizontal, 4)
                                                    .padding(.vertical, 2)
                                                    .background(Color.black.opacity(0.6))
                                                    .foregroundColor(.white)
                                                    .cornerRadius(4)
                                                Spacer()
                                            }
                                            .padding(4)
                                        }
                                    }
                                    
                                    Text(item.filename)
                                        .font(.caption2)
                                        .lineLimit(1)
                                    
                                    Text("\(item.aperture)  \(item.iso)")
                                        .font(.system(size: 9))
                                        .foregroundColor(.secondary)
                                }
                                .onTapGesture {
                                    selectedItem = item
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("相机媒体库")
            .sheet(item: $selectedItem) { item in
                NavigationView {
                    VStack(spacing: 16) {
                        Image(systemName: item.imageName)
                            .font(.system(size: 80))
                            .foregroundColor(.blue)
                            .padding()
                        
                        List {
                            Section(header: Text("照片 Exif 元数据")) {
                                HStack { Text("文件名"); Spacer(); Text(item.filename) }
                                HStack { Text("格式"); Spacer(); Text(item.fileType) }
                                HStack { Text("光圈"); Spacer(); Text(item.aperture) }
                                HStack { Text("ISO"); Spacer(); Text(item.iso) }
                                HStack { Text("快门速度"); Spacer(); Text(item.shutter) }
                                HStack { Text("大小"); Spacer(); Text(item.fileSize) }
                            }
                        }
                    }
                    .navigationTitle("照片详情")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { selectedItem = nil }
                        }
                    }
                }
            }
        }
    }
}
