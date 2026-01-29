import Foundation

actor DatabaseService {
    static let shared = DatabaseService()

    private let songsFileName = "songs_library.json"
    private let settingsFileName = "settings.json"

    private var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var songsFileURL: URL {
        documentsDirectory.appendingPathComponent(songsFileName)
    }

    private var settingsFileURL: URL {
        documentsDirectory.appendingPathComponent(settingsFileName)
    }

    func saveSongs(_ songs: [Song]) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(songs)
        try data.write(to: songsFileURL, options: .atomic)
    }

    func loadSongs() async throws -> [Song] {
        guard FileManager.default.fileExists(atPath: songsFileURL.path) else {
            return []
        }

        let data = try Data(contentsOf: songsFileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Song].self, from: data)
    }

    func updateSong(_ song: Song) async throws {
        var songs = try await loadSongs()
        if let index = songs.firstIndex(where: { $0.id == song.id }) {
            songs[index] = song
            try await saveSongs(songs)
        }
    }

    func deleteSong(withId id: UUID) async throws {
        var songs = try await loadSongs()
        songs.removeAll { $0.id == id }
        try await saveSongs(songs)
    }

    func findSong(byPath path: String) async throws -> Song? {
        let songs = try await loadSongs()
        return songs.first { $0.iCloudPath == path }
    }

    func getLastRefreshDate() async -> Date? {
        guard let settings = try? await loadSettings() else { return nil }
        return settings.lastRefreshDate
    }

    func setLastRefreshDate(_ date: Date) async throws {
        var settings = (try? await loadSettings()) ?? AppSettings()
        settings.lastRefreshDate = date
        try await saveSettings(settings)
    }

    func getMusicFolderBookmark() async -> Data? {
        guard let settings = try? await loadSettings() else { return nil }
        return settings.musicFolderBookmark
    }

    func setMusicFolderBookmark(_ bookmark: Data?) async throws {
        var settings = (try? await loadSettings()) ?? AppSettings()
        settings.musicFolderBookmark = bookmark
        try await saveSettings(settings)
    }

    func getSettings() async throws -> AppSettings {
        return try await loadSettings()
    }

    private func loadSettings() async throws -> AppSettings {
        guard FileManager.default.fileExists(atPath: settingsFileURL.path) else {
            return AppSettings()
        }

        let data = try Data(contentsOf: settingsFileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AppSettings.self, from: data)
    }

    private func saveSettings(_ settings: AppSettings) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(settings)
        try data.write(to: settingsFileURL, options: .atomic)
    }
}

struct AppSettings: Codable {
    var lastRefreshDate: Date?
    var cachePruneDays: Int = 7
    var musicFolderBookmark: Data?
}
