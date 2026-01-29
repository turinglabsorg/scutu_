import Foundation
import SwiftUI

// MARK: - Timeout Error
struct TimeoutError: Error {
    let message: String
}

// MARK: - Timeout Helper
func withTimeout<T>(seconds: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        // Add the actual operation
        group.addTask {
            try await operation()
        }
        
        // Add timeout task
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw TimeoutError(message: "Operation timed out after \(seconds) seconds")
        }
        
        // Return the first one to complete
        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}

@MainActor
class MetadataDownloadService: ObservableObject {
    static let shared = MetadataDownloadService()
    
    @Published var isDownloading = false
    @Published var progress: Double = 0
    @Published var processedCount = 0
    @Published var totalCount = 0
    @Published var currentFileName = ""
    @Published var errorMessage: String?
    
    private init() {}
    
    func downloadAllMetadata() async {
        // Prevent concurrent operations
        guard !isDownloading else {
            print("⚠️ [MetadataDownloadService] Already downloading metadata")
            return
        }
        
        let cloudService = iCloudService.shared
        let metadataService = MetadataService.shared
        let databaseService = DatabaseService.shared
        
        isDownloading = true
        progress = 0
        processedCount = 0
        totalCount = 0
        errorMessage = nil
        
        defer {
            Task { @MainActor in
                self.isDownloading = false
                self.progress = 1.0
                self.currentFileName = ""
            }
        }
        
        // Run the actual work on a background task to avoid blocking main actor
        await Task.detached(priority: .userInitiated) {
            do {
                // Step 1: Sync with iCloud Drive
                guard await cloudService.isAvailable else {
                    await MainActor.run {
                        self.errorMessage = "iCloud is not available"
                    }
                    return
                }
                
                let iCloudFiles = try await cloudService.discoverMusicFiles()
                var existingSongs = try await databaseService.loadSongs()
                
                let existingPaths = Set(existingSongs.map { $0.iCloudPath })
                let iCloudPaths = Set(iCloudFiles.map { $0.path })
                
                // Find new files and add them with basic metadata
                let newFiles = iCloudFiles.filter { !existingPaths.contains($0.path) }
                for file in newFiles {
                    let basicSong = await metadataService.extractMetadataWithoutDownload(from: file)
                    existingSongs.append(basicSong)
                }
                
                // Find removed files
                let removedPaths = existingPaths.subtracting(iCloudPaths)
                existingSongs.removeAll { removedPaths.contains($0.iCloudPath) }
                
                // Save the updated library
                try await databaseService.saveSongs(existingSongs)
                
                // Step 2: Filter songs that need metadata extraction
                // Skip songs that already have complete metadata
                // Store the original indices to update the correct songs
                let songsNeedingMetadata: [(originalIndex: Int, song: Song)] = existingSongs.enumerated().compactMap { index, song in
                    // Consider metadata incomplete if missing key fields
                    let needsMetadata = song.artist == "Unknown Artist" ||
                                       song.album == "Unknown Album" ||
                                       song.duration == 0 ||
                                       song.artworkData == nil
                    
                    return needsMetadata ? (index, song) : nil
                }
                
                let totalCount = songsNeedingMetadata.count
                
                print("📊 [MetadataDownloadService] Found \(totalCount) songs needing metadata out of \(existingSongs.count) total")
                
                await MainActor.run {
                    self.totalCount = totalCount
                }
                
                var processedCount = 0
                
                // Process only songs that need metadata
                for (originalIndex, song) in songsNeedingMetadata {
                    processedCount += 1
                    
                    let url = URL(fileURLWithPath: song.iCloudPath)
                    let fileName = url.lastPathComponent
                    
                    print("📦 [MetadataDownloadService] Processing \(processedCount)/\(totalCount): \(fileName) (index: \(originalIndex))")
                    
                    // Update UI on main actor
                    await MainActor.run {
                        self.processedCount = processedCount
                        self.progress = Double(processedCount) / Double(max(totalCount, 1))
                        self.currentFileName = fileName
                    }
                    
                    do {
                        // Add timeout to prevent hanging indefinitely
                        let updatedMetadata = try await withTimeout(seconds: 60) {
                            try await metadataService.extractMetadataAndEvict(from: url)
                        }
                        
                        // Preserve ID and download status
                        let updatedSong = Song(
                            id: song.id,
                            iCloudPath: updatedMetadata.iCloudPath,
                            localCachePath: song.localCachePath,
                            title: updatedMetadata.title,
                            artist: updatedMetadata.artist,
                            album: updatedMetadata.album,
                            albumArtist: updatedMetadata.albumArtist,
                            trackNumber: updatedMetadata.trackNumber,
                            discNumber: updatedMetadata.discNumber,
                            duration: updatedMetadata.duration,
                            genre: updatedMetadata.genre,
                            year: updatedMetadata.year,
                            artworkData: updatedMetadata.artworkData,
                            fileSize: updatedMetadata.fileSize,
                            lastModified: updatedMetadata.lastModified,
                            metadataLastUpdated: Date(),
                            isDownloaded: song.isDownloaded,
                            downloadedAt: song.downloadedAt
                        )
                        
                        // Update the song in the ORIGINAL array using the correct index
                        existingSongs[originalIndex] = updatedSong
                        
                        // Update in database immediately
                        try await databaseService.updateSong(updatedSong)
                        
                        print("✅ [MetadataDownloadService] Successfully processed: \(fileName)")
                    } catch is TimeoutError {
                        print("⏱️ [MetadataDownloadService] Timeout processing \(fileName) - skipping")
                    } catch {
                        // Skip this song if extraction fails
                        print("❌ [MetadataDownloadService] Failed to extract metadata for \(fileName): \(error.localizedDescription)")
                    }
                }
                
                // Final save
                try await databaseService.saveSongs(existingSongs)
                
                await MainActor.run {
                    // IMPORTANT: Trigger library reload to refresh UI
                    NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
                }
                
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to download metadata: \(error.localizedDescription)"
                }
            }
        }.value
    }
    
    func cancel() {
        isDownloading = false
        progress = 0
        processedCount = 0
        totalCount = 0
        currentFileName = ""
    }
}

// MARK: - Metadata Download Status Bar
struct MetadataDownloadStatusBar: View {
    @ObservedObject var service: MetadataDownloadService
    
    var body: some View {
        if service.isDownloading {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ProgressView()
                        .scaleEffect(0.8)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Downloading Metadata")
                            .font(.caption)
                            .fontWeight(.semibold)
                        
                        if !service.currentFileName.isEmpty {
                            Text(service.currentFileName)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    
                    Spacer()
                    
                    if service.totalCount > 0 {
                        Text("\(service.processedCount)/\(service.totalCount)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    } else {
                        Text("\(Int(service.progress * 100))%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    
                    Button {
                        service.cancel()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 16))
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color.blue.opacity(0.1))
                
                ProgressView(value: service.progress)
                    .progressViewStyle(.linear)
            }
        }
    }
}
