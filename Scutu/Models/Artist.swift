import Foundation

struct Artist: Identifiable, Hashable {
    let id: UUID
    let name: String
    let songs: [Song]
    let albums: [Album]

    init(name: String, songs: [Song]) {
        self.id = UUID()
        self.name = name
        self.songs = songs
        self.albums = Album.fromSongs(songs)
    }

    var songCount: Int {
        songs.count
    }

    var albumCount: Int {
        albums.count
    }

    var artworkData: Data? {
        albums.first?.artworkData ?? songs.first?.artworkData
    }

    var displayName: String {
        name.isEmpty ? "Unknown Artist" : name
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: Artist, rhs: Artist) -> Bool {
        lhs.id == rhs.id
    }
}

extension Artist {
    static func fromSongs(_ songs: [Song]) -> [Artist] {
        let grouped = Dictionary(grouping: songs) { $0.artist }

        return grouped.map { name, songs in
            Artist(name: name, songs: songs)
        }.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }
}
