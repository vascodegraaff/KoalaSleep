import AVFoundation
import Foundation

/// Plays the in-app wake alarm: a looping "beep-beep …" tone that rings the moment
/// the clock reaches the wake time while Sleep Mode is open. The app ships no audio
/// assets, so the tone is synthesized once into a temp WAV and looped with
/// `AVAudioPlayer`. The `.playback` category lets it sound even with the silent
/// switch on — the behaviour you want from an alarm. Haptics + the (now foreground-
/// presented) local notification back it up if audio is unavailable.
@MainActor
final class AlarmPlayer: ObservableObject {
    @Published private(set) var isRinging = false

    private var player: AVAudioPlayer?
    private static var cachedToneURL: URL?

    func start() {
        guard !isRinging else { return }
        isRinging = true

        do {
            let session = AVAudioSession.sharedInstance()
            // .playback overrides the silent switch so the alarm is actually audible.
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // Audio session unavailable — haptics + notification still cover the wake.
        }

        if let url = Self.toneURL(), let player = try? AVAudioPlayer(contentsOf: url) {
            player.numberOfLoops = -1 // loop until stopped
            player.volume = 1
            player.prepareToPlay()
            player.play()
            self.player = player
        }
    }

    func stop() {
        guard isRinging else { return }
        isRinging = false
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    // MARK: - Synthesized alarm tone

    private static func toneURL() -> URL? {
        if let cachedToneURL { return cachedToneURL }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("koala-wake-alarm.wav")
        guard let data = makeAlarmWAV() else { return nil }
        do {
            try data.write(to: url)
            cachedToneURL = url
            return url
        } catch {
            return nil
        }
    }

    /// One loop of a classic "beep-beep … rest" alarm, ending in silence so the loop
    /// boundary is click-free. Each tone is fade-shaped to avoid edge clicks.
    private static func makeAlarmWAV() -> Data? {
        let sampleRate = 44_100.0
        var samples: [Int16] = []

        func appendTone(frequency: Double, duration: Double) {
            let count = Int(sampleRate * duration)
            let fade = max(1, min(240, count / 4)) // ~5ms fade in/out
            for i in 0..<count {
                let t = Double(i) / sampleRate
                var amplitude = 0.62
                if i < fade {
                    amplitude *= Double(i) / Double(fade)
                } else if i >= count - fade {
                    amplitude *= Double(count - i) / Double(fade)
                }
                let value = sin(2 * .pi * frequency * t) * amplitude
                samples.append(Int16((max(-1, min(1, value))) * 32_767))
            }
        }

        func appendSilence(_ duration: Double) {
            samples.append(contentsOf: repeatElement(0, count: Int(sampleRate * duration)))
        }

        appendTone(frequency: 880, duration: 0.16)
        appendSilence(0.10)
        appendTone(frequency: 880, duration: 0.16)
        appendSilence(0.82)

        return wavData(samples: samples, sampleRate: Int(sampleRate))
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
