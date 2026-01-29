import Foundation
import UIKit

struct Album: Identifiable, Hashable {
    let id: String
    let name: String
    let artist: String
    var songs: [Song]
    
    init(name: String, artist: String, songs: [Song]) {
        self.id = "\(artist)-\(name)"
        self.name = name
        self.artist = artist
        self.songs = songs.sorted { song1, song2 in
            if let track1 = song1.trackNumber, let track2 = song2.trackNumber {
                if let disc1 = song1.discNumber, let disc2 = song2.discNumber, disc1 != disc2 {
                    return disc1 < disc2
                }
                return track1 < track2
            }
            return song1.title < song2.title
        }
    }
    
    var artworkData: Data? {
        songs.first?.artworkData
    }
    
    var totalDuration: TimeInterval {
        songs.reduce(0) { $0 + $1.duration }
    }
    
    var formattedDuration: String {
        let minutes = Int(totalDuration) / 60
        let seconds = Int(totalDuration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
    
    var year: Int? {
        songs.compactMap { $0.year }.min()
    }
    
    var displayName: String {
        name.isEmpty ? "Unknown Album" : name
    }
    
    var displayArtist: String {
        artist.isEmpty ? "Unknown Artist" : artist
    }
    
    static func fromSongs(_ songs: [Song]) -> [Album] {
        let grouped = Dictionary(grouping: songs) { song in
            (song.album, song.albumArtist ?? song.artist)
        }
        
        return grouped.map { key, songs in
            Album(name: key.0, artist: key.1, songs: songs)
        }.sorted { album1, album2 in
            if album1.artist != album2.artist {
                return album1.artist < album2.artist
            }
            return album1.name < album2.name
        }
    }
}
