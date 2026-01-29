import SwiftUI

struct DownloadStatusBar: View {
    @ObservedObject var viewModel: DownloadStatusViewModel
    
    var body: some View {
        if viewModel.isDownloading || viewModel.errorMessage != nil {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if let error = viewModel.errorMessage {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                            .imageScale(.medium)
                    } else {
                        ProgressView()
                            .scaleEffect(0.8)
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        if let error = viewModel.errorMessage {
                            Text("Download Failed")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(.red)
                            
                            Text(error)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        } else {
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
                    }
                    
                    Spacer()
                    
                    if viewModel.errorMessage == nil {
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
                    
                    Button(action: {
                        viewModel.cancelDownload()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .imageScale(.medium)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(
                    (viewModel.errorMessage != nil ? Color.red.opacity(0.1) : Color.accentColor.opacity(0.1))
                )
                
                if viewModel.errorMessage == nil {
                    ProgressView(value: viewModel.downloadProgress)
                        .progressViewStyle(.linear)
                        .tint(viewModel.downloadProgress >= 1.0 ? .green : .accentColor)
                }
            }
            .transition(.move(edge: .top).combined(with: .opacity))
            .animation(.easeInOut(duration: 0.3), value: viewModel.isDownloading)
            .animation(.easeInOut(duration: 0.3), value: viewModel.errorMessage)
        }
    }
}

#Preview("Downloading") {
    VStack {
        DownloadStatusBar(viewModel: {
            let vm = DownloadStatusViewModel.shared
            vm.startDownload(fileName: "Test Song.mp3", total: 1)
            vm.updateProgress(0.5)
            return vm
        }())
        
        Spacer()
    }
}

#Preview("Error") {
    VStack {
        DownloadStatusBar(viewModel: {
            let vm = DownloadStatusViewModel.shared
            vm.startDownload(fileName: "Test Song.mp3", total: 1)
            vm.failDownload(error: "Network connection lost")
            return vm
        }())
        
        Spacer()
    }
}

#Preview("Complete") {
    VStack {
        DownloadStatusBar(viewModel: {
            let vm = DownloadStatusViewModel.shared
            vm.startDownload(fileName: "Test Song.mp3", total: 1)
            vm.updateProgress(1.0)
            return vm
        }())
        
        Spacer()
    }
}
