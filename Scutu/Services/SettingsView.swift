import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = SettingsViewModel()
    @StateObject private var downloadStatusViewModel = DownloadStatusViewModel.shared
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Status bar for background operations
                if viewModel.isRefreshing {
                    BackgroundOperationStatusBar(viewModel: viewModel)
                }
                
            Form {
                Section {
                    if let folderPath = viewModel.selectedFolderPath {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Music Folder", systemImage: "folder.fill")
                                .font(.headline)
                            
                            Text(folderPath)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }
                        .padding(.vertical, 4)
                        
                        Button(role: .destructive) {
                            viewModel.clearMusicFolder()
                        } label: {
                            Label("Clear Selection", systemImage: "xmark.circle")
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("No Music Folder Selected", systemImage: "folder.badge.questionmark")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                            
                            Text("Select a folder to scan for your music library.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    
                    Button {
                        viewModel.showFolderPicker = true
                    } label: {
                        Label("Select Music Folder", systemImage: "folder.badge.plus")
                    }
                    
                } header: {
                    Text("Library Location")
                } footer: {
                    Text("Choose a folder on iCloud Drive or your device to scan for music files. Scutu supports MP3, M4A, AAC, WAV, FLAC, AIFF, and ALAC formats.")
                }
                
                Section {
                    HStack {
                        Text("Last Refresh")
                        Spacer()
                        if let lastRefresh = viewModel.lastRefreshDate {
                            Text(lastRefresh, style: .relative)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Never")
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    Button {
                        Task {
                            await viewModel.refreshLibrary()
                        }
                    } label: {
                        HStack {
                            Label("Refresh Library Now", systemImage: "arrow.clockwise")
                            if viewModel.isRefreshing {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(viewModel.isRefreshing || !viewModel.hasSelectedFolder || downloadStatusViewModel.isDownloading)
                    
                } header: {
                    Text("Library Management")
                } footer: {
                    Text("Refresh scans your music folder for new or removed files.")
                }
                
                Section {
                    HStack {
                        Text("Cache Prune Days")
                        Spacer()
                        Text("\(viewModel.cachePruneDays) days")
                            .foregroundStyle(.secondary)
                    }
                    
                    Stepper("", value: $viewModel.cachePruneDays, in: 1...30)
                        .labelsHidden()
                    
                    Button(role: .destructive) {
                        Task {
                            await viewModel.clearCache()
                        }
                    } label: {
                        Label("Clear Cache Now", systemImage: "trash")
                    }
                    
                } header: {
                    Text("Cache Management")
                } footer: {
                    Text("Downloaded music files are cached locally. Files older than the specified days will be automatically removed.")
                }
                
                Section {
                    LabeledContent("Version", value: viewModel.appVersion)
                } header: {
                    Text("About")
                }
            }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $viewModel.showFolderPicker) {
                DocumentPickerSheet { url in
                    Task {
                        await viewModel.selectMusicFolder(url)
                    }
                }
            }
            .alert("Error", isPresented: $viewModel.showError) {
                Button("OK") {
                    viewModel.errorMessage = nil
                }
            } message: {
                if let error = viewModel.errorMessage {
                    Text(error)
                }
            }
            .alert("Success", isPresented: $viewModel.showSuccess) {
                Button("OK") {
                    viewModel.successMessage = nil
                }
            } message: {
                if let message = viewModel.successMessage {
                    Text(message)
                }
            }
        }
    }
}

@MainActor
class SettingsViewModel: ObservableObject {
    @Published var selectedFolderPath: String?
    @Published var hasSelectedFolder = false
    @Published var lastRefreshDate: Date?
    @Published var cachePruneDays = 7
    @Published var isRefreshing = false
    @Published var refreshProgress: Double = 0
    @Published var showFolderPicker = false
    @Published var showError = false
    @Published var errorMessage: String?
    @Published var showSuccess = false
    @Published var successMessage: String?
    
    var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
    }
    
    init() {
        Task {
            await loadSettings()
        }
    }
    
    func loadSettings() async {
        let cloudService = iCloudService.shared
        let databaseService = DatabaseService.shared
        
        hasSelectedFolder = await cloudService.hasMusicFolderSelected()
        
        if hasSelectedFolder {
            if let url = try? await cloudService.getMusicFolderURL() {
                selectedFolderPath = url.path
            }
        }
        
        lastRefreshDate = await databaseService.getLastRefreshDate()
        
        if let settings = try? await databaseService.getSettings() {
            cachePruneDays = settings.cachePruneDays
        }
    }
    
    func selectMusicFolder(_ url: URL) async {
        let cloudService = iCloudService.shared
        
        do {
            try await cloudService.setMusicFolder(url)
            selectedFolderPath = url.path
            hasSelectedFolder = true
            showFolderPicker = false
            
            successMessage = "Music folder selected successfully. The library will now refresh."
            showSuccess = true
            
            // Trigger refresh in background - don't wait for it
            Task {
                await refreshLibrary()
            }
        } catch {
            errorMessage = "Failed to select folder: \(error.localizedDescription)"
            showError = true
        }
    }
    
    func clearMusicFolder() {
        Task {
            let databaseService = DatabaseService.shared
            
            do {
                try await databaseService.setMusicFolderBookmark(nil)
                selectedFolderPath = nil
                hasSelectedFolder = false
                
                successMessage = "Music folder selection cleared."
                showSuccess = true
            } catch {
                errorMessage = "Failed to clear folder: \(error.localizedDescription)"
                showError = true
            }
        }
    }
    
    func refreshLibrary() async {
        // Prevent concurrent operations
        guard !isRefreshing else {
            print("⚠️ [SettingsViewModel] Cannot refresh: another operation is in progress")
            return
        }
        
        let refreshService = RefreshService.shared
        let databaseService = DatabaseService.shared
        
        isRefreshing = true
        refreshProgress = 0
        
        defer {
            isRefreshing = false
            refreshProgress = 1.0
        }
        
        await refreshService.refreshLibrary()
        
        // Monitor progress
        while refreshService.isRefreshing {
            refreshProgress = refreshService.refreshProgress
            try? await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
        }
        
        lastRefreshDate = await databaseService.getLastRefreshDate()
        
        if let error = refreshService.refreshError {
            errorMessage = error
            showError = true
        }
    }
    
    func clearCache() async {
        let cacheService = CacheService.shared
        
        do {
            let count = try await cacheService.clearAllCache()
            successMessage = "Cleared \(count) cached files."
            showSuccess = true
        } catch {
            errorMessage = "Failed to clear cache: \(error.localizedDescription)"
            showError = true
        }
    }
}

// MARK: - Background Operation Status Bar
struct BackgroundOperationStatusBar: View {
    @ObservedObject var viewModel: SettingsViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ProgressView()
                    .scaleEffect(0.8)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Refreshing Library")
                        .font(.caption)
                        .fontWeight(.semibold)
                }
                
                Spacer()
                
                Text("\(Int(viewModel.refreshProgress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Color.accentColor.opacity(0.1))
            
            ProgressView(value: viewModel.refreshProgress)
                .progressViewStyle(.linear)
        }
    }
}

struct DocumentPickerSheet: UIViewControllerRepresentable {
    let onFolderSelected: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: DocumentPickerSheet
        
        init(_ parent: DocumentPickerSheet) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            parent.onFolderSelected(url)
        }
        
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.dismiss()
        }
    }
}

#Preview {
    SettingsView()
}
