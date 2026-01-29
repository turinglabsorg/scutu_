import SwiftUI

struct ArtistView: View {
    let artist: Artist
    @State private var songs: [Song]
    
    @EnvironmentObject var playerViewModel: PlayerViewModel
    @State private var isDownloading = false

    init(artist: Artist, songs: [Song]) {
        self.artist = artist
        self._songs = State(initialValue: songs)
    }

    private var albums: [Album] {
        Album.fromSongs(songs)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Header
                artistHeader

                // Play buttons
                playButtons

                // Albums section
                if !albums.isEmpty {
                    albumsSection
                }

                // All songs section
                allSongsSection

                // Mini Player spacing
                if playerViewModel.currentSong != nil {
                    Color.clear.frame(height: 70)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var artistHeader: some View {
        VStack(spacing: 16) {
            // Artwork
            ZStack {
                Circle()
                    .fill(Color.secondary.opacity(0.2))

                if let artworkData = artist.artworkData,
                   let uiImage = UIImage(data: artworkData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "person.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 180, height: 180)
            .clipShape(Circle())
            .shadow(color: .black.opacity(0.2), radius: 10, y: 5)

            // Artist info
            VStack(spacing: 4) {
                Text(artist.displayName)
                    .font(.title)
                    .fontWeight(.bold)
                    .multilineTextAlignment(.center)

                Text("\(artist.albumCount) albums, \(artist.songCount) songs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .padding(.top)
    }

    private var playButtons: some View {
        HStack(spacing: 12) {
            Button {
                Task {
                    await playerViewModel.playArtist(artist)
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
            songs = updatedSongs
        } catch {
            print("❌ [ArtistView] Failed to download all songs: \(error)")
        }
    }
    
    private func reloadSongs() async {
        do {
            let allSongs = try await DatabaseService.shared.loadSongs()
            songs = allSongs.filter { $0.artist == artist.name }
            print("🔄 [ArtistView] Reloaded \(songs.count) songs for artist: \(artist.name)")
        } catch {
            print("❌ [ArtistView] Failed to reload songs: \(error)")
        }
    }

    private var albumsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Albums")
                .font(.title2)
                .fontWeight(.bold)
                .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(albums) { album in
                        NavigationLink {
                            AlbumView(album: album, songs: album.songs)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color.secondary.opacity(0.2))

                                    if let artworkData = album.artworkData,
                                       let uiImage = UIImage(data: artworkData) {
                                        Image(uiImage: uiImage)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                    } else {
                                        Image(systemName: "music.note")
                                            .font(.system(size: 30))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(width: 150, height: 150)
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(album.displayName)
                                        .font(.subheadline)
                                        .fontWeight(.medium)
                                        .lineLimit(1)

                                    if let year = album.year {
                                        Text(String(year))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .frame(width: 150)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical)
    }

    private var allSongsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Songs")
                .font(.title2)
                .fontWeight(.bold)
                .padding(.horizontal)

            LazyVStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    VStack(spacing: 0) {
                        SongRowView(song: song) {
                            Task {
                                await playerViewModel.playSongs(songs, startingAt: index)
                            }
                        }
                        .padding(.horizontal)

                        if index < songs.count - 1 {
                            Divider()
                                .padding(.leading, 78)
                        }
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
}

#Preview {
    NavigationStack {
        ArtistView(
            artist: Artist(
                name: "Test Artist",
                songs: [
                    Song(iCloudPath: "/test/1.mp3", title: "Song 1", artist: "Test Artist", album: "Album 1", duration: 180),
                    Song(iCloudPath: "/test/2.mp3", title: "Song 2", artist: "Test Artist", album: "Album 1", duration: 210)
                ]
            ),
            songs: [
                Song(iCloudPath: "/test/1.mp3", title: "Song 1", artist: "Test Artist", album: "Album 1", duration: 180),
                Song(iCloudPath: "/test/2.mp3", title: "Song 2", artist: "Test Artist", album: "Album 1", duration: 210)
            ]
        )
    }
    .environmentObject(PlayerViewModel())
}
