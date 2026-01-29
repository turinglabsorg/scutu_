import SwiftUI

struct AlbumView: View {
    let album: Album
    @State private var songs: [Song]

    @EnvironmentObject var playerViewModel: PlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isDownloading = false

    init(album: Album, songs: [Song]) {
        self.album = album
        self._songs = State(initialValue: songs)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Header
                albumHeader

                // Play buttons
                playButtons

                // Song list
                songList

                // Album info
                albumInfo

                // Mini Player spacing
                if playerViewModel.currentSong != nil {
                    Color.clear.frame(height: 70)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var albumHeader: some View {
        VStack(spacing: 16) {
            // Artwork
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.secondary.opacity(0.2))

                if let artworkData = album.artworkData,
                   let uiImage = UIImage(data: artworkData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 60))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 220, height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.2), radius: 10, y: 5)

            // Album info
            VStack(spacing: 4) {
                Text(album.displayName)
                    .font(.title2)
                    .fontWeight(.bold)
                    .multilineTextAlignment(.center)

                Text(album.displayArtist)
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)

                if let year = album.year {
                    Text(String(year))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .padding(.top)
    }

    private var playButtons: some View {
        HStack(spacing: 12) {
            Button {
                Task {
                    await playerViewModel.playAlbum(album)
                }
            } label: {
                HStack {
                    Image(systemName: "play.fill")
                    Text("Play")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.accentColor)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Button {
                Task {
                    await playerViewModel.playSongs(songs.shuffled())
                }
            } label: {
                HStack {
                    Image(systemName: "shuffle")
                    Text("Shuffle")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.secondary.opacity(0.2))
                .foregroundStyle(.primary)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            
            // Download button
            Button {
                Task {
                    await downloadAllSongs()
                }
            } label: {
                HStack {
                    if isDownloading {
                        ProgressView()
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: allSongsDownloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                    }
                }
                .font(.headline)
                .frame(width: 44, height: 44)
                .background(allSongsDownloaded ? Color.green.opacity(0.2) : Color.secondary.opacity(0.2))
                .foregroundStyle(allSongsDownloaded ? .green : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(isDownloading || allSongsDownloaded)
        }
        .padding(.horizontal)
        .padding(.bottom)
    }
    
    private var allSongsDownloaded: Bool {
        !songs.isEmpty && songs.allSatisfy { $0.isDownloaded }
    }
    
    private func downloadAllSongs() async {
        isDownloading = true
        defer { isDownloading = false }
        
        do {
            let updatedSongs = try await CacheService.shared.downloadMultipleSongs(songs)
            // Update local state with downloaded songs
            songs = updatedSongs
        } catch {
            print("❌ [AlbumView] Failed to download all songs: \(error)")
        }
    }

    private var songList: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                VStack(spacing: 0) {
                    SongRowViewCompact(
                        song: song,
                        trackNumber: song.trackNumber ?? (index + 1),
                        onTap: {
                            Task {
                                await playerViewModel.playAlbum(album, startingAt: index)
                            }
                        }
                    )
                    .padding(.horizontal)

                    if index < songs.count - 1 {
                        Divider()
                            .padding(.leading, 52)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("LibraryDidUpdate"))) { _ in
            Task {
                await reloadSongs()
            }
        }
    }
    
    private func reloadSongs() async {
        do {
            let allSongs = try await DatabaseService.shared.loadSongs()
            // Filter to only songs in this album
            songs = allSongs.filter { $0.album == album.name && $0.artist == album.artist }
            print("🔄 [AlbumView] Reloaded \(songs.count) songs for album: \(album.name)")
        } catch {
            print("❌ [AlbumView] Failed to reload songs: \(error)")
        }
    }

    private var albumInfo: some View {
        VStack(spacing: 4) {
            Text("\(album.songCount) songs, \(album.formattedDuration)")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

#Preview {
    NavigationStack {
        AlbumView(
            album: Album(
                name: "Test Album",
                artist: "Test Artist",
                songs: [
                    Song(iCloudPath: "/test/1.mp3", title: "Song 1", artist: "Test Artist", album: "Test Album", duration: 180),
                    Song(iCloudPath: "/test/2.mp3", title: "Song 2", artist: "Test Artist", album: "Test Album", duration: 210)
                ],
                year: 2024
            ),
            songs: [
                Song(iCloudPath: "/test/1.mp3", title: "Song 1", artist: "Test Artist", album: "Test Album", duration: 180),
                Song(iCloudPath: "/test/2.mp3", title: "Song 2", artist: "Test Artist", album: "Test Album", duration: 210)
            ]
        )
    }
    .environmentObject(PlayerViewModel())
}
