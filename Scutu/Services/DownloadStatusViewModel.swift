import Foundation
import Combine

@MainActor
class DownloadStatusViewModel: ObservableObject {
    static let shared = DownloadStatusViewModel()
    
    @Published var isDownloading = false
    @Published var currentDownload: String?
    @Published var downloadProgress: Double = 0
    @Published var downloadedCount: Int = 0
    @Published var totalCount: Int = 0
    @Published var errorMessage: String?
    
    private var downloadTask: Task<Void, Never>?
    
    private init() {}
    
    func startDownload(fileName: String, total: Int) {
        isDownloading = true
        currentDownload = fileName
        downloadProgress = 0
        downloadedCount = 0
        totalCount = total
        errorMessage = nil
    }
    
    func updateProgress(_ progress: Double, downloaded: Int = 0) {
        downloadProgress = min(max(progress, 0), 1.0) // Clamp between 0 and 1
        if downloaded > 0 {
            downloadedCount = downloaded
        }
    }
    
    // Convenience method for updating progress without downloaded count
    func updateProgress(_ progress: Double) {
        downloadProgress = min(max(progress, 0), 1.0) // Clamp between 0 and 1
    }
    
    func completeDownload() {
        // Add a small delay to show completion state
        downloadProgress = 1.0
        
        Task {
            try? await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
            reset()
        }
    }
    
    func failDownload(error: String) {
        errorMessage = error
        downloadProgress = 0
        
        // Clear error after 3 seconds
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000) // 3 seconds
            reset()
        }
    }
    
    func cancelDownload() {
        downloadTask?.cancel()
        reset()
    }
    
    private func reset() {
        isDownloading = false
        currentDownload = nil
        downloadProgress = 0
        downloadedCount = 0
        totalCount = 0
        errorMessage = nil
    }
}
