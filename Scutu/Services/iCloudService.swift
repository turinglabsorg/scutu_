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
        
        // Retry up to 3 times with proper cleanup between attempts
        let maxRetries = 3
        for retryCount in 0..<maxRetries {
            if retryCount > 0 {
                print("🔄 [iCloudService] Retry \(retryCount)/\(maxRetries) for: \(fileName)")
                
                // CRITICAL: Evict the file to release any locks before retrying
                do {
                    try fileManager.evictUbiquitousItem(at: url)
                    print("🗑️ [iCloudService] Evicted file to release locks: \(fileName)")
                    // Give iCloud a moment to clean up
                    try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                } catch {
                    print("⚠️ [iCloudService] Could not evict file (may not be needed): \(error)")
                }
            }
            
            do {
                return try await attemptDownload(url: url, fileName: fileName, retryCount: retryCount)
            } catch let error as iCloudError {
                if case .downloadFailed(let reason) = error {
                    print("⚠️ [iCloudService] Download attempt failed: \(reason)")
                    if retryCount < maxRetries - 1 {
                        continue
                    }
                }
                throw error
            }
        }
        
        throw iCloudError.downloadFailed("Failed after \(maxRetries) retries")
    }
    
    private func attemptDownload(url: URL, fileName: String, retryCount: Int) async throws -> URL {
        print("🔵 [iCloudService] === ATTEMPT \(retryCount + 1) START ===")
        print("🔵 [iCloudService] File path: \(url.path)")
        print("🔵 [iCloudService] File name: \(fileName)")
        
        var shouldEvict = false
        
        // Check current file status before starting
        do {
            let preCheck = try url.resourceValues(forKeys: [
                .ubiquitousItemDownloadingStatusKey,
                .ubiquitousItemIsDownloadingKey,
                .isUbiquitousItemKey,
                .fileSizeKey
            ])
            print("🔵 [iCloudService] Pre-check status: \(String(describing: preCheck.ubiquitousItemDownloadingStatus))")
            print("🔵 [iCloudService] Pre-check isDownloading: \(preCheck.ubiquitousItemIsDownloading ?? false)")
            print("🔵 [iCloudService] Pre-check isUbiquitous: \(preCheck.isUbiquitousItem ?? false)")
            if let size = preCheck.fileSize {
                print("🔵 [iCloudService] Pre-check file size: \(size) bytes")
            }
            
            // Check if file really exists with actual size
            if let size = preCheck.fileSize, size > 0 {
                print("🔍 [iCloudService] File has size (\(size) bytes)")
                
                // If status is .current, definitely use it
                if preCheck.ubiquitousItemDownloadingStatus == .current {
                    print("✅ [iCloudService] Status is .current - FILE IS READY!")
                    return url
                }
                
                // Status is not .current but file has size - it might still be usable
                // Test if file is actually readable WITHOUT blocking
                print("⚠️ [iCloudService] Status is \(String(describing: preCheck.ubiquitousItemDownloadingStatus))")
                print("🧪 [iCloudService] Will evict then download to force materialization")
                shouldEvict = true
            }
        } catch {
            print("⚠️ [iCloudService] Could not check pre-status: \(error)")
        }
        
        // FORCE iCloud to actually download by evicting first if it's a stub
        if shouldEvict {
            print("🗑️ [iCloudService] EVICTING first to force real download")
            do {
                try fileManager.evictUbiquitousItem(at: url)
                print("✅ [iCloudService] Evicted successfully")
                try await Task.sleep(nanoseconds: 500_000_000) // Wait 0.5s for eviction
            } catch {
                print("⚠️ [iCloudService] Evict failed (might be OK): \(error)")
            }
        }
        
        // NOW start the download
        do {
            try fileManager.startDownloadingUbiquitousItem(at: url)
            print("✅ [iCloudService] startDownloadingUbiquitousItem() called successfully")
        } catch {
            print("❌ [iCloudService] startDownloadingUbiquitousItem() FAILED: \(error)")
            // If start fails, check if file is already accessible (non-blocking only)
            if fileManager.fileExists(atPath: url.path) && fileManager.isReadableFile(atPath: url.path) {
                print("✅ [iCloudService] Start failed but file appears accessible - returning URL")
                return url
            }
            throw iCloudError.downloadFailed("Failed to start download: \(error.localizedDescription)")
        }
        
        // Give system a brief moment to initiate, then proceed to monitoring
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
        print("🔄 [iCloudService] Starting download monitoring loop")

        // Wait for download with aggressive stall detection
        return try await withCheckedThrowingContinuation { continuation in
            Task {
                var checkCount = 0
                let maxChecks = 60 // 30 seconds max per attempt
                let stallThreshold = 10 // 5 seconds without progress = stalled
                var checksWithoutProgress = 0
                var lastStatus: URLUbiquitousItemDownloadingStatus?
                var hasStartedDownloading = false
                var lastIsDownloading = false

                while checkCount < maxChecks {
                    try await Task.sleep(nanoseconds: 500_000_000) // Check every 0.5 seconds
                    checkCount += 1

                    do {
                        let values = try url.resourceValues(forKeys: [
                            .ubiquitousItemDownloadingStatusKey,
                            .ubiquitousItemIsDownloadingKey,
                            .ubiquitousItemDownloadingErrorKey,
                            .fileSizeKey
                        ])
                        
                        let currentStatus = values.ubiquitousItemDownloadingStatus
                        let isDownloading = values.ubiquitousItemIsDownloading == true
                        
                        // Log every second
                        if checkCount % 2 == 0 {
                            print("📊 [iCloudService] Check \(checkCount): status=\(String(describing: currentStatus)), isDownloading=\(isDownloading)")
                            if let size = values.fileSize {
                                print("📊 [iCloudService] File size: \(size) bytes")
                            }
                        }
                        
                        // CRITICAL: Check if file is actually readable with non-blocking test
                        if let size = values.fileSize, size > 0, !isDownloading {
                            // Only check if status indicates it might be ready
                            if currentStatus == .current || currentStatus == nil {
                                // Quick non-blocking readability check
                                if fileManager.fileExists(atPath: url.path) && fileManager.isReadableFile(atPath: url.path) {
                                    print("✅ [iCloudService] File has size (\(size) bytes) and appears readable - treating as complete!")
                                    await MainActor.run {
                                        DownloadStatusViewModel.shared.updateProgress(1.0)
                                    }
                                    print("✅ [iCloudService] === ATTEMPT \(retryCount + 1) SUCCESS (FILE AVAILABLE) ===")
                                    continuation.resume(returning: url)
                                    return
                                }
                            }
                        }

                        // Check for download errors
                        if let downloadError = values.ubiquitousItemDownloadingError {
                            print("❌ [iCloudService] Download error detected: \(downloadError)")
                            continuation.resume(throwing: iCloudError.downloadFailed(downloadError.localizedDescription))
                            return
                        }

                        // Track download status changes
                        let statusChanged = currentStatus != lastStatus
                        let downloadingChanged = isDownloading != lastIsDownloading
                        
                        if statusChanged || downloadingChanged {
                            print("🔄 [iCloudService] State change: status=\(String(describing: currentStatus)), isDownloading=\(isDownloading)")
                            checksWithoutProgress = 0
                        } else {
                            checksWithoutProgress += 1
                        }
                        
                        lastStatus = currentStatus
                        lastIsDownloading = isDownloading

                        // Track if download has started
                        if isDownloading {
                            if !hasStartedDownloading {
                                print("✅ [iCloudService] Download actively progressing: \(fileName)")
                                await MainActor.run {
                                    DownloadStatusViewModel.shared.updateProgress(0.2)
                                }
                            }
                            hasStartedDownloading = true
                            checksWithoutProgress = 0 // Reset stall counter
                            
                            // Update progress estimate
                            let progress = min(0.2 + (Double(checkCount) / Double(maxChecks)) * 0.7, 0.95)
                            await MainActor.run {
                                DownloadStatusViewModel.shared.updateProgress(progress)
                            }
                        }

                        // Check if download is complete
                        if currentStatus == .current {
                            print("🎉 [iCloudService] Status is .current, verifying file...")
                            if fileManager.fileExists(atPath: url.path) {
                                print("✅ [iCloudService] File exists at path")
                                if fileManager.isReadableFile(atPath: url.path) {
                                    print("✅ [iCloudService] File is readable")
                                    await MainActor.run {
                                        DownloadStatusViewModel.shared.updateProgress(1.0)
                                    }
                                    print("🎉 [iCloudService] === ATTEMPT \(retryCount + 1) SUCCESS ===")
                                    continuation.resume(returning: url)
                                    return
                                } else {
                                    print("❌ [iCloudService] File exists but NOT readable!")
                                }
                            } else {
                                print("❌ [iCloudService] File does NOT exist at path!")
                            }
                        }

                        // AGGRESSIVE STALL DETECTION
                        if checksWithoutProgress >= stallThreshold {
                            print("⚠️ [iCloudService] Download stalled (no progress for \(Double(checksWithoutProgress) * 0.5)s): \(fileName)")
                            
                            // Check if file is accessible before giving up
                            if fileManager.fileExists(atPath: url.path) && fileManager.isReadableFile(atPath: url.path) {
                                print("✅ [iCloudService] File accessible despite stall: \(fileName)")
                                continuation.resume(returning: url)
                                return
                            }
                            
                            print("❌ [iCloudService] === ATTEMPT \(retryCount + 1) STALLED ===")
                            continuation.resume(throwing: iCloudError.downloadFailed("Download stalled"))
                            return
                        }
                        
                        // Fast failure if not starting - but file might already be usable!
                        if !hasStartedDownloading && checkCount > 6 { // 3 seconds
                            print("⚠️ [iCloudService] Download not starting after 3s - testing if file is already usable")
                            
                            // Quick verification with tight timeout
                            print("🧪 [iCloudService] Attempting to verify file is readable...")
                            let verified = await Task.detached {
                                // Try with 2 second timeout
                                return await Task.detached {
                                    do {
                                        let handle = try FileHandle(forReadingFrom: url)
                                        let data = try handle.read(upToCount: 1024)
                                        try handle.close()
                                        return data != nil && (data?.count ?? 0) > 0
                                    } catch {
                                        return false
                                    }
                                }.result.get()
                            }.value
                            
                            if verified {
                                print("✅ [iCloudService] File is READABLE despite status - using it!")
                                continuation.resume(returning: url)
                                return
                            } else {
                                print("❌ [iCloudService] File is NOT readable - it's a stub, need retry with evict")
                                print("❌ [iCloudService] === ATTEMPT \(retryCount + 1) STUB DETECTED ===")
                                continuation.resume(throwing: iCloudError.downloadFailed("File is stub, needs eviction"))
                                return
                            }
                        }

                    } catch {
                        print("❌ [iCloudService] Error checking download status: \(error)")
                        continuation.resume(throwing: error)
                        return
                    }
                }

                print("⏱️ [iCloudService] === ATTEMPT \(retryCount + 1) TIMEOUT ===")
                continuation.resume(throwing: iCloudError.downloadFailed("Download timeout"))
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
