import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = CameraViewModel()
    
    var body: some View {
        TabView {
            CameraControlView(viewModel: viewModel)
                .tabItem {
                    Label("遥控", systemImage: "camera.aperture")
                }
            
            GalleryView(viewModel: viewModel)
                .tabItem {
                    Label("图库", systemImage: "photo.stack.fill")
                }
            
            ConnectionView(viewModel: viewModel)
                .tabItem {
                    Label("连接", systemImage: "wifi")
                }
            
            SettingsView(viewModel: viewModel)
                .tabItem {
                    Label("设置", systemImage: "gearshape.fill")
                }
        }
        .tint(.blue)
    }
}
