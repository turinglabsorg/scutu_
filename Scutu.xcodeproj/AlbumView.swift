import SwiftUI

struct AlbumView: View {
    let album: Album
    let songs: [Song]
    @EnvironmentObject var playerViewModel: PlayerViewModel
    @State private var showingDeleteConfirmation = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Album Header
                VStack(spacing: 16) {
                    // Artwork
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.secondary.opacity(0.2))
                            .frame(width: 250, height: 250)
                        
                        if let artworkData = album.artworkData,
                           let uiImage = UIImage(data: artworkData) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 250, height: 250)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .shadow(color: .black.opacity(0.3), radius: 20, y: 10)
                        } else {
                            Image(systemName: "music.note")
                                .font(.system(size: 80))
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    // Album Info
                    VStack(spacing: 8) {
                        Text(album.displayName)
                            .font(.title2)
                            .fontWeight(.bold)
                            .multilineTextAlignment(.center)
                        
                        Text(album.displayArtist)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                        
                        HStack(spacing: 16) {
                            if let year = album.year {
                                Text("\(year)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Text("\(songs.count) songs")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            
                            Text(album.formattedDuration)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal)
                    
                    // Play/Shuffle Buttons
                    HStack(spacing: 16) {
                        Button {
                            Task {
                                await playerViewModel.playAlbum(album)
                            }
                        } label: {
                            Label("Play", systemImage: "play.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.accentColor)
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        
                        Button {
                            Task {
                                var shuffledAlbum = album
                                shuffledAlbum.songs.shuffle()
                                await playerViewModel.playAlbum(shuffledAlbum)
                            }
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.accentColor.opacity(0.2))
                                .foregroundStyle(.accentColor)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.top)
                
                // Songs List
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                        Button {
                            Task {
                                await playerViewModel.playAlbum(album, startingAt: index)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                // Track Number
                                if let trackNumber = song.trackNumber {
                                    Text("\(trackNumber)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 30, alignment: .trailing)
                                } else {
                                    Text("\(index + 1)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 30, alignment: .trailing)
                                }
                                
                                // Song Info
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(song.title)
                                        .font(.body)
                                        .fontWeight(playerViewModel.currentSong?.id == song.id ? .semibold : .regular)
                                        .foregroundStyle(playerViewModel.currentSong?.id == song.id ? .accentColor : .primary)
                                        .lineLimit(1)
                                    
                                    if song.artist != album.artist {
                                        Text(song.artist)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                
                                Spacer()
                                
                                // Duration
                                Text(song.formattedDuration)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                
                                // Playing Indicator
                                if playerViewModel.currentSong?.id == song.id {
                                    Image(systemName: "waveform")
                                        .foregroundStyle(.accentColor)
                                        .symbolEffect(.variableColor.iterative)
                                }
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal)
                            .background(
                                playerViewModel.currentSong?.id == song.id ?
                                Color.accentColor.opacity(0.1) : Color.clear
                            )
                        }
                        .buttonStyle(.plain)
                        
                        if index < songs.count - 1 {
                            Divider()
                                .padding(.leading, 54)
                        }
                    }
                }
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal)
                .padding(.bottom, 100)
            }
        }
        .navigationTitle(album.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        AlbumView(
            album: Album(
                name: "Test Album",
                artist: "Test Artist",
                songs: [
                    Song(
                        iCloudPath: "/test1.mp3",
                        title: "Test Song 1",
                        artist: "Test Artist",
                        album: "Test Album",
                        trackNumber: 1,
                        duration: 180
                    ),
                    Song(
                        iCloudPath: "/test2.mp3",
                        title: "Test Song 2",
                        artist: "Test Artist",
                        album: "Test Album",
                        trackNumber: 2,
                        duration: 200
                    )
                ]
            ),
            songs: []
        )
    }
    .environmentObject(PlayerViewModel())
}
