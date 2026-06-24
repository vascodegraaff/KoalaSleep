import Foundation

enum SleepPhaseAnalyzer {
    static func phaseAnalysis(
        bedtime: Date,
        wakeTime: Date,
        quality: Int,
        disturbances: Int,
        audioSamples: [SleepAudioSample] = [],
        source: SleepPhaseSource
    ) -> SleepPhaseAnalysis {
        let epochs = estimatedEpochs(
            bedtime: bedtime,
            wakeTime: wakeTime,
            audioSamples: audioSamples,
            source: source
        )
        let segments = estimatedSegments(
            bedtime: bedtime,
            wakeTime: wakeTime,
            quality: quality,
            disturbances: disturbances,
            audioSamples: audioSamples,
            source: source
        )
        return SleepPhaseAnalysis(epochs: epochs, phaseSegments: segments)
    }

    static func estimatedSegments(
        bedtime: Date,
        wakeTime: Date,
        quality: Int,
        disturbances: Int,
        audioSamples: [SleepAudioSample] = [],
        source: SleepPhaseSource
    ) -> [SleepPhaseSegment] {
        let totalDuration = wakeTime.timeIntervalSince(bedtime)
        guard totalDuration >= 30 * 60 else { return [] }

        let relevantSamples = audioSamples
            .filter { $0.timestamp >= bedtime && $0.timestamp <= wakeTime }
            .sorted { $0.timestamp < $1.timestamp }
        let boundedQuality = min(max(quality, 0), 100)
        let boundedDisturbances = max(0, disturbances)
        let audioProfile = source == .koalaAudioEstimate
            ? AudioProfile(samples: relevantSamples, bedtime: bedtime, wakeTime: wakeTime)
            : nil
        let confidence = estimatedConfidence(
            quality: boundedQuality,
            disturbances: boundedDisturbances,
            sampleCount: relevantSamples.count,
            audioProfile: audioProfile,
            source: source
        )

        let earlyRestlessness = audioProfile?.averageRestlessness(
            in: bedtime...minDate(wakeTime, bedtime.addingTimeInterval(45 * 60))
        ) ?? 0
        let lateRestlessness = audioProfile?.averageRestlessness(
            in: maxDate(bedtime, wakeTime.addingTimeInterval(-30 * 60))...wakeTime
        ) ?? 0

        let latency = bounded(
            minutes: 6 + Double(100 - boundedQuality) / 9 + Double(boundedDisturbances) * 1.8 + earlyRestlessness * 10,
            min: 4,
            max: min(40, totalDuration / 210)
        )
        let finalAwake = bounded(
            minutes: 2 + Double(boundedDisturbances) * 0.8 + lateRestlessness * 7,
            min: 2,
            max: min(16, totalDuration / 540)
        )

        var segments: [SleepPhaseSegment] = []
        var cursor = bedtime

        append(
            phase: .awake,
            from: cursor,
            duration: latency * 60,
            source: source,
            confidence: confidenceFor(.awake, base: confidence, source: source),
            to: &segments
        )
        cursor = segments.last?.endDate ?? cursor

        let estimatedSleepEnd = wakeTime.addingTimeInterval(-finalAwake * 60)
        var cycleIndex = 0
        var plannedInterruptionsRemaining = min(boundedDisturbances, 6)

        while cursor < estimatedSleepEnd.addingTimeInterval(-5 * 60) {
            let remaining = estimatedSleepEnd.timeIntervalSince(cursor)

            if cycleIndex > 0, plannedInterruptionsRemaining > 0, remaining > 45 * 60 {
                let wakeMinutes = interruptionMinutes(cycleIndex: cycleIndex, disturbances: boundedDisturbances)
                append(
                    phase: .awake,
                    from: cursor,
                    duration: min(wakeMinutes * 60, remaining * 0.14),
                    source: source,
                    confidence: confidenceFor(.awake, base: confidence, source: source),
                    to: &segments
                )
                cursor = segments.last?.endDate ?? cursor
                plannedInterruptionsRemaining -= 1
            }

            let plannedCycle = plannedCycleDuration(index: cycleIndex, quality: boundedQuality)
            let cycleDuration = min(plannedCycle, estimatedSleepEnd.timeIntervalSince(cursor))
            appendCycle(
                from: cursor,
                duration: cycleDuration,
                cycleIndex: cycleIndex,
                quality: boundedQuality,
                audioProfile: audioProfile,
                source: source,
                confidence: confidence,
                to: &segments
            )
            cursor = segments.last?.endDate ?? cursor
            cycleIndex += 1
        }

        if cursor < estimatedSleepEnd {
            append(
                phase: .core,
                from: cursor,
                duration: estimatedSleepEnd.timeIntervalSince(cursor),
                source: source,
                confidence: confidenceFor(.core, base: confidence, source: source),
                to: &segments
            )
            cursor = segments.last?.endDate ?? cursor
        }

        if cursor < wakeTime {
            append(
                phase: .awake,
                from: cursor,
                duration: wakeTime.timeIntervalSince(cursor),
                source: source,
                confidence: confidenceFor(.awake, base: confidence, source: source),
                to: &segments
            )
        }

        guard let audioProfile else {
            return mergedAdjacentSegments(segments)
        }

        let restlessAdjustedSegments = applyingAudioCoreMarkers(
            audioProfile.restlessMarkers,
            to: segments,
            source: source,
            confidence: confidenceFor(.core, base: confidence, source: source)
        )
        let wakeAdjustedSegments = applyingAudioWakeMarkers(
            audioProfile.wakeMarkers,
            to: restlessAdjustedSegments,
            source: source,
            confidence: min(confidence + 0.08, 0.62)
        )
        let epochSegments = phaseSegmentsFromEpochs(
            estimatedEpochs(
                bedtime: bedtime,
                wakeTime: wakeTime,
                audioSamples: relevantSamples,
                source: source
            ),
            fallbackSegments: wakeAdjustedSegments,
            source: source
        )
        return mergedAdjacentSegments(epochSegments.isEmpty ? wakeAdjustedSegments : epochSegments)
    }

    static func estimatedEpochs(
        bedtime: Date,
        wakeTime: Date,
        audioSamples: [SleepAudioSample],
        source: SleepPhaseSource
    ) -> [SleepEpochEstimate] {
        guard source == .koalaAudioEstimate, wakeTime.timeIntervalSince(bedtime) > 0 else {
            return []
        }

        let classifier = HeuristicSleepEpochClassifier()
        let rawEpochs = audioSamples
            .filter { $0.timestamp >= bedtime && $0.timestamp <= wakeTime }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap { sample in
                classifier.epoch(
                    from: sample,
                    bedtime: bedtime,
                    wakeTime: wakeTime
                )
            }
        return temporallySmoothedEpochs(rawEpochs)
    }

    static func liveEpochEstimate(
        sessionStart: Date,
        now: Date = Date(),
        audioSamples: [SleepAudioSample]
    ) -> SleepEpochEstimate? {
        guard let latestSample = audioSamples.last else { return nil }
        let classifier = HeuristicSleepEpochClassifier()
        return classifier.epoch(
            from: latestSample,
            bedtime: sessionStart,
            wakeTime: maxDate(now, latestSample.timestamp.addingTimeInterval(30))
        )
    }

    private static func temporallySmoothedEpochs(_ epochs: [SleepEpochEstimate]) -> [SleepEpochEstimate] {
        guard epochs.count > 1 else { return epochs }

        return epochs.indices.map { index in
            let previous = index > epochs.startIndex ? epochs[index - 1] : nil
            let current = epochs[index]
            let next = index < epochs.index(before: epochs.endIndex) ? epochs[index + 1] : nil

            let totalWeight = (previous == nil ? 0 : 0.22) + 0.56 + (next == nil ? 0 : 0.22)
            func smoothed(_ keyPath: KeyPath<SleepStageProbabilities, Double>) -> Double {
                let previousValue = previous.map { $0.probabilities[keyPath: keyPath] * 0.22 } ?? 0
                let currentValue = current.probabilities[keyPath: keyPath] * 0.56
                let nextValue = next.map { $0.probabilities[keyPath: keyPath] * 0.22 } ?? 0
                return (previousValue + currentValue + nextValue) / totalWeight
            }

            let probabilities = SleepStageProbabilities(
                wake: smoothed(\.wake),
                core: smoothed(\.core),
                deep: smoothed(\.deep),
                rem: smoothed(\.rem),
                unknown: smoothed(\.unknown)
            )
            let confidence = (
                (previous?.confidence ?? current.confidence) * (previous == nil ? 0 : 0.22)
                    + current.confidence * 0.56
                    + (next?.confidence ?? current.confidence) * (next == nil ? 0 : 0.22)
            ) / totalWeight

            return SleepEpochEstimate(
                id: current.id,
                startDate: current.startDate,
                endDate: current.endDate,
                features: current.features,
                probabilities: probabilities,
                confidence: confidence,
                sourceEventKind: current.sourceEventKind
            )
        }
    }

    private static func phaseSegmentsFromEpochs(
        _ epochs: [SleepEpochEstimate],
        fallbackSegments: [SleepPhaseSegment],
        source: SleepPhaseSource
    ) -> [SleepPhaseSegment] {
        guard !epochs.isEmpty else { return [] }

        var segments: [SleepPhaseSegment] = []
        var currentPhase: SleepPhaseKind?
        var currentStart: Date?
        var currentEnd: Date?
        var confidenceTotal = 0.0
        var confidenceCount = 0.0

        func appendFallbackGap(from start: Date, to end: Date) {
            guard end.timeIntervalSince(start) >= 60 else { return }
            let midpoint = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
            segments.append(
                SleepPhaseSegment(
                    phase: phase(at: midpoint, in: fallbackSegments),
                    startDate: start,
                    endDate: end,
                    source: source,
                    confidence: confidence(at: midpoint, in: fallbackSegments)
                )
            )
        }

        func appendCurrent() {
            guard
                let phase = currentPhase,
                let start = currentStart,
                let end = currentEnd,
                end.timeIntervalSince(start) >= 60
            else {
                return
            }

            segments.append(
                SleepPhaseSegment(
                    phase: phase,
                    startDate: start,
                    endDate: end,
                    source: source,
                    confidence: bounded(
                        value: confidenceCount > 0 ? confidenceTotal / confidenceCount : 0.32,
                        min: 0.20,
                        max: 0.66
                    )
                )
            )
        }

        if
            let fallbackStart = fallbackSegments.first?.startDate,
            let firstEpochStart = epochs.first?.startDate,
            firstEpochStart.timeIntervalSince(fallbackStart) > 45
        {
            appendFallbackGap(from: fallbackStart, to: firstEpochStart)
        }

        for epoch in epochs {
            let fallbackPhase = phase(at: epoch.startDate.addingTimeInterval(epoch.duration / 2), in: fallbackSegments)
            let phase = epoch.probabilities.unknown >= 0.55 && epoch.confidence < 0.34 ? fallbackPhase : epoch.phaseForSegments

            if currentPhase == phase, let end = currentEnd, epoch.startDate.timeIntervalSince(end) <= 45 {
                currentEnd = epoch.endDate
                confidenceTotal += epoch.confidence
                confidenceCount += 1
            } else {
                if let end = currentEnd, epoch.startDate.timeIntervalSince(end) > 45 {
                    appendCurrent()
                    appendFallbackGap(from: end, to: epoch.startDate)
                    currentPhase = nil
                    currentStart = nil
                    currentEnd = nil
                    confidenceTotal = 0
                    confidenceCount = 0
                } else {
                    appendCurrent()
                }
                currentPhase = phase
                currentStart = epoch.startDate
                currentEnd = epoch.endDate
                confidenceTotal = epoch.confidence
                confidenceCount = 1
            }
        }
        appendCurrent()

        if
            let lastEpochEnd = epochs.last?.endDate,
            let fallbackEnd = fallbackSegments.last?.endDate,
            fallbackEnd.timeIntervalSince(lastEpochEnd) > 45
        {
            appendFallbackGap(from: lastEpochEnd, to: fallbackEnd)
        }

        return mergedAdjacentSegments(segments)
    }

    private static func phase(at date: Date, in segments: [SleepPhaseSegment]) -> SleepPhaseKind {
        segments.first { date >= $0.startDate && date <= $0.endDate }?.phase ?? .core
    }

    private static func confidence(at date: Date, in segments: [SleepPhaseSegment]) -> Double {
        segments.first { date >= $0.startDate && date <= $0.endDate }?.confidence ?? 0.30
    }

    private static func appendCycle(
        from start: Date,
        duration: TimeInterval,
        cycleIndex: Int,
        quality: Int,
        audioProfile: AudioProfile?,
        source: SleepPhaseSource,
        confidence: Double,
        to segments: inout [SleepPhaseSegment]
    ) {
        guard duration > 0 else { return }
        if duration < 22 * 60 {
            append(
                phase: .core,
                from: start,
                duration: duration,
                source: source,
                confidence: confidenceFor(.core, base: confidence, source: source),
                to: &segments
            )
            return
        }

        let end = start.addingTimeInterval(duration)
        let audioMetrics = audioProfile?.metrics(in: DateInterval(start: start, end: end)) ?? .empty
        let elapsedShare = audioProfile.map {
            start.timeIntervalSince($0.bedtime) / max($0.totalDuration, 1)
        } ?? min(Double(cycleIndex) / 5, 1)
        var deepShare = 0.27 - Double(cycleIndex) * 0.05 + Double(quality - 70) / 800
        if cycleIndex >= 3 {
            deepShare -= 0.04
        }
        deepShare += audioMetrics.restfulRatio * 0.07
        deepShare -= audioMetrics.restlessRatio * 0.12 + audioMetrics.likelyAwakeRatio * 0.18 + audioMetrics.spikeRatio * 0.04
        deepShare = bounded(value: deepShare, min: 0.04, max: cycleIndex <= 1 ? 0.34 : 0.22)

        var remShare = 0.08 + min(Double(cycleIndex), 4) * 0.045 + elapsedShare * 0.06 + Double(quality - 70) / 1_200
        remShare -= audioMetrics.likelyAwakeRatio * 0.05
        remShare = bounded(value: remShare, min: cycleIndex == 0 ? 0.04 : 0.08, max: cycleIndex == 0 ? 0.14 : 0.34)

        let shares = stageShares(deepShare: deepShare, remShare: remShare)
        let phaseDurations: [(SleepPhaseKind, TimeInterval)] = [
            (.core, duration * shares.core * 0.54),
            (.deep, duration * shares.deep),
            (.core, duration * shares.core * 0.46),
            (.rem, duration * shares.rem)
        ]

        var cursor = start
        for (index, phaseDuration) in phaseDurations.enumerated() {
            let isLast = index == phaseDurations.indices.last
            let segmentEnd = isLast ? end : cursor.addingTimeInterval(phaseDuration.1)
            append(
                phase: phaseDuration.0,
                from: cursor,
                until: segmentEnd,
                source: source,
                confidence: confidenceFor(phaseDuration.0, base: confidence, source: source),
                to: &segments
            )
            cursor = segmentEnd
        }
    }

    private static func stageShares(deepShare: Double, remShare: Double) -> (core: Double, deep: Double, rem: Double) {
        var deepShare = deepShare
        var remShare = remShare
        var coreShare = 1 - deepShare - remShare
        let minimumCoreShare = 0.48

        if coreShare < minimumCoreShare {
            let reduction = minimumCoreShare - coreShare
            let flexibleShare = max(deepShare + remShare, 0.001)
            deepShare = max(0.03, deepShare - reduction * deepShare / flexibleShare)
            remShare = max(0.03, remShare - reduction * remShare / flexibleShare)
            coreShare = 1 - deepShare - remShare
        }

        return (coreShare, deepShare, remShare)
    }

    private static func append(
        phase: SleepPhaseKind,
        from start: Date,
        duration: TimeInterval,
        source: SleepPhaseSource,
        confidence: Double,
        to segments: inout [SleepPhaseSegment]
    ) {
        append(
            phase: phase,
            from: start,
            until: start.addingTimeInterval(duration),
            source: source,
            confidence: confidence,
            to: &segments
        )
    }

    private static func append(
        phase: SleepPhaseKind,
        from start: Date,
        until end: Date,
        source: SleepPhaseSource,
        confidence: Double,
        to segments: inout [SleepPhaseSegment]
    ) {
        guard end.timeIntervalSince(start) >= 60 else { return }
        segments.append(
            SleepPhaseSegment(
                phase: phase,
                startDate: start,
                endDate: end,
                source: source,
                confidence: confidence
            )
        )
    }

    private static func plannedCycleDuration(index: Int, quality: Int) -> TimeInterval {
        let base = 88 + min(index, 3) * 6
        let qualityAdjustment = quality >= 80 ? 4 : quality < 60 ? -7 : 0
        return Double(base + qualityAdjustment) * 60
    }

    private static func estimatedConfidence(
        quality: Int,
        disturbances: Int,
        sampleCount: Int,
        audioProfile: AudioProfile?,
        source: SleepPhaseSource
    ) -> Double {
        let inputConfidence: Double
        let upperBound: Double
        let lowerBound: Double

        switch source {
        case .koalaAudioEstimate:
            let coverage = audioProfile?.coverage ?? min(1, Double(sampleCount) / 90)
            let poorSignalPenalty = (audioProfile?.poorSignalRatio ?? 0.4) * 0.06
            inputConfidence = min(0.12, coverage * 0.12) - poorSignalPenalty
            upperBound = 0.56
            lowerBound = 0.28
        case .sleepWindowEstimate:
            inputConfidence = 0.02
            upperBound = 0.44
            lowerBound = 0.24
        case .manualEstimate:
            inputConfidence = 0
            upperBound = 0.38
            lowerBound = 0.22
        }

        let raw = 0.30 + Double(quality) / 100 * 0.12 + inputConfidence - Double(min(disturbances, 8)) * 0.012
        return bounded(value: raw, min: lowerBound, max: upperBound)
    }

    private static func confidenceFor(
        _ phase: SleepPhaseKind,
        base: Double,
        source: SleepPhaseSource
    ) -> Double {
        var value = base
        switch phase {
        case .awake:
            value += source == .koalaAudioEstimate ? 0.02 : 0
        case .core:
            value -= 0.02
        case .deep:
            value -= 0.05
        case .rem:
            value -= 0.10
        }
        return bounded(value: value, min: 0.18, max: 0.62)
    }

    private static func interruptionMinutes(cycleIndex: Int, disturbances: Int) -> Double {
        Double(3 + ((disturbances + cycleIndex) % 5))
    }

    private static func applyingAudioWakeMarkers(
        _ markers: [DateInterval],
        to segments: [SleepPhaseSegment],
        source: SleepPhaseSource,
        confidence: Double
    ) -> [SleepPhaseSegment] {
        applyingAudioMarkers(markers, replacementPhase: .awake, to: segments, source: source, confidence: confidence)
    }

    private static func applyingAudioCoreMarkers(
        _ markers: [DateInterval],
        to segments: [SleepPhaseSegment],
        source: SleepPhaseSource,
        confidence: Double
    ) -> [SleepPhaseSegment] {
        let eligibleSegments = segments.filter { $0.phase == .deep || $0.phase == .rem }
        guard !markers.isEmpty, !eligibleSegments.isEmpty else { return segments }
        return applyingAudioMarkers(
            markers,
            replacementPhase: .core,
            to: segments,
            source: source,
            confidence: confidence,
            replaceOnly: [.deep, .rem]
        )
    }

    private static func applyingAudioMarkers(
        _ markers: [DateInterval],
        replacementPhase: SleepPhaseKind,
        to segments: [SleepPhaseSegment],
        source: SleepPhaseSource,
        confidence: Double,
        replaceOnly: Set<SleepPhaseKind>? = nil
    ) -> [SleepPhaseSegment] {
        guard !markers.isEmpty else { return segments }

        var adjusted = segments
        for marker in markers {
            adjusted = adjusted.flatMap { segment in
                if let replaceOnly, !replaceOnly.contains(segment.phase) {
                    return [segment]
                }

                guard marker.intersects(DateInterval(start: segment.startDate, end: segment.endDate)) else {
                    return [segment]
                }

                let start = maxDate(segment.startDate, marker.start)
                let end = minDate(segment.endDate, marker.end)
                guard end.timeIntervalSince(start) >= 60 else { return [segment] }

                var split: [SleepPhaseSegment] = []
                if start.timeIntervalSince(segment.startDate) >= 60 {
                    split.append(
                        SleepPhaseSegment(
                            phase: segment.phase,
                            startDate: segment.startDate,
                            endDate: start,
                            source: segment.source,
                            confidence: segment.confidence
                        )
                    )
                }
                split.append(
                    SleepPhaseSegment(
                        phase: replacementPhase,
                        startDate: start,
                        endDate: end,
                        source: source,
                        confidence: confidence
                    )
                )
                if segment.endDate.timeIntervalSince(end) >= 60 {
                    split.append(
                        SleepPhaseSegment(
                            phase: segment.phase,
                            startDate: end,
                            endDate: segment.endDate,
                            source: segment.source,
                            confidence: segment.confidence
                        )
                    )
                }
                return split
            }
        }

        return adjusted.sorted { $0.startDate < $1.startDate }
    }

    private static func bounded(minutes: Double, min minimum: Double, max maximum: Double) -> Double {
        Swift.min(Swift.max(minutes, minimum), Swift.max(minimum, maximum))
    }

    private static func bounded(value: Double, min minimum: Double, max maximum: Double) -> Double {
        Swift.min(Swift.max(value, minimum), Swift.max(minimum, maximum))
    }

    private static func mergedAdjacentSegments(_ segments: [SleepPhaseSegment]) -> [SleepPhaseSegment] {
        segments.reduce(into: []) { result, segment in
            guard
                let last = result.last,
                last.phase == segment.phase,
                last.source == segment.source,
                abs(last.confidence - segment.confidence) < 0.001
            else {
                result.append(segment)
                return
            }

            result[result.count - 1].endDate = segment.endDate
        }
    }

    private static func minDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs < rhs ? lhs : rhs
    }

    private static func maxDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs > rhs ? lhs : rhs
    }
}

private struct AudioProfile {
    var samples: [SleepAudioSample]
    var bedtime: Date
    var wakeTime: Date

    var totalDuration: TimeInterval {
        max(0, wakeTime.timeIntervalSince(bedtime))
    }

    var coverage: Double {
        let expectedCount = max(1, Int(totalDuration / 30))
        let usableCount = samples.filter { $0.sampleQuality >= 0.3 && $0.eventKind != .poorSignal }.count
        return min(1, Double(usableCount) / Double(expectedCount))
    }

    var poorSignalRatio: Double {
        guard !samples.isEmpty else { return 1 }
        let poorCount = samples.filter { $0.sampleQuality < 0.3 || $0.eventKind == .poorSignal }.count
        return Double(poorCount) / Double(samples.count)
    }

    var wakeMarkers: [DateInterval] {
        markers { cluster in
            let likelyAwakeCount = cluster.filter(Self.isLikelyAwake).count
            let restlessCount = cluster.filter(Self.isRestless).count
            return likelyAwakeCount > 0 || restlessCount >= 3
        }
    }

    var restlessMarkers: [DateInterval] {
        markers { cluster in
            let likelyAwakeCount = cluster.filter(Self.isLikelyAwake).count
            let restlessCount = cluster.filter(Self.isRestless).count
            return likelyAwakeCount == 0 && restlessCount >= 2 && restlessCount < 3
        }
    }

    func averageRestlessness(in interval: ClosedRange<Date>) -> Double {
        metrics(in: DateInterval(start: interval.lowerBound, end: interval.upperBound)).averageRestlessness
    }

    func metrics(in interval: DateInterval) -> AudioIntervalMetrics {
        let usableSamples = samples.filter {
            interval.contains($0.timestamp)
                && $0.sampleQuality >= 0.3
                && $0.eventKind != .poorSignal
        }
        guard !usableSamples.isEmpty else { return .empty }

        var adjustedRestlessnessTotal = 0.0
        var restfulCount = 0
        var restlessCount = 0
        var spikeCount = 0
        var likelyAwakeCount = 0
        var qualityTotal = 0.0

        for sample in usableSamples {
            adjustedRestlessnessTotal += Self.adjustedRestlessness(sample)
            qualityTotal += sample.sampleQuality

            if Self.isRestful(sample) {
                restfulCount += 1
            }
            if Self.isRestless(sample) {
                restlessCount += 1
            }
            if Self.isSpike(sample) {
                spikeCount += 1
            }
            if Self.isLikelyAwake(sample) {
                likelyAwakeCount += 1
            }
        }

        let count = Double(usableSamples.count)
        return AudioIntervalMetrics(
            averageRestlessness: adjustedRestlessnessTotal / count,
            restfulRatio: Double(restfulCount) / count,
            restlessRatio: Double(restlessCount) / count,
            spikeRatio: Double(spikeCount) / count,
            likelyAwakeRatio: Double(likelyAwakeCount) / count,
            averageSampleQuality: qualityTotal / count,
            sampleCount: usableSamples.count
        )
    }

    private func markers(where qualifies: ([SleepAudioSample]) -> Bool) -> [DateInterval] {
        let clusters = signalClusters()
        var intervals: [DateInterval] = []

        for cluster in clusters where qualifies(cluster) {
            guard let first = cluster.first, let last = cluster.last else { continue }
            let hasLikelyAwake = cluster.contains(where: Self.isLikelyAwake)
            let startPadding: TimeInterval = hasLikelyAwake ? 120 : 75
            let endPadding: TimeInterval = hasLikelyAwake ? 180 : 135
            let start = maxDate(bedtime, first.timestamp.addingTimeInterval(-startPadding))
            let end = minDate(wakeTime, last.timestamp.addingTimeInterval(endPadding))
            guard end.timeIntervalSince(start) >= 60 else { continue }
            intervals.append(DateInterval(start: start, end: end))
        }

        return mergedIntervals(intervals)
    }

    private func signalClusters() -> [[SleepAudioSample]] {
        let eligibleSamples = samples.filter { sample in
            sample.timestamp > bedtime.addingTimeInterval(20 * 60)
                && sample.timestamp < wakeTime.addingTimeInterval(-12 * 60)
                && Self.wakeSignal(for: sample) != .none
        }

        var clusters: [[SleepAudioSample]] = []
        for sample in eligibleSamples {
            guard
                var lastCluster = clusters.last,
                let lastSample = lastCluster.last,
                sample.timestamp.timeIntervalSince(lastSample.timestamp) <= 150
            else {
                clusters.append([sample])
                continue
            }

            lastCluster.append(sample)
            clusters[clusters.count - 1] = lastCluster
        }
        return clusters
    }

    private static func wakeSignal(for sample: SleepAudioSample) -> AudioWakeSignal {
        if isLikelyAwake(sample) {
            return .likelyAwake
        }
        if isRestless(sample) {
            return .restless
        }
        return .none
    }

    private static func adjustedRestlessness(_ sample: SleepAudioSample) -> Double {
        switch sample.eventKind {
        case .soundSpike, .likelyTalking:
            min(sample.restlessnessScore, 0.35)
        case .steadyNoise, .likelySnoring:
            min(sample.restlessnessScore, 0.25)
        case .poorSignal:
            0
        case .quiet, .restlessMovement, .likelyAwake:
            sample.restlessnessScore
        }
    }

    private static func isRestful(_ sample: SleepAudioSample) -> Bool {
        sample.eventKind == .quiet
            && sample.restlessnessScore <= 0.30
            && sample.signalToNoiseRatio <= 8
            && sample.loudnessVariation <= 3.5
            && sample.sampleQuality >= 0.45
    }

    private static func isRestless(_ sample: SleepAudioSample) -> Bool {
        guard
            sample.eventKind != .soundSpike,
            sample.eventKind != .steadyNoise,
            sample.eventKind != .poorSignal,
            sample.sampleQuality >= 0.35
        else {
            return false
        }

        return sample.eventKind == .restlessMovement
            || sample.eventKind == .likelyAwake
            || (sample.restlessnessScore >= 0.58 && sample.loudnessVariation >= 2.0)
    }

    private static func isSpike(_ sample: SleepAudioSample) -> Bool {
        sample.eventKind == .soundSpike || sample.eventKind == .likelyTalking || sample.transientScore >= 0.68
    }

    private static func isLikelyAwake(_ sample: SleepAudioSample) -> Bool {
        guard
            sample.eventKind != .soundSpike,
            sample.eventKind != .likelySnoring,
            sample.eventKind != .likelyTalking,
            sample.eventKind != .steadyNoise,
            sample.eventKind != .poorSignal,
            sample.sampleQuality >= 0.40
        else {
            return false
        }

        return sample.eventKind == .likelyAwake
            || (
                sample.restlessnessScore >= 0.82
                    && sample.transientScore >= 0.35
                    && sample.signalToNoiseRatio >= 12
            )
    }

    private func mergedIntervals(_ intervals: [DateInterval]) -> [DateInterval] {
        intervals.sorted { $0.start < $1.start }.reduce(into: []) { result, interval in
            guard let last = result.last, interval.start.timeIntervalSince(last.end) <= 180 else {
                result.append(interval)
                return
            }

            result[result.count - 1] = DateInterval(start: last.start, end: maxDate(last.end, interval.end))
        }
    }

    private func minDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs < rhs ? lhs : rhs
    }

    private func maxDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs > rhs ? lhs : rhs
    }
}

private struct AudioIntervalMetrics {
    static let empty = AudioIntervalMetrics(
        averageRestlessness: 0,
        restfulRatio: 0,
        restlessRatio: 0,
        spikeRatio: 0,
        likelyAwakeRatio: 0,
        averageSampleQuality: 0,
        sampleCount: 0
    )

    var averageRestlessness: Double
    var restfulRatio: Double
    var restlessRatio: Double
    var spikeRatio: Double
    var likelyAwakeRatio: Double
    var averageSampleQuality: Double
    var sampleCount: Int
}

private enum AudioWakeSignal {
    case none
    case restless
    case likelyAwake
}

enum SleepSoundEventAnalyzer {
    static func events(
        bedtime: Date,
        wakeTime: Date,
        audioSamples: [SleepAudioSample]
    ) -> [SleepSoundEventSegment] {
        let classified = audioSamples
            .filter { $0.timestamp >= bedtime && $0.timestamp <= wakeTime && $0.sampleQuality >= 0.34 }
            .sorted { $0.timestamp < $1.timestamp }
            .compactMap { sample -> ClassifiedSoundSample? in
                guard let classification = classify(sample) else { return nil }
                return ClassifiedSoundSample(
                    sample: sample,
                    kind: classification.kind,
                    confidence: classification.confidence
                )
            }

        guard !classified.isEmpty else { return [] }

        var clusters: [[ClassifiedSoundSample]] = []
        for item in classified {
            guard
                var lastCluster = clusters.last,
                let last = lastCluster.last,
                last.kind == item.kind,
                item.sample.timestamp.timeIntervalSince(last.sample.timestamp) <= 120
            else {
                clusters.append([item])
                continue
            }

            lastCluster.append(item)
            clusters[clusters.count - 1] = lastCluster
        }

        return clusters.compactMap { cluster in
            guard let first = cluster.first, let last = cluster.last else { return nil }
            let minimumSamples = first.kind == .snoring ? 2 : 1
            guard cluster.count >= minimumSamples else { return nil }

            let startPadding: TimeInterval = first.kind == .snoring ? 20 : 10
            let endPadding: TimeInterval = first.kind == .snoring ? 35 : 25
            let start = maxDate(bedtime, first.sample.timestamp.addingTimeInterval(-30 - startPadding))
            let end = minDate(wakeTime, last.sample.timestamp.addingTimeInterval(endPadding))
            guard end.timeIntervalSince(start) >= (first.kind == .snoring ? 45 : 20) else { return nil }

            let confidence = cluster.map(\.confidence).reduce(0, +) / Double(cluster.count)
            return SleepSoundEventSegment(
                kind: first.kind,
                startDate: start,
                endDate: end,
                confidence: confidence,
                sampleCount: cluster.count
            )
        }
    }

    private static func classify(_ sample: SleepAudioSample) -> (kind: SleepSoundEventKind, confidence: Double)? {
        guard sample.eventKind != .poorSignal, sample.sampleQuality >= 0.34 else { return nil }

        let signalScore = normalized(sample.signalToNoiseRatio, floor: 5, ceiling: 18)
        let variationScore = normalized(sample.loudnessVariation, floor: 1.4, ceiling: 7.5)
        let transientScore = min(max(sample.transientScore, 0), 1)
        let restlessnessScore = min(max(sample.restlessnessScore, 0), 1)

        var snoreScore = signalScore * 0.32
            + (1 - variationScore) * 0.22
            + normalized(restlessnessScore, floor: 0.18, ceiling: 0.58) * 0.16
            + sample.sampleQuality * 0.14
            + (1 - transientScore) * 0.16
        var talkScore = signalScore * 0.24
            + variationScore * 0.28
            + transientScore * 0.28
            + restlessnessScore * 0.12
            + sample.sampleQuality * 0.08

        switch sample.eventKind {
        case .likelySnoring:
            snoreScore += 0.26
            talkScore -= 0.10
        case .likelyTalking:
            talkScore += 0.24
            snoreScore -= 0.10
        case .steadyNoise:
            snoreScore += 0.08
            talkScore -= 0.18
        case .soundSpike:
            talkScore += 0.10
            snoreScore -= 0.18
        case .likelyAwake:
            talkScore += 0.06
            snoreScore -= 0.12
        case .restlessMovement:
            talkScore += 0.03
            snoreScore -= 0.08
        case .quiet, .poorSignal:
            break
        }

        let boundedSnore = bounded(snoreScore, lower: 0, upper: 1)
        let boundedTalk = bounded(talkScore, lower: 0, upper: 1)

        if boundedSnore >= 0.60 && boundedSnore >= boundedTalk + 0.08 {
            return (.snoring, boundedSnore)
        }
        if boundedTalk >= 0.62 && boundedTalk >= boundedSnore + 0.04 {
            return (.talking, boundedTalk)
        }
        return nil
    }

    private static func normalized(_ value: Double, floor: Double, ceiling: Double) -> Double {
        bounded((value - floor) / (ceiling - floor), lower: 0, upper: 1)
    }

    private static func bounded(_ value: Double, lower: Double, upper: Double) -> Double {
        min(max(value.isFinite ? value : lower, lower), upper)
    }

    private static func minDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs < rhs ? lhs : rhs
    }

    private static func maxDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs > rhs ? lhs : rhs
    }

    private struct ClassifiedSoundSample {
        var sample: SleepAudioSample
        var kind: SleepSoundEventKind
        var confidence: Double
    }
}

private protocol SleepEpochClassifying {
    func epoch(from sample: SleepAudioSample, bedtime: Date, wakeTime: Date) -> SleepEpochEstimate?
}

private struct HeuristicSleepEpochClassifier: SleepEpochClassifying {
    private let epochDuration: TimeInterval = 30

    func epoch(from sample: SleepAudioSample, bedtime: Date, wakeTime: Date) -> SleepEpochEstimate? {
        let start = maxDate(bedtime, sample.timestamp.addingTimeInterval(-epochDuration))
        let end = minDate(wakeTime, maxDate(sample.timestamp, start.addingTimeInterval(epochDuration)))
        guard end.timeIntervalSince(start) > 0 else { return nil }

        let elapsedShare = bounded(
            sample.timestamp.timeIntervalSince(bedtime) / max(wakeTime.timeIntervalSince(bedtime), epochDuration),
            lower: 0,
            upper: 1
        )
        let variationScore = normalized(sample.loudnessVariation, floor: 1.2, ceiling: 7.5)
        let signalScore = normalized(sample.signalToNoiseRatio, floor: 3, ceiling: 18)
        let quietScore = quietScore(for: sample, variationScore: variationScore, signalScore: signalScore)
        let breathRegularity = bounded(
            quietScore * (1 - variationScore * 0.55) * sample.sampleQuality,
            lower: 0,
            upper: 1
        )
        let features = featureSummary(
            for: sample,
            quietScore: quietScore,
            breathRegularity: breathRegularity
        )

        var wake = sample.restlessnessScore * 0.58 + variationScore * 0.10
        var core = 0.30 + quietScore * 0.20 + (1 - abs(elapsedShare - 0.55)) * 0.08
        var deep = quietScore * breathRegularity * (0.66 - elapsedShare * 0.38)
        var rem = quietScore * (0.16 + elapsedShare * 0.48) + variationScore * 0.06
        var unknown = (1 - sample.sampleQuality) * 0.42

        switch sample.eventKind {
        case .quiet:
            deep += 0.08
            core += 0.08
        case .steadyNoise:
            core += 0.07
            unknown += 0.14
            rem -= 0.04
            deep -= 0.06
        case .likelySnoring:
            core += 0.08
            unknown += 0.08
            deep -= 0.04
            rem -= 0.03
        case .likelyTalking:
            wake += 0.12
            core += 0.08
            unknown += 0.08
            deep -= 0.08
        case .soundSpike:
            wake += 0.16
            unknown += 0.08
            deep -= 0.10
        case .restlessMovement:
            wake += 0.18
            core += 0.12
            deep -= 0.12
        case .likelyAwake:
            wake += 0.44
            core += 0.06
            deep -= 0.18
            rem -= 0.08
        case .poorSignal:
            unknown += 0.55
            wake *= 0.75
            core *= 0.80
            deep *= 0.70
            rem *= 0.70
        }

        let probabilities = SleepStageProbabilities(
            wake: wake,
            core: core,
            deep: deep,
            rem: rem,
            unknown: unknown
        )
        let confidence = bounded(
            sample.sampleQuality * 0.48
                + quietScore * 0.20
                + (1 - probabilities.unknown) * 0.18
                + max(probabilities.wake, probabilities.core, probabilities.deep, probabilities.rem) * 0.14,
            lower: 0.12,
            upper: 0.72
        )

        return SleepEpochEstimate(
            startDate: start,
            endDate: end,
            features: features,
            probabilities: probabilities,
            confidence: confidence,
            sourceEventKind: sample.eventKind
        )
    }

    private func featureSummary(
        for sample: SleepAudioSample,
        quietScore: Double,
        breathRegularity: Double
    ) -> SleepEpochFeatureSummary {
        let movementSeconds: Double
        let speechSeconds: Double
        let snoreSeconds: Double
        let noiseSeconds: Double

        switch sample.eventKind {
        case .quiet:
            movementSeconds = sample.restlessnessScore >= 0.35 ? 4 : 0
            speechSeconds = 0
            snoreSeconds = 0
            noiseSeconds = 0
        case .steadyNoise:
            movementSeconds = 0
            speechSeconds = 0
            snoreSeconds = bounded(sample.signalToNoiseRatio * 0.7, lower: 3, upper: 18)
            noiseSeconds = bounded((1 - quietScore) * 18, lower: 4, upper: 22)
        case .likelySnoring:
            movementSeconds = 0
            speechSeconds = 0
            snoreSeconds = bounded(sample.signalToNoiseRatio * 0.9, lower: 8, upper: 26)
            noiseSeconds = bounded((1 - quietScore) * 12, lower: 2, upper: 18)
        case .likelyTalking:
            movementSeconds = bounded(sample.restlessnessScore * 8, lower: 0, upper: 12)
            speechSeconds = bounded((sample.transientScore + sample.loudnessVariation / 8) * 12, lower: 6, upper: 24)
            snoreSeconds = 0
            noiseSeconds = bounded(sample.transientScore * 14, lower: 3, upper: 18)
        case .soundSpike:
            movementSeconds = bounded(sample.restlessnessScore * 10, lower: 0, upper: 12)
            speechSeconds = bounded(sample.transientScore * 12, lower: 2, upper: 16)
            snoreSeconds = 0
            noiseSeconds = bounded(sample.transientScore * 18, lower: 3, upper: 20)
        case .restlessMovement:
            movementSeconds = bounded(sample.restlessnessScore * 24, lower: 8, upper: 28)
            speechSeconds = 0
            snoreSeconds = 0
            noiseSeconds = bounded(sample.transientScore * 10, lower: 0, upper: 12)
        case .likelyAwake:
            movementSeconds = bounded(sample.restlessnessScore * 26, lower: 10, upper: 30)
            speechSeconds = bounded(sample.transientScore * 14, lower: 0, upper: 18)
            snoreSeconds = 0
            noiseSeconds = bounded((sample.restlessnessScore + sample.transientScore) * 10, lower: 4, upper: 24)
        case .poorSignal:
            movementSeconds = 0
            speechSeconds = 0
            snoreSeconds = 0
            noiseSeconds = 30
        }

        return SleepEpochFeatureSummary(
            quietScore: quietScore,
            breathRegularity: breathRegularity,
            signalQuality: sample.sampleQuality,
            snoreSeconds: snoreSeconds,
            movementSeconds: movementSeconds,
            speechSeconds: speechSeconds,
            noiseSeconds: noiseSeconds
        )
    }

    private func quietScore(
        for sample: SleepAudioSample,
        variationScore: Double,
        signalScore: Double
    ) -> Double {
        guard sample.eventKind != .poorSignal else { return 0 }
        var quiet = 1 - sample.restlessnessScore * 0.65 - variationScore * 0.22 - signalScore * 0.13
        if sample.eventKind == .quiet {
            quiet += 0.18
        }
        if sample.eventKind == .steadyNoise {
            quiet -= 0.12
        }
        if sample.eventKind == .likelySnoring {
            quiet -= 0.08
        }
        if sample.eventKind == .likelyTalking {
            quiet -= 0.16
        }
        return bounded(quiet * sample.sampleQuality, lower: 0, upper: 1)
    }

    private func normalized(_ value: Double, floor: Double, ceiling: Double) -> Double {
        bounded((value - floor) / (ceiling - floor), lower: 0, upper: 1)
    }

    private func bounded(_ value: Double, lower: Double, upper: Double) -> Double {
        min(max(value.isFinite ? value : lower, lower), upper)
    }

    private func minDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs < rhs ? lhs : rhs
    }

    private func maxDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs > rhs ? lhs : rhs
    }
}
