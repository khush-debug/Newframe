import Foundation
import AppKit
import Combine

@MainActor
final class MusicService: ObservableObject {
    @Published var track: MusicTrackInfo = .placeholder
    @Published var audioLevels: [CGFloat] = [0.18, 0.24, 0.18, 0.24, 0.18]

    private var pollTimer: Timer?
    private var visualizerTimer: Timer?
    private var artworkCache: [String: NSImage] = [:]
    private var lastTrackSignature: String = ""

    init() {
        startTimers()
        pollSystemPlayers()
    }

    func togglePlayPause() {
        guard track.source != .idle else {
            openMusicApp()
            return
        }
        let appName = track.source == .spotify ? "Spotify" : "Music"
        runAppleScriptAsync("tell application \"\(appName)\" to playpause") { [weak self] _ in
            self?.pollSystemPlayers()
        }
        track.isPlaying.toggle()
    }

    func nextTrack() {
        guard track.source != .idle else { return }
        let appName = track.source == .spotify ? "Spotify" : "Music"
        runAppleScriptAsync("tell application \"\(appName)\" to next track") { [weak self] _ in
            self?.pollSystemPlayers()
        }
    }

    func previousTrack() {
        guard track.source != .idle else { return }
        let appName = track.source == .spotify ? "Spotify" : "Music"
        runAppleScriptAsync("tell application \"\(appName)\" to previous track") { [weak self] _ in
            self?.pollSystemPlayers()
        }
    }

    func openSpotify() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func openMusicApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func startTimers() {
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollSystemPlayers()
            }
        }

        visualizerTimer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.track.isPlaying {
                    self.audioLevels = (0..<5).map { _ in CGFloat.random(in: 0.25...1.0) }
                    if self.track.position < self.track.duration {
                        self.track.position += 0.16
                    }
                } else {
                    self.audioLevels = [0.16, 0.22, 0.16, 0.22, 0.16]
                }
            }
        }
    }

    func pollSystemPlayers() {
        let runningApps = NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier }
        let hasSpotify = runningApps.contains("com.spotify.client")
        let hasMusic = runningApps.contains("com.apple.Music")

        if hasSpotify {
            querySpotify { [weak self] info in
                guard let self else { return }
                if let info {
                    self.applyTrackUpdate(info)
                } else if hasMusic {
                    self.queryAppleMusicFallback()
                } else {
                    self.track = .placeholder
                }
            }
        } else if hasMusic {
            queryAppleMusicFallback()
        } else {
            track = .placeholder
        }
    }

    private func applyTrackUpdate(_ newInfo: MusicTrackInfo) {
        let existingArt = (newInfo.title == track.title && newInfo.artist == track.artist) ? track.artworkImage : nil
        var updated = newInfo
        if updated.artworkImage == nil {
            updated.artworkImage = existingArt
        }
        track = updated
    }

    private func queryAppleMusicFallback() {
        queryAppleMusic { [weak self] info in
            guard let self else { return }
            if let info {
                self.applyTrackUpdate(info)
            } else {
                self.track = .placeholder
            }
        }
    }

    private func querySpotify(completion: @escaping (MusicTrackInfo?) -> Void) {
        let script = """
        tell application "Spotify"
            if player state is stopped then return "STOPPED"
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set tDur to duration of current track
            set tPos to player position
            set tState to (player state as string)
            set tArt to artwork url of current track
            return tName & "||" & tArtist & "||" & tAlbum & "||" & (tDur as string) & "||" & (tPos as string) & "||" & tState & "||" & tArt
        end tell
        """
        runAppleScriptAsync(script) { [weak self] descriptor in
            guard let output = descriptor?.stringValue, output != "STOPPED" else {
                completion(nil)
                return
            }
            let parts = output.components(separatedBy: "||")
            guard parts.count >= 6 else {
                completion(nil)
                return
            }
            let durMs = Double(parts[3]) ?? 180000
            let pos = Double(parts[4]) ?? 0
            let playing = parts[5].lowercased().contains("playing")
            let artURL = parts.count >= 7 ? parts[6] : ""

            let cachedImage = self?.artworkCache[artURL]
            if cachedImage == nil, !artURL.isEmpty, let url = URL(string: artURL) {
                self?.fetchRemoteArtwork(url: url, cacheKey: artURL)
            }

            completion(MusicTrackInfo(
                title: parts[0],
                artist: parts[1],
                album: parts[2],
                isPlaying: playing,
                duration: max(durMs / 1000.0, 1),
                position: pos,
                source: .spotify,
                artworkImage: cachedImage
            ))
        }
    }

    private func queryAppleMusic(completion: @escaping (MusicTrackInfo?) -> Void) {
        let script = """
        tell application "Music"
            if player state is stopped then return "STOPPED"
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set tDur to duration of current track
            set tPos to player position
            set tState to (player state as string)
            return tName & "||" & tArtist & "||" & tAlbum & "||" & (tDur as string) & "||" & (tPos as string) & "||" & tState
        end tell
        """
        runAppleScriptAsync(script) { [weak self] descriptor in
            guard let output = descriptor?.stringValue, output != "STOPPED" else {
                completion(nil)
                return
            }
            let parts = output.components(separatedBy: "||")
            guard parts.count >= 6 else {
                completion(nil)
                return
            }
            let dur = Double(parts[3]) ?? 180
            let pos = Double(parts[4]) ?? 0
            let playing = parts[5].lowercased().contains("playing")
            let sig = "\(parts[0])|\(parts[1])"

            if let self, sig != self.lastTrackSignature {
                self.lastTrackSignature = sig
                self.fetchAppleMusicArtwork(signature: sig)
            }

            completion(MusicTrackInfo(
                title: parts[0],
                artist: parts[1],
                album: parts[2],
                isPlaying: playing,
                duration: max(dur, 1),
                position: pos,
                source: .appleMusic,
                artworkImage: self?.artworkCache[sig]
            ))
        }
    }

    private func fetchAppleMusicArtwork(signature: String) {
        let script = """
        tell application "Music"
            if (count of artworks of current track) > 0 then
                return raw data of artwork 1 of current track
            end if
        end tell
        """
        runAppleScriptAsync(script) { [weak self] descriptor in
            guard let self, let data = descriptor?.data, let image = NSImage(data: data) else { return }
            self.artworkCache[signature] = image
            if "\(self.track.title)|\(self.track.artist)" == signature {
                self.track.artworkImage = image
            }
        }
    }

    private func fetchRemoteArtwork(url: URL, cacheKey: String) {
        Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = NSImage(data: data) else { return }
            self.artworkCache[cacheKey] = image
            self.track.artworkImage = image
        }
    }

    private func runAppleScriptAsync(_ source: String, completion: @escaping (NSAppleEventDescriptor?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            var errorInfo: NSDictionary?
            let script = NSAppleScript(source: source)
            let result = script?.executeAndReturnError(&errorInfo)
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }
}
