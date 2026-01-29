import SwiftUI

struct PlayerView: View {
    @EnvironmentObject var playerViewModel: PlayerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var isDragging = false
    @State private var dragProgress: Double = 0

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                // Drag handle
                dragHandle

                Spacer()

                // Artwork
                artworkView(size: min(geometry.size.width - 80, 350))

                Spacer()

                // Song info
                songInfo

                // Progress bar
                progressBar

                // Controls
                controlButtons

                // Volume and extras
                extraControls

                Spacer()
            }
            .padding()
        }
        .background(Color(.systemBackground))
    }

    private var dragHandle: some View {
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.secondary.opacity(0.5))
                .frame(width: 40, height: 5)
                .padding(.top, 8)

            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    Button {
                        // Queue action
                    } label: {
                        Label("View Queue", systemImage: "list.bullet")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func artworkView(size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.secondary.opacity(0.2))

            if let song = playerViewModel.currentSong,
               let artworkData = song.artworkData,
               let uiImage = UIImage(data: artworkData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.3))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.3), radius: 20, y: 10)
    }

    private var songInfo: some View {
        VStack(spacing: 4) {
            Text(playerViewModel.currentSong?.title ?? "Not Playing")
                .font(.title2)
                .fontWeight(.bold)
                .lineLimit(1)

            Text(playerViewModel.currentSong?.artist ?? "")
                .font(.title3)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal)
        .padding(.top, 24)
    }

    private var progressBar: some View {
        VStack(spacing: 8) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // Track
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.secondary.opacity(0.3))
                        .frame(height: 4)

                    // Progress
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.primary)
                        .frame(width: geometry.size.width * (isDragging ? dragProgress : playerViewModel.progress), height: 4)

                    // Thumb
                    Circle()
                        .fill(Color.primary)
                        .frame(width: isDragging ? 16 : 0, height: isDragging ? 16 : 0)
                        .offset(x: geometry.size.width * (isDragging ? dragProgress : playerViewModel.progress) - (isDragging ? 8 : 0))
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDragging = true
                            dragProgress = min(max(value.location.x / geometry.size.width, 0), 1)
                        }
                        .onEnded { _ in
                            playerViewModel.seekToProgress(dragProgress)
                            isDragging = false
                        }
                )
            }
            .frame(height: 20)

            // Time labels
            HStack {
                Text(playerViewModel.currentTimeFormatted)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("-\(playerViewModel.remainingTimeFormatted)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.top, 16)
    }

    private var controlButtons: some View {
        HStack(spacing: 40) {
            // Previous
            Button {
                Task {
                    await playerViewModel.playPrevious()
                }
            } label: {
                Image(systemName: "backward.fill")
                    .font(.title)
            }
            .foregroundStyle(.primary)

            // Play/Pause
            Button {
                playerViewModel.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.primary)
                        .frame(width: 70, height: 70)

                    if playerViewModel.isLoading {
                        ProgressView()
                            .tint(Color(.systemBackground))
                    } else {
                        Image(systemName: playerViewModel.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title)
                            .foregroundStyle(Color(.systemBackground))
                            .offset(x: playerViewModel.isPlaying ? 0 : 2)
                    }
                }
            }

            // Next
            Button {
                Task {
                    await playerViewModel.playNext()
                }
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title)
            }
            .foregroundStyle(.primary)
        }
        .padding(.top, 24)
    }

    private var extraControls: some View {
        HStack(spacing: 40) {
            // Shuffle
            Button {
                playerViewModel.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.title3)
                    .foregroundStyle(playerViewModel.shuffleEnabled ? Color.accentColor : Color.secondary)
            }

            Spacer()

            // Repeat
            Button {
                playerViewModel.cycleRepeatMode()
            } label: {
                ZStack {
                    Image(systemName: repeatIcon)
                        .font(.title3)
                        .foregroundStyle(playerViewModel.repeatMode == .off ? Color.secondary : Color.accentColor)
                }
            }
        }
        .padding(.horizontal, 40)
        .padding(.top, 24)
    }

    private var repeatIcon: String {
        switch playerViewModel.repeatMode {
        case .off, .all:
            return "repeat"
        case .one:
            return "repeat.1"
        }
    }
}

#Preview {
    PlayerView()
        .environmentObject(PlayerViewModel())
}
