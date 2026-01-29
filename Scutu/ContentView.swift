import SwiftUI

// Main content view
struct ContentView: View {
    @StateObject private var playerViewModel = PlayerViewModel()
    @StateObject private var refreshService = RefreshService.shared
    @StateObject private var downloadViewModel = DownloadStatusViewModel.shared
    @StateObject private var metadataService = MetadataDownloadService.shared
    @State private var showFullPlayer = false

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Download status bar at the top
                DownloadStatusBar(viewModel: downloadViewModel)
                
                // Metadata download status bar
                MetadataDownloadStatusBar(service: metadataService)
                
                LibraryView()
                    .environmentObject(playerViewModel)
                    .environmentObject(refreshService)
                    .environmentObject(metadataService)
            }

            // Mini Player
            if playerViewModel.currentSong != nil {
                MiniPlayerView(showFullPlayer: $showFullPlayer)
                    .environmentObject(playerViewModel)
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: playerViewModel.currentSong != nil)
        .fullScreenCover(isPresented: $showFullPlayer) {
            PlayerView()
                .environmentObject(playerViewModel)
        }
    }
}

#Preview {
    ContentView()
}
