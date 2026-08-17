import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = CameraViewModel(useMock: true)
    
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
                    Label("设备连接", systemImage: "network")
                }
            
            SettingsView(viewModel: viewModel)
                .tabItem {
                    Label("系统", systemImage: "gearshape.fill")
                }
        }
        .accentColor(.blue)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
