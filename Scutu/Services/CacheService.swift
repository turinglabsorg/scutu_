import Foundation

actor CacheService {
    static let shared = CacheService()

    private let fileManager = FileManager.default
    private var databaseService: DatabaseService {
        DatabaseService.shared
    }
    private var cloudService: iCloudService {
        iCloudService.shared
    }

    private let cacheRetentionDays = 7

    private var cacheDirectory: URL {
        let cachesDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return cachesDir.appendingPathComponent("AudioCache", isDirectory: true)
    }

    init() {
        Task {
            await ensureCacheDirectoryExists()
        }
    }

    private func ensureCacheDirectoryExists() {
        if !fileManager.fileExists(atPath: cacheDirectory.path) {
            try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        }
    }

    func getCachedFileURL(for song: Song) -> URL? {
        guard let localPath = song.localCachePath else { return nil }
        let url = URL(fileURLWithPath: localPath)
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func downloadAndCache(song: Song) async throws -> (URL, Song) {
        let iCloudURL = URL(fileURLWithPath: song.iCloudPath)
        
        // Notify download started
        await MainActor.run {
            print("📊 [CacheService] Starting download status for: \(iCloudURL.lastPathComponent)")
            DownloadStatusViewModel.shared.startDownload(
                fileName: iCloudURL.lastPathComponent,
                total: 1
            )
        }
        
        do {
            print("🔵 [CacheService] Attempting to download: \(iCloudURL.lastPathComponent)")
            let downloadedURL = try await cloudService.downloadFile(at: iCloudURL)
            print("📥 [CacheService] Download completed, got URL: \(downloadedURL.path)")
            
            // Verify the file is actually accessible
            guard fileManager.fileExists(atPath: downloadedURL.path) else {
                throw iCloudError.fileNotFound(downloadedURL.path)
            }
            
            guard fileManager.isReadableFile(atPath: downloadedURL.path) else {
                throw iCloudError.accessDenied
            }

            let cacheFileName = "\(song.id.uuidString).\(iCloudURL.pathExtension)"
            let cacheURL = cacheDirectory.appendingPathComponent(cacheFileName)

            if fileManager.fileExists(atPath: cacheURL.path) {
                print("🗑️ [CacheService] Removing existing cache file")
                try fileManager.removeItem(at: cacheURL)
            }

            print("📋 [CacheService] Copying to cache: \(cacheURL.lastPathComponent)")
            do {
                try fileManager.copyItem(at: downloadedURL, to: cacheURL)
                print("✅ [CacheService] Copy successful")
            } catch {
                print("❌ [CacheService] Copy failed: \(error.localizedDescription)")
                throw error
            }
            
            // Verify the cached file
            guard fileManager.fileExists(atPath: cacheURL.path) else {
                throw NSError(domain: "CacheService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "Cached file not found after copy"
                ])
            }

            // Extract full metadata from the cached file
            print("🎵 [CacheService] Extracting metadata from cached file")
            let metadataService = MetadataService.shared
            let extractedMetadata = try await metadataService.extractMetadataAndEvict(from: cacheURL)
            
            // Merge the extracted metadata with download info, preserving ID
            var updatedSong = Song(
                id: song.id,
                iCloudPath: song.iCloudPath,
                localCachePath: cacheURL.path,
                title: extractedMetadata.title,
                artist: extractedMetadata.artist,
                album: extractedMetadata.album,
                albumArtist: extractedMetadata.albumArtist,
                trackNumber: extractedMetadata.trackNumber,
                discNumber: extractedMetadata.discNumber,
                duration: extractedMetadata.duration,
                genre: extractedMetadata.genre,
                year: extractedMetadata.year,
                artworkData: extractedMetadata.artworkData,
                fileSize: extractedMetadata.fileSize,
                lastModified: extractedMetadata.lastModified,
                metadataLastUpdated: Date(),
                isDownloaded: true,
                downloadedAt: Date()
            )

            print("💾 [CacheService] Updating database with metadata")
            try await databaseService.updateSong(updatedSong)
            
            // Notify download complete
            await MainActor.run {
                print("✅ [CacheService] Notifying download complete")
                DownloadStatusViewModel.shared.completeDownload()
                // Database update will trigger its own LibraryDidUpdate notification
            }
            
            print("✅ [CacheService] Successfully cached with metadata: \(iCloudURL.lastPathComponent)")
            return (cacheURL, updatedSong)
        } catch {
            print("❌ [CacheService] Download failed for \(iCloudURL.lastPathComponent): \(error)")
            print("❌ [CacheService] Error details: \(error)")
            
            // Show error in status bar
            await MainActor.run {
                let errorMessage: String
                if let iCloudError = error as? iCloudError {
                    errorMessage = iCloudError.errorDescription ?? "Download failed"
                } else {
                    errorMessage = error.localizedDescription
                }
                print("📢 [CacheService] Notifying download failure: \(errorMessage)")
                DownloadStatusViewModel.shared.failDownload(error: errorMessage)
            }
            throw error
        }
    }
    
    func downloadMultipleSongs(_ songs: [Song]) async throws -> [Song] {
        let songsToDownload = songs.filter { !$0.isDownloaded }
        
        guard !songsToDownload.isEmpty else {
            print("ℹ️ [CacheService] All songs already downloaded")
            return songs
        }
        
        print("📦 [CacheService] Downloading \(songsToDownload.count) songs")
        
        var updatedSongs = songs
        
        for (index, song) in songsToDownload.enumerated() {
            // Update progress
            await MainActor.run {
                DownloadStatusViewModel.shared.startDownload(
                    fileName: "\(index + 1) of \(songsToDownload.count)",
                    total: songsToDownload.count
                )
                DownloadStatusViewModel.shared.updateProgress(
                    Double(index) / Double(songsToDownload.count),
                    downloaded: index
                )
            }
            
            do {
                let (_, downloadedSong) = try await downloadAndCacheInternal(song: song)
                
                // Update the song in the array
                if let originalIndex = updatedSongs.firstIndex(where: { $0.id == song.id }) {
                    updatedSongs[originalIndex] = downloadedSong
                }
                
                print("✅ [CacheService] Downloaded \(index + 1)/\(songsToDownload.count): \(song.title)")
            } catch {
                print("❌ [CacheService] Failed to download \(song.title): \(error)")
                // Continue with next song
            }
        }
        
        // Complete download
        await MainActor.run {
            DownloadStatusViewModel.shared.completeDownload()
            // Database updates will trigger LibraryDidUpdate notification
        }
        
        print("✅ [CacheService] Batch download complete")
        return updatedSongs
    }
    
    // Internal method without download status updates (used by downloadMultipleSongs)
    private func downloadAndCacheInternal(song: Song) async throws -> (URL, Song) {
        let iCloudURL = URL(fileURLWithPath: song.iCloudPath)
        
        print("🔵 [CacheService] Downloading: \(iCloudURL.lastPathComponent)")
        let downloadedURL = try await cloudService.downloadFile(at: iCloudURL)
        
        // Verify the file is actually accessible
        guard fileManager.fileExists(atPath: downloadedURL.path) else {
            throw iCloudError.fileNotFound(downloadedURL.path)
        }
        
        guard fileManager.isReadableFile(atPath: downloadedURL.path) else {
            throw iCloudError.accessDenied
        }

        let cacheFileName = "\(song.id.uuidString).\(iCloudURL.pathExtension)"
        let cacheURL = cacheDirectory.appendingPathComponent(cacheFileName)

        if fileManager.fileExists(atPath: cacheURL.path) {
            try fileManager.removeItem(at: cacheURL)
        }

        try fileManager.copyItem(at: downloadedURL, to: cacheURL)
        
        // Verify the cached file
        guard fileManager.fileExists(atPath: cacheURL.path) else {
            throw NSError(domain: "CacheService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Cached file not found after copy"
            ])
        }

        // Extract full metadata from the cached file
        print("🎵 [CacheService] Extracting metadata from cached file: \(song.title)")
        let metadataService = MetadataService.shared
        let extractedMetadata = try await metadataService.extractMetadataAndEvict(from: cacheURL)
        
        // Merge the extracted metadata with download info, preserving ID
        var updatedSong = Song(
            id: song.id,
            iCloudPath: song.iCloudPath,
            localCachePath: cacheURL.path,
            title: extractedMetadata.title,
            artist: extractedMetadata.artist,
            album: extractedMetadata.album,
            albumArtist: extractedMetadata.albumArtist,
            trackNumber: extractedMetadata.trackNumber,
            discNumber: extractedMetadata.discNumber,
            duration: extractedMetadata.duration,
            genre: extractedMetadata.genre,
            year: extractedMetadata.year,
            artworkData: extractedMetadata.artworkData,
            fileSize: extractedMetadata.fileSize,
            lastModified: extractedMetadata.lastModified,
            metadataLastUpdated: Date(),
            isDownloaded: true,
            downloadedAt: Date()
        )

        try await databaseService.updateSong(updatedSong)
        
        return (cacheURL, updatedSong)
    }

    func pruneOldCache() async throws -> Int {
        ensureCacheDirectoryExists()

        var songs = try await databaseService.loadSongs()
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -cacheRetentionDays, to: Date())!
        var prunedCount = 0

        for (index, song) in songs.enumerated() {
            guard song.isDownloaded,
                  let downloadedAt = song.downloadedAt,
                  downloadedAt < cutoffDate,
                  let localPath = song.localCachePath else {
                continue
            }

            let fileURL = URL(fileURLWithPath: localPath)

            if fileManager.fileExists(atPath: fileURL.path) {
                try? fileManager.removeItem(at: fileURL)
            }

            songs[index].localCachePath = nil
            songs[index].isDownloaded = false
            songs[index].downloadedAt = nil
            prunedCount += 1
        }

        if prunedCount > 0 {
            try await databaseService.saveSongs(songs)
            
            // Notify library to refresh UI
            await MainActor.run {
                NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
            }
        }

        try await cleanOrphanedCacheFiles(validSongs: songs)

        return prunedCount
    }

    private func cleanOrphanedCacheFiles(validSongs: [Song]) async throws {
        ensureCacheDirectoryExists()

        let validCachePaths = Set(validSongs.compactMap { $0.localCachePath })

        let cachedFiles = try fileManager.contentsOfDirectory(
            at: cacheDirectory,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        )

        for fileURL in cachedFiles {
            if !validCachePaths.contains(fileURL.path) {
                try? fileManager.removeItem(at: fileURL)
            }
        }
    }

    func getCacheSize() async -> Int64 {
        ensureCacheDirectoryExists()

        var totalSize: Int64 = 0

        guard let files = try? fileManager.contentsOfDirectory(
            at: cacheDirectory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: .skipsHiddenFiles
        ) else {
            return 0
        }

        for fileURL in files {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                totalSize += Int64(size)
            }
        }

        return totalSize
    }

    func clearAllCache() async throws -> Int {
        ensureCacheDirectoryExists()

        var songs = try await databaseService.loadSongs()
        var clearedCount = 0

        for index in songs.indices {
            if songs[index].isDownloaded {
                clearedCount += 1
            }
            songs[index].localCachePath = nil
            songs[index].isDownloaded = false
            songs[index].downloadedAt = nil
        }

        try await databaseService.saveSongs(songs)

        if fileManager.fileExists(atPath: cacheDirectory.path) {
            try fileManager.removeItem(at: cacheDirectory)
        }

        ensureCacheDirectoryExists()
        
        // Notify library to refresh UI
        await MainActor.run {
            NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
        }
        
        return clearedCount
    }

    var formattedCacheSize: String {
        get async {
            let size = await getCacheSize()
            return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
        }
    }
}
