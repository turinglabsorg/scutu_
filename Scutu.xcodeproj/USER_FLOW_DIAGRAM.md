# User Experience Flow Diagram

## First Launch Experience

```
┌─────────────────────────────────────────────────────────────────────┐
│                          App Launches                               │
└───────────────────────────────┬─────────────────────────────────────┘
                                │
                                ▼
                    ┌───────────────────────┐
                    │ Has folder selected?  │
                    └───────┬───────────────┘
                            │
                   ┌────────┴────────┐
                   │                 │
                  NO                YES
                   │                 │
                   ▼                 ▼
      ┌────────────────────┐   ┌──────────────────┐
      │ Show Onboarding    │   │ Show Library     │
      │                    │   │ (with data)      │
      │ Page 1: Welcome    │   └──────────────────┘
      │ Page 2: Features   │
      │ Page 3: Setup      │
      └─────────┬──────────┘
                │
                ▼
      ┌────────────────────┐
      │ User taps          │
      │ "Select Folder"    │
      └─────────┬──────────┘
                │
                ▼
      ┌────────────────────┐
      │ iOS Folder Picker  │
      │ (UIDocumentPicker) │
      └─────────┬──────────┘
                │
                ▼
      ┌────────────────────┐
      │ Folder Selected    │
      │ + Bookmark Saved   │
      └─────────┬──────────┘
                │
                ▼
      ┌────────────────────┐
      │ Scan Library       │
      │ (Shows Progress)   │
      └─────────┬──────────┘
                │
                ▼
      ┌────────────────────┐
      │ "Get Started"      │
      │ Button Appears     │
      └─────────┬──────────┘
                │
                ▼
      ┌────────────────────┐
      │ Show Library       │
      │ (with music)       │
      └────────────────────┘
```

## Settings Screen Flow

```
┌─────────────────────────────────────────────────────────────────────┐
│                    User Opens Settings                              │
│                    (Gear icon in navbar)                            │
└───────────────────────────────┬─────────────────────────────────────┘
                                │
                                ▼
                    ┌───────────────────────┐
                    │   Settings Screen     │
                    │                       │
                    │ ┌───────────────────┐ │
                    │ │ Library Location  │ │
                    │ │ • Current folder  │ │
                    │ │ • Select new      │ │
                    │ │ • Clear selection │ │
                    │ └───────────────────┘ │
                    │                       │
                    │ ┌───────────────────┐ │
                    │ │ Library Mgmt      │ │
                    │ │ • Last refresh    │ │
                    │ │ • Refresh now     │ │
                    │ │ • Progress bar    │ │
                    │ └───────────────────┘ │
                    │                       │
                    │ ┌───────────────────┐ │
                    │ │ Cache Mgmt        │ │
                    │ │ • Retention days  │ │
                    │ │ • Clear cache     │ │
                    │ └───────────────────┘ │
                    │                       │
                    │ ┌───────────────────┐ │
                    │ │ About             │ │
                    │ │ • Version         │ │
                    │ └───────────────────┘ │
                    └───────────────────────┘
```

## Library Empty State Flow

```
┌─────────────────────────────────────────────────────────────────────┐
│                      Library View Loads                             │
└───────────────────────────────┬─────────────────────────────────────┘
                                │
                                ▼
                    ┌───────────────────────┐
                    │ Has folder selected?  │
                    └───────┬───────────────┘
                            │
                   ┌────────┴────────┐
                   │                 │
                  NO                YES
                   │                 │
                   ▼                 ▼
      ┌────────────────────┐   ┌──────────────────┐
      │ Empty State:       │   │ Has songs?       │
      │                    │   └────┬─────────────┘
      │ 📁 No Folder       │        │
      │ Select a folder    │   ┌────┴─────┐
      │ to scan            │  YES         NO
      │                    │   │          │
      │ [Open Settings]    │   ▼          ▼
      │ button             │ Show      Empty State:
      └────────────────────┘ Songs     🎵 No Songs
                                       Add files to
                                       your folder
```

## Folder Scanning Process

```
┌─────────────────────────────────────────────────────────────────────┐
│                    Folder Selected / Refresh                        │
└───────────────────────────────┬─────────────────────────────────────┘
                                │
                                ▼
                    ┌───────────────────────┐
                    │ iCloudService         │
                    │ .discoverMusicFiles() │
                    └───────┬───────────────┘
                            │
                            ▼
                ┌───────────────────────────┐
                │ Scan folder recursively   │
                │ Find: .mp3, .m4a, .aac    │
                │       .wav, .flac, .aiff  │
                └───────┬───────────────────┘
                        │
                        ▼
            ┌───────────────────────────────┐
            │ For each file:                │
            │ 1. Extract metadata           │
            │ 2. Create Song object         │
            │ 3. Update progress            │
            └───────┬───────────────────────┘
                    │
                    ▼
        ┌───────────────────────────────────┐
        │ Check for changes:                │
        │ • New files → Add to database     │
        │ • Modified → Update metadata      │
        │ • Removed → Delete from database  │
        └───────┬───────────────────────────┘
                │
                ▼
    ┌───────────────────────────────────────┐
    │ Save to database                      │
    │ Update UI                             │
    │ Show results                          │
    └───────────────────────────────────────┘
```

## User Journey Map

### New User
```
Install App → Onboarding → Select Folder → Scan → Browse Music → Play ✓
    │             │             │            │         │           │
  1 min         2 min         30 sec      1-5 min   ongoing    ongoing
```

### Existing User (App Restart)
```
Open App → Load Bookmark → Verify Folder → Check for Changes → Browse ✓
    │           │               │                │                │
  instant     instant        1-2 sec           5-30 sec        ongoing
```

### Changing Folder
```
Settings → Clear Old → Select New → Scan → Updated Library ✓
    │          │           │         │           │
  tap       instant     30 sec    1-5 min     instant
```

## Screen Navigation Map

```
                        ContentView
                            │
                ┌───────────┴───────────┐
                │                       │
          LibraryView              PlayerView
                │                  (Full Screen)
    ┌───────────┼───────────┐
    │           │           │
 Songs      Albums      Artists
    │           │           │
    └───────────┴───────────┘
                │
        ┌───────┴────────┐
        │                │
   SettingsView    OnboardingView
   (Sheet)         (Full Screen)
        │
    FolderPicker
    (Sheet)
```

## State Management Flow

```
┌──────────────────────────────────────────────────────────────┐
│                     State Management                         │
└──────────────────────────────────────────────────────────────┘

LibraryViewModel (MainActor, ObservableObject)
    ├─ @Published songs: [Song]
    ├─ @Published albums: [Album]
    ├─ @Published artists: [Artist]
    ├─ @Published isLoading: Bool
    └─ @Published searchText: String

SettingsViewModel (MainActor, ObservableObject)
    ├─ @Published selectedFolderPath: String?
    ├─ @Published hasSelectedFolder: Bool
    ├─ @Published isRefreshing: Bool
    └─ @Published refreshProgress: Double

RefreshService (MainActor, ObservableObject)
    ├─ @Published isRefreshing: Bool
    ├─ @Published refreshProgress: Double
    └─ @Published lastRefreshDate: Date?

AudioPlayerService (MainActor, ObservableObject)
    ├─ @Published currentSong: Song?
    ├─ @Published isPlaying: Bool
    ├─ @Published queue: [Song]
    └─ @Published shuffleEnabled: Bool
```

## Data Persistence

```
┌──────────────────────────────────────────────────────────────┐
│                    File System Layout                        │
└──────────────────────────────────────────────────────────────┘

Documents/
    ├─ songs_library.json
    │   └─ Array of all songs with metadata
    │
    └─ settings.json
        ├─ lastRefreshDate: Date?
        ├─ cachePruneDays: Int
        └─ musicFolderBookmark: Data?
                └─ Security-scoped bookmark
                    for persistent folder access

Caches/
    └─ AudioCache/
        ├─ {UUID}.mp3
        ├─ {UUID}.m4a
        └─ ... (downloaded music files)
```

## Error Handling Flow

```
┌──────────────────────────────────────────────────────────────┐
│                    Error Scenarios                           │
└──────────────────────────────────────────────────────────────┘

Error Occurs
    │
    ├─ iCloud Not Available
    │   └─> Alert: "Sign in to iCloud in Settings"
    │
    ├─ Folder Access Denied
    │   └─> Alert: "Access denied, try again"
    │
    ├─ No Music Files Found
    │   └─> Empty State: "Add music files"
    │
    ├─ Network Error (download)
    │   └─> Alert: "Check internet connection"
    │
    └─ Bookmark Stale
        └─> Fallback to default or re-prompt
```

## Key User Actions

### Primary Actions
```
┌────────────────────────────────────────────────────────┐
│ Action              │ Location        │ Result         │
├────────────────────────────────────────────────────────┤
│ Select Folder       │ Onboarding/     │ Scans folder   │
│                     │ Settings        │ for music      │
├────────────────────────────────────────────────────────┤
│ Refresh Library     │ Settings or     │ Re-scans       │
│                     │ Pull-to-refresh │ for changes    │
├────────────────────────────────────────────────────────┤
│ Clear Cache         │ Settings        │ Frees up       │
│                     │                 │ storage        │
├────────────────────────────────────────────────────────┤
│ Change Folder       │ Settings        │ New library    │
│                     │                 │ scanned        │
└────────────────────────────────────────────────────────┘
```

## Performance Considerations

```
┌──────────────────────────────────────────────────────────────┐
│                Performance Characteristics                   │
└──────────────────────────────────────────────────────────────┘

Operation               Time (approx)      Notes
────────────────────────────────────────────────────────────────
Folder Selection        Instant            Native picker
Bookmark Save           < 100ms            Small data
Initial Scan (100)      30-60 sec          Network dependent
Initial Scan (1000)     5-10 min           Large library
Refresh Check           5-30 sec           Only checks changes
Cache Download          Per file           Streaming playback
Database Load           < 1 sec            JSON parsing
UI Update               Instant            SwiftUI reactive
```
