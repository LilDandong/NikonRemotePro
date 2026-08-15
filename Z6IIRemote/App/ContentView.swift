import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = CameraViewModel(useMock: true)
    
    var body: some View {
        TabView {
            CameraControlView(viewModel: viewModel)
                .tabItem {
                    Label("操控", systemImage: "camera.fill")
                }
            
            ConnectionView(viewModel: viewModel)
                .tabItem {
                    Label("设备连接", systemImage: "network")
                }
            
            SettingsView(viewModel: viewModel)
                .tabItem {
                    Label("设置", systemImage: "gearshape")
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
