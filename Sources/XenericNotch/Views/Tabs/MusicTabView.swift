import SwiftUI

struct MusicTabView: View {
    @ObservedObject var musicService: MusicService
    @ObservedObject var systemData: SystemDataService

    private func formatTime(_ seconds: Double) -> String {
        let s = max(Int(seconds), 0)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 18) {
                // Real Album Art or Idle Card
                ZStack {
                    if let art = musicService.track.artworkImage {
                        Image(nsImage: art)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 138, height: 138)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18)
                                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 18)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.14, green: 0.56, blue: 0.36).opacity(0.65),
                                        Color(red: 0.08, green: 0.18, blue: 0.28)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 138, height: 138)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18)
                                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
                            )

                        VStack(spacing: 8) {
                            Image(systemName: musicService.track.isPlaying ? "waveform.circle.fill" : "music.quarternote.3")
                                .font(.system(size: 40))
                                .foregroundColor(.white)
                                .symbolEffect(.pulse, isActive: musicService.track.isPlaying)

                            Text(musicService.track.source.rawValue)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.white.opacity(0.85))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.35))
                                .clipShape(Capsule())
                        }
                    }
                }

                // Track Info & Controls
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(musicService.track.title)
                                .font(.system(size: 16.5, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text("\(musicService.track.artist) • \(musicService.track.album)")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.65))
                                .lineLimit(1)
                        }
                        Spacer()

                        HStack(alignment: .bottom, spacing: 3) {
                            ForEach(0..<musicService.audioLevels.count, id: \.self) { idx in
                                Capsule()
                                    .fill(Color(red: 0.20, green: 0.88, blue: 0.50))
                                    .frame(width: 3.5, height: 4 + musicService.audioLevels[idx] * 18)
                                    .animation(.easeOut(duration: 0.14), value: musicService.audioLevels[idx])
                            }
                        }
                        .frame(height: 24)
                    }

                    // Progress bar
                    VStack(spacing: 4) {
                        GeometryReader { geo in
                            let progress = min(max(musicService.track.position / max(musicService.track.duration, 1), 0), 1)
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.12)).frame(height: 5)
                                Capsule().fill(Color(red: 0.20, green: 0.88, blue: 0.50))
                                    .frame(width: geo.size.width * progress, height: 5)
                            }
                        }
                        .frame(height: 5)

                        HStack {
                            Text(formatTime(musicService.track.position))
                            Spacer()
                            Text(formatTime(musicService.track.duration))
                        }
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.white.opacity(0.45))
                    }

                    // Transport or Launch Player
                    if musicService.track.source == .idle {
                        HStack(spacing: 8) {
                            Button {
                                musicService.openMusicApp()
                            } label: {
                                Label("Open Apple Music", systemImage: "music.note")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Color.white)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                musicService.openSpotify()
                            } label: {
                                Label("Open Spotify", systemImage: "play.circle.fill")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Color(red: 0.18, green: 0.84, blue: 0.48))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            Spacer()
                        }
                    } else {
                        HStack(spacing: 20) {
                            Button { musicService.previousTrack() } label: {
                                Image(systemName: "backward.fill")
                                    .font(.system(size: 17))
                                    .foregroundColor(.white.opacity(0.85))
                            }
                            .buttonStyle(.plain)

                            Button { musicService.togglePlayPause() } label: {
                                Image(systemName: musicService.track.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 36))
                                    .foregroundColor(.white)
                            }
                            .buttonStyle(.plain)

                            Button { musicService.nextTrack() } label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 17))
                                    .foregroundColor(.white.opacity(0.85))
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            Button { musicService.pollSystemPlayers() } label: {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 12))
                                    .foregroundColor(.white.opacity(0.8))
                                    .padding(7)
                                    .background(Color.white.opacity(0.08))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Live MacBook Audio Output Device & Volume Control
            HStack(spacing: 10) {
                Image(systemName: systemData.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.75))

                Text(systemData.audioOutputDeviceName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)

                Slider(
                    value: Binding(
                        get: { Double(systemData.systemVolume) },
                        set: { systemData.setSystemVolume(Float($0)) }
                    ),
                    in: 0...1
                )
                .tint(Color(red: 0.20, green: 0.88, blue: 0.50))

                Text("\(Int(systemData.systemVolume * 100))%")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.65))
                    .frame(width: 36, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 11))
        }
    }
}
