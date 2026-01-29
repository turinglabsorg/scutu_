import SwiftUI
import UniformTypeIdentifiers

struct FolderPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showingDocumentPicker = false
    @State private var isSelecting = false
    @State private var error: String?
    
    let onFolderSelected: () -> Void
    
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            
            // Icon
            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 80))
                .foregroundStyle(Color.accentColor)
            
            // Title and description
            VStack(spacing: 12) {
                Text("Select Music Folder")
                    .font(.title)
                    .fontWeight(.bold)
                
                Text("Choose the folder in iCloud Drive where your music files are stored.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            
            // Error message
            if let error = error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding()
                    .background(Color.red.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal)
            }
            
            Spacer()
            
            // Select button
            Button {
                showingDocumentPicker = true
            } label: {
                HStack {
                    Image(systemName: "folder.badge.plus")
                    Text("Select Folder")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color.accentColor)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .disabled(isSelecting)
            .padding(.horizontal, 32)
            .padding(.bottom, 32)
        }
        .sheet(isPresented: $showingDocumentPicker) {
            DocumentPicker(
                onFolderSelected: { url in
                    handleFolderSelection(url)
                },
                onError: { errorMessage in
                    error = errorMessage
                }
            )
        }
    }
    
    private func handleFolderSelection(_ url: URL) {
        isSelecting = true
        error = nil
        
        Task {
            do {
                try await iCloudService.shared.setMusicFolder(url)
                
                // Don't wait for refresh - let it happen in background
                // The onboarding/library view will handle it
                Task {
                    await RefreshService.shared.refreshLibrary()
                }
                
                await MainActor.run {
                    isSelecting = false
                    onFolderSelected()
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                    isSelecting = false
                }
            }
        }
    }
}

struct DocumentPicker: UIViewControllerRepresentable {
    let onFolderSelected: (URL) -> Void
    let onError: (String) -> Void
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }
    
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: DocumentPicker
        
        init(parent: DocumentPicker) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                parent.onError("No folder selected")
                return
            }
            
            parent.onFolderSelected(url)
        }
        
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            // User cancelled
        }
    }
}

#Preview {
    FolderPickerView {
        // Folder selected
    }
}
