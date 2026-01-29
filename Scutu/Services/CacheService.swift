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
            DownloadStatusViewModel.shared.startDownload(
                fileName: iCloudURL.lastPathComponent,
                total: 1
            )
        }
        
        do {
            let downloadedURL = try await cloudService.downloadFile(at: iCloudURL)

            let cacheFileName = "\(song.id.uuidString).\(iCloudURL.pathExtension)"
            let cacheURL = cacheDirectory.appendingPathComponent(cacheFileName)

            if fileManager.fileExists(atPath: cacheURL.path) {
                try fileManager.removeItem(at: cacheURL)
            }

            try fileManager.copyItem(at: downloadedURL, to: cacheURL)

            var updatedSong = song
            updatedSong.localCachePath = cacheURL.path
            updatedSong.isDownloaded = true
            updatedSong.downloadedAt = Date()

            try await databaseService.updateSong(updatedSong)
            
            // Notify download complete
            await MainActor.run {
                DownloadStatusViewModel.shared.completeDownload()
                // Notify library to refresh UI
                NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
            }

            return (cacheURL, updatedSong)
        } catch {
            // Show error in status bar
            await MainActor.run {
                let errorMessage: String
                if let iCloudError = error as? iCloudError {
                    errorMessage = iCloudError.errorDescription ?? "Download failed"
                } else {
                    errorMessage = error.localizedDescription
                }
                DownloadStatusViewModel.shared.failDownload(error: errorMessage)
            }
            throw error
        }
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
