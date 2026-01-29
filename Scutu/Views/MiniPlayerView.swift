import SwiftUI

struct MiniPlayerView: View {
    @EnvironmentObject var playerViewModel: PlayerViewModel
    @Binding var showFullPlayer: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Content
            HStack(spacing: 12) {
                // Artwork
                Button {
                    showFullPlayer = true
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.secondary.opacity(0.2))

                        if let song = playerViewModel.currentSong,
                           let artworkData = song.artworkData,
                           let uiImage = UIImage(data: artworkData) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: "music.note")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }

                // Song info
                Button {
                    showFullPlayer = true
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(playerViewModel.currentSong?.title ?? "Not Playing")
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(playerViewModel.currentSong?.artist ?? "")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                // Play/Pause
                Button {
                    playerViewModel.togglePlayPause()
                } label: {
                    if playerViewModel.isLoading {
                        ProgressView()
                            .frame(width: 44, height: 44)
                    } else {
                        Image(systemName: playerViewModel.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2)
                            .frame(width: 44, height: 44)
                    }
                }
                .foregroundStyle(.primary)

                // Next
                Button {
                    Task {
                        await playerViewModel.playNext()
                    }
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .foregroundStyle(.primary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            
            // Progress bar at the bottom
            GeometryReader { geometry in
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: geometry.size.width * playerViewModel.progress, height: 2)
            }
            .frame(height: 2)
        }
        .background(
            Rectangle()
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.1), radius: 5, y: 2)
        )
        .onTapGesture {
            showFullPlayer = true
        }
    }
}

#Preview {
    VStack {
        Spacer()
        MiniPlayerView(showFullPlayer: .constant(false))
    }
    .environmentObject(PlayerViewModel())
}
