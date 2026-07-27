import AVFoundation
import Foundation

/// Plays the in-app wake alarm: a looping selected tone that rings the moment
/// the clock reaches the wake time while Sleep Mode is open. The app ships no audio
/// assets, so tones are synthesized into WAV files and played with `AVAudioPlayer`.
/// The `.playback` category lets it sound even with the silent switch on — the
/// behaviour you want from an alarm. Haptics + the foreground-presented local
/// notification back it up if audio is unavailable.
@MainActor
final class AlarmPlayer: ObservableObject {
    static let safeTestPreviewVolume: Float = 0.42
    static let safeTestPreviewMaximumDuration: TimeInterval = 12

    @Published private(set) var isRinging = false

    private var player: AVAudioPlayer?
    private var currentSoundID: String?
    private var ringingSound: AlarmSound?
    private var sessionObserverTokens: [NSObjectProtocol] = []

    func start(sound: AlarmSound = AlarmSound.defaultSound) {
        ringingSound = sound
        registerSessionObserversIfNeeded()

        if player?.isPlaying == true, currentSoundID == sound.id {
            isRinging = true
            return
        }
        play(sound: sound, loops: -1, volume: 1)
    }

    func preview(sound: AlarmSound) {
        play(sound: sound, loops: 0, volume: 0.92)
    }

    /// Runs a bounded-volume, in-process simulation of the selected alarm.
    ///
    /// This never registers interruption observers, persists alarm state, schedules a
    /// system alarm, or marks the player as a resumable live wake alarm. The caller owns
    /// the lifetime and must stop it no later than `safeTestPreviewMaximumDuration`.
    func startSafeTestPreview(sound: AlarmSound) {
        ringingSound = nil
        removeSessionObservers()
        play(
            sound: sound,
            loops: -1,
            volume: Self.safeTestPreviewVolume
        )
    }

    private func play(sound: AlarmSound, loops: Int, volume: Float) {
        player?.stop()
        player = nil
        isRinging = false
        currentSoundID = sound.id

        do {
            let session = AVAudioSession.sharedInstance()
            // .playback overrides the silent switch so the alarm is actually audible.
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // Audio session unavailable — haptics + notification still cover the wake.
        }

        if let url = AlarmToneGenerator.playerURL(for: sound), let player = try? AVAudioPlayer(contentsOf: url) {
            player.numberOfLoops = loops
            player.volume = volume
            player.prepareToPlay()
            if player.play() {
                self.player = player
                isRinging = true
            }
        }
    }

    func stop() {
        ringingSound = nil
        isRinging = false
        currentSoundID = nil
        player?.stop()
        player = nil
        removeSessionObservers()
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    /// Reasserts a required alarm after the app or audio session becomes active again.
    /// `isRinging` alone is not sufficient because AVAudioPlayer can be interrupted while
    /// the process and the persisted wake mission both remain alive.
    func resumeRingingIfNeeded() {
        guard let ringingSound else { return }
        start(sound: ringingSound)
    }

    private func registerSessionObserversIfNeeded() {
        guard sessionObserverTokens.isEmpty else { return }

        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        sessionObserverTokens.append(
            center.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: session,
                queue: nil
            ) { [weak self] notification in
                let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                Task { @MainActor [weak self] in
                    self?.handleInterruption(typeRaw: typeRaw)
                }
            }
        )
        sessionObserverTokens.append(
            center.addObserver(
                forName: AVAudioSession.routeChangeNotification,
                object: session,
                queue: nil
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.resumeRingingIfNeeded()
                }
            }
        )
        sessionObserverTokens.append(
            center.addObserver(
                forName: AVAudioSession.mediaServicesWereResetNotification,
                object: session,
                queue: nil
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.resumeRingingIfNeeded()
                }
            }
        )
    }

    private func removeSessionObservers() {
        let center = NotificationCenter.default
        sessionObserverTokens.forEach(center.removeObserver)
        sessionObserverTokens.removeAll()
    }

    private func handleInterruption(typeRaw: UInt?) {
        guard let typeRaw,
              let type = AVAudioSession.InterruptionType(rawValue: typeRaw)
        else {
            return
        }

        switch type {
        case .began:
            isRinging = false
        case .ended:
            // An alarm mission is still mandatory even when iOS doesn't include the
            // media-oriented `.shouldResume` hint in the interruption notification.
            resumeRingingIfNeeded()
        @unknown default:
            break
        }
    }
}

enum AlarmToneGenerator {
    static let soundResourceVersion = 3
    private static let sampleRate = 44_100.0

    static func playerURL(for sound: AlarmSound) -> URL? {
        soundURL(
            for: sound,
            directory: FileManager.default.temporaryDirectory.appendingPathComponent("KoalaAlarmSounds", isDirectory: true)
        )
    }

    /// Local notification custom sounds must be available in `Library/Sounds`.
    /// The generated tone is short; iOS plays it once for the firm wake notification.
    static func notificationSoundName(for sound: AlarmSound) -> String? {
        guard
            let soundsDirectory = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first?
                .appendingPathComponent("Sounds", isDirectory: true),
            soundURL(for: sound, directory: soundsDirectory) != nil
        else {
            return nil
        }

        return sound.fileName
    }

    private static func soundURL(for sound: AlarmSound, directory: URL) -> URL? {
        let url = directory.appendingPathComponent(sound.fileName)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        guard let data = makeAlarmWAV(for: sound) else { return nil }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    /// One short loop for the selected alarm. Each tone is envelope-shaped to avoid
    /// edge clicks; the loop ends in silence so repeating alarms stay clean.
    private static func makeAlarmWAV(for sound: AlarmSound) -> Data? {
        let duration: Double = {
            switch sound.id {
            case "classic-beep":
                return 2.5
            case "deep-pulse":
                return 3.35
            default:
                return 4.15
            }
        }()

        var samples = [Double](repeating: 0, count: Int(sampleRate * duration))

        func mixTone(
            start: Double,
            duration: Double,
            frequency: Double,
            amplitude: Double,
            harmonics: [(ratio: Double, gain: Double)] = [(1, 1)],
            attack: Double = 0.03,
            release: Double = 0.16,
            decay: Double = 0,
            vibrato: Double = 0,
            tremolo: Double = 0
        ) {
            let startIndex = max(0, Int(start * sampleRate))
            let count = max(1, Int(duration * sampleRate))
            let endIndex = min(samples.count, startIndex + count)
            let harmonicWeight = max(0.001, harmonics.reduce(0) { $0 + abs($1.gain) })

            for index in startIndex..<endIndex {
                let localIndex = index - startIndex
                let t = Double(localIndex) / sampleRate
                let remaining = max(0, duration - t)
                let attackGain = attack > 0 ? min(1, t / attack) : 1
                let releaseGain = release > 0 ? min(1, remaining / release) : 1
                let decayGain = decay > 0 ? exp(-decay * t) : 1
                let tremoloGain = tremolo > 0 ? 1 - tremolo * 0.5 + sin(2 * .pi * 5.2 * t) * tremolo * 0.5 : 1
                let frequencyOffset = vibrato > 0 ? sin(2 * .pi * 5.7 * t) * vibrato : 0
                let tone = harmonics.reduce(0) { partial, harmonic in
                    let adjustedFrequency = frequency * harmonic.ratio + frequencyOffset
                    return partial + sin(2 * .pi * adjustedFrequency * t) * harmonic.gain
                } / harmonicWeight
                let envelope = attackGain * releaseGain * decayGain * tremoloGain
                samples[index] += tone * amplitude * envelope
            }
        }

        func mixBell(start: Double, frequency: Double, amplitude: Double) {
            mixTone(
                start: start,
                duration: 1.28,
                frequency: frequency,
                amplitude: amplitude,
                harmonics: [(1, 1), (2.01, 0.42), (3.02, 0.14), (4.12, 0.08)],
                attack: 0.018,
                release: 0.34,
                decay: 1.95,
                vibrato: 0.35
            )
        }

        func mixPluck(start: Double, frequency: Double, amplitude: Double) {
            mixTone(
                start: start,
                duration: 0.64,
                frequency: frequency,
                amplitude: amplitude,
                harmonics: [(1, 1), (2, 0.34), (3, 0.16)],
                attack: 0.012,
                release: 0.18,
                decay: 3.65
            )
        }

        switch sound.id {
        case "classic-beep":
            mixTone(
                start: 0,
                duration: 0.34,
                frequency: 740,
                amplitude: 0.46,
                harmonics: [(1, 1), (2, 0.18)],
                attack: 0.035,
                release: 0.11,
                tremolo: 0.08
            )
            mixTone(
                start: 0.48,
                duration: 0.34,
                frequency: 880,
                amplitude: 0.48,
                harmonics: [(1, 1), (2, 0.18)],
                attack: 0.035,
                release: 0.11,
                tremolo: 0.08
            )
            mixTone(
                start: 1.34,
                duration: 0.3,
                frequency: 880,
                amplitude: 0.43,
                harmonics: [(1, 1), (2, 0.16)],
                attack: 0.035,
                release: 0.1
            )

        case "sunrise-bells":
            mixTone(
                start: 0,
                duration: 3.15,
                frequency: 196.0,
                amplitude: 0.14,
                harmonics: [(1, 0.8), (1.5, 0.28), (2, 0.22)],
                attack: 0.6,
                release: 0.64,
                vibrato: 0.16
            )
            [392.0, 493.88, 587.33, 739.99, 987.77].enumerated().forEach { offset, frequency in
                mixBell(start: 0.32 + Double(offset) * 0.42, frequency: frequency, amplitude: 0.27)
            }

        case "soft-marimba":
            [523.25, 587.33, 659.25, 783.99, 659.25, 587.33].enumerated().forEach { offset, frequency in
                mixPluck(start: Double(offset) * 0.38, frequency: frequency, amplitude: 0.42)
            }
            mixTone(
                start: 0.04,
                duration: 2.5,
                frequency: 261.63,
                amplitude: 0.10,
                harmonics: [(1, 1), (2, 0.24)],
                attack: 0.35,
                release: 0.55,
                vibrato: 0.08
            )

        case "deep-pulse":
            mixTone(
                start: 0,
                duration: 0.82,
                frequency: 261.63,
                amplitude: 0.34,
                harmonics: [(1, 1), (1.5, 0.22), (2, 0.18)],
                attack: 0.09,
                release: 0.22,
                tremolo: 0.12
            )
            mixTone(
                start: 1.02,
                duration: 0.82,
                frequency: 329.63,
                amplitude: 0.36,
                harmonics: [(1, 1), (1.5, 0.18), (2, 0.16)],
                attack: 0.09,
                release: 0.22,
                tremolo: 0.12
            )
            mixTone(
                start: 2.03,
                duration: 0.66,
                frequency: 392.0,
                amplitude: 0.24,
                harmonics: [(1, 1), (2, 0.14)],
                attack: 0.08,
                release: 0.24
            )

        default:
            mixBell(start: 0, frequency: 523.25, amplitude: 0.31)
            mixBell(start: 0.48, frequency: 659.25, amplitude: 0.28)
            mixBell(start: 1.04, frequency: 783.99, amplitude: 0.26)
            mixBell(start: 1.72, frequency: 1046.50, amplitude: 0.20)
            mixTone(
                start: 0.16,
                duration: 2.6,
                frequency: 261.63,
                amplitude: 0.08,
                harmonics: [(1, 1), (2, 0.16)],
                attack: 0.48,
                release: 0.72,
                vibrato: 0.10
            )
        }

        return wavData(samples: masteredPCMSamples(from: samples), sampleRate: Int(sampleRate))
    }

    /// AlarmKit respects the user's device alarm volume, which apps cannot raise.
    /// Master the source close to full scale and gently compress its dynamics so the
    /// selected tone makes effective use of that volume without digital clipping.
    private static func masteredPCMSamples(from samples: [Double]) -> [Int16] {
        let peak = samples.reduce(0) { max($0, abs($1)) }
        guard peak > 0 else {
            return samples.map { _ in 0 }
        }

        let peakScale = 1 / peak
        let drive = 1.6
        let compressionCeiling = tanh(drive)
        return samples.map { sample in
            let normalized = max(-1, min(1, sample * peakScale))
            let mastered = tanh(normalized * drive) / compressionCeiling * 0.98
            let clamped = max(-0.98, min(0.98, mastered))
            return Int16(clamped * 32_767)
        }
    }

    private static func wavData(samples: [Int16], sampleRate: Int) -> Data {
        let channels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let blockAlign = Int(channels) * Int(bitsPerSample) / 8
        let byteRate = sampleRate * blockAlign
        let dataSize = samples.count * MemoryLayout<Int16>.size

        var data = Data()
        func append32(_ value: UInt32) { var v = value.littleEndian; data.append(Data(bytes: &v, count: 4)) }
        func append16(_ value: UInt16) { var v = value.littleEndian; data.append(Data(bytes: &v, count: 2)) }

        data.append(Data("RIFF".utf8))
        append32(UInt32(36 + dataSize))
        data.append(Data("WAVE".utf8))
        data.append(Data("fmt ".utf8))
        append32(16)                       // fmt chunk size
        append16(1)                        // PCM
        append16(channels)
        append32(UInt32(sampleRate))
        append32(UInt32(byteRate))
        append16(UInt16(blockAlign))
        append16(bitsPerSample)
        data.append(Data("data".utf8))
        append32(UInt32(dataSize))
        samples.withUnsafeBufferPointer { data.append(Data(buffer: $0)) }
        return data
    }
}
