import Foundation

/// Reads Vorbis Comment metadata from FLAC files
/// FLAC files contain metadata in Vorbis Comment blocks
class FLACMetadataReader {
    
    struct Metadata {
        var title: String?
        var artist: String?
        var album: String?
        var albumArtist: String?
        var genre: String?
        var date: String?
        var trackNumber: Int?
        var discNumber: Int?
        var artworkData: Data?
    }
    
    static func extractMetadata(from url: URL) -> Metadata? {
        guard let fileHandle = try? FileHandle(forReadingFrom: url) else {
            print("❌ [FLACMetadataReader] Cannot open file: \(url.lastPathComponent)")
            return nil
        }
        
        defer {
            try? fileHandle.close()
        }
        
        var metadata = Metadata()
        
        // Read FLAC signature (4 bytes: "fLaC")
        guard let signature = try? fileHandle.read(upToCount: 4),
              signature == Data([0x66, 0x4C, 0x61, 0x43]) else {
            print("❌ [FLACMetadataReader] Invalid FLAC signature")
            return nil
        }
        
        print("✅ [FLACMetadataReader] Valid FLAC file detected")
        
        // Read metadata blocks
        var isLastBlock = false
        
        while !isLastBlock {
            // Read block header (1 byte)
            guard let headerByte = try? fileHandle.read(upToCount: 1)?.first else {
                break
            }
            
            // First bit indicates if this is the last metadata block
            isLastBlock = (headerByte & 0x80) != 0
            
            // Last 7 bits indicate block type
            let blockType = headerByte & 0x7F
            
            // Read block size (3 bytes, big-endian)
            guard let sizeData = try? fileHandle.read(upToCount: 3) else {
                break
            }
            
            let blockSize = Int(sizeData[0]) << 16 | Int(sizeData[1]) << 8 | Int(sizeData[2])
            
            print("📦 [FLACMetadataReader] Block type: \(blockType), size: \(blockSize)")
            
            // Block type 4 = Vorbis Comment
            // Block type 6 = Picture
            
            if blockType == 4 {
                // Read Vorbis Comment block
                guard let vorbisData = try? fileHandle.read(upToCount: blockSize) else {
                    break
                }
                
                parseVorbisComments(vorbisData, into: &metadata)
            } else if blockType == 6 {
                // Read Picture block
                guard let pictureData = try? fileHandle.read(upToCount: blockSize) else {
                    break
                }
                
                if let artwork = parsePictureBlock(pictureData) {
                    metadata.artworkData = artwork
                }
            } else {
                // Skip other block types
                try? fileHandle.seek(toOffset: fileHandle.offsetInFile + UInt64(blockSize))
            }
        }
        
        return metadata
    }
    
    private static func parseVorbisComments(_ data: Data, into metadata: inout Metadata) {
        var offset = 0
        
        // Skip vendor string
        guard offset + 4 <= data.count else { return }
        let vendorLength = Int(readLittleEndianUInt32(from: data, at: offset))
        offset += 4
        
        guard offset + vendorLength <= data.count else { return }
        offset += vendorLength
        
        // Read number of comments
        guard offset + 4 <= data.count else { return }
        let commentCount = Int(readLittleEndianUInt32(from: data, at: offset))
        offset += 4
        
        print("📝 [FLACMetadataReader] Found \(commentCount) Vorbis comments")
        
        // Read each comment
        for _ in 0..<commentCount {
            guard offset + 4 <= data.count else { break }
            let commentLength = Int(readLittleEndianUInt32(from: data, at: offset))
            offset += 4
            
            guard offset + commentLength <= data.count else { break }
            let commentData = data.subdata(in: offset..<(offset + commentLength))
            offset += commentLength
            
            guard let comment = String(data: commentData, encoding: .utf8) else {
                continue
            }
            
            // Comments are in "FIELD=value" format
            let parts = comment.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            
            let field = String(parts[0]).uppercased()
            let value = String(parts[1])
            
            print("  📌 \(field) = \(value)")
            
            switch field {
            case "TITLE":
                metadata.title = value
            case "ARTIST":
                metadata.artist = value
            case "ALBUM":
                metadata.album = value
            case "ALBUMARTIST", "ALBUM ARTIST":
                metadata.albumArtist = value
            case "GENRE":
                metadata.genre = value
            case "DATE", "YEAR":
                metadata.date = value
            case "TRACKNUMBER", "TRACK":
                if let track = Int(value.components(separatedBy: "/").first ?? value) {
                    metadata.trackNumber = track
                }
            case "DISCNUMBER", "DISC":
                if let disc = Int(value.components(separatedBy: "/").first ?? value) {
                    metadata.discNumber = disc
                }
            default:
                break
            }
        }
    }
    
    private static func parsePictureBlock(_ data: Data) -> Data? {
        var offset = 0
        
        // Skip picture type (4 bytes)
        guard offset + 4 <= data.count else { return nil }
        offset += 4
        
        // Read MIME type length
        guard offset + 4 <= data.count else { return nil }
        let mimeLength = Int(readBigEndianUInt32(from: data, at: offset))
        offset += 4
        
        // Skip MIME type
        guard offset + mimeLength <= data.count else { return nil }
        offset += mimeLength
        
        // Read description length
        guard offset + 4 <= data.count else { return nil }
        let descLength = Int(readBigEndianUInt32(from: data, at: offset))
        offset += 4
        
        // Skip description
        guard offset + descLength <= data.count else { return nil }
        offset += descLength
        
        // Skip width, height, color depth, colors used (16 bytes total)
        guard offset + 16 <= data.count else { return nil }
        offset += 16
        
        // Read picture data length
        guard offset + 4 <= data.count else { return nil }
        let pictureLength = Int(readBigEndianUInt32(from: data, at: offset))
        offset += 4
        
        // Read picture data
        guard offset + pictureLength <= data.count else { return nil }
        let pictureData = data.subdata(in: offset..<(offset + pictureLength))
        
        print("🖼️ [FLACMetadataReader] Extracted artwork: \(pictureLength) bytes")
        
        return pictureData
    }
    
    private static func readLittleEndianUInt32(from data: Data, at offset: Int) -> UInt32 {
        return UInt32(data[offset]) |
               (UInt32(data[offset + 1]) << 8) |
               (UInt32(data[offset + 2]) << 16) |
               (UInt32(data[offset + 3]) << 24)
    }
    
    private static func readBigEndianUInt32(from data: Data, at offset: Int) -> UInt32 {
        return (UInt32(data[offset]) << 24) |
               (UInt32(data[offset + 1]) << 16) |
               (UInt32(data[offset + 2]) << 8) |
               UInt32(data[offset + 3])
    }
}
