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
    
    private init() {}
    
    func startDownload(fileName: String, total: Int) {
        isDownloading = true
        currentDownload = fileName
        downloadProgress = 0
        downloadedCount = 0
        totalCount = total
    }
    
    func updateProgress(_ progress: Double, downloaded: Int) {
        downloadProgress = progress
        downloadedCount = downloaded
    }
    
    func completeDownload() {
        isDownloading = false
        currentDownload = nil
        downloadProgress = 0
        downloadedCount = 0
        totalCount = 0
    }
}
