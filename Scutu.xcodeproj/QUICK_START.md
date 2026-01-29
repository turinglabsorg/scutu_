# Quick Start Guide - Adding Music Folder Selection to Your Project

## Files to Add to Xcode

Make sure these new files are added to your Xcode project:

1. **SettingsView.swift** - Settings interface with folder selection
2. **OnboardingView.swift** - First-run experience

## Files That Were Modified

These existing files have been enhanced:

1. **LibraryView.swift** - Added settings button and onboarding
2. **CacheService.swift** - Updated `clearAllCache()` to return count

## What This Adds

### For Users
- 🎵 Choose any folder to scan for music (iCloud or local)
- 👋 Welcome onboarding on first launch
- ⚙️ Settings screen to manage library and cache
- 🔄 Manual refresh with progress indication
- 🗑️ Cache management with configurable retention

### For You
- Your backend infrastructure (iCloudService, DatabaseService) already supports this!
- Just needed the UI layer to expose the functionality
- Proper iOS folder picker with security-scoped access
- Persistent folder selection via bookmarks

## How to Test

1. **First Launch:**
   - Delete the app from simulator/device
   - Run the app
   - You should see the onboarding screen
   - Complete onboarding by selecting a folder

2. **Settings:**
   - Tap the gear icon in Library view
   - Try selecting a different folder
   - Check the cache management options
   - Trigger a manual refresh

3. **Empty States:**
   - Clear folder selection in Settings
   - Verify empty states show in all tabs (Songs, Albums, Artists)
   - Verify "Open Settings" button works

4. **Persistence:**
   - Select a folder
   - Close and reopen the app
   - Verify the folder selection is remembered

## Common Issues & Solutions

### "No Songs" After Selection
- Check that the selected folder actually contains supported audio files
- Verify iCloud files are downloaded (not just in the cloud)
- Check console for any error messages from RefreshService

### Folder Picker Not Appearing
- Make sure you're running on a real device or iOS 16+ simulator
- Check that UIDocumentPickerViewController is properly configured

### Bookmarks Not Persisting
- Verify DatabaseService is saving settings correctly
- Check file system permissions in simulator

## Next Steps

After confirming everything works:

1. **Customize the onboarding** if you want different messaging
2. **Add analytics** to track folder selection and library size
3. **Enhance settings** with more options as needed
4. **Test edge cases** like very large libraries (1000+ songs)

## Architecture Notes

### Data Flow
```
User Selects Folder
    ↓
FolderPickerView returns URL
    ↓
iCloudService.setMusicFolder() saves bookmark
    ↓
DatabaseService persists bookmark
    ↓
RefreshService.refreshLibrary() scans folder
    ↓
MetadataService extracts song info
    ↓
DatabaseService saves songs
    ↓
LibraryViewModel loads and displays
```

### Key Components

**SettingsViewModel** (MainActor)
- Manages settings UI state
- Coordinates between services
- Handles user actions

**iCloudService** (Actor)
- Manages folder access and bookmarks
- Scans for music files recursively
- Handles file downloads

**RefreshService** (MainActor, ObservableObject)
- Orchestrates library scanning
- Tracks progress
- Schedules background updates

## Requirements

- iOS 16.0+ (for async/await and modern Swift features)
- iCloud capability enabled in project (for iCloud Drive access)
- Access to Documents folder (handled by UIDocumentPickerViewController)

## Supported Formats

The scanner will find files with these extensions:
- MP3
- M4A
- AAC
- WAV
- FLAC
- AIFF
- ALAC

## Tips for Users

You should communicate to your users:

1. **Where to Store Music:**
   - iCloud Drive is recommended for cross-device sync
   - Local folders work for single-device usage
   - External storage (Files app) is supported

2. **Organization:**
   - Subfolders are scanned recursively
   - Folder structure doesn't affect organization in app
   - Metadata from files determines artist/album grouping

3. **File Names:**
   - Original filenames don't matter
   - App uses embedded metadata (ID3 tags, etc.)
   - Songs without metadata will show "Unknown Artist/Album"

4. **Cache:**
   - Files are cached locally for faster playback
   - Cache can be cleared to free space
   - Files automatically re-download when needed

## Troubleshooting

### Problem: Folder keeps getting "forgotten"
**Solution:** This usually means bookmarks aren't being saved. Check:
- DatabaseService.setMusicFolderBookmark() is being called
- settings.json file is being written
- App has permission to write to Documents directory

### Problem: Some songs not appearing
**Solution:** Check:
- File format is supported
- Files aren't corrupted
- iCloud files are fully downloaded
- No errors in RefreshService

### Problem: Slow scanning
**Solution:**
- Normal for large libraries (1000+ files)
- Progress indicator shows in settings
- Can take several minutes for initial scan
- Subsequent scans are faster (only checks for changes)
