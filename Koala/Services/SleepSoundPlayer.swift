import AVFoundation
import Foundation

@MainActor
final class SleepSoundPlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var currentSoundID: String?
    @Published private(set) var errorMessage: String?

    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var audioPlayer: AVAudioPlayer?
    private var stopTask: Task<Void, Never>?

    /// Starts the requested sound unless that exact sound is already producing audio.
    /// This is intentionally stronger than checking `isPlaying`: a shared audio-session
    /// reconfiguration can pause AVFoundation while leaving our published UI state stale.
    func ensurePlaying(_ soundscape: Soundscape, durationMinutes: Double? = nil) {
        guard soundscape.id != KoalaSeedData.noSoundscapeID else {
            stop()
            return
        }

        let playbackIsActive = audioPlayer?.isPlaying == true
            || (engine?.isRunning == true && playerNode?.isPlaying == true)
        guard currentSoundID == soundscape.id, playbackIsActive else {
            play(soundscape, durationMinutes: durationMinutes)
            return
        }

        isPlaying = true
        errorMessage = nil
    }

    func play(_ soundscape: Soundscape, durationMinutes: Double? = nil) {
        stop()
        errorMessage = nil

        guard soundscape.id != KoalaSeedData.noSoundscapeID else {
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            // Preserve measurement mode when the sleep recorder already owns the shared
            // session. Switching modes mid-capture can pause both the recorder and player.
            let mode = session.category == .playAndRecord ? session.mode : .default
            try session.setCategory(.playAndRecord, mode: mode, options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true)
            try Self.routeBuiltInAudioToSpeaker(session)

            if let audioURL = Self.bundledAudioURL(for: soundscape.id) {
                let audioPlayer = try AVAudioPlayer(contentsOf: audioURL)
                audioPlayer.numberOfLoops = -1
                audioPlayer.volume = 1
                audioPlayer.prepareToPlay()

                guard audioPlayer.play() else {
                    throw SleepSoundPlayerError.playbackUnavailable
                }

                self.audioPlayer = audioPlayer
                currentSoundID = soundscape.id
                isPlaying = true
                scheduleStop(after: durationMinutes)
                return
            }

            let sampleRate = session.sampleRate > 0 ? session.sampleRate : 44_100
            let engine = AVAudioEngine()
            let playerNode = AVAudioPlayerNode()
            let buffer = try Self.makeLoopBuffer(soundID: soundscape.id, sampleRate: sampleRate)

            engine.attach(playerNode)
            engine.connect(playerNode, to: engine.mainMixerNode, format: buffer.format)
            engine.prepare()
            try engine.start()
            playerNode.scheduleBuffer(buffer, at: nil, options: .loops)
            playerNode.play()

            self.engine = engine
            self.playerNode = playerNode
            playerNode.volume = 1
            currentSoundID = soundscape.id
            isPlaying = true
            scheduleStop(after: durationMinutes)
        } catch {
            stop()
            errorMessage = "Could not play \(soundscape.title): \(error.localizedDescription)"
        }
    }

    private func scheduleStop(after durationMinutes: Double?) {
        guard let durationMinutes, durationMinutes > 0 else {
            return
        }

        stopTask = Task { [weak self] in
            let duration = UInt64(durationMinutes * 60 * 1_000_000_000)
            try? await Task.sleep(nanoseconds: duration)
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        stopTask?.cancel()
        stopTask = nil

        audioPlayer?.stop()
        audioPlayer = nil

        playerNode?.stop()
        engine?.stop()
        if let playerNode {
            engine?.detach(playerNode)
        }
        playerNode = nil
        engine = nil
        currentSoundID = nil
        isPlaying = false
    }

    private nonisolated static func bundledAudioURL(for soundID: String) -> URL? {
        let fileName: String
        switch soundID {
        case "rain":
            fileName = "rain-on-leaves"
        case "forest":
            fileName = "night-forest"
        case "ocean":
            fileName = "ocean-waves"
        default:
            return nil
        }

        return Bundle.main.url(forResource: fileName, withExtension: "m4a")
    }

    private nonisolated static func routeBuiltInAudioToSpeaker(_ session: AVAudioSession) throws {
        let builtInPorts: Set<AVAudioSession.Port> = [.builtInReceiver, .builtInSpeaker]
        let hasExternalOutput = session.currentRoute.outputs.contains {
            !builtInPorts.contains($0.portType)
        }
        if !hasExternalOutput {
            try session.overrideOutputAudioPort(.speaker)
        }
    }

    private nonisolated static func makeLoopBuffer(soundID: String, sampleRate: Double) throws -> AVAudioPCMBuffer {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            throw SleepSoundPlayerError.formatUnavailable
        }

        let seconds = 8.0
        let frameCount = AVAudioFrameCount(sampleRate * seconds)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            throw SleepSoundPlayerError.bufferUnavailable
        }

        buffer.frameLength = frameCount

        guard let channels = buffer.floatChannelData else {
            throw SleepSoundPlayerError.bufferUnavailable
        }

        let generator = ProceduralSleepSoundGenerator(soundID: soundID, sampleRate: sampleRate)
        let totalFrames = Int(frameCount)
        let fadeFrames = max(1, Int(sampleRate * 0.08))

        for frame in 0..<totalFrames {
            var sample = generator.nextSample()

            if frame < fadeFrames {
                sample *= Float(frame) / Float(fadeFrames)
            } else if frame > totalFrames - fadeFrames {
                sample *= Float(totalFrames - frame) / Float(fadeFrames)
            }

            channels[0][frame] = sample
            channels[1][frame] = sample * 0.96
        }

        return buffer
    }
}

private enum SleepSoundPlayerError: LocalizedError {
    case formatUnavailable
    case bufferUnavailable
    case playbackUnavailable

    var errorDescription: String? {
        switch self {
        case .formatUnavailable:
            return "The audio format is unavailable."
        case .bufferUnavailable:
            return "The audio buffer could not be created."
        case .playbackUnavailable:
            return "The audio file could not be played."
        }
    }
}

private final class ProceduralSleepSoundGenerator {
    private let kind: SoundKind
    private let sampleRate: Double
    private var randomState: UInt64
    private var brown = Float(0)
    private var low = Float(0)
    private var mid = Float(0)
    private var drop = Float(0)
    private var wavePhase = Double(0)
    private var chirpPhase = Double(0)
    private var chirpFrames = 0
    private var chirpFrequency = Double(2_800)

    init(soundID: String, sampleRate: Double) {
        self.kind = SoundKind(soundID: soundID)
        self.sampleRate = sampleRate
        self.randomState = UInt64(abs(soundID.hashValue)) ^ 0x9E3779B97F4A7C15
    }

    func nextSample() -> Float {
        let sample: Float
        switch kind {
        case .rain:
            sample = rain()
        case .brownNoise:
            sample = brownNoise()
        case .ocean:
            sample = ocean()
        case .forest:
            sample = forest()
        }
        return max(-0.82, min(0.82, sample))
    }

    private func rain() -> Float {
        if random01() < 0.0012 {
            drop = 0.20 + random01() * 0.30
        }
        drop *= 0.975
        let hiss = noise() * 0.10
        let leaves = abs(noise()) * noise() * 0.10
        return hiss + leaves + drop * noise() * 0.45
    }

    private func brownNoise() -> Float {
        brown += noise() * 0.028
        brown *= 0.985
        return brown * 0.62
    }

    private func ocean() -> Float {
        wavePhase += 2 * .pi * 0.075 / sampleRate
        if wavePhase > 2 * .pi {
            wavePhase -= 2 * .pi
        }
        let swell = Float((sin(wavePhase) + 1) / 2)
        low = low * 0.992 + noise() * 0.008
        mid = mid * 0.94 + noise() * 0.06
        let foam = mid * (0.10 + swell * 0.26)
        let body = low * (0.24 + swell * 0.58)
        return body + foam
    }

    private func forest() -> Float {
        low = low * 0.995 + noise() * 0.005
        mid = mid * 0.985 + noise() * 0.015

        if chirpFrames <= 0, random01() < 0.000035 {
            chirpFrames = Int(sampleRate * Double(0.05 + random01() * 0.10))
            chirpFrequency = Double(2_600 + random01() * 1_400)
        }

        var chirp = Float(0)
        if chirpFrames > 0 {
            chirpPhase += 2 * .pi * chirpFrequency / sampleRate
            let envelope = Float(chirpFrames) / Float(max(1, Int(sampleRate * 0.12)))
            chirp = Float(sin(chirpPhase)) * min(1, envelope) * 0.14
            chirpFrames -= 1
        }

        return low * 0.20 + mid * 0.07 + chirp
    }

    private func noise() -> Float {
        randomState = randomState &* 6364136223846793005 &+ 1442695040888963407
        let value = Float(UInt32(truncatingIfNeeded: randomState >> 32)) / Float(UInt32.max)
        return value * 2 - 1
    }

    private func random01() -> Float {
        (noise() + 1) / 2
    }
}

private enum SoundKind {
    case rain
    case brownNoise
    case ocean
    case forest

    init(soundID: String) {
        switch soundID {
        case "brown-noise":
            self = .brownNoise
        case "ocean":
            self = .ocean
        case "forest":
            self = .forest
        default:
            self = .rain
        }
    }
}
