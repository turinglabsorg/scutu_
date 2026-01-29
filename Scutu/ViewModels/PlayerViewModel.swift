import Foundation
import Combine

@MainActor
class PlayerViewModel: ObservableObject {
    @Published var currentSong: Song?
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var isLoading = false
    @Published var error: String?
    @Published var shuffleEnabled = false
    @Published var repeatMode: AudioPlayerService.RepeatMode = .off
    @Published var showFullPlayer = false

    private let playerService = AudioPlayerService.shared
    private var cancellables = Set<AnyCancellable>()

    var progress: Double {
        guard duration > 0 else { return 0 }
        return currentTime / duration
    }

    var currentTimeFormatted: String {
        formatTime(currentTime)
    }

    var durationFormatted: String {
        formatTime(duration)
    }

    var remainingTimeFormatted: String {
        formatTime(max(0, duration - currentTime))
    }

    init() {
        setupBindings()
    }

    private func setupBindings() {
        playerService.$currentSong
            .receive(on: DispatchQueue.main)
            .assign(to: &$currentSong)

        playerService.$isPlaying
            .receive(on: DispatchQueue.main)
            .assign(to: &$isPlaying)

        playerService.$currentTime
            .receive(on: DispatchQueue.main)
            .assign(to: &$currentTime)

        playerService.$duration
            .receive(on: DispatchQueue.main)
            .assign(to: &$duration)

        playerService.$isLoading
            .receive(on: DispatchQueue.main)
            .assign(to: &$isLoading)

        playerService.$error
            .receive(on: DispatchQueue.main)
            .assign(to: &$error)

        playerService.$shuffleEnabled
            .receive(on: DispatchQueue.main)
            .assign(to: &$shuffleEnabled)

        playerService.$repeatMode
            .receive(on: DispatchQueue.main)
            .assign(to: &$repeatMode)
    }

    func playSong(_ song: Song) async {
        await playerService.playSong(song)
    }

    func playAlbum(_ album: Album, startingAt index: Int = 0) async {
        await playerService.setQueue(album.songs, startingAt: index)
    }

    func playArtist(_ artist: Artist, startingAt index: Int = 0) async {
        await playerService.setQueue(artist.songs, startingAt: index)
    }

    func playSongs(_ songs: [Song], startingAt index: Int = 0) async {
        await playerService.setQueue(songs, startingAt: index)
    }

    func togglePlayPause() {
        playerService.togglePlayPause()
    }

    func playNext() async {
        await playerService.playNext()
    }

    func playPrevious() async {
        await playerService.playPrevious()
    }

    func seek(to time: TimeInterval) {
        playerService.seek(to: time)
    }

    func seekToProgress(_ progress: Double) {
        let time = progress * duration
        seek(to: time)
    }

    func toggleShuffle() {
        playerService.toggleShuffle()
    }

    func cycleRepeatMode() {
        playerService.cycleRepeatMode()
    }

    private func formatTime(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}
