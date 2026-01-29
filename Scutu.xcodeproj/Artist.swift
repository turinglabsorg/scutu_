import Foundation

struct Artist: Identifiable, Hashable {
    let id: String
    let name: String
    var songs: [Song]
    var albums: [Album]
    
    init(name: String, songs: [Song]) {
        self.id = name
        self.name = name
        self.songs = songs.sorted { $0.title < $1.title }
        
        // Group songs by album
        let albumDict = Dictionary(grouping: songs) { $0.album }
        self.albums = albumDict.map { albumName, albumSongs in
            Album(name: albumName, artist: name, songs: albumSongs)
        }.sorted { $0.name < $1.name }
    }
    
    var artworkData: Data? {
        albums.first?.artworkData ?? songs.first?.artworkData
    }
    
    var totalDuration: TimeInterval {
        songs.reduce(0) { $0 + $1.duration }
    }
    
    var formattedDuration: String {
        let minutes = Int(totalDuration) / 60
        let seconds = Int(totalDuration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
    
    var displayName: String {
        name.isEmpty ? "Unknown Artist" : name
    }
    
    var albumCount: Int {
        albums.count
    }
    
    var songCount: Int {
        songs.count
    }
    
    static func fromSongs(_ songs: [Song]) -> [Artist] {
        let grouped = Dictionary(grouping: songs) { $0.artist }
        
        return grouped.map { artistName, songs in
            Artist(name: artistName, songs: songs)
        }.sorted { $0.name < $1.name }
    }
}
