import SwiftUI

struct DownloadStatusBar: View {
    @ObservedObject var viewModel: DownloadStatusViewModel
    
    var body: some View {
        if viewModel.isDownloading {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ProgressView()
                        .scaleEffect(0.8)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Downloading")
                            .font(.caption)
                            .fontWeight(.semibold)
                        
                        if let currentDownload = viewModel.currentDownload {
                            Text(currentDownload)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    
                    Spacer()
                    
                    if viewModel.totalCount > 1 {
                        Text("\(viewModel.downloadedCount)/\(viewModel.totalCount)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    } else {
                        Text("\(Int(viewModel.downloadProgress * 100))%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.1))
                
                ProgressView(value: viewModel.downloadProgress)
                    .progressViewStyle(.linear)
            }
        }
    }
}

#Preview {
    VStack {
        DownloadStatusBar(viewModel: {
            let vm = DownloadStatusViewModel.shared
            vm.startDownload(fileName: "Test Song.mp3", total: 1)
            vm.updateProgress(0.5, downloaded: 0)
            return vm
        }())
        
        Spacer()
    }
}
