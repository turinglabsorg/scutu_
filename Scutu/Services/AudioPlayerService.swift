import Foundation
import AVFoundation
import MediaPlayer

@MainActor
class AudioPlayerService: NSObject, ObservableObject {
    static let shared = AudioPlayerService()

    private var player: AVPlayer?
    private var playerItem: AVPlayerItem?
    private var timeObserver: Any?

    @Published var currentSong: Song?
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var isLoading = false
    @Published var error: String?

    @Published var queue: [Song] = []
    @Published var queueIndex: Int = 0
    @Published var shuffleEnabled = false
    @Published var repeatMode: RepeatMode = .off

    private var originalQueue: [Song] = []

    enum RepeatMode {
        case off
        case all
        case one
    }

    override init() {
        super.init()
        setupAudioSession()
        setupRemoteCommandCenter()
    }

    private func setupAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            self.error = "Failed to setup audio session: \(error.localizedDescription)"
        }
    }

    private func setupRemoteCommandCenter() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.play()
            }
            return .success
        }

        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                self?.pause()
            }
            return .success
        }

        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                await self?.playNext()
            }
            return .success
        }

        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                await self?.playPrevious()
            }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in
                self?.seek(to: event.positionTime)
            }
            return .success
        }
    }

    func playSong(_ song: Song) async {
        isLoading = true
        error = nil

        do {
            print("🎵 [AudioPlayerService] Starting playback for: \(song.title)")
            let (fileURL, updatedSong) = try await getPlayableURL(for: song)

            cleanupCurrentPlayer()

            playerItem = AVPlayerItem(url: fileURL)
            player = AVPlayer(playerItem: playerItem)

            currentSong = updatedSong

            addTimeObserver()
            observePlayerItem()

            player?.play()
            isPlaying = true
            isLoading = false

            updateNowPlayingInfo()
            print("✅ [AudioPlayerService] Now playing: \(song.title)")
            
            // Pre-download next song in queue
            await predownloadNextSong()
            
        } catch {
            print("❌ [AudioPlayerService] Failed to play \(song.title): \(error.localizedDescription)")
            self.error = error.localizedDescription
            isLoading = false
            isPlaying = false
            
            // Clear current song on error so player doesn't get stuck
            // But keep the queue so user can try next track
            currentSong = nil
        }
    }
    
    private func predownloadNextSong() async {
        guard !queue.isEmpty else { return }
        
        let nextIndex = getNextSongIndex()
        guard nextIndex >= 0 && nextIndex < queue.count else { return }
        
        let nextSong = queue[nextIndex]
        let cacheService = CacheService.shared
        
        // Check if next song is already cached
        if await cacheService.getCachedFileURL(for: nextSong) != nil {
            print("✅ [AudioPlayerService] Next song already cached: \(nextSong.title)")
            return
        }
        
        // Pre-download in background without blocking
        Task.detached(priority: .utility) {
            do {
                print("⏭️ [AudioPlayerService] Pre-downloading next song: \(nextSong.title)")
                _ = try await cacheService.downloadAndCache(song: nextSong)
                print("✅ [AudioPlayerService] Pre-download complete: \(nextSong.title)")
            } catch {
                print("⚠️ [AudioPlayerService] Pre-download failed for \(nextSong.title): \(error.localizedDescription)")
                // Non-fatal, will download when needed
            }
        }
    }
    
    private func getNextSongIndex() -> Int {
        guard !queue.isEmpty else { return -1 }
        
        if repeatMode == .one {
            return queueIndex
        }
        
        var nextIndex = queueIndex + 1
        
        if nextIndex >= queue.count {
            if repeatMode == .all {
                nextIndex = 0
            } else {
                return -1
            }
        }
        
        return nextIndex
    }

    private func getPlayableURL(for song: Song) async throws -> (URL, Song) {
        let cacheService = CacheService.shared
        
        // First check if we have it in cache
        if let cachedURL = await cacheService.getCachedFileURL(for: song) {
            print("✅ [AudioPlayerService] Using cached file for: \(song.title)")
            return (cachedURL, song)
        }
        
        // Need to download and cache - this will handle all status updates
        print("📥 [AudioPlayerService] Downloading from iCloud: \(song.title)")
        return try await cacheService.downloadAndCache(song: song)
    }

    func play() {
        player?.play()
        isPlaying = true
        updateNowPlayingInfo()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func seek(to time: TimeInterval) {
        let cmTime = CMTime(seconds: time, preferredTimescale: 1000)
        player?.seek(to: cmTime)
        currentTime = time
        updateNowPlayingInfo()
    }

    func setQueue(_ songs: [Song], startingAt index: Int = 0) async {
        originalQueue = songs

        if shuffleEnabled {
            var shuffled = songs
            if index < songs.count {
                let startSong = shuffled.remove(at: index)
                shuffled.shuffle()
                shuffled.insert(startSong, at: 0)
            } else {
                shuffled.shuffle()
            }
            queue = shuffled
            queueIndex = 0
        } else {
            queue = songs
            queueIndex = index
        }

        if !queue.isEmpty {
            await playSong(queue[queueIndex])
        }
    }

    func playNext() async {
        guard !queue.isEmpty else { return }

        if repeatMode == .one {
            await playSong(queue[queueIndex])
            return
        }

        queueIndex += 1

        if queueIndex >= queue.count {
            if repeatMode == .all {
                queueIndex = 0
            } else {
                queueIndex = queue.count - 1
                pause()
                return
            }
        }

        await playSong(queue[queueIndex])
    }

    func playPrevious() async {
        guard !queue.isEmpty else { return }

        if currentTime > 3 {
            seek(to: 0)
            return
        }

        queueIndex -= 1

        if queueIndex < 0 {
            if repeatMode == .all {
                queueIndex = queue.count - 1
            } else {
                queueIndex = 0
            }
        }

        await playSong(queue[queueIndex])
    }

    func toggleShuffle() {
        shuffleEnabled.toggle()

        if shuffleEnabled {
            guard let currentSong = currentSong,
                  let currentIndex = queue.firstIndex(where: { $0.id == currentSong.id }) else {
                return
            }

            var shuffled = queue
            shuffled.remove(at: currentIndex)
            shuffled.shuffle()
            shuffled.insert(currentSong, at: 0)
            queue = shuffled
            queueIndex = 0
        } else {
            guard let currentSong = currentSong,
                  let originalIndex = originalQueue.firstIndex(where: { $0.id == currentSong.id }) else {
                return
            }
            queue = originalQueue
            queueIndex = originalIndex
        }
    }

    func cycleRepeatMode() {
        switch repeatMode {
        case .off:
            repeatMode = .all
        case .all:
            repeatMode = .one
        case .one:
            repeatMode = .off
        }
    }

    private func addTimeObserver() {
        // Remove existing observer if any
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
        
        let interval = CMTime(seconds: 0.5, preferredTimescale: 1000)
        timeObserver = player?.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self else { return }
            Task { @MainActor in
                self.currentTime = CMTimeGetSeconds(time)
                if let item = self.playerItem {
                    let duration = item.duration
                    if duration.isNumeric {
                        self.duration = CMTimeGetSeconds(duration)
                    }
                }
            }
        }
    }

    private func observePlayerItem() {
        guard let item = playerItem else { return }
        
        // Remove existing observers
        NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: nil)
        NotificationCenter.default.removeObserver(self, name: .AVPlayerItemFailedToPlayToEndTime, object: nil)
        
        // Add observers for playback events
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerDidFinishPlaying),
            name: .AVPlayerItemDidPlayToEndTime,
            object: item
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerItemFailedToPlay),
            name: .AVPlayerItemFailedToPlayToEndTime,
            object: item
        )
        
        // Observe player item status
        Task { @MainActor in
            await observePlayerStatus(item: item)
        }
    }
    
    private func observePlayerStatus(item: AVPlayerItem) async {
        do {
            let status = try await item.asset.load(.isPlayable)
            if !status {
                self.error = "This audio file cannot be played."
                self.isLoading = false
                self.isPlaying = false
            }
        } catch {
            self.error = "Failed to load audio: \(error.localizedDescription)"
            self.isLoading = false
            self.isPlaying = false
        }
    }

    @objc private func playerDidFinishPlaying() {
        Task { @MainActor in
            await playNext()
        }
    }
    
    @objc private func playerItemFailedToPlay(_ notification: Notification) {
        Task { @MainActor in
            if let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error {
                self.error = "Playback failed: \(error.localizedDescription)"
            } else {
                self.error = "Playback failed unexpectedly."
            }
            self.isPlaying = false
            self.isLoading = false
        }
    }

    private func cleanupCurrentPlayer() {
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }

        NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: playerItem)
        NotificationCenter.default.removeObserver(self, name: .AVPlayerItemFailedToPlayToEndTime, object: playerItem)

        player?.pause()
        playerItem = nil
        player = nil
        
        // Reset time tracking
        currentTime = 0
        duration = 0
    }

    private func updateNowPlayingInfo() {
        guard let song = currentSong else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var nowPlayingInfo: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]

        if let artworkData = song.artworkData,
           let image = UIImage(data: artworkData) {
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            nowPlayingInfo[MPMediaItemPropertyArtwork] = artwork
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
    }

    deinit {
        // Cleanup must be done synchronously in deinit
        // Since deinit is nonisolated, we need to handle cleanup differently
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
        }
        
        NotificationCenter.default.removeObserver(self)
        
        player?.pause()
        player = nil
        playerItem = nil
    }
}
