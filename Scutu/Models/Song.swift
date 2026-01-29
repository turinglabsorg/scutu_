import Foundation

struct Song: Identifiable, Codable, Hashable {
    let id: UUID
    var iCloudPath: String
    var localCachePath: String?
    var title: String
    var artist: String
    var album: String
    var albumArtist: String?
    var trackNumber: Int?
    var discNumber: Int?
    var duration: TimeInterval
    var genre: String?
    var year: Int?
    var artworkData: Data?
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
        duration: TimeInterval = 0,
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

    var formattedDuration: String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var displayArtist: String {
        artist.isEmpty ? "Unknown Artist" : artist
    }

    var displayAlbum: String {
        album.isEmpty ? "Unknown Album" : album
    }
}

extension Song {
    static var placeholder: Song {
        Song(
            iCloudPath: "",
            title: "Loading...",
            artist: "Loading...",
            album: "Loading..."
        )
    }
}
