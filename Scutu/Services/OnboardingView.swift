import SwiftUI

struct OnboardingView: View {
    @Binding var isPresented: Bool
    @ObservedObject private var refreshService = RefreshService.shared
    @State private var currentPage = 0
    @State private var showFolderPicker = false
    @State private var isSelectingFolder = false
    @State private var folderSelected = false
    
    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Page indicator
                HStack(spacing: 8) {
                    ForEach(0..<3) { index in
                        Circle()
                            .fill(currentPage == index ? Color.accentColor : Color.secondary.opacity(0.3))
                            .frame(width: 8, height: 8)
                    }
                }
                .padding(.top, 32)
                .padding(.bottom, 16)
                
                // Content
                TabView(selection: $currentPage) {
                    welcomePage
                        .tag(0)
                    
                    featuresPage
                        .tag(1)
                    
                    setupPage
                        .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut, value: currentPage)
                
                // Navigation buttons
                HStack {
                    if currentPage > 0 {
                        Button {
                            withAnimation {
                                currentPage -= 1
                            }
                        } label: {
                            Text("Back")
                                .font(.body.weight(.medium))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding()
                        }
                    }
                    
                    Spacer()
                    
                    Button {
                        if currentPage < 2 {
                            withAnimation {
                                currentPage += 1
                            }
                        } else {
                            if folderSelected {
                                isPresented = false
                            } else {
                                showFolderPicker = true
                            }
                        }
                    } label: {
                        HStack {
                            if currentPage == 2 {
                                if folderSelected {
                                    Text("Get Started")
                                } else {
                                    Text("Select Folder")
                                }
                                if isSelectingFolder {
                                    ProgressView()
                                        .tint(.white)
                                }
                            } else {
                                Text("Next")
                            }
                        }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.accentColor)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(isSelectingFolder)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 32)
            }
        }
        .sheet(isPresented: $showFolderPicker) {
            FolderPickerView {
                folderSelected = true
                showFolderPicker = false
                // Refresh will be started by FolderPickerView
            }
        }
    }
    
    private var welcomePage: some View {
        VStack(spacing: 24) {
            Spacer()
            
            Image(systemName: "music.note.list")
                .font(.system(size: 100))
                .foregroundStyle(.accent)
                .padding(.bottom, 16)
            
            Text("Welcome to Scutu")
                .font(.largeTitle.bold())
            
            Text("Your personal music library,\nstreamlined and beautiful")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            
            Spacer()
        }
        .padding(.horizontal, 32)
    }
    
    private var featuresPage: some View {
        VStack(spacing: 32) {
            Spacer()
            
            Text("Features")
                .font(.largeTitle.bold())
                .padding(.bottom, 16)
            
            VStack(alignment: .leading, spacing: 24) {
                FeatureRow(
                    icon: "cloud",
                    title: "iCloud Integration",
                    description: "Access your music from iCloud Drive or local storage"
                )
                
                FeatureRow(
                    icon: "music.note",
                    title: "Multiple Formats",
                    description: "Supports MP3, M4A, AAC, WAV, FLAC, AIFF, and ALAC"
                )
                
                FeatureRow(
                    icon: "waveform",
                    title: "Rich Metadata",
                    description: "Automatically extracts artist, album, and artwork"
                )
                
                FeatureRow(
                    icon: "arrow.triangle.2.circlepath",
                    title: "Auto Sync",
                    description: "Keeps your library updated automatically"
                )
            }
            .padding(.horizontal, 32)
            
            Spacer()
        }
    }
    
    private var setupPage: some View {
        VStack(spacing: 24) {
            Spacer()
            
            Image(systemName: folderSelected ? "checkmark.circle.fill" : "folder.badge.plus")
                .font(.system(size: 80))
                .foregroundStyle(folderSelected ? .green : .accent)
                .padding(.bottom, 16)
            
            Text(folderSelected ? "Folder Selected!" : "Select Your Music")
                .font(.largeTitle.bold())
            
            Text(folderSelected ? 
                 "Your library is being scanned. You can start using Scutu now." :
                 "Choose a folder containing your music files. We'll scan it and build your library.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            
            if folderSelected {
                VStack(spacing: 8) {
                    if refreshService.isRefreshing {
                        ProgressView(value: refreshService.refreshProgress)
                            .padding(.horizontal, 32)
                        
                        Text("Scanning library...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title)
                            .foregroundStyle(.green)
                        
                        Text("Library scan complete")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 16)
            }
            
            Spacer()
        }
    }
}

struct FeatureRow: View {
    let icon: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.accent)
                .frame(width: 40)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    OnboardingView(isPresented: .constant(true))
}
