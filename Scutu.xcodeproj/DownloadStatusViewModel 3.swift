import Foundation
import Combine

@MainActor
class DownloadStatusViewModel: ObservableObject {
    static let shared = DownloadStatusViewModel()
    
    @Published var isDownloading = false
    @Published var currentDownload: String?
    @Published var downloadProgress: Double = 0
    
    private init() {}
    
    func startDownload(fileName: String) {
        isDownloading = true
        currentDownload = fileName
        downloadProgress = 0
    }
    
    func updateProgress(_ progress: Double) {
        downloadProgress = progress
    }
    
    func completeDownload() {
        isDownloading = false
        currentDownload = nil
        downloadProgress = 0
    }
}
