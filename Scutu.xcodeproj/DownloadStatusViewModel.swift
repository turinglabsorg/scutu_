import Foundation
import SwiftUI

@MainActor
class DownloadStatusViewModel: ObservableObject {
    static let shared = DownloadStatusViewModel()
    
    @Published var isDownloading = false
    @Published var currentFile: String = ""
    @Published var progress: Double = 0
    @Published var downloadedSize: Int64 = 0
    @Published var totalSize: Int64 = 0
    
    var formattedProgress: String {
        if totalSize > 0 {
            let downloaded = ByteCountFormatter.string(fromByteCount: downloadedSize, countStyle: .file)
            let total = ByteCountFormatter.string(fromByteCount: totalSize, countStyle: .file)
            return "\(downloaded) / \(total)"
        } else {
            return "Downloading..."
        }
    }
    
    func startDownload(fileName: String, fileSize: Int64 = 0) {
        isDownloading = true
        currentFile = fileName
        progress = 0
        downloadedSize = 0
        totalSize = fileSize
    }
    
    func updateProgress(_ newProgress: Double, downloaded: Int64 = 0) {
        progress = newProgress
        if downloaded > 0 {
            downloadedSize = downloaded
        }
    }
    
    func completeDownload() {
        isDownloading = false
        currentFile = ""
        progress = 0
        downloadedSize = 0
        totalSize = 0
    }
}
