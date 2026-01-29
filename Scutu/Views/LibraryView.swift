import SwiftUI

struct LibraryView: View {
    @StateObject private var viewModel = LibraryViewModel()
    @EnvironmentObject var playerViewModel: PlayerViewModel
    @EnvironmentObject var refreshService: RefreshService
    @EnvironmentObject var metadataService: MetadataDownloadService
    @State private var showSettings = false
    @State private var showOnboarding = false
    @State private var hasMusicFolder = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Tab Picker
                Picker("Library", selection: $viewModel.selectedTab) {
                    ForEach(LibraryViewModel.LibraryTab.allCases, id: \.self) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                // Content
                Group {
                    switch viewModel.selectedTab {
                    case .songs:
                        songsList
                    case .albums:
                        albumsList
                    case .artists:
                        artistsList
                    }
                }

                // Mini Player spacing
                if playerViewModel.currentSong != nil {
                    Color.clear.frame(height: 70)
                }
            }
            .navigationTitle("Library")
            .searchable(text: $viewModel.searchText, prompt: "Search music")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            Task {
                                await viewModel.refreshLibrary()
                            }
                        } label: {
                            Label("Refresh Library", systemImage: "arrow.clockwise")
                        }
                        .disabled(!hasMusicFolder || refreshService.isRefreshing)
                        
                        Button {
                            Task {
                                await metadataService.downloadAllMetadata()
                            }
                        } label: {
                            Label("Download All Metadata", systemImage: "arrow.down.circle")
                        }
                        .disabled(!hasMusicFolder || metadataService.isDownloading)
                    } label: {
                        if refreshService.isRefreshing {
                            ProgressView()
                        } else {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                    .disabled(!hasMusicFolder)
                }
            }
            .task {
                // Check if music folder is selected
                hasMusicFolder = await iCloudService.shared.hasMusicFolderSelected()
                
                if !hasMusicFolder {
                    showOnboarding = true
                } else {
                    await viewModel.loadLibrary()
                    
                    // Only refresh if not already refreshing
                    if !refreshService.isRefreshing {
                        await viewModel.refreshLibrary()
                    }
                    
                    refreshService.startPeriodicRefresh()
                }
            }
            .onDisappear {
                refreshService.stopPeriodicRefresh()
            }
            .refreshable {
                await viewModel.refreshLibrary()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .fullScreenCover(isPresented: $showOnboarding) {
                OnboardingView(isPresented: $showOnboarding)
            }
            .onChange(of: showOnboarding) { _, newValue in
                if !newValue {
                    // Onboarding dismissed, reload library
                    Task {
                        hasMusicFolder = await iCloudService.shared.hasMusicFolderSelected()
                        if hasMusicFolder {
                            await viewModel.loadLibrary()
                            
                            // Don't double-refresh if already happening
                            if !refreshService.isRefreshing {
                                await viewModel.refreshLibrary()
                            }
                            
                            refreshService.startPeriodicRefresh()
                        }
                    }
                }
            }
        }
    }

    private var songsList: some View {
        Group {
            if !hasMusicFolder {
                emptyState(
                    icon: "folder.badge.questionmark",
                    title: "No Music Folder",
                    message: "Select a folder containing your music files in Settings to get started.",
                    showSettingsButton: true
                )
            } else if viewModel.filteredSongs.isEmpty {
                emptyState(
                    icon: "music.note",
                    title: "No Songs",
                    message: "Add music files to your selected folder to see them here.",
                    showSettingsButton: false
                )
            } else {
                List {
                    ForEach(viewModel.filteredSongs) { song in
                        SongRowView(song: song) {
                            Task {
                                let index = viewModel.filteredSongs.firstIndex(where: { $0.id == song.id }) ?? 0
                                await playerViewModel.playSongs(viewModel.filteredSongs, startingAt: index)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                Task {
                                    await viewModel.fetchFullMetadata(for: song)
                                }
                            } label: {
                                Label("Update", systemImage: "arrow.down.circle")
                            }
                            .tint(.blue)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private var albumsList: some View {
        Group {
            if !hasMusicFolder {
                emptyState(
                    icon: "folder.badge.questionmark",
                    title: "No Music Folder",
                    message: "Select a folder containing your music files in Settings to get started.",
                    showSettingsButton: true
                )
            } else if viewModel.filteredAlbums.isEmpty {
                emptyState(
                    icon: "square.stack",
                    title: "No Albums",
                    message: "Albums will appear here once you add music.",
                    showSettingsButton: false
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: [
                        GridItem(.adaptive(minimum: 160), spacing: 16)
                    ], spacing: 16) {
                        ForEach(viewModel.filteredAlbums) { album in
                            NavigationLink {
                                AlbumView(album: album, songs: viewModel.songsForAlbum(album))
                            } label: {
                                AlbumGridItem(album: album)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
            }
        }
    }

    private var artistsList: some View {
        Group {
            if !hasMusicFolder {
                emptyState(
                    icon: "folder.badge.questionmark",
                    title: "No Music Folder",
                    message: "Select a folder containing your music files in Settings to get started.",
                    showSettingsButton: true
                )
            } else if viewModel.filteredArtists.isEmpty {
                emptyState(
                    icon: "person.2",
                    title: "No Artists",
                    message: "Artists will appear here once you add music.",
                    showSettingsButton: false
                )
            } else {
                List {
                    ForEach(viewModel.filteredArtists) { artist in
                        NavigationLink {
                            ArtistView(artist: artist, songs: viewModel.songsForArtist(artist))
                        } label: {
                            ArtistRowView(artist: artist)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func emptyState(icon: String, title: String, message: String, showSettingsButton: Bool = false) -> some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 60))
                .foregroundStyle(.secondary)

            Text(title)
                .font(.title2)
                .fontWeight(.semibold)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            if showSettingsButton {
                Button {
                    showSettings = true
                } label: {
                    Label("Open Settings", systemImage: "gearshape")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.accentColor)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct AlbumGridItem: View {
    let album: Album

    var body: some View {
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
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(album.displayName)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Text(album.displayArtist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

struct ArtistRowView: View {
    let artist: Artist

    var body: some View {
        HStack(spacing: 12) {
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
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 50, height: 50)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(artist.displayName)
                    .font(.body)
                    .fontWeight(.medium)

                Text("\(artist.albumCount) albums, \(artist.songCount) songs")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    LibraryView()
        .environmentObject(PlayerViewModel())
        .environmentObject(RefreshService.shared)
}
