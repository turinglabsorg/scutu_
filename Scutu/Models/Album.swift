import Foundation

struct Album: Identifiable, Hashable {
    let id: UUID
    let name: String
    let artist: String
    let artworkData: Data?
    let songs: [Song]
    let year: Int?

    init(name: String, artist: String, artworkData: Data? = nil, songs: [Song] = [], year: Int? = nil) {
        self.id = UUID()
        self.name = name
        self.artist = artist
        self.artworkData = artworkData
        self.songs = songs.sorted { song1, song2 in
            if let disc1 = song1.discNumber, let disc2 = song2.discNumber, disc1 != disc2 {
                return disc1 < disc2
            }
            if let track1 = song1.trackNumber, let track2 = song2.trackNumber {
                return track1 < track2
            }
            return song1.title < song2.title
        }
        self.year = year
    }

    var songCount: Int {
        songs.count
    }

    var totalDuration: TimeInterval {
        songs.reduce(0) { $0 + $1.duration }
    }

    var formattedDuration: String {
        let totalMinutes = Int(totalDuration) / 60
        if totalMinutes >= 60 {
            let hours = totalMinutes / 60
            let minutes = totalMinutes % 60
            return "\(hours) hr \(minutes) min"
        }
        return "\(totalMinutes) min"
    }

    var displayName: String {
        name.isEmpty ? "Unknown Album" : name
    }

    var displayArtist: String {
        artist.isEmpty ? "Unknown Artist" : artist
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: Album, rhs: Album) -> Bool {
        lhs.id == rhs.id
    }
}

extension Album {
    static func fromSongs(_ songs: [Song]) -> [Album] {
        let grouped = Dictionary(grouping: songs) { song in
            AlbumKey(name: song.album, artist: song.albumArtist ?? song.artist)
        }

        return grouped.map { key, songs in
            Album(
                name: key.name,
                artist: key.artist,
                artworkData: songs.first?.artworkData,
                songs: songs,
                year: songs.compactMap { $0.year }.first
            )
        }.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }
}

private struct AlbumKey: Hashable {
    let name: String
    let artist: String
}
