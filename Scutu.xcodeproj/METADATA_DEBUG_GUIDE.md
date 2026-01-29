# FLAC Metadata Debugging Guide

## Enhanced Logging Features

The `MetadataService` now includes comprehensive logging to help diagnose FLAC metadata parsing issues.

## What Gets Logged

### 1. **File Information**
```
🎵 ==========================================
🎵 METADATA EXTRACTION START
🎵 ==========================================
📁 File: song.flac
📂 Path: /path/to/song.flac
🏷️ Extension: FLAC
📥 Downloaded to: /local/path/song.flac
✅ File exists and is accessible
```

### 2. **AVAsset Analysis**
```
🔍 AVAsset created, analyzing...
   ✓ Playable: true/false
   ✓ Readable: true/false
   ✓ Exportable: true/false
🎵 Audio Tracks: 1
   Track #1:
      Sample Rate: 44100.0 Hz
      Channels: 2
      Format: flac
```

### 3. **Common Metadata (AVFoundation built-in)**
```
📋 COMMON METADATA (X items)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  📦 Item #1:
     🔑 Key: title
     📝 String: Song Title
     ✅ Set title
     
  📦 Item #2:
     🔑 Key: artist
     📝 String: Artist Name
     ✅ Set artist
```

### 4. **All Metadata (Format-Specific)**
```
📋 ALL METADATA (X items)
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

🎯 FLAC FILE DETECTED - Looking for Vorbis Comments
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  📦 Item #1:
     📍 KeySpace: org.xiph
     🆔 Identifier: org.xiph/TITLE
     🔑 Key: TITLE
     🌐 CommonKey: title
     📊 Value Type: String
     📝 String: My Song Title
     ✅ Set title (FLAC/Vorbis)
```

### 5. **Data Items (Artwork Detection)**
```
  📦 Item #5:
     📍 KeySpace: org.xiph
     🆔 Identifier: org.xiph/METADATA_BLOCK_PICTURE
     🔑 Key: METADATA_BLOCK_PICTURE
     🌐 CommonKey: none
     📊 Value Type: Data
     💾 Data: 123456 bytes
     🔍 Checking if this is artwork...
     📸 Artwork detected by identifier: true
     🖼️ Processing detected artwork
     ✅ Compressed to 45678 bytes
```

For FLAC files without proper artwork identifiers:
```
     🖼️ Detected JPEG signature in data
     ✅ Using data as artwork based on image signature
     ✅ Compressed to 45678 bytes
```

### 6. **Final Summary**
```
🎵 ==========================================
✅ EXTRACTION COMPLETE
🎵 ==========================================
📀 Title:        My Song
🎤 Artist:       My Artist
💿 Album:        My Album
👥 Album Artist: Various Artists
#️⃣ Track #:      5
💽 Disc #:       1
🎸 Genre:        Rock
📅 Year:         2024
🖼️ Artwork:      Yes (45678 bytes)
⏱️ Duration:     245.67s
💾 File Size:    12.5 MB
🎵 ==========================================
```

## Common Issues to Look For

### Issue 1: No Metadata Items Found
**Log to check:**
```
📋 ALL METADATA (0 items)
```
**Cause:** AVFoundation can't read FLAC metadata
**Solution:** Check if file is actually FLAC format, not corrupted

### Issue 2: Metadata Items Present But Not Parsed
**Log to check:**
```
  📦 Item #1:
     📍 KeySpace: unknown
     🆔 Identifier: something_unusual
     ⚪ Not processed
```
**Cause:** Unrecognized metadata format or identifier
**Solution:** Add support for the specific identifier

### Issue 3: Artwork Data Present But Not Image
**Log to check:**
```
     💾 Data: 123456 bytes
     🔍 Checking if this is artwork...
     📸 Artwork detected by identifier: false
     ❌ Failed to compress
```
**Cause:** Data isn't actually image data
**Solution:** Check if data needs Base64 decoding or other preprocessing

### Issue 4: Wrong Metadata Values
**Log to check:**
```
     📝 String: Some Value
     ⚪ Not processed
```
**Cause:** Identifier/key doesn't match expected patterns
**Solution:** Check the exact identifier format in logs

## FLAC-Specific Metadata Tags

The parser now handles these FLAC/Vorbis comment variations:

| Standard Tag | Variations Checked |
|--------------|-------------------|
| TITLE | title, Title |
| ARTIST | artist, Artist |
| ALBUM | album, Album |
| ALBUMARTIST | albumartist, album_artist, album artist |
| TRACKNUMBER | tracknumber, track |
| DISCNUMBER | discnumber, disc |
| DATE/YEAR | date, year |
| GENRE | genre |
| METADATA_BLOCK_PICTURE | (binary artwork) |

## How to Use These Logs

1. **Run your app in Xcode**
2. **Open Console** (Cmd+Shift+Y)
3. **Trigger a library refresh**
4. **Look for the 🎵 markers** - these indicate metadata extraction
5. **Copy the entire log block** for a problematic file
6. **Share the log** to diagnose the issue

## Example Problem Log

If you see this:
```
🎯 FLAC FILE DETECTED - Looking for Vorbis Comments
📋 ALL METADATA (0 items)
```

It means AVFoundation found **no metadata at all** in the FLAC file. This could mean:
- The FLAC file has no embedded metadata
- AVFoundation doesn't support this FLAC variant
- The file is corrupted
- iOS version doesn't support FLAC metadata reading

## Next Steps

After running the app, check the console output and look for:
1. How many metadata items are found
2. What the KeySpace and Identifier values are
3. Whether string values are being extracted
4. Whether the values match what you expect

Share the console output and we can determine exactly what's going wrong!
