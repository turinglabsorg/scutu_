import Foundation
import Combine

@MainActor
class LibraryViewModel: ObservableObject {
    @Published var songs: [Song] = []
    @Published var albums: [Album] = []
    @Published var artists: [Artist] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var searchText = ""
    @Published var selectedTab: LibraryTab = .songs

    private let databaseService = DatabaseService.shared
    private let refreshService = RefreshService.shared
    private var cancellables = Set<AnyCancellable>()
    private var reloadTask: Task<Void, Never>?

    enum LibraryTab: String, CaseIterable {
        case songs = "Songs"
        case albums = "Albums"
        case artists = "Artists"
    }

    var filteredSongs: [Song] {
        if searchText.isEmpty {
            return songs
        }
        let query = searchText.lowercased()
        return songs.filter {
            $0.title.lowercased().contains(query) ||
            $0.artist.lowercased().contains(query) ||
            $0.album.lowercased().contains(query)
        }
    }

    var filteredAlbums: [Album] {
        if searchText.isEmpty {
            return albums
        }
        let query = searchText.lowercased()
        return albums.filter {
            $0.name.lowercased().contains(query) ||
            $0.artist.lowercased().contains(query)
        }
    }

    var filteredArtists: [Artist] {
        if searchText.isEmpty {
            return artists
        }
        let query = searchText.lowercased()
        return artists.filter {
            $0.name.lowercased().contains(query)
        }
    }

    init() {
        setupBindings()
        setupRefreshCallback()
        setupNotificationObservers()
    }

    private func setupBindings() {
        refreshService.$isRefreshing
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isRefreshing in
                if !isRefreshing {
                    Task {
                        await self?.loadLibrary()
                    }
                }
            }
            .store(in: &cancellables)
    }
    
    private func setupRefreshCallback() {
        refreshService.onRefreshCompleted = { [weak self] in
            Task { @MainActor in
                await self?.loadLibrary()
            }
        }
    }
    
    private func setupNotificationObservers() {
        // Listen for library updates from Settings or other sources
        NotificationCenter.default.publisher(for: NSNotification.Name("LibraryDidUpdate"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                Task {
                    await self?.loadLibrary()
                }
            }
            .store(in: &cancellables)
    }

    func loadLibrary() async {
        isLoading = true
        error = nil

        do {
            songs = try await databaseService.loadSongs()
            albums = Album.fromSongs(songs)
            artists = Artist.fromSongs(songs)
            isLoading = false
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    func refreshLibrary() async {
        await refreshService.refreshLibrary()
    }

    func refreshLibraryWithFullExtraction() async {
        await refreshService.refreshLibraryWithFullExtraction()
    }

    func fetchFullMetadata(for song: Song) async {
        let updatedSong = await refreshService.fetchFullMetadata(for: song)

        if let index = songs.firstIndex(where: { $0.id == song.id }) {
            songs[index] = updatedSong
            albums = Album.fromSongs(songs)
            artists = Artist.fromSongs(songs)
        }
    }

    func songsForAlbum(_ album: Album) -> [Song] {
        songs.filter { $0.album == album.name && ($0.albumArtist ?? $0.artist) == album.artist }
            .sorted { song1, song2 in
                if let disc1 = song1.discNumber, let disc2 = song2.discNumber, disc1 != disc2 {
                    return disc1 < disc2
                }
                if let track1 = song1.trackNumber, let track2 = song2.trackNumber {
                    return track1 < track2
                }
                return song1.title < song2.title
            }
    }

    func songsForArtist(_ artist: Artist) -> [Song] {
        songs.filter { $0.artist == artist.name }
    }

    func albumsForArtist(_ artist: Artist) -> [Album] {
        Album.fromSongs(songsForArtist(artist))
    }
}
