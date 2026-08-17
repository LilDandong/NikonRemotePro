import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = CameraViewModel()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false
    
    var body: some View {
        if !hasCompletedOnboarding {
            OnboardingView(hasCompletedOnboarding: $hasCompletedOnboarding)
                .preferredColorScheme(.dark)
        } else {
            TabView {
                CameraControlView(viewModel: viewModel)
                    .tabItem {
                        Label("遥控", systemImage: "camera.aperture")
                    }
                
                GalleryView(viewModel: viewModel)
                    .tabItem {
                        Label("图库", systemImage: "photo.stack.fill")
                    }
                    .badge(viewModel.galleryItems.count > 0 ? viewModel.galleryItems.count : 0)
                
                ConnectionView(viewModel: viewModel)
                    .tabItem {
                        Label("连接", systemImage: "wifi")
                    }
                    .badge(viewModel.connectionState.isConnected ? 0 : 1)
                
                SettingsView(viewModel: viewModel)
                    .tabItem {
                        Label("设置", systemImage: "gearshape.fill")
                    }
            }
            .tint(.blue)
        }
    }
}
