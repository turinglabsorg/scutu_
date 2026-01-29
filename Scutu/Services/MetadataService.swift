import Foundation
import AVFoundation
import CoreMedia
import UIKit

actor MetadataService {
    static let shared = MetadataService()

    private var cloudService: iCloudService {
        iCloudService.shared
    }


    func extractMetadata(from url: URL) async throws -> Song {
        let fileName = url.lastPathComponent
        print("🔵 [MetadataService] Starting download for: \(fileName)")
        
        // Download file first to ensure it's available locally
        let downloadedURL = try await cloudService.downloadFile(at: url)
        print("✅ [MetadataService] Download complete for: \(fileName)")
        
        // Verify file exists
        guard FileManager.default.fileExists(atPath: downloadedURL.path) else {
            print("❌ [MetadataService] File not found after download: \(fileName)")
            throw NSError(domain: "MetadataService", code: 1, userInfo: [NSLocalizedDescriptionKey: "File not found"])
        }
        
        print("🔍 [MetadataService] Extracting metadata from: \(fileName)")
        
        // For FLAC files, use our custom reader since AVFoundation has poor FLAC support
        if downloadedURL.pathExtension.lowercased() == "flac" {
            print("🎵 [MetadataService] Using FLAC metadata reader for: \(fileName)")
            return await extractFLACMetadata(from: url, downloadedURL: downloadedURL)
        }
        
        // Create asset and load metadata
        let asset = AVURLAsset(url: downloadedURL)
        
        var title = url.deletingPathExtension().lastPathComponent
        var artist = "Unknown Artist"
        var album = "Unknown Album"
        var albumArtist: String?
        var trackNumber: Int?
        var discNumber: Int?
        var genre: String?
        var year: Int?
        var artworkData: Data?
        var duration: TimeInterval = 0

        // Try to load metadata items from common metadata
        let commonMetadata = asset.commonMetadata
        
        print("🔍 [MetadataService] Found \(commonMetadata.count) common metadata items")
        
        for item in commonMetadata {
            
            if let key = item.commonKey?.rawValue {
                print("  📝 Common key: \(key), value: \(item.stringValue ?? "nil")")
                
                if let value = item.stringValue {
                    
                    switch key {
                    case "title":
                        title = value
                    case "artist":
                        artist = value
                    case "albumName":
                        album = value
                    default:
                        break
                    }
                }
                
                if let numValue = item.numberValue {
                    // Process number value
                }
                
                // Check for artwork
                if key == "artwork" || key == "artworkData", let data = item.dataValue {
                    artworkData = await compressArtwork(data)
                }
            }
        }
        
        // Also check format-specific metadata
        let allMetadata = asset.metadata
        
        print("🔍 [MetadataService] Found \(allMetadata.count) total metadata items")
        
        for item in allMetadata {
            let keySpace = item.keySpace?.rawValue ?? "unknown"
            let identifier = item.identifier?.rawValue ?? "unknown"
            let key = item.key as? String ?? "unknown"
            
            print("  📝 Item - keySpace: \(keySpace), identifier: \(identifier), key: \(key), value: \(item.stringValue ?? "nil")")
            
            if let value = item.stringValue {
                // FLAC/Vorbis Comments (used in FLAC and OGG files)
                // FLAC uses case-insensitive Vorbis comment tags
                let identifierLower = identifier.lowercased()
                let keyLower = key.lowercased()
                
                if identifierLower.contains("title") || keyLower == "title" {
                    title = value
                } else if identifierLower.contains("artist") && !identifierLower.contains("album") || keyLower == "artist" {
                    artist = value
                } else if identifierLower.contains("album") && !identifierLower.contains("artist") || keyLower == "album" {
                    album = value
                } else if identifierLower.contains("albumartist") || keyLower == "albumartist" || keyLower == "album_artist" || keyLower == "album artist" {
                    albumArtist = value
                } else if identifierLower.contains("genre") || keyLower == "genre" {
                    genre = value
                } else if identifierLower.contains("date") || identifierLower.contains("year") || keyLower == "date" || keyLower == "year" {
                    // Extract just the year from formats like "2024", "2024-01-15", etc.
                    let yearString = value.prefix(4)
                    if let yearInt = Int(yearString) {
                        year = yearInt
                    }
                } else if identifierLower.contains("tracknumber") || keyLower == "tracknumber" || keyLower == "track" {
                    // Handle formats like "5", "05", "5/12"
                    let trackString = value.components(separatedBy: "/").first ?? value
                    if let trackInt = Int(trackString) {
                        trackNumber = trackInt
                    }
                } else if identifierLower.contains("discnumber") || keyLower == "discnumber" || keyLower == "disc" {
                    // Handle formats like "1", "01", "1/2"
                    let discString = value.components(separatedBy: "/").first ?? value
                    if let discInt = Int(discString) {
                        discNumber = discInt
                    }
                }
                
                // ID3 metadata (MP3 files)
                else if identifier.contains("TIT2") {
                    title = value
                } else if identifier.contains("TPE1") {
                    artist = value
                } else if identifier.contains("TALB") {
                    album = value
                } else if identifier.contains("TPE2") {
                    albumArtist = value
                } else if identifier.contains("TCON") {
                    genre = value
                } else if identifier.contains("TDRC") || identifier.contains("TYER") {
                    if let yearInt = Int(value.prefix(4)) {
                        year = yearInt
                    }
                } else if identifier.contains("TRCK") {
                    if let trackInt = Int(value.components(separatedBy: "/").first ?? value) {
                        trackNumber = trackInt
                    }
                } else if identifier.contains("TPOS") {
                    if let discInt = Int(value.components(separatedBy: "/").first ?? value) {
                        discNumber = discInt
                    }
                }
                
                // iTunes metadata (M4A/AAC files)
                else if identifier.contains("©nam") {
                    title = value
                } else if identifier.contains("©ART") {
                    artist = value
                } else if identifier.contains("©alb") {
                    album = value
                } else if identifier.contains("aART") {
                    albumArtist = value
                } else if identifier.contains("©gen") {
                    genre = value
                } else if identifier.contains("©day") {
                    if let yearInt = Int(value.prefix(4)) {
                        year = yearInt
                    }
                }
            }
            
            // Special handling for track/disc numbers (they might be binary data)
            if let numValue = item.numberValue {
                if identifier.contains("trkn") || identifier.contains("TRCK") || identifier.lowercased().contains("tracknumber") {
                    trackNumber = numValue.intValue
                }
                if identifier.contains("disk") || identifier.contains("TPOS") || identifier.lowercased().contains("discnumber") {
                    discNumber = numValue.intValue
                }
            }
            
            // Check for artwork in format-specific metadata
            if artworkData == nil {
                if let data = item.dataValue {
                    // Check various artwork identifiers
                    let isArtwork = identifier.contains("covr") ||
                                   identifier.contains("APIC") ||
                                   identifier.lowercased().contains("picture") ||
                                   identifier.lowercased().contains("artwork") ||
                                   identifier.lowercased().contains("metadata_block_picture") ||
                                   keySpace.lowercased().contains("picture")
                    
                    // For FLAC files, also try to detect image data by content
                    if !isArtwork && url.pathExtension.lowercased() == "flac" {
                        let hasJPEGSignature = data.count > 2 && data[0] == 0xFF && data[1] == 0xD8
                        let hasPNGSignature = data.count > 8 && 
                                             data[0] == 0x89 && data[1] == 0x50 && 
                                             data[2] == 0x4E && data[3] == 0x47
                        
                        if hasJPEGSignature || hasPNGSignature {
                            artworkData = await compressArtwork(data)
                        }
                    } else if isArtwork {
                        artworkData = await compressArtwork(data)
                    }
                }
            }
        }
        
        // Get duration
        if asset.duration.isNumeric {
            duration = CMTimeGetSeconds(asset.duration)
        }

        let fileSize = try await cloudService.getFileSize(at: url)
        let lastModified = try await cloudService.getFileModificationDate(at: url) ?? Date()
        
        print("✅ [MetadataService] Metadata extraction complete for: \(fileName)")

        return Song(
            iCloudPath: url.path,
            title: title,
            artist: artist,
            album: album,
            albumArtist: albumArtist,
            trackNumber: trackNumber,
            discNumber: discNumber,
            duration: duration,
            genre: genre,
            year: year,
            artworkData: artworkData,
            fileSize: fileSize,
            lastModified: lastModified,
            metadataLastUpdated: Date(),
            isDownloaded: false,
            downloadedAt: nil
        )
    }
    
    func extractMetadataAndEvict(from url: URL) async throws -> Song {
        let fileName = url.lastPathComponent
        print("🟢 [MetadataService] START extractMetadataAndEvict for: \(fileName)")
        
        // Extract full metadata (downloads the file)
        let song = try await extractMetadata(from: url)
        print("🟡 [MetadataService] Metadata extracted, now evicting: \(fileName)")
        
        // Evict the local copy to free up space
        try await cloudService.evictFile(at: url)
        print("✅ [MetadataService] COMPLETE extractMetadataAndEvict for: \(fileName)")
        
        return song
    }
    
    func extractMetadataWithoutDownload(from url: URL) async -> Song {
        var filename = url.deletingPathExtension().lastPathComponent
        var artist = "Unknown Artist"
        var album = "Unknown Album"
        var trackNumber: Int?
        var fileSize: Int64 = 0
        var lastModified = Date()

        do {
            fileSize = try await cloudService.getFileSize(at: url)
            lastModified = try await cloudService.getFileModificationDate(at: url) ?? Date()
        } catch {
            // Ignore errors, use defaults
        }
        
        // Parse folder structure to derive metadata
        // Expected structure: .../Artist/Album/Track.ext
        let pathComponents = url.pathComponents
        
        if pathComponents.count >= 3 {
            // Get album from immediate parent folder
            album = pathComponents[pathComponents.count - 2]
            
            // Get artist from parent's parent folder
            artist = pathComponents[pathComponents.count - 3]
        }
        
        // Try to extract track number and clean title from filename
        // Handles formats like: "01. Song Name.flac", "1 - Song Name.mp3", "01 Song Name.m4a"
        let patterns = [
            "^(\\d+)\\.\\s*(.+)$",      // "01. Song Name"
            "^(\\d+)\\s*-\\s*(.+)$",    // "01 - Song Name"
            "^(\\d+)\\s+(.+)$"          // "01 Song Name"
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []),
               let match = regex.firstMatch(in: filename, options: [], range: NSRange(filename.startIndex..., in: filename)) {
                
                // Extract track number
                if let trackRange = Range(match.range(at: 1), in: filename) {
                    let trackString = String(filename[trackRange])
                    trackNumber = Int(trackString)
                }
                
                // Extract clean title
                if let titleRange = Range(match.range(at: 2), in: filename) {
                    filename = String(filename[titleRange])
                }
                
                break
            }
        }
        
        print("📁 [MetadataService] Parsed from path: artist=\(artist), album=\(album), title=\(filename), track=\(trackNumber ?? 0)")

        return Song(
            iCloudPath: url.path,
            title: filename,
            artist: artist,
            album: album,
            trackNumber: trackNumber,
            fileSize: fileSize,
            lastModified: lastModified,
            metadataLastUpdated: Date()
        )
    }

    private func compressArtwork(_ data: Data) async -> Data? {
        guard let image = UIImage(data: data) else { return nil }

        let maxSize: CGFloat = 500
        let scale = min(maxSize / image.size.width, maxSize / image.size.height, 1.0)
        
        // Skip compression if image is already small enough
        if scale >= 1.0 {
            return image.jpegData(compressionQuality: 0.8)
        }
        
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)

        // Use the modern UIGraphicsImageRenderer for better performance
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resizedImage = renderer.image { context in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }

        return resizedImage.jpegData(compressionQuality: 0.7)
    }
    
    private func extractFLACMetadata(from originalURL: URL, downloadedURL: URL) async -> Song {
        let fileName = originalURL.lastPathComponent
        var title = originalURL.deletingPathExtension().lastPathComponent
        var artist = "Unknown Artist"
        var album = "Unknown Album"
        var albumArtist: String?
        var trackNumber: Int?
        var discNumber: Int?
        var genre: String?
        var year: Int?
        var artworkData: Data?
        var duration: TimeInterval = 0
        
        // Read FLAC-specific metadata using our custom reader
        if let flacMetadata = FLACMetadataReader.extractMetadata(from: downloadedURL) {
            if let t = flacMetadata.title { title = t }
            if let a = flacMetadata.artist { artist = a }
            if let alb = flacMetadata.album { album = alb }
            albumArtist = flacMetadata.albumArtist
            genre = flacMetadata.genre
            trackNumber = flacMetadata.trackNumber
            discNumber = flacMetadata.discNumber
            
            if let date = flacMetadata.date {
                // Extract year from date string (could be "2024", "2024-01-15", etc.)
                let yearString = String(date.prefix(4))
                year = Int(yearString)
            }
            
            if let artwork = flacMetadata.artworkData {
                artworkData = await compressArtwork(artwork)
            }
        }
        
        // Still use AVFoundation to get duration
        let asset = AVURLAsset(url: downloadedURL)
        if asset.duration.isNumeric {
            duration = CMTimeGetSeconds(asset.duration)
        }
        
        let fileSize = (try? await cloudService.getFileSize(at: originalURL)) ?? 0
        let lastModified = (try? await cloudService.getFileModificationDate(at: originalURL)) ?? Date()
        
        print("✅ [MetadataService] FLAC metadata extraction complete")
        print("   Title: \(title)")
        print("   Artist: \(artist)")
        print("   Album: \(album)")
        print("   Duration: \(duration)")
        print("   Has artwork: \(artworkData != nil)")
        
        return Song(
            iCloudPath: originalURL.path,
            title: title,
            artist: artist,
            album: album,
            albumArtist: albumArtist,
            trackNumber: trackNumber,
            discNumber: discNumber,
            duration: duration,
            genre: genre,
            year: year,
            artworkData: artworkData,
            fileSize: fileSize,
            lastModified: lastModified,
            metadataLastUpdated: Date(),
            isDownloaded: false,
            downloadedAt: nil
        )
    }
}
