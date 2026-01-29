import Foundation

actor DatabaseService {
    static let shared = DatabaseService()
    
    // Keep JSON file paths for legacy support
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
    
    // Use SwiftData service
    private nonisolated var swiftDataService: SwiftDataService {
        SwiftDataService.shared
    }

    func saveSongs(_ songs: [Song]) async throws {
        // Use SwiftData
        try await MainActor.run {
            try swiftDataService.saveSongs(songs)
        }
    }

    func loadSongs() async throws -> [Song] {
        // Use SwiftData
        return try await MainActor.run {
            try swiftDataService.loadSongs()
        }
    }

    func updateSong(_ song: Song) async throws {
        // Use SwiftData
        try await MainActor.run {
            try swiftDataService.updateSong(song)
        }
    }

    func deleteSong(withId id: UUID) async throws {
        // Use SwiftData
        try await MainActor.run {
            try swiftDataService.deleteSong(withId: id)
        }
    }

    func findSong(byPath path: String) async throws -> Song? {
        // Use SwiftData
        return try await MainActor.run {
            try swiftDataService.findSong(byPath: path)
        }
    }

    func getLastRefreshDate() async -> Date? {
        return await MainActor.run {
            (try? swiftDataService.getLastRefreshDate()) ?? nil
        }
    }

    func setLastRefreshDate(_ date: Date) async throws {
        try await MainActor.run {
            try swiftDataService.setLastRefreshDate(date)
        }
    }

    func getMusicFolderBookmark() async -> Data? {
        return await MainActor.run {
            (try? swiftDataService.getMusicFolderBookmark()) ?? nil
        }
    }

    func setMusicFolderBookmark(_ bookmark: Data?) async throws {
        try await MainActor.run {
            try swiftDataService.setMusicFolderBookmark(bookmark)
        }
    }

    func getSettings() async throws -> AppSettings {
        return try await MainActor.run {
            try swiftDataService.getSettings()
        }
    }
    
    // Legacy JSON methods for backup/migration only
    private func loadSongsFromJSON() async throws -> [Song] {
        guard FileManager.default.fileExists(atPath: songsFileURL.path) else {
            return []
        }

        let data = try Data(contentsOf: songsFileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Song].self, from: data)
    }

    private func loadSettingsFromJSON() async throws -> AppSettings {
        guard FileManager.default.fileExists(atPath: settingsFileURL.path) else {
            return AppSettings()
        }

        let data = try Data(contentsOf: settingsFileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AppSettings.self, from: data)
    }
}

struct AppSettings: Codable {
    var lastRefreshDate: Date?
    var cachePruneDays: Int = 7
    var musicFolderBookmark: Data?
}
