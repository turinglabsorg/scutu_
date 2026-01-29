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
                
                // Step 2: Process songs that need metadata extraction
                // We check each song dynamically to handle restarts correctly
                var processedCount = 0
                var successCount = 0
                var skippedCount = 0
                
                // Count total songs needing metadata
                let songsNeedingMetadata = existingSongs.filter { song in
                    song.duration == 0 || song.artworkData == nil
                }
                
                let remaining = songsNeedingMetadata.count
                
                print("📊 [MetadataDownloadService] Remaining: \(remaining) songs")
                
                if remaining == 0 {
                    print("✅ [MetadataDownloadService] All metadata extracted!")
                    await MainActor.run {
                        self.totalCount = 0
                        NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
                    }
                    return
                }
                
                await MainActor.run {
                    self.totalCount = remaining
                    self.processedCount = 0
                    self.currentFileName = "Remaining: \(remaining) files"
                }
                
                // Process ONLY the first song that needs metadata, then restart
                guard let songToProcess = songsNeedingMetadata.first else {
                    return
                }
                
                let url = URL(fileURLWithPath: songToProcess.iCloudPath)
                let fileName = url.lastPathComponent
                
                print("📦 [MetadataDownloadService] Processing: \(fileName) (Remaining: \(remaining))")
                print("   Before: artist=\(songToProcess.artist), album=\(songToProcess.album), duration=\(songToProcess.duration), hasArtwork=\(songToProcess.artworkData != nil)")
                
                await MainActor.run {
                    self.currentFileName = fileName
                }
                
                do {
                    // Extract metadata with timeout
                    let updatedMetadata = try await withTimeout(seconds: 60) {
                        try await metadataService.extractMetadataAndEvict(from: url)
                    }
                    
                    print("   Extracted: artist=\(updatedMetadata.artist), album=\(updatedMetadata.album), duration=\(updatedMetadata.duration), hasArtwork=\(updatedMetadata.artworkData != nil)")
                    
                    // Check if extraction succeeded
                    let extractionSucceeded = updatedMetadata.artist != "Unknown Artist" || 
                                             updatedMetadata.album != "Unknown Album" || 
                                             updatedMetadata.duration > 0
                    
                    if !extractionSucceeded {
                        print("⚠️ [MetadataDownloadService] Metadata extraction failed for \(fileName)")
                    } else {
                        // Update the song
                        let updatedSong = Song(
                            id: songToProcess.id,
                            iCloudPath: updatedMetadata.iCloudPath,
                            localCachePath: songToProcess.localCachePath,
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
                            isDownloaded: songToProcess.isDownloaded,
                            downloadedAt: songToProcess.downloadedAt
                        )
                        
                        print("   After: artist=\(updatedSong.artist), album=\(updatedSong.album), duration=\(updatedSong.duration), hasArtwork=\(updatedSong.artworkData != nil)")
                        
                        // Save ONLY this one song
                        try await databaseService.updateSong(updatedSong)
                        
                        print("✅ [MetadataDownloadService] Saved: \(fileName)")
                    }
                    
                } catch {
                    print("❌ [MetadataDownloadService] Error processing \(fileName): \(error)")
                }
                
                // RESTART the whole process to get fresh state
                print("🔄 [MetadataDownloadService] Restarting process for next file...")
                await MainActor.run {
                    // Small delay to let everything settle
                    Task {
                        try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                        await self.downloadAllMetadata()
                    }
                }
                
            } catch {
                print("❌ [MetadataDownloadService] Error: \(error.localizedDescription)")
                await MainActor.run {
                    self.errorMessage = "Failed: \(error.localizedDescription)"
                    NotificationCenter.default.post(name: NSNotification.Name("LibraryDidUpdate"), object: nil)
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
