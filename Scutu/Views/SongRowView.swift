import SwiftUI

struct SongRowView: View {
    @State private var song: Song
    let onTap: () -> Void

    @EnvironmentObject var playerViewModel: PlayerViewModel

    init(song: Song, onTap: @escaping () -> Void) {
        self._song = State(initialValue: song)
        self.onTap = onTap
    }

    private var isCurrentSong: Bool {
        playerViewModel.currentSong?.id == song.id
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Artwork
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.secondary.opacity(0.2))

                    if let artworkData = song.artworkData,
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
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 6))

                // Song info
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(song.title)
                            .font(.body)
                            .fontWeight(isCurrentSong ? .semibold : .regular)
                            .foregroundStyle(isCurrentSong ? Color.accentColor : Color.primary)
                            .lineLimit(1)

                        if isCurrentSong && playerViewModel.isPlaying {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.caption)
                                .foregroundStyle(Color.accentColor)
                        }
                    }

                    Text(song.displayArtist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                // Duration and status
                VStack(alignment: .trailing, spacing: 2) {
                    if song.duration > 0 {
                        Text(song.formattedDuration)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if song.isDownloaded {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    } else {
                        Image(systemName: "icloud")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("LibraryDidUpdate"))) { _ in
            Task {
                await refreshSong()
            }
        }
    }
    
    private func refreshSong() async {
        do {
            let songs = try await DatabaseService.shared.loadSongs()
            if let updatedSong = songs.first(where: { $0.id == song.id }) {
                song = updatedSong
            }
        } catch {
            print("❌ [SongRowView] Failed to refresh song: \(error)")
        }
    }
}

struct SongRowViewCompact: View {
    @State private var song: Song
    let trackNumber: Int?
    let onTap: () -> Void

    @EnvironmentObject var playerViewModel: PlayerViewModel

    init(song: Song, trackNumber: Int?, onTap: @escaping () -> Void) {
        self._song = State(initialValue: song)
        self.trackNumber = trackNumber
        self.onTap = onTap
    }

    private var isCurrentSong: Bool {
        playerViewModel.currentSong?.id == song.id
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Track number or playing indicator
                ZStack {
                    if isCurrentSong && playerViewModel.isPlaying {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                    } else if let number = trackNumber {
                        Text("\(number)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 24)

                // Song info
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.body)
                        .fontWeight(isCurrentSong ? .semibold : .regular)
                        .foregroundStyle(isCurrentSong ? Color.accentColor : Color.primary)
                        .lineLimit(1)

                    if !song.artist.isEmpty && song.artist != "Unknown Artist" {
                        Text(song.displayArtist)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                // Duration
                if song.duration > 0 {
                    Text(song.formattedDuration)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // Download status
                if song.isDownloaded {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    Image(systemName: "icloud")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("LibraryDidUpdate"))) { _ in
            Task {
                await refreshSong()
            }
        }
    }
    
    private func refreshSong() async {
        do {
            let songs = try await DatabaseService.shared.loadSongs()
            if let updatedSong = songs.first(where: { $0.id == song.id }) {
                song = updatedSong
            }
        } catch {
            print("❌ [SongRowViewCompact] Failed to refresh song: \(error)")
        }
    }
}

#Preview {
    List {
        SongRowView(
            song: Song(
                iCloudPath: "/test/song.mp3",
                title: "Test Song",
                artist: "Test Artist",
                album: "Test Album",
                duration: 213
            ),
            onTap: {}
        )
    }
    .environmentObject(PlayerViewModel())
}
