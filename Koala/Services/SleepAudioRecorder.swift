import AVFoundation
import Foundation

enum SleepAudioRecordingStore {
    private static let directoryName = "SleepRecordings"

    static func recordingsDirectory() throws -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = base.appendingPathComponent(directoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func makeRecordingURL(id: UUID = UUID()) throws -> URL {
        try recordingsDirectory().appendingPathComponent("sleep-audio-\(id.uuidString).m4a")
    }

    static func url(for recording: SleepAudioRecording) -> URL? {
        try? recordingsDirectory().appendingPathComponent(recording.fileName)
    }

    static func delete(_ recording: SleepAudioRecording) {
        guard let url = url(for: recording) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

enum SleepAudioRecorderState: Equatable {
    case idle
    case requestingPermission
    case recording
    case denied
    case unavailable(String)
    case failed(String)

    var label: String {
        switch self {
        case .idle: "Mic idle"
        case .requestingPermission: "Requesting mic"
        case .recording: "Mic sampling"
        case .denied: "Mic blocked"
        case .unavailable: "Mic unavailable"
        case .failed: "Mic stopped"
        }
    }

    var detail: String {
        switch self {
        case .idle:
            return "Koala can record local sleep audio and sample microphone features during a sleep session."
        case .requestingPermission:
            return "Waiting for microphone permission."
        case .recording:
            return "Recording local sleep audio and sampling sound features for restlessness, snoring, and talking."
        case .denied:
            return "Microphone permission was denied, so phases will use the sleep window only."
        case .unavailable(let message), .failed(let message):
            return message
        }
    }
}

struct SleepAudioMeterSample: Equatable {
    var timestamp: Date
    var level: Double
    var decibels: Double
}

struct SleepAudioMeterSnapshot {
    var level: Double
    var decibels: Double?
    var samples: [SleepAudioMeterSample]

    static let idle = SleepAudioMeterSnapshot(
        level: 0,
        decibels: nil,
        samples: []
    )
}

/// A narrow observable surface for the high-frequency room-sound UI. Keeping it
/// separate from `SleepAudioRecorder` prevents every meter tick from invalidating
/// the full sleep screen.
@MainActor
final class SleepAudioLiveMeter: ObservableObject {
    @Published private(set) var snapshot = SleepAudioMeterSnapshot.idle

    func reset() {
        snapshot = .idle
    }

    func append(level: Double, decibels: Double, at timestamp: Date, capacity: Int) {
        var samples = snapshot.samples
        samples.append(
            SleepAudioMeterSample(
                timestamp: timestamp,
                level: level,
                decibels: decibels
            )
        )
        if samples.count > capacity {
            samples.removeFirst(samples.count - capacity)
        }
        snapshot = SleepAudioMeterSnapshot(
            level: level,
            decibels: decibels,
            samples: samples
        )
    }
}

@MainActor
final class SleepAudioRecorder: ObservableObject {
    nonisolated static let liveLevelUpdateInterval: TimeInterval = 0.05

    @Published private(set) var state: SleepAudioRecorderState = .idle
    @Published private(set) var samples: [SleepAudioSample] = []
    /// Live, throttled microphone level (0...1) so the session UI can confirm
    /// the mic is actually capturing sound in real time, well before the first 30s sample.
    /// Scaled relative to an adaptive noise floor so sound above the room's ambient
    /// level is clearly visible regardless of absolute input gain.
    let liveMeter = SleepAudioLiveMeter()

    /// Adaptive ambient floor (dBFS) the live level is measured against.
    private var noiseFloorDb = -55.0
    private let levelHistoryCapacity = 240
    /// Full-scale span above the noise floor (dB) that maps to a level of 1.0.
    private let levelDynamicRangeDb = 24.0

    private var engine: AVAudioEngine?
    private var audioFileRecorder: AVAudioRecorder?
    private var recordingURL: URL?
    private var recordingStartedAt: Date?
    private var latestRecording: SleepAudioRecording?
    private var meteringTask: Task<Void, Never>?
    private var lastFileMeterReadingAt: Date?
    private var isTapInstalled = false
    private let sampleInterval: TimeInterval = 30

    // Tracks whether the user is still in an active overnight session. The engine may be
    // momentarily torn down by an interruption (phone call/Siri) or a media-services reset,
    // but as long as this is true we want to bring it back automatically so the night keeps
    // being sampled. Set true in start(), cleared in stop().
    private var isInSession = false
    // True while an interruption has paused the engine, so .ended can decide to resume.
    private var isInterrupted = false
    // Tokens for the notification observers registered while recording, so we can remove
    // exactly these (and avoid duplicate observers across start/stop cycles).
    private var observerTokens: [NSObjectProtocol] = []

    func start() async {
        samples = []
        liveMeter.reset()
        noiseFloorDb = -55
        lastFileMeterReadingAt = nil
        latestRecording = nil
        stopAudioFileRecording(deleteFile: true)
        stopEngine()

        #if targetEnvironment(simulator)
        state = .unavailable("Microphone analysis is disabled in the simulator. Sleep phases will fall back to sleep-window estimates.")
        return
        #else
        state = .requestingPermission
        guard await microphonePermissionGranted() else {
            state = .denied
            return
        }

        // We're now committed to an overnight session: register observers so the engine
        // survives interruptions, route changes, and media-services resets, then build it.
        isInSession = true
        registerSessionObservers()
        startAudioFileRecording()
        buildAndStartEngine()
        #endif
    }

    @discardableResult
    func stop() -> [SleepAudioSample] {
        stopCapture().samples
    }

    @discardableResult
    func stopCapture() -> SleepAudioCapture {
        let collectedSamples = samples
        let recording = stopAudioFileRecording() ?? latestRecording
        isInSession = false
        removeSessionObservers()
        stopEngine()
        liveMeter.reset()
        if state == .recording || state == .requestingPermission {
            state = .idle
        }
        return SleepAudioCapture(samples: collectedSamples, recording: recording)
    }

    /// Configures the audio session and (re)builds the engine + tap. Used both for the
    /// initial start and for recovery after an interruption / route change / reset.
    /// Intentionally does NOT deactivate the session on backgrounding — only stop() does —
    /// so sampling continues with the screen locked under the `audio` background mode.
    private func buildAndStartEngine() {
        #if !targetEnvironment(simulator)
        guard isInSession else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true)
            guard session.isInputAvailable else {
                state = .unavailable("No microphone input is available on the current audio route.")
                deactivateAudioSession()
                return
            }

            let engine = AVAudioEngine()
            let inputNode = engine.inputNode
            guard inputNode.numberOfOutputs > 0 else {
                state = .unavailable("No microphone input bus is available.")
                deactivateAudioSession()
                return
            }

            let format = inputNode.outputFormat(forBus: 0)
            guard Self.isUsableInputFormat(format) else {
                state = .unavailable("The current microphone input format is unavailable.")
                deactivateAudioSession()
                return
            }

            let aggregator = AudioFeatureWindowAggregator(windowDuration: sampleInterval)
            let recordSample = Self.makeSampleRecorder(for: self)
            let reportLevel = Self.makeLevelReporter(for: self)
            let tapBlock = Self.makeAudioTapBlock(
                aggregator: aggregator,
                recordSample: recordSample,
                reportLevel: reportLevel
            )
            self.engine = engine
            inputNode.installTap(onBus: 0, bufferSize: 2_048, format: format, block: tapBlock)
            isTapInstalled = true

            engine.prepare()
            try engine.start()
            isInterrupted = false
            state = .recording
        } catch {
            stopEngine()
            state = .failed(error.localizedDescription)
        }
        #endif
    }

    private func record(_ sample: SleepAudioSample) {
        guard state == .recording else { return }
        samples.append(sample)
    }

    /// Converts a frame's average power (dBFS) into a 0...1 level relative to an adaptive
    /// ambient floor, so quiet rooms read low and any added sound (speech, movement) rises
    /// clearly — independent of the device's absolute input gain.
    private func updateLevel(db: Double, source: LiveMeterSource) {
        guard state == .recording, db.isFinite else { return }

        let now = Date()
        if source == .engineTap,
           let lastFileMeterReadingAt,
           now.timeIntervalSince(lastFileMeterReadingAt) < 0.25 {
            return
        }
        if source == .audioRecorder {
            lastFileMeterReadingAt = now
        }

        // Track the floor toward quiet moments quickly, let it rise slowly while sound is
        // present, so it settles on the room's ambient level rather than on speech.
        if db < noiseFloorDb {
            noiseFloorDb += (db - noiseFloorDb) * 0.2
        } else {
            noiseFloorDb += (db - noiseFloorDb) * 0.01
        }

        let aboveFloor = db - noiseFloorDb
        let rawLevel = min(max(aboveFloor / levelDynamicRangeDb, 0), 1)
        let previousLevel = liveMeter.snapshot.level
        let smoothing = rawLevel > previousLevel ? 0.34 : 0.14
        let level = previousLevel + (rawLevel - previousLevel) * smoothing

        let boundedDecibels = min(max(db, -80), 0)
        let decibels: Double
        if let previousDecibels = liveMeter.snapshot.decibels {
            let decibelSmoothing = boundedDecibels > previousDecibels ? 0.38 : 0.20
            decibels = previousDecibels
                + (boundedDecibels - previousDecibels) * decibelSmoothing
        } else {
            decibels = boundedDecibels
        }

        liveMeter.append(
            level: level,
            decibels: decibels,
            at: now,
            capacity: levelHistoryCapacity
        )
    }

    private func stopEngine() {
        if isTapInstalled {
            engine?.inputNode.removeTap(onBus: 0)
            isTapInstalled = false
        }
        engine?.stop()
        engine = nil

        deactivateAudioSession()
    }

    private func startAudioFileRecording() {
        #if !targetEnvironment(simulator)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true)
            let url = try SleepAudioRecordingStore.makeRecordingURL()
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 24_000,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.isMeteringEnabled = true
            recorder.prepareToRecord()
            guard recorder.record() else {
                try? FileManager.default.removeItem(at: url)
                return
            }
            audioFileRecorder = recorder
            recordingURL = url
            recordingStartedAt = Date()
            startLiveMetering()
        } catch {
            latestRecording = nil
        }
        #endif
    }

    @discardableResult
    private func stopAudioFileRecording(deleteFile: Bool = false) -> SleepAudioRecording? {
        stopLiveMetering()
        guard let recorder = audioFileRecorder else {
            if deleteFile, let recordingURL {
                try? FileManager.default.removeItem(at: recordingURL)
            }
            audioFileRecorder = nil
            recordingURL = nil
            recordingStartedAt = nil
            return nil
        }

        let endedAt = Date()
        recorder.stop()
        audioFileRecorder = nil

        guard let url = recordingURL else {
            recordingStartedAt = nil
            return nil
        }
        recordingURL = nil

        if deleteFile {
            try? FileManager.default.removeItem(at: url)
            recordingStartedAt = nil
            return nil
        }

        let startedAt = recordingStartedAt ?? endedAt
        recordingStartedAt = nil
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = attributes?[.size] as? Int64 ?? 0
        guard fileSize > 0 else {
            try? FileManager.default.removeItem(at: url)
            latestRecording = nil
            return nil
        }

        let recording = SleepAudioRecording(
            fileName: url.lastPathComponent,
            startedAt: startedAt,
            endedAt: endedAt,
            duration: endedAt.timeIntervalSince(startedAt),
            fileSizeBytes: fileSize
        )
        latestRecording = recording
        return recording
    }

    private func deactivateAudioSession() {
        #if !targetEnvironment(simulator)
        guard audioFileRecorder?.isRecording != true else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        #endif
    }

    private func startLiveMetering() {
        stopLiveMetering()
        meteringTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(
                    nanoseconds: UInt64(Self.liveLevelUpdateInterval * 1_000_000_000)
                )
                guard !Task.isCancelled else { return }
                self?.sampleAudioRecorderMeter()
            }
        }
    }

    private func stopLiveMetering() {
        meteringTask?.cancel()
        meteringTask = nil
        lastFileMeterReadingAt = nil
    }

    private func sampleAudioRecorderMeter() {
        guard
            state == .recording,
            isInSession,
            let audioFileRecorder,
            audioFileRecorder.isRecording
        else {
            return
        }

        audioFileRecorder.updateMeters()
        let decibels = Double(audioFileRecorder.averagePower(forChannel: 0))
        // AVAudioRecorder uses -160 as its sentinel until the first real meter
        // window is available. Let the engine-tap fallback drive the UI meanwhile.
        guard decibels.isFinite, decibels > -159 else { return }
        updateLevel(db: decibels, source: .audioRecorder)
    }

    // MARK: - Overnight survival: audio-session observers

    /// Registers interruption, route-change, and media-services-reset observers so an
    /// overnight session keeps sampling through phone calls, Siri, headphone (un)plugging,
    /// and audio daemon resets. Observers are torn down in stop()/removeSessionObservers()
    /// to avoid duplicates across start/stop cycles.
    private func registerSessionObservers() {
        #if !targetEnvironment(simulator)
        guard observerTokens.isEmpty else { return }
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        // The handlers below hop onto the main actor (this class is @MainActor) the same way
        // the audio tap does, via `Task { @MainActor … }`, so we never touch @Published state
        // off the main executor — that was the source of the earlier wrong-executor crash.
        observerTokens.append(
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: nil) { [weak self] note in
                // Pull the Sendable primitives out here so we never send the non-Sendable
                // Notification/userInfo across the actor hop (Swift 6 data-race safety).
                let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                Task { @MainActor [weak self] in self?.handleInterruption(typeRaw: typeRaw, optionsRaw: optionsRaw) }
            }
        )
        observerTokens.append(
            center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: nil) { [weak self] note in
                let reasonRaw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                Task { @MainActor [weak self] in self?.handleRouteChange(reasonRaw: reasonRaw) }
            }
        )
        observerTokens.append(
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: nil) { [weak self] _ in
                Task { @MainActor [weak self] in self?.handleMediaServicesReset() }
            }
        )
        #endif
    }

    private func removeSessionObservers() {
        let center = NotificationCenter.default
        for token in observerTokens {
            center.removeObserver(token)
        }
        observerTokens.removeAll()
    }

    /// Phone call / Siri / alarm. On `.began` the system has already paused our engine; we
    /// just note it. On `.ended` with `.shouldResume`, re-activate the session and rebuild
    /// the engine so sampling resumes without the user reopening the app.
    private func handleInterruption(typeRaw: UInt?, optionsRaw: UInt) {
        #if !targetEnvironment(simulator)
        guard isInSession,
              let typeRaw,
              let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }

        switch type {
        case .began:
            // System paused capture; mark it so a later .ended knows to resume.
            isInterrupted = true
            engine?.pause()
        case .ended:
            isInterrupted = false
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            if options.contains(.shouldResume) {
                // Rebuild from scratch — the input format/route may have changed during the call.
                stopEngine()
                buildAndStartEngine()
            }
        @unknown default:
            break
        }
        #endif
    }

    /// Headphones plugged/unplugged or category change mid-night. The active route may have
    /// flipped to one whose format differs, leaving the engine stopped; rebuild if so.
    private func handleRouteChange(reasonRaw: UInt?) {
        #if !targetEnvironment(simulator)
        guard isInSession, !isInterrupted,
              let reasonRaw,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else { return }

        switch reason {
        case .oldDeviceUnavailable, .newDeviceAvailable, .categoryChange:
            if engine?.isRunning != true {
                stopEngine()
                buildAndStartEngine()
            }
        default:
            break
        }
        #endif
    }

    /// The audio daemon was reset (rare). All AVAudioEngine/session objects are now invalid,
    /// so tear everything down and rebuild from scratch if still in a session.
    private func handleMediaServicesReset() {
        #if !targetEnvironment(simulator)
        guard isInSession else { return }
        isInterrupted = false
        stopEngine()
        buildAndStartEngine()
        #endif
    }

    private nonisolated static func isUsableInputFormat(_ format: AVAudioFormat) -> Bool {
        format.channelCount > 0 && format.sampleRate.isFinite && format.sampleRate > 0
    }

    private nonisolated static func makeSampleRecorder(for recorder: SleepAudioRecorder) -> (SleepAudioSample) -> Void {
        { [weak recorder] sample in
            Task { @MainActor [weak recorder] in
                recorder?.record(sample)
            }
        }
    }

    private nonisolated static func makeLevelReporter(for recorder: SleepAudioRecorder) -> (Double) -> Void {
        { [weak recorder] db in
            Task { @MainActor [weak recorder] in
                recorder?.updateLevel(db: db, source: .engineTap)
            }
        }
    }

    private nonisolated static func makeAudioTapBlock(
        aggregator: AudioFeatureWindowAggregator,
        recordSample: @escaping (SleepAudioSample) -> Void,
        reportLevel: @escaping (Double) -> Void
    ) -> AVAudioNodeTapBlock {
        // Throttle live-level reporting so we don't flood the main actor; the
        // 30s feature samples still come from the aggregator.
        let throttle = LevelReportThrottle(minimumInterval: liveLevelUpdateInterval)
        return { buffer, _ in
            guard let frameMetrics = frameMetrics(from: buffer) else { return }
            let now = Date()
            if throttle.shouldReport(at: now) {
                reportLevel(frameMetrics.averagePower) // raw dBFS; scaled adaptively on the main actor
            }
            if let sample = aggregator.append(frameMetrics, timestamp: now) {
                recordSample(sample)
            }
        }
    }

    private nonisolated static func frameMetrics(from buffer: AVAudioPCMBuffer) -> AudioFrameMetrics? {
        guard
            let channelData = buffer.floatChannelData,
            buffer.frameLength > 0
        else {
            return nil
        }

        let frameCount = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        var sumSquares: Float = 0
        var peak: Float = 0

        for channel in 0..<channelCount {
            let samples = channelData[channel]
            for frame in 0..<frameCount {
                let value = samples[frame]
                sumSquares += value * value
                peak = max(peak, abs(value))
            }
        }

        let totalSamples = max(frameCount * channelCount, 1)
        let rms = sqrt(sumSquares / Float(totalSamples))
        return AudioFrameMetrics(
            rmsAmplitude: Double(rms),
            peakAmplitude: Double(peak),
            averagePower: decibels(from: Double(rms)),
            peakPower: decibels(from: Double(peak))
        )
    }

    private nonisolated static func decibels(from amplitude: Double) -> Double {
        20 * log10(max(amplitude, 0.000_000_1))
    }

    private func microphonePermissionGranted() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}

private enum LiveMeterSource {
    case audioRecorder
    case engineTap
}

private struct AudioFrameMetrics {
    var rmsAmplitude: Double
    var peakAmplitude: Double
    var averagePower: Double
    var peakPower: Double
}

/// Rate-limits live-level reporting from the (serial) audio tap thread.
private final class LevelReportThrottle {
    private let minimumInterval: TimeInterval
    private var lastReportAt = Date.distantPast

    init(minimumInterval: TimeInterval) {
        self.minimumInterval = minimumInterval
    }

    func shouldReport(at date: Date) -> Bool {
        guard date.timeIntervalSince(lastReportAt) >= minimumInterval else { return false }
        lastReportAt = date
        return true
    }
}

private final class AudioFeatureWindowAggregator {
    private let windowDuration: TimeInterval
    private var windowStart: Date?
    private var lastFrameAt: Date?
    private var frameCount = 0
    private var energySum = 0.0
    private var powerSum = 0.0
    private var powerSquaredSum = 0.0
    private var peakAmplitude = 0.0
    private var quietestPower: Double?
    private var loudFrameCount = 0
    private var transientFrameCount = 0
    private var clippedFrameCount = 0
    private var rollingNoiseFloor: Double?

    init(windowDuration: TimeInterval) {
        self.windowDuration = windowDuration
    }

    func append(_ metrics: AudioFrameMetrics, timestamp: Date) -> SleepAudioSample? {
        if windowStart == nil {
            reset(startingAt: timestamp)
        }

        if
            let windowStart,
            timestamp.timeIntervalSince(windowStart) >= windowDuration,
            let sample = makeSample(timestamp: lastFrameAt ?? timestamp)
        {
            reset(startingAt: timestamp)
            add(metrics, timestamp: timestamp)
            return sample
        }

        add(metrics, timestamp: timestamp)
        return nil
    }

    private func reset(startingAt timestamp: Date) {
        windowStart = timestamp
        lastFrameAt = nil
        frameCount = 0
        energySum = 0
        powerSum = 0
        powerSquaredSum = 0
        peakAmplitude = 0
        quietestPower = nil
        loudFrameCount = 0
        transientFrameCount = 0
        clippedFrameCount = 0
    }

    private func add(_ metrics: AudioFrameMetrics, timestamp: Date) {
        frameCount += 1
        lastFrameAt = timestamp
        energySum += metrics.rmsAmplitude * metrics.rmsAmplitude
        powerSum += metrics.averagePower
        powerSquaredSum += metrics.averagePower * metrics.averagePower
        peakAmplitude = max(peakAmplitude, metrics.peakAmplitude)
        quietestPower = min(quietestPower ?? metrics.averagePower, metrics.averagePower)

        let currentFloor = rollingNoiseFloor ?? quietestPower ?? -60
        let averageAboveFloor = metrics.averagePower - currentFloor
        let peakAboveFloor = metrics.peakPower - currentFloor
        let impulsiveDifference = metrics.peakPower - metrics.averagePower

        if averageAboveFloor >= 12 || peakAboveFloor >= 24 {
            loudFrameCount += 1
        }
        if impulsiveDifference >= 14 && peakAboveFloor >= 16 {
            transientFrameCount += 1
        }
        if metrics.peakAmplitude >= 0.98 {
            clippedFrameCount += 1
        }
    }

    private func makeSample(timestamp: Date) -> SleepAudioSample? {
        guard frameCount > 0 else { return nil }

        let count = Double(frameCount)
        let averageEnergy = energySum / count
        let averagePower = decibels(from: sqrt(averageEnergy))
        let peakPower = decibels(from: peakAmplitude)
        let meanPower = powerSum / count
        let loudnessVariation = sqrt(max(0, powerSquaredSum / count - meanPower * meanPower))
        let quietestPower = quietestPower ?? averagePower
        let transientFrameRatio = Double(transientFrameCount) / count
        let loudFrameRatio = Double(loudFrameCount) / count
        let clippedFrameRatio = Double(clippedFrameCount) / count
        let noiseFloorPower = updatedNoiseFloor(
            averagePower: averagePower,
            quietestPower: quietestPower,
            transientFrameRatio: transientFrameRatio
        )
        let signalToNoiseRatio = max(0, averagePower - noiseFloorPower)
        let peakSignalToNoiseRatio = max(0, peakPower - noiseFloorPower)
        let transientScore = bounded(
            normalized(transientFrameRatio, floor: 0.02, ceiling: 0.25) * 0.45
                + normalized(peakSignalToNoiseRatio, floor: 12, ceiling: 36) * 0.35
                + normalized(loudnessVariation, floor: 1.5, ceiling: 8) * 0.20,
            lower: 0,
            upper: 1
        )
        let sampleQuality = sampleQuality(
            frameCount: frameCount,
            clippedFrameRatio: clippedFrameRatio,
            noiseFloorPower: noiseFloorPower,
            peakPower: peakPower
        )
        let restlessnessScore = bounded(
            normalized(signalToNoiseRatio, floor: 4, ceiling: 18) * 0.35
                + normalized(peakSignalToNoiseRatio, floor: 12, ceiling: 34) * 0.25
                + normalized(loudnessVariation, floor: 1.5, ceiling: 8) * 0.25
                + transientScore * 0.15,
            lower: 0,
            upper: 1
        ) * (0.65 + sampleQuality * 0.35)
        let eventKind = eventKind(
            restlessnessScore: restlessnessScore,
            transientScore: transientScore,
            sampleQuality: sampleQuality,
            signalToNoiseRatio: signalToNoiseRatio,
            loudnessVariation: loudnessVariation,
            loudFrameRatio: loudFrameRatio,
            noiseFloorPower: noiseFloorPower
        )

        return SleepAudioSample(
            timestamp: timestamp,
            averagePower: averagePower,
            peakPower: peakPower,
            noiseFloorPower: noiseFloorPower,
            signalToNoiseRatio: signalToNoiseRatio,
            loudnessVariation: loudnessVariation,
            transientScore: transientScore,
            sampleQuality: sampleQuality,
            restlessnessScore: restlessnessScore,
            eventKind: eventKind
        )
    }

    private func updatedNoiseFloor(
        averagePower: Double,
        quietestPower: Double,
        transientFrameRatio: Double
    ) -> Double {
        let windowFloor = min(averagePower, quietestPower + 2)
        guard let rollingNoiseFloor else {
            self.rollingNoiseFloor = windowFloor
            return windowFloor
        }

        let adaptation = transientFrameRatio < 0.08 && averagePower < rollingNoiseFloor + 8 ? 0.16 : 0.035
        let updated = rollingNoiseFloor * (1 - adaptation) + windowFloor * adaptation
        self.rollingNoiseFloor = updated
        return updated
    }

    private func sampleQuality(
        frameCount: Int,
        clippedFrameRatio: Double,
        noiseFloorPower: Double,
        peakPower: Double
    ) -> Double {
        let coverage = normalized(Double(frameCount), floor: 30, ceiling: 120)
        let clippingPenalty = min(0.45, clippedFrameRatio * 4)
        let loudRoomPenalty = normalized(noiseFloorPower, floor: -42, ceiling: -25) * 0.30
        let deadMicPenalty = peakPower < -85 ? 0.50 : 0
        return bounded(coverage - clippingPenalty - loudRoomPenalty - deadMicPenalty, lower: 0, upper: 1)
    }

    private func eventKind(
        restlessnessScore: Double,
        transientScore: Double,
        sampleQuality: Double,
        signalToNoiseRatio: Double,
        loudnessVariation: Double,
        loudFrameRatio: Double,
        noiseFloorPower: Double
    ) -> SleepAudioEventKind {
        if sampleQuality < 0.3 {
            return .poorSignal
        }
        if
            loudFrameRatio >= 0.16,
            signalToNoiseRatio >= 7,
            loudnessVariation <= 3.3,
            transientScore < 0.46,
            noiseFloorPower < -38
        {
            return .likelySnoring
        }
        if
            loudFrameRatio >= 0.07,
            signalToNoiseRatio >= 8,
            loudnessVariation >= 3.1,
            transientScore >= 0.38
        {
            return .likelyTalking
        }
        if transientScore >= 0.68 && loudFrameRatio < 0.08 {
            return .soundSpike
        }
        if restlessnessScore >= 0.78 && loudFrameRatio >= 0.08 {
            return .likelyAwake
        }
        if restlessnessScore >= 0.55 && loudnessVariation >= 2.5 {
            return .restlessMovement
        }
        if noiseFloorPower > -42 && signalToNoiseRatio < 6 && loudnessVariation < 2 {
            return .steadyNoise
        }
        return .quiet
    }

    private func decibels(from amplitude: Double) -> Double {
        20 * log10(max(amplitude, 0.000_000_1))
    }

    private func normalized(_ value: Double, floor: Double, ceiling: Double) -> Double {
        min(max((value - floor) / (ceiling - floor), 0), 1)
    }

    private func bounded(_ value: Double, lower: Double, upper: Double) -> Double {
        min(max(value, lower), upper)
    }
}
