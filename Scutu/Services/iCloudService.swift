import Foundation
import UIKit

enum iCloudError: Error, LocalizedError {
    case notAvailable
    case containerNotFound
    case fileNotFound(String)
    case downloadFailed(String)
    case accessDenied

    var errorDescription: String? {
        switch self {
        case .notAvailable:
            return "iCloud is not available. Please sign in to iCloud in Settings."
        case .containerNotFound:
            return "iCloud Drive container not found."
        case .fileNotFound(let path):
            return "File not found: \(path)"
        case .downloadFailed(let reason):
            return "Download failed: \(reason)"
        case .accessDenied:
            return "Access to iCloud Drive was denied."
        }
    }
}

actor iCloudService {
    static let shared = iCloudService()

    private let fileManager = FileManager.default
    private let supportedExtensions = ["mp3", "m4a", "aac", "wav", "flac", "aiff", "alac"]
    private var databaseService: DatabaseService {
        DatabaseService.shared
    }
    private var selectedMusicFolderURL: URL?

    private var containerURL: URL? {
        fileManager.url(forUbiquityContainerIdentifier: nil)?.appendingPathComponent("Documents")
    }

    var isAvailable: Bool {
        fileManager.ubiquityIdentityToken != nil
    }

    func setMusicFolder(_ url: URL) async throws {
        // Start accessing the security-scoped resource
        guard url.startAccessingSecurityScopedResource() else {
            throw iCloudError.accessDenied
        }
        
        // Create a bookmark for persistent access
        let bookmark = try url.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        
        // Stop accessing since we'll use the bookmark later
        url.stopAccessingSecurityScopedResource()
        
        // Save the bookmark
        try await databaseService.setMusicFolderBookmark(bookmark)
        selectedMusicFolderURL = url
    }

    func getMusicFolderURL() async throws -> URL {
        guard isAvailable else {
            throw iCloudError.notAvailable
        }

        // Try to get the user-selected folder first
        if let bookmark = await databaseService.getMusicFolderBookmark() {
            var isStale = false
            if let url = try? URL(
                resolvingBookmarkData: bookmark,
                options: .withoutUI,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                selectedMusicFolderURL = url
                return url
            }
        }

        // Fallback to default iCloud Documents folder
        guard let container = containerURL else {
            throw iCloudError.containerNotFound
        }

        if !fileManager.fileExists(atPath: container.path) {
            try fileManager.createDirectory(at: container, withIntermediateDirectories: true)
        }

        return container
    }

    func hasMusicFolderSelected() async -> Bool {
        await databaseService.getMusicFolderBookmark() != nil
    }

    func discoverMusicFiles() async throws -> [URL] {
        let musicFolder = try await getMusicFolderURL()
        
        // Start accessing security-scoped resource if it's a user-selected folder
        let needsAccess = await databaseService.getMusicFolderBookmark() != nil
        if needsAccess {
            _ = musicFolder.startAccessingSecurityScopedResource()
        }
        
        defer {
            if needsAccess {
                musicFolder.stopAccessingSecurityScopedResource()
            }
        }
        
        return try await discoverFilesRecursively(in: musicFolder)
    }

    private func discoverFilesRecursively(in directory: URL) async throws -> [URL] {
        var musicFiles: [URL] = []

        let contents = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey],
            options: [.skipsHiddenFiles]
        )

        for url in contents {
            let resourceValues = try url.resourceValues(forKeys: [.isDirectoryKey])

            if resourceValues.isDirectory == true {
                let subFiles = try await discoverFilesRecursively(in: url)
                musicFiles.append(contentsOf: subFiles)
            } else {
                let ext = url.pathExtension.lowercased()
                if supportedExtensions.contains(ext) {
                    musicFiles.append(url)
                }
            }
        }

        return musicFiles
    }

    func downloadFile(at url: URL) async throws -> URL {
        let fileName = url.lastPathComponent
        print("🔵 [iCloudService] Starting download for: \(fileName)")
        
        // Get the music folder to ensure we have security scope access
        let musicFolder = try await getMusicFolderURL()
        
        // Start accessing security-scoped resource if needed
        let needsAccess = await databaseService.getMusicFolderBookmark() != nil
        if needsAccess {
            guard musicFolder.startAccessingSecurityScopedResource() else {
                print("❌ [iCloudService] Access denied for: \(fileName)")
                throw iCloudError.accessDenied
            }
        }
        
        defer {
            if needsAccess {
                musicFolder.stopAccessingSecurityScopedResource()
            }
        }
        
        // Verify the file exists and is accessible
        guard fileManager.fileExists(atPath: url.path) else {
            print("❌ [iCloudService] File not found: \(fileName)")
            throw iCloudError.fileNotFound(url.path)
        }
        
        print("✅ [iCloudService] File exists: \(fileName)")
        
        // Check if it's an iCloud file
        let resourceValues = try url.resourceValues(forKeys: [
            .ubiquitousItemDownloadingStatusKey,
            .isUbiquitousItemKey
        ])
        
        // If it's not an iCloud file, return immediately
        guard resourceValues.isUbiquitousItem == true else {
            print("ℹ️ [iCloudService] Not an iCloud file, returning immediately: \(fileName)")
            return url
        }
        
        print("☁️ [iCloudService] iCloud file detected: \(fileName)")
        
        // If it's already downloaded, return it
        if resourceValues.ubiquitousItemDownloadingStatus == .current {
            print("✅ [iCloudService] Already downloaded: \(fileName)")
            return url
        }

        print("📥 [iCloudService] Starting iCloud download: \(fileName)")
        
        // Start downloading the iCloud file
        do {
            try fileManager.startDownloadingUbiquitousItem(at: url)
            print("🔄 [iCloudService] Download initiated: \(fileName)")
        } catch {
            print("❌ [iCloudService] Failed to start download for \(fileName): \(error)")
            throw iCloudError.downloadFailed("Failed to start download: \(error.localizedDescription)")
        }

        // Wait for download to complete with progress reporting
        return try await withCheckedThrowingContinuation { continuation in
            Task {
                var attempts = 0
                let maxAttempts = 120 // 60 seconds max (reduced from 10 minutes)
                var lastStatus: URLUbiquitousItemDownloadingStatus?
                var hasStartedDownloading = false

                while attempts < maxAttempts {
                    try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                    
                    if attempts % 10 == 0 { // Log every 5 seconds
                        print("⏳ [iCloudService] Waiting for download (\(attempts/2)s): \(fileName)")
                    }

                    do {
                        let values = try url.resourceValues(forKeys: [
                            .ubiquitousItemDownloadingStatusKey,
                            .ubiquitousItemIsDownloadingKey,
                            .ubiquitousItemDownloadingErrorKey
                        ])

                        // Check for download errors
                        if let downloadError = values.ubiquitousItemDownloadingError {
                            print("❌ [iCloudService] Download error for \(fileName): \(downloadError)")
                            continuation.resume(throwing: iCloudError.downloadFailed(downloadError.localizedDescription))
                            return
                        }

                        // Track if download has ever started
                        if values.ubiquitousItemIsDownloading == true {
                            if !hasStartedDownloading {
                                print("🔄 [iCloudService] Download in progress: \(fileName)")
                            }
                            hasStartedDownloading = true
                        }

                        // Check if download is complete
                        if values.ubiquitousItemDownloadingStatus == .current {
                            // Verify file actually exists and is readable
                            if fileManager.fileExists(atPath: url.path) && fileManager.isReadableFile(atPath: url.path) {
                                print("✅ [iCloudService] Download complete: \(fileName)")
                                continuation.resume(returning: url)
                                return
                            }
                        }

                        // Track status changes
                        if let status = values.ubiquitousItemDownloadingStatus, status != lastStatus {
                            print("📊 [iCloudService] Status changed to \(status) for: \(fileName)")
                            lastStatus = status
                        }

                        // Check if download never started after multiple attempts
                        if !hasStartedDownloading && attempts > 10 {
                            print("⚠️ [iCloudService] Download not starting after \(attempts/2)s, checking file: \(fileName)")
                            // Try to use the file as-is if it exists
                            if fileManager.fileExists(atPath: url.path) && fileManager.isReadableFile(atPath: url.path) {
                                print("✅ [iCloudService] File accessible without download: \(fileName)")
                                continuation.resume(returning: url)
                                return
                            } else {
                                print("❌ [iCloudService] File not accessible: \(fileName)")
                                continuation.resume(throwing: iCloudError.downloadFailed("File not accessible"))
                                return
                            }
                        }

                        // Check if download stopped unexpectedly (only if it had started)
                        if hasStartedDownloading &&
                           values.ubiquitousItemIsDownloading == false && 
                           values.ubiquitousItemDownloadingStatus != .current {
                            print("❌ [iCloudService] Download stopped unexpectedly: \(fileName)")
                            continuation.resume(throwing: iCloudError.downloadFailed("Download stopped unexpectedly"))
                            return
                        }
                    } catch {
                        print("❌ [iCloudService] Error checking download status for \(fileName): \(error)")
                        continuation.resume(throwing: error)
                        return
                    }

                    attempts += 1
                }

                print("⏱️ [iCloudService] Download timeout for \(fileName) after \(maxAttempts/2) seconds")
                continuation.resume(throwing: iCloudError.downloadFailed("Download timed out after 60 seconds"))
            }
        }
    }

    func getFileStatus(at url: URL) throws -> FileDownloadStatus {
        let resourceValues = try url.resourceValues(forKeys: [
            .ubiquitousItemDownloadingStatusKey,
            .ubiquitousItemIsDownloadingKey,
            .ubiquitousItemDownloadRequestedKey
        ])

        if resourceValues.ubiquitousItemDownloadingStatus == .current {
            return .downloaded
        } else if resourceValues.ubiquitousItemIsDownloading == true {
            return .downloading
        } else if resourceValues.ubiquitousItemDownloadRequested == true {
            return .pending
        } else {
            return .notDownloaded
        }
    }

    func getFileModificationDate(at url: URL) throws -> Date? {
        let resourceValues = try url.resourceValues(forKeys: [.contentModificationDateKey])
        return resourceValues.contentModificationDate
    }

    func getFileSize(at url: URL) throws -> Int64 {
        let resourceValues = try url.resourceValues(forKeys: [.fileSizeKey, .totalFileSizeKey])
        return Int64(resourceValues.totalFileSize ?? resourceValues.fileSize ?? 0)
    }
    
    func evictFile(at url: URL) async throws {
        let fileName = url.lastPathComponent
        print("🗑️ [iCloudService] Evicting file: \(fileName)")
        
        // Check if it's an iCloud file
        let resourceValues = try url.resourceValues(forKeys: [.isUbiquitousItemKey])
        
        guard resourceValues.isUbiquitousItem == true else {
            print("ℹ️ [iCloudService] Not an iCloud file, skipping eviction: \(fileName)")
            // Not an iCloud file, nothing to evict
            return
        }
        
        // Evict the local copy while keeping it in iCloud
        try fileManager.evictUbiquitousItem(at: url)
        print("✅ [iCloudService] Successfully evicted: \(fileName)")
    }
}

enum FileDownloadStatus {
    case notDownloaded
    case pending
    case downloading
    case downloaded
}
