import Foundation
import SwiftData

@MainActor
class SwiftDataService: ObservableObject {
    static let shared = SwiftDataService()
    
    let modelContainer: ModelContainer
    var modelContext: ModelContext {
        modelContainer.mainContext
    }
    
    private init() {
        do {
            let schema = Schema([
                SongModel.self,
                AppSettingsModel.self
            ])
            
            // Explicitly disable CloudKit and set local storage only
            let modelConfiguration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none  // Disable CloudKit
            )
            
            modelContainer = try ModelContainer(
                for: schema,
                configurations: [modelConfiguration]
            )
            
            print("✅ [SwiftDataService] Initialized successfully")
        } catch {
            fatalError("❌ [SwiftDataService] Could not create ModelContainer: \(error)")
        }
    }
    
    // MARK: - Song Operations
    
    func saveSongs(_ songs: [Song]) throws {
        // Check if we're doing a full replace or incremental updates
        let existingCount = try modelContext.fetchCount(FetchDescriptor<SongModel>())
        
        if existingCount == 0 || songs.count != existingCount {
            // Full replace - initial load or library changed
            print("🔄 [SwiftDataService] Full replace: deleting \(existingCount), inserting \(songs.count)")
            try deleteAllSongs()
            
            for song in songs {
                let songModel = SongModel.from(song)
                modelContext.insert(songModel)
            }
        } else {
            // Incremental update - update existing songs
            print("🔄 [SwiftDataService] Incremental update: updating \(songs.count) songs")
            
            // Build a map of existing songs by ID
            let descriptor = FetchDescriptor<SongModel>()
            let existingSongs = try modelContext.fetch(descriptor)
            var existingMap = Dictionary(uniqueKeysWithValues: existingSongs.map { ($0.id, $0) })
            
            // Update or insert each song
            for song in songs {
                if let existing = existingMap[song.id] {
                    // Update existing
                    existing.update(from: song)
                    existingMap.removeValue(forKey: song.id)
                } else {
                    // Insert new
                    let songModel = SongModel.from(song)
                    modelContext.insert(songModel)
                }
            }
            
            // Delete any songs that are no longer in the list
            for (_, songToDelete) in existingMap {
                modelContext.delete(songToDelete)
            }
        }
        
        try modelContext.save()
        print("✅ [SwiftDataService] Saved \(songs.count) songs")
        
        // Notify observers
        NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
    }
    
    func loadSongs() throws -> [Song] {
        let descriptor = FetchDescriptor<SongModel>(
            sortBy: [
                SortDescriptor(\.artist),
                SortDescriptor(\.album),
                SortDescriptor(\.discNumber),
                SortDescriptor(\.trackNumber)
            ]
        )
        
        let songModels = try modelContext.fetch(descriptor)
        
        // Post-process to handle nil track numbers by sorting by title
        let songs = songModels
            .sorted { song1, song2 in
                // First compare by artist
                if song1.artist != song2.artist {
                    return song1.artist < song2.artist
                }
                
                // Then by album
                if song1.album != song2.album {
                    return song1.album < song2.album
                }
                
                // Then by disc number
                let disc1 = song1.discNumber ?? 0
                let disc2 = song2.discNumber ?? 0
                if disc1 != disc2 {
                    return disc1 < disc2
                }
                
                // Then by track number if both exist
                if let track1 = song1.trackNumber, let track2 = song2.trackNumber {
                    return track1 < track2
                }
                
                // If one has track number and other doesn't, track number comes first
                if song1.trackNumber != nil && song2.trackNumber == nil {
                    return true
                }
                if song1.trackNumber == nil && song2.trackNumber != nil {
                    return false
                }
                
                // Finally, sort by title (filename)
                return song1.title < song2.title
            }
            .map { $0.toSong() }
        
        print("✅ [SwiftDataService] Loaded \(songs.count) songs")
        return songs
    }
    
    func updateSong(_ song: Song) throws {
        let predicate = #Predicate<SongModel> { $0.id == song.id }
        var descriptor = FetchDescriptor(predicate: predicate)
        descriptor.fetchLimit = 1
        
        if let existingSong = try modelContext.fetch(descriptor).first {
            existingSong.update(from: song)
            try modelContext.save()
            print("✅ [SwiftDataService] Updated song: \(song.title)")
        } else {
            // Song doesn't exist, insert it
            let songModel = SongModel.from(song)
            modelContext.insert(songModel)
            try modelContext.save()
            print("✅ [SwiftDataService] Inserted new song: \(song.title)")
        }
        
        // Notify observers immediately after update
        NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
    }
    
    func deleteSong(withId id: UUID) throws {
        let predicate = #Predicate<SongModel> { $0.id == id }
        var descriptor = FetchDescriptor(predicate: predicate)
        descriptor.fetchLimit = 1
        
        if let song = try modelContext.fetch(descriptor).first {
            modelContext.delete(song)
            try modelContext.save()
            print("✅ [SwiftDataService] Deleted song with ID: \(id)")
            
            // Notify observers
            NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
        }
    }
    
    func findSong(byPath path: String) throws -> Song? {
        let predicate = #Predicate<SongModel> { $0.iCloudPath == path }
        var descriptor = FetchDescriptor(predicate: predicate)
        descriptor.fetchLimit = 1
        
        if let songModel = try modelContext.fetch(descriptor).first {
            return songModel.toSong()
        }
        return nil
    }
    
    func deleteAllSongs() throws {
        try modelContext.delete(model: SongModel.self)
        print("✅ [SwiftDataService] Deleted all songs")
    }
    
    // MARK: - Settings Operations
    
    func getSettings() throws -> AppSettings {
        let descriptor = FetchDescriptor<AppSettingsModel>()
        
        if let settingsModel = try modelContext.fetch(descriptor).first {
            return AppSettings(
                lastRefreshDate: settingsModel.lastRefreshDate,
                cachePruneDays: settingsModel.cachePruneDays,
                musicFolderBookmark: settingsModel.musicFolderBookmark
            )
        } else {
            // Create default settings
            let settings = AppSettings()
            let settingsModel = AppSettingsModel(
                lastRefreshDate: settings.lastRefreshDate,
                cachePruneDays: settings.cachePruneDays,
                musicFolderBookmark: settings.musicFolderBookmark
            )
            modelContext.insert(settingsModel)
            try modelContext.save()
            return settings
        }
    }
    
    func saveSettings(_ settings: AppSettings) throws {
        let descriptor = FetchDescriptor<AppSettingsModel>()
        
        if let settingsModel = try modelContext.fetch(descriptor).first {
            settingsModel.lastRefreshDate = settings.lastRefreshDate
            settingsModel.cachePruneDays = settings.cachePruneDays
            settingsModel.musicFolderBookmark = settings.musicFolderBookmark
        } else {
            let settingsModel = AppSettingsModel(
                lastRefreshDate: settings.lastRefreshDate,
                cachePruneDays: settings.cachePruneDays,
                musicFolderBookmark: settings.musicFolderBookmark
            )
            modelContext.insert(settingsModel)
        }
        
        try modelContext.save()
        print("✅ [SwiftDataService] Saved settings")
    }
    
    func getLastRefreshDate() throws -> Date? {
        let settings = try getSettings()
        return settings.lastRefreshDate
    }
    
    func setLastRefreshDate(_ date: Date) throws {
        var settings = try getSettings()
        settings.lastRefreshDate = date
        try saveSettings(settings)
    }
    
    func getMusicFolderBookmark() throws -> Data? {
        let settings = try getSettings()
        return settings.musicFolderBookmark
    }
    
    func setMusicFolderBookmark(_ bookmark: Data?) throws {
        var settings = try getSettings()
        settings.musicFolderBookmark = bookmark
        try saveSettings(settings)
    }
    
    // MARK: - Migration from JSON
    
    func migrateFromJSON() async throws {
        print("🔄 [SwiftDataService] Starting JSON migration...")
        
        // Check if we already have data
        let existingCount = try modelContext.fetchCount(FetchDescriptor<SongModel>())
        if existingCount > 0 {
            print("ℹ️ [SwiftDataService] Database already has \(existingCount) songs, skipping migration")
            return
        }
        
        // Try to load from old JSON database
        let oldService = DatabaseService.shared
        do {
            let songs = try await oldService.loadSongs()
            if !songs.isEmpty {
                print("📦 [SwiftDataService] Migrating \(songs.count) songs from JSON...")
                try saveSongs(songs)
                print("✅ [SwiftDataService] Migration complete!")
            } else {
                print("ℹ️ [SwiftDataService] No songs to migrate")
            }
            
            // Migrate settings
            let settings = try await oldService.getSettings()
            try saveSettings(settings)
            print("✅ [SwiftDataService] Settings migrated")
            
        } catch {
            print("⚠️ [SwiftDataService] No JSON data to migrate or migration failed: \(error)")
        }
    }
}
