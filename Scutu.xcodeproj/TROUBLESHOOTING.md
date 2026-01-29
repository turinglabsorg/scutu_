# Scutu - Quick Troubleshooting Guide

## Common Issues and Solutions

### 1. "No songs found" after selecting folder

**Possible Causes:**
- Folder doesn't contain supported audio files
- Files are in subdirectories (should work, but verify)
- iCloud files not downloaded yet

**Solutions:**
- Verify folder contains: MP3, M4A, AAC, WAV, FLAC, AIFF, or ALAC files
- Wait for iCloud to download files (check iCloud status)
- Trigger manual refresh from library view
- Check app permissions in Settings

### 2. Songs appear but won't play

**Possible Causes:**
- File not downloaded from iCloud
- Corrupted audio file
- Unsupported codec within supported format
- Security-scoped access issue

**Solutions:**
```swift
// Check AudioPlayerService error property
if let error = playerViewModel.error {
    print("Playback error: \(error)")
}
```
- Re-download the file
- Try a different song to isolate issue
- Check device storage space
- Verify file plays in Files app

### 3. Metadata not showing correctly

**Possible Causes:**
- File has no embedded metadata
- Metadata in unsupported format
- Special characters in tags
- File extension doesn't match actual format

**Solutions:**
- Use "Fetch Full Metadata" swipe action
- Check file in desktop music app (iTunes/Music)
- Re-encode file with proper metadata
- Use a metadata editor (Kid3, MusicBrainz Picard)

### 4. Album artwork missing

**Possible Causes:**
- No embedded artwork in file
- Artwork in unsupported format
- Artwork too large (>10MB)
- Corrupted image data

**Solutions:**
- Embed artwork using iTunes/Music app
- Use JPEG format for artwork
- Keep artwork under 5MB
- Use square images (ideally 600x600 or 1000x1000)

### 5. Playback stutters or stops

**Possible Causes:**
- Network issues during iCloud download
- Low device storage
- Background app refresh disabled
- Audio session interrupted

**Solutions:**
- Download songs to local cache first
- Free up device storage
- Enable background refresh in Settings
- Check for other apps using audio

### 6. Library won't refresh

**Possible Causes:**
- iCloud not available
- No network connection
- Folder bookmark expired
- Permission issue

**Solutions:**
```swift
// Check iCloud availability
if await iCloudService.shared.isAvailable {
    print("iCloud is available")
} else {
    print("iCloud not available - check Settings")
}
```
- Verify iCloud Drive is enabled
- Check network connection
- Re-select music folder
- Sign out and back into iCloud

### 7. App crashes on launch

**Possible Causes:**
- Corrupted database file
- Invalid bookmark data
- Memory issue with large libraries

**Solutions:**
- Delete and reinstall app (loses settings)
- Clear app data in Settings
- Reduce library size
- Check crash logs in Console app

### 8. Songs duplicated in library

**Possible Causes:**
- File copied/moved within music folder
- Hard links or aliases
- Refresh ran multiple times during file operations

**Solutions:**
- Manually remove duplicates
- Clear cache and refresh
- Reorganize music folder to avoid duplicates

---

## Debug Logging

### Enable Verbose Logging:

Add to service methods for debugging:

```swift
// In MetadataService
func extractMetadata(from url: URL) async throws -> Song {
    print("🎵 Extracting metadata from: \(url.lastPathComponent)")
    // ... existing code
    print("✅ Extracted: \(title) by \(artist)")
    return song
}

// In AudioPlayerService
func playSong(_ song: Song) async {
    print("▶️ Playing: \(song.title)")
    // ... existing code
}

// In iCloudService
func downloadFile(at url: URL) async throws -> URL {
    print("⬇️ Downloading: \(url.lastPathComponent)")
    // ... existing code
    print("✅ Download complete")
    return url
}
```

### Check Player State:

```swift
// In any view with access to PlayerViewModel
Button("Debug Player") {
    print("Current song: \(playerViewModel.currentSong?.title ?? "None")")
    print("Is playing: \(playerViewModel.isPlaying)")
    print("Current time: \(playerViewModel.currentTime)")
    print("Duration: \(playerViewModel.duration)")
    print("Queue size: \(AudioPlayerService.shared.queue.count)")
}
```

---

## Performance Monitoring

### Check Library Size:
```swift
let songs = try await DatabaseService.shared.loadSongs()
print("📚 Library size: \(songs.count) songs")

let totalSize = songs.reduce(0) { $0 + $1.fileSize }
print("💾 Total size: \(ByteCountFormatter.string(fromByteCount: totalSize, countStyle: .file))")
```

### Check Cache Usage:
```swift
let cacheSize = await CacheService.shared.getCacheSize()
print("📦 Cache size: \(ByteCountFormatter.string(fromByteCount: cacheSize, countStyle: .file))")

let cachedCount = songs.filter { $0.isDownloaded }.count
print("📥 Cached songs: \(cachedCount)/\(songs.count)")
```

---

## Testing Scenarios

### Basic Flow Test:
1. Launch app
2. Select music folder
3. Wait for refresh to complete
4. Tap a song
5. Verify playback starts
6. Test pause/play
7. Test next/previous
8. Test seek bar

### iCloud Test:
1. Enable iCloud Drive
2. Upload test music files
3. Select iCloud folder
4. Verify files discovered
5. Play without downloading first
6. Verify download progress
7. Play from cache after download

### Metadata Test:
1. Create test files with various metadata:
   - Complete metadata
   - Missing artist
   - Missing album
   - No metadata at all
   - Non-standard tags
2. Import and verify display
3. Test "Fetch Full Metadata"

### Edge Cases:
- Very long song titles (>100 chars)
- Special characters: é, ñ, 中文, 日本語, emoji
- Large libraries (1000+ songs)
- Large audio files (>500MB)
- Very short audio files (<1 second)
- Corrupted files
- Unsupported formats mixed in folder

---

## Info.plist Requirements

Ensure these keys are present:

```xml
<key>UIBackgroundModes</key>
<array>
    <string>audio</string>
    <string>fetch</string>
    <string>processing</string>
</array>

<key>NSAppleMusicUsageDescription</key>
<string>Access your music library</string>

<key>UISupportsDocumentBrowser</key>
<true/>

<key>UIFileSharingEnabled</key>
<true/>
```

---

## Support Contacts

For issues not covered here:
1. Check console logs
2. Review crash reports
3. Test on different devices
4. Test with different file formats
5. Create minimal reproduction case

---

## Version History

### v1.0 - Initial Release
- Basic playback functionality
- iCloud integration
- Metadata extraction
- Album/Artist organization
