import Foundation
import SwiftData

@Model
final class SongModel {
    var id: UUID  // Removed @Attribute(.unique) - causes CloudKit issues
    var iCloudPath: String
    var localCachePath: String?
    var title: String
    var artist: String
    var album: String
    var albumArtist: String?
    var trackNumber: Int?
    var discNumber: Int?
    var duration: Double
    var genre: String?
    var year: Int?
    @Attribute(.externalStorage) var artworkData: Data?
    var fileSize: Int64
    var lastModified: Date
    var metadataLastUpdated: Date
    var isDownloaded: Bool
    var downloadedAt: Date?
    
    init(
        id: UUID = UUID(),
        iCloudPath: String,
        localCachePath: String? = nil,
        title: String,
        artist: String = "Unknown Artist",
        album: String = "Unknown Album",
        albumArtist: String? = nil,
        trackNumber: Int? = nil,
        discNumber: Int? = nil,
        duration: Double = 0,
        genre: String? = nil,
        year: Int? = nil,
        artworkData: Data? = nil,
        fileSize: Int64 = 0,
        lastModified: Date = Date(),
        metadataLastUpdated: Date = Date(),
        isDownloaded: Bool = false,
        downloadedAt: Date? = nil
    ) {
        self.id = id
        self.iCloudPath = iCloudPath
        self.localCachePath = localCachePath
        self.title = title
        self.artist = artist
        self.album = album
        self.albumArtist = albumArtist
        self.trackNumber = trackNumber
        self.discNumber = discNumber
        self.duration = duration
        self.genre = genre
        self.year = year
        self.artworkData = artworkData
        self.fileSize = fileSize
        self.lastModified = lastModified
        self.metadataLastUpdated = metadataLastUpdated
        self.isDownloaded = isDownloaded
        self.downloadedAt = downloadedAt
    }
    
    // Convert to Song struct for compatibility
    func toSong() -> Song {
        Song(
            id: id,
            iCloudPath: iCloudPath,
            localCachePath: localCachePath,
            title: title,
            artist: artist,
            album: album,
            albumArtist: albumArtist,
            trackNumber: trackNumber,
            discNumber: discNumber,
            duration: TimeInterval(duration),
            genre: genre,
            year: year,
            artworkData: artworkData,
            fileSize: fileSize,
            lastModified: lastModified,
            metadataLastUpdated: metadataLastUpdated,
            isDownloaded: isDownloaded,
            downloadedAt: downloadedAt
        )
    }
    
    // Update from Song struct
    func update(from song: Song) {
        self.iCloudPath = song.iCloudPath
        self.localCachePath = song.localCachePath
        self.title = song.title
        self.artist = song.artist
        self.album = song.album
        self.albumArtist = song.albumArtist
        self.trackNumber = song.trackNumber
        self.discNumber = song.discNumber
        self.duration = Double(song.duration)
        self.genre = song.genre
        self.year = song.year
        self.artworkData = song.artworkData
        self.fileSize = song.fileSize
        self.lastModified = song.lastModified
        self.metadataLastUpdated = song.metadataLastUpdated
        self.isDownloaded = song.isDownloaded
        self.downloadedAt = song.downloadedAt
    }
    
    // Create from Song struct
    static func from(_ song: Song) -> SongModel {
        SongModel(
            id: song.id,
            iCloudPath: song.iCloudPath,
            localCachePath: song.localCachePath,
            title: song.title,
            artist: song.artist,
            album: song.album,
            albumArtist: song.albumArtist,
            trackNumber: song.trackNumber,
            discNumber: song.discNumber,
            duration: Double(song.duration),
            genre: song.genre,
            year: song.year,
            artworkData: song.artworkData,
            fileSize: song.fileSize,
            lastModified: song.lastModified,
            metadataLastUpdated: song.metadataLastUpdated,
            isDownloaded: song.isDownloaded,
            downloadedAt: song.downloadedAt
        )
    }
}

@Model
final class AppSettingsModel {
    var lastRefreshDate: Date?
    var cachePruneDays: Int
    var musicFolderBookmark: Data?
    
    init(
        lastRefreshDate: Date? = nil,
        cachePruneDays: Int = 7,
        musicFolderBookmark: Data? = nil
    ) {
        self.lastRefreshDate = lastRefreshDate
        self.cachePruneDays = cachePruneDays
        self.musicFolderBookmark = musicFolderBookmark
    }
}
