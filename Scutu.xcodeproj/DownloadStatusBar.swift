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
                            .fontWeight(.medium)
                            .foregroundStyle(.primary)
                        
                        Text(viewModel.currentFile)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(Int(viewModel.progress * 100))%")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(.primary)
                        
                        if viewModel.totalSize > 0 {
                            Text(viewModel.formattedProgress)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Color.accentColor.opacity(0.1)
                )
                
                GeometryReader { geometry in
                    Rectangle()
                        .fill(Color.accentColor)
                        .frame(width: geometry.size.width * viewModel.progress, height: 2)
                }
                .frame(height: 2)
            }
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

#Preview {
    VStack {
        let viewModel = DownloadStatusViewModel.shared
        DownloadStatusBar(viewModel: viewModel)
            .onAppear {
                viewModel.startDownload(fileName: "My Song - Artist.flac", fileSize: 45_000_000)
                
                Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { timer in
                    viewModel.updateProgress(
                        min(viewModel.progress + 0.05, 1.0),
                        downloaded: Int64(Double(45_000_000) * viewModel.progress)
                    )
                    
                    if viewModel.progress >= 1.0 {
                        timer.invalidate()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                            viewModel.completeDownload()
                        }
                    }
                }
            }
        
        Spacer()
    }
}
