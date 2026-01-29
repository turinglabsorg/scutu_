import Foundation
import BackgroundTasks
import UIKit

@MainActor
class RefreshService: ObservableObject {
    static let shared = RefreshService()

    private var cloudService: iCloudService {
        iCloudService.shared
    }
    private var metadataService: MetadataService {
        MetadataService.shared
    }
    private var databaseService: DatabaseService {
        DatabaseService.shared
    }
    private var cacheService: CacheService {
        CacheService.shared
    }

    private let refreshTaskIdentifier = "com.turinglabs.Scutu.refresh"
    private let cleanupTaskIdentifier = "com.turinglabs.Scutu.cleanup"

    @Published var isRefreshing = false
    @Published var refreshProgress: Double = 0
    @Published var lastRefreshDate: Date?
    @Published var refreshError: String?

    private var refreshTimer: Timer?
    private let refreshInterval: TimeInterval = 5 * 60 // 5 minutes
    
    // Completion handler to notify when refresh is done
    var onRefreshCompleted: (() -> Void)?

    init() {
        Task {
            lastRefreshDate = await databaseService.getLastRefreshDate()
        }
    }

    func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshTaskIdentifier, using: nil) { task in
            self.handleBackgroundRefresh(task: task as! BGAppRefreshTask)
        }

        BGTaskScheduler.shared.register(forTaskWithIdentifier: cleanupTaskIdentifier, using: nil) { task in
            self.handleBackgroundCleanup(task: task as! BGProcessingTask)
        }
    }

    func scheduleBackgroundTasks() {
        scheduleRefreshTask()
        scheduleCleanupTask()
    }

    private func scheduleRefreshTask() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: refreshInterval)

        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Failed to schedule refresh task
        }
    }

    private func scheduleCleanupTask() {
        let request = BGProcessingTaskRequest(identifier: cleanupTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 24 * 60 * 60) // Daily
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false

        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Failed to schedule cleanup task
        }
    }

    private func handleBackgroundRefresh(task: BGAppRefreshTask) {
        scheduleRefreshTask()

        let refreshTask = Task {
            await refreshLibrary()
        }

        task.expirationHandler = {
            refreshTask.cancel()
        }

        Task {
            _ = await refreshTask.value
            task.setTaskCompleted(success: true)
        }
    }

    private func handleBackgroundCleanup(task: BGProcessingTask) {
        scheduleCleanupTask()

        let cleanupTask = Task {
            try await cacheService.pruneOldCache()
        }

        task.expirationHandler = {
            cleanupTask.cancel()
        }

        Task {
            do {
                _ = try await cleanupTask.value
                task.setTaskCompleted(success: true)
            } catch {
                task.setTaskCompleted(success: false)
            }
        }
    }

    func startPeriodicRefresh() {
        stopPeriodicRefresh()

        refreshTimer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refreshLibrary()
            }
        }
    }

    func stopPeriodicRefresh() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    func refreshLibrary() async {
        await refreshLibrary(forceFullExtraction: false)
    }

    func refreshLibraryWithFullExtraction() async {
        await refreshLibrary(forceFullExtraction: true)
    }

    private func refreshLibrary(forceFullExtraction: Bool) async {
        guard !isRefreshing else { return }

        isRefreshing = true
        refreshProgress = 0
        refreshError = nil

        do {
            guard await cloudService.isAvailable else {
                throw iCloudError.notAvailable
            }

            let iCloudFiles = try await cloudService.discoverMusicFiles()
            let existingSongs = try await databaseService.loadSongs()

            let existingPaths = Set(existingSongs.map { $0.iCloudPath })
            let iCloudPaths = Set(iCloudFiles.map { $0.path })

            // Find new files
            let newFiles = iCloudFiles.filter { !existingPaths.contains($0.path) }

            // Find removed files
            let removedPaths = existingPaths.subtracting(iCloudPaths)

            var updatedSongs = existingSongs.filter { !removedPaths.contains($0.iCloudPath) }

            let totalWork = newFiles.count
            var completed = 0

            // Process new files - ONLY add basic metadata, no downloading
            for file in newFiles {
                let basicSong = await metadataService.extractMetadataWithoutDownload(from: file)
                updatedSongs.append(basicSong)
                completed += 1
                refreshProgress = Double(completed) / Double(max(totalWork, 1))
            }

            try await databaseService.saveSongs(updatedSongs)

            let now = Date()
            try await databaseService.setLastRefreshDate(now)
            lastRefreshDate = now

            refreshProgress = 1.0
            isRefreshing = false
            
            // Post notification to update UI
            NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
            
            onRefreshCompleted?()

        } catch {
            refreshError = error.localizedDescription
            isRefreshing = false
            
            // Still notify completion even on error
            onRefreshCompleted?()
        }
    }

    func fetchFullMetadata(for song: Song) async -> Song {
        let url = URL(fileURLWithPath: song.iCloudPath)

        do {
            var updatedSong = try await metadataService.extractMetadata(from: url)
            updatedSong = Song(
                id: song.id,
                iCloudPath: updatedSong.iCloudPath,
                localCachePath: song.localCachePath,
                title: updatedSong.title,
                artist: updatedSong.artist,
                album: updatedSong.album,
                albumArtist: updatedSong.albumArtist,
                trackNumber: updatedSong.trackNumber,
                discNumber: updatedSong.discNumber,
                duration: updatedSong.duration,
                genre: updatedSong.genre,
                year: updatedSong.year,
                artworkData: updatedSong.artworkData,
                fileSize: updatedSong.fileSize,
                lastModified: updatedSong.lastModified,
                metadataLastUpdated: Date(),
                isDownloaded: song.isDownloaded,
                downloadedAt: song.downloadedAt
            )

            try await databaseService.updateSong(updatedSong)
            return updatedSong
        } catch {
            return song
        }
    }

    func pruneCache() async -> Int {
        do {
            return try await cacheService.pruneOldCache()
        } catch {
            return 0
        }
    }
}
