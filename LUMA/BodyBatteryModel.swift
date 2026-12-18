import Foundation

/// Defines a trailing activity-history window in local calendar days.
enum StepHistoryWindow {
    /// Keeps a genuine zero distinct from a missing or invalid HealthKit sum.
    static func normalizedCount(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }

    /// Counts days with a finite, non-negative HealthKit sum; missing days are not inactivity.
    static func observedDayCount(_ values: [Double?]) -> Int {
        values.filter { normalizedCount($0) != nil }.count
    }

    /// Mean steps per day with a valid sum; missing days are excluded from the denominator.
    static func averageObservedCount(_ values: [Double?]) -> Double? {
        let observed = values.compactMap(normalizedCount)
        guard !observed.isEmpty else { return nil }
        let average = observed.reduce(0.0) { $0 + $1 / Double(observed.count) }
        return average.isFinite ? average : nil
    }

    static func maximumObservedCount(_ values: [Double?]) -> Double? {
        values.compactMap(normalizedCount).max()
    }

    /// Returns a total only when every day is valid and the sum stays finite.
    static func completeTotal(_ values: [Double?]) -> Double? {
        let counts = values.compactMap(normalizedCount)
        guard counts.count == values.count, !counts.isEmpty else { return nil }
        var total = 0.0
        for count in counts {
            total += count
            guard total.isFinite else { return nil }
        }
        return total
    }

    static func startDate(days: Int, referenceDate: Date, calendar: Calendar) -> Date? {
        guard days > 0, referenceDate.timeIntervalSince1970.isFinite else { return nil }
        return calendar.date(
            byAdding: .day,
            value: -(days - 1),
            to: calendar.startOfDay(for: referenceDate)
        )
    }
}

/// Shared median implementation that avoids overflow when averaging two large finite values.
enum MedianStatistics {
    static func median(ofSorted values: [Double]) -> Double {
        precondition(!values.isEmpty)
        let middle = values.count / 2
        guard values.count.isMultiple(of: 2) else { return values[middle] }
        return values[middle - 1] / 2 + values[middle] / 2
    }

    static func median(of values: [Double]) -> Double {
        median(ofSorted: values.sorted())
    }
}

/// Collapses recovery samples to one median per observed local calendar day.
enum DailyRecoveryAggregation {
    static func medians(
        from history: [RecoveryHistoryPoint],
        startingAt start: Date,
        endingBefore end: Date,
        now: Date,
        calendar: Calendar
    ) -> [Double] {
        guard start.timeIntervalSince1970.isFinite,
              end.timeIntervalSince1970.isFinite,
              now.timeIntervalSince1970.isFinite,
              start < end else { return [] }
        let valid = history.filter {
            $0.date.timeIntervalSince1970.isFinite &&
            $0.date >= start && $0.date < end &&
            $0.date <= now && $0.value.isFinite && $0.value > 0
        }
        let grouped = Dictionary(grouping: valid) {
            calendar.startOfDay(for: $0.date)
        }
        return grouped.keys.sorted().compactMap { day in
            guard let points = grouped[day], !points.isEmpty else { return nil }
            let values = points.map(\.value).sorted()
            return MedianStatistics.median(ofSorted: values)
        }
    }
}

/// Adds valid positive sleep durations without allowing an overflowing total
/// to leak into session summaries or history aggregation.
enum SleepDurationAggregation {
    static func sumPositiveFiniteIntervals(_ intervals: [SleepInterval]) -> Double? {
        var total = 0.0
        for interval in intervals {
            let duration = interval.end.timeIntervalSince(interval.start)
            guard duration.isFinite, duration > 0 else { continue }
            total += duration
            guard total.isFinite else { return nil }
        }
        return total > 0 ? total : nil
    }

    /// Measures the union of valid intervals, so overlapping in-bed samples
    /// from multiple sources cannot count the same minute more than once.
    static func unionDuration(of intervals: [SleepInterval]) -> Double? {
        let sorted = intervals.filter {
            $0.start.timeIntervalSince1970.isFinite &&
            $0.end.timeIntervalSince1970.isFinite && $0.end > $0.start
        }.sorted { $0.start < $1.start }
        guard var current = sorted.first else { return nil }
        var total = 0.0
        for interval in sorted.dropFirst() {
            if interval.start <= current.end {
                current = SleepInterval(start: current.start, end: max(current.end, interval.end))
            } else {
                let duration = current.end.timeIntervalSince(current.start)
                guard duration.isFinite, duration > 0 else { return nil }
                total += duration
                guard total.isFinite else { return nil }
                current = interval
            }
        }
        let finalDuration = current.end.timeIntervalSince(current.start)
        guard finalDuration.isFinite, finalDuration > 0 else { return nil }
        total += finalDuration
        return total.isFinite && total > 0 ? total : nil
    }
}


/// Calculates a representative local clock time without treating midnight
/// as a discontinuity. Times before noon are shifted into the following day
/// before taking the median, then normalized back to minutes since midnight.
enum SleepClockAggregation {
    /// Rotates clock values to begin immediately after the largest gap on the
    /// 24-hour circle. This keeps observations near any clock boundary together,
    /// including midnight and noon for people with shifted sleep schedules.
    private static func unwrappedClockMinutes(from minuteValues: [Int]) -> [Double] {
        let sorted = minuteValues.filter { (0..<(24 * 60)).contains($0) }.sorted()
        guard sorted.count > 1 else { return sorted.map(Double.init) }
        let day = 24 * 60
        var largestGap = -1
        var cutIndex = 0
        for index in sorted.indices {
            let nextIndex = (index + 1) % sorted.count
            let nextValue = nextIndex == 0 ? sorted[0] + day : sorted[nextIndex]
            let gap = nextValue - sorted[index]
            if gap > largestGap {
                largestGap = gap
                cutIndex = nextIndex
            }
        }
        let rotated = Array(sorted[cutIndex...]) + Array(sorted[..<cutIndex])
        return rotated.enumerated().map { index, value in
            Double(value + (index < sorted.count - cutIndex ? 0 : day))
        }
    }

    static func typicalMinuteOfDay(from minuteValues: [Int]) -> Int? {
        let unwrapped = unwrappedClockMinutes(from: minuteValues)
        guard !unwrapped.isEmpty else { return nil }
        let median = MedianStatistics.median(ofSorted: unwrapped)
        guard median.isFinite else { return nil }
        let rounded = Int(median.rounded())
        return ((rounded % (24 * 60)) + (24 * 60)) % (24 * 60)
    }

    /// Robust clock-time variability using median absolute deviation (MAD)
    /// after cutting the circular clock at its largest observation gap.
    static func medianAbsoluteDeviationMinutes(from minuteValues: [Int]) -> Int? {
        let unwrapped = unwrappedClockMinutes(from: minuteValues)
        guard unwrapped.count >= 3 else { return nil }
        let center = MedianStatistics.median(ofSorted: unwrapped)
        let deviations = unwrapped.map { abs($0 - center) }.sorted()
        let mad = MedianStatistics.median(ofSorted: deviations)
        guard mad.isFinite, mad >= 0, mad < Double(Int.max) else { return nil }
        return Int(mad.rounded())
    }
}

struct SleepInterval {
    let start: Date
    let end: Date
}

enum SleepIntervalProcessing {
    /// Keeps only intervals that have fully ended by the supplied instant.
    /// In-progress samples are never converted into completed sleep by clipping
    /// their end time to the current clock.
    static func completedIntervals(
        from intervals: [SleepInterval],
        through cutoff: Date
    ) -> [SleepInterval] {
        guard cutoff.timeIntervalSince1970.isFinite else { return [] }
        return intervals.filter {
            $0.start.timeIntervalSince1970.isFinite &&
            $0.end.timeIntervalSince1970.isFinite &&
            $0.end > $0.start &&
            $0.end <= cutoff
        }
    }

    /// Merges overlapping intervals across sources, then groups sessions.
    /// Gaps up to 90 minutes remain within a session.
    static func sessions(
        from intervals: [SleepInterval],
        maximumGap: TimeInterval = 90 * 60
    ) -> [[SleepInterval]] {
        guard maximumGap.isFinite, maximumGap >= 0 else { return [] }
        let valid = intervals
            .filter { $0.start.timeIntervalSince1970.isFinite &&
                      $0.end.timeIntervalSince1970.isFinite &&
                      $0.end > $0.start }
            .sorted { $0.start < $1.start }

        var merged: [SleepInterval] = []
        for interval in valid {
            if let last = merged.last, interval.start < last.end {
                merged[merged.count - 1] = SleepInterval(
                    start: last.start, end: max(last.end, interval.end)
                )
            } else {
                merged.append(interval)
            }
        }

        var result: [[SleepInterval]] = []
        for interval in merged {
            if let last = result.last?.last,
               interval.start.timeIntervalSince(last.end) <= maximumGap {
                result[result.count - 1].append(interval)
            } else {
                result.append([interval])
            }
        }
        return result
    }
}



struct DetectedSleepSession {
    let start: Date
    let end: Date
    let asleepDuration: TimeInterval
}

enum SleepSessionSelection {
    /// Selects the most recently ended session meeting the minimum asleep duration.
    /// Shorter sessions remain available to history aggregation but are not
    /// promoted to the latest principal-sleep summary.
    static func latestMainSession(
        from sessions: [[SleepInterval]],
        minimumAsleepDuration: TimeInterval = 3 * 60 * 60
    ) -> DetectedSleepSession? {
        guard minimumAsleepDuration.isFinite, minimumAsleepDuration >= 0 else { return nil }
        return sessions.compactMap { session -> DetectedSleepSession? in
            guard let first = session.first, let last = session.last,
                  first.start.timeIntervalSince1970.isFinite,
                  last.end.timeIntervalSince1970.isFinite else { return nil }
            guard let duration = SleepDurationAggregation.sumPositiveFiniteIntervals(session),
                  duration >= minimumAsleepDuration else { return nil }
            return DetectedSleepSession(start: first.start, end: last.end, asleepDuration: duration)
        }.max { $0.end < $1.end }
    }
}

extension SleepSessionSelection {
    /// Returns at most one principal sleep session per local wake date.
    /// The longest qualifying asleep duration wins; ties prefer the later
    /// end time, then the earlier start time for deterministic selection.
    static func representativeSessionsPerWakeDate(
        from sessions: [[SleepInterval]],
        calendar: Calendar,
        minimumAsleepDuration: TimeInterval = 3 * 60 * 60
    ) -> [DetectedSleepSession] {
        guard minimumAsleepDuration.isFinite, minimumAsleepDuration >= 0 else { return [] }
        let candidates = sessions.compactMap { session -> DetectedSleepSession? in
            guard let first = session.first, let last = session.last else { return nil }
            guard first.start.timeIntervalSince1970.isFinite,
                  last.end.timeIntervalSince1970.isFinite,
                  let duration = SleepDurationAggregation.sumPositiveFiniteIntervals(session),
                  duration >= minimumAsleepDuration else { return nil }
            return DetectedSleepSession(start: first.start, end: last.end, asleepDuration: duration)
        }
        let byWakeDate = Dictionary(grouping: candidates) {
            calendar.startOfDay(for: $0.end)
        }
        return byWakeDate.keys.sorted().compactMap { day in
            byWakeDate[day]?.max { lhs, rhs in
                if lhs.asleepDuration != rhs.asleepDuration {
                    return lhs.asleepDuration < rhs.asleepDuration
                }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.start > rhs.start
            }
        }
    }
}

struct SleepWakeDayTotal {
    let date: Date
    let duration: TimeInterval
}

enum SleepHistoryAggregation {
    /// Assigns each deduplicated session to the local calendar day on which
    /// it ends. Separate sessions ending on the same day are added together.
    /// Builds one principal-sleep value per wake date for night averages and
    /// sleep/recovery comparisons. Shorter naps are excluded; if multiple
    /// qualifying sessions end on one date, the longest is retained.
    static func principalTotals(
        for sessions: [[SleepInterval]],
        calendar: Calendar,
        firstVisibleDay: Date,
        minimumAsleepDuration: TimeInterval = 3 * 60 * 60
    ) -> [SleepWakeDayTotal] {
        guard firstVisibleDay.timeIntervalSince1970.isFinite else { return [] }
        return SleepSessionSelection.representativeSessionsPerWakeDate(
            from: sessions,
            calendar: calendar,
            minimumAsleepDuration: minimumAsleepDuration
        ).compactMap { session in
            let wakeDate = calendar.startOfDay(for: session.end)
            guard wakeDate.timeIntervalSince1970.isFinite,
                  wakeDate >= firstVisibleDay,
                  session.asleepDuration.isFinite,
                  session.asleepDuration > 0 else { return nil }
            return SleepWakeDayTotal(date: wakeDate, duration: session.asleepDuration)
        }
    }

    static func totals(
        for sessions: [[SleepInterval]],
        calendar: Calendar,
        firstVisibleDay: Date
    ) -> [SleepWakeDayTotal] {
        guard firstVisibleDay.timeIntervalSince1970.isFinite else { return [] }
        var totals: [Date: TimeInterval] = [:]
        var invalidWakeDates = Set<Date>()
        for session in sessions {
            guard let finalInterval = session.last,
                  finalInterval.end.timeIntervalSince1970.isFinite else { continue }
            guard let duration = SleepDurationAggregation.sumPositiveFiniteIntervals(session) else { continue }
            let wakeDate = calendar.startOfDay(for: finalInterval.end)
            guard wakeDate.timeIntervalSince1970.isFinite,
                  wakeDate >= firstVisibleDay,
                  !invalidWakeDates.contains(wakeDate) else { continue }
            let combined = totals[wakeDate, default: 0] + duration
            guard combined.isFinite else {
                totals.removeValue(forKey: wakeDate)
                invalidWakeDates.insert(wakeDate)
                continue
            }
            totals[wakeDate] = combined
        }
        return totals.keys.sorted().compactMap { day in
            guard let duration = totals[day], duration.isFinite, duration > 0 else { return nil }
            return SleepWakeDayTotal(date: day, duration: duration)
        }
    }
}


struct SleepAverageSummary {
    let averageDuration: TimeInterval
    let recordedWakeDates: Int
}

enum SleepAverageAggregation {
    /// Averages recorded principal-sleep dates within an inclusive calendar-day
    /// window. Missing dates are omitted, future dates and invalid durations
    /// are rejected, and duplicate entries cannot inflate the night count.
    static func summary(
        from totals: [SleepWakeDayTotal],
        days: Int,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> SleepAverageSummary? {
        guard days > 0, now.timeIntervalSince1970.isFinite else { return nil }
        let today = calendar.startOfDay(for: now)
        guard today.timeIntervalSince1970.isFinite,
              let firstDay = calendar.date(byAdding: .day, value: -(days - 1), to: today),
              firstDay.timeIntervalSince1970.isFinite else {
            return nil
        }
        let valid = totals.filter {
            guard $0.duration.isFinite, $0.duration > 0,
                  $0.date.timeIntervalSince1970.isFinite else { return false }
            let wakeDay = calendar.startOfDay(for: $0.date)
            return wakeDay.timeIntervalSince1970.isFinite &&
                wakeDay >= firstDay && wakeDay <= today
        }
        let byWakeDate = Dictionary(grouping: valid) {
            calendar.startOfDay(for: $0.date)
        }
        let dailyDurations = byWakeDate.values.compactMap { entries in
            entries.map(\.duration).max()
        }
        guard !dailyDurations.isEmpty else { return nil }
        // Incremental mean avoids overflowing an intermediate sum when every
        // individual duration is finite but their total is not representable.
        var average = 0.0
        for (index, duration) in dailyDurations.enumerated() {
            average += (duration - average) / Double(index + 1)
        }
        guard average.isFinite, average > 0 else { return nil }
        return SleepAverageSummary(
            averageDuration: average,
            recordedWakeDates: dailyDurations.count
        )
    }
}

struct SleepStageRecord {
    let stage: String
    let start: Date
    let end: Date
    let sourceIdentifier: String
}

struct ResolvedSleepStage {
    let stage: String
    let start: Date
    let end: Date
}

enum SleepStageSourceSelection {
    /// Selects one source by union coverage, then classified-stage coverage,
    /// avoiding inflated scores from overlapping duplicate records.
    /// Ties are resolved by source identifier for deterministic output.
    static func resolve(
        _ records: [SleepStageRecord],
        within window: SleepInterval
    ) -> [ResolvedSleepStage] {
        guard window.start.timeIntervalSince1970.isFinite,
              window.end.timeIntervalSince1970.isFinite,
              window.end > window.start else { return [] }

        let valid = records.compactMap { record -> SleepStageRecord? in
            guard !record.sourceIdentifier.isEmpty,
                  !record.stage.isEmpty,
                  record.start.timeIntervalSince1970.isFinite,
                  record.end.timeIntervalSince1970.isFinite,
                  record.end > record.start else { return nil }
            let start = max(record.start, window.start)
            let end = min(record.end, window.end)
            guard end > start else { return nil }
            return SleepStageRecord(
                stage: record.stage, start: start, end: end,
                sourceIdentifier: record.sourceIdentifier
            )
        }
        let grouped = Dictionary(grouping: valid, by: \.sourceIdentifier)
        func unionDuration(_ values: [SleepStageRecord]) -> TimeInterval {
            let sorted = values.sorted { $0.start < $1.start }
            guard var first = sorted.first else { return 0 }
            var total: TimeInterval = 0
            for item in sorted.dropFirst() {
                if item.start <= first.end {
                    first = SleepStageRecord(
                        stage: first.stage, start: first.start,
                        end: max(first.end, item.end),
                        sourceIdentifier: first.sourceIdentifier
                    )
                } else {
                    let duration = first.end.timeIntervalSince(first.start)
                    guard duration.isFinite, duration > 0 else { return 0 }
                    total += duration
                    guard total.isFinite else { return 0 }
                    first = item
                }
            }
            let finalDuration = first.end.timeIntervalSince(first.start)
            guard finalDuration.isFinite, finalDuration > 0 else { return 0 }
            total += finalDuration
            return total.isFinite ? total : 0
        }
        let selectedSource = grouped.keys.sorted().max { lhs, rhs in
            let left = grouped[lhs] ?? []
            let right = grouped[rhs] ?? []
            let leftCoverage = unionDuration(left)
            let rightCoverage = unionDuration(right)
            if leftCoverage != rightCoverage { return leftCoverage < rightCoverage }
            let leftClassified = unionDuration(left.filter { $0.stage != "Unspecified" })
            let rightClassified = unionDuration(right.filter { $0.stage != "Unspecified" })
            if leftClassified != rightClassified { return leftClassified < rightClassified }
            return lhs > rhs
        }
        guard let selectedSource, let selected = grouped[selectedSource] else { return [] }

        // Earlier starts take precedence. For identical starts, retain the
        // widest interval first; stage name is the final deterministic tie-break.
        let sorted = selected.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            if $0.end != $1.end { return $0.end > $1.end }
            return $0.stage < $1.stage
        }
        var result: [ResolvedSleepStage] = []
        var occupiedUntil: Date?
        for item in sorted {
            let start = max(item.start, occupiedUntil ?? item.start)
            guard item.end > start else { continue }
            result.append(ResolvedSleepStage(stage: item.stage, start: start, end: item.end))
            occupiedUntil = item.end
        }
        return result
    }
}

struct LatestQuantityReading {
    let value: Double
    let date: Date
}

struct RecoveryHistoryPoint: Identifiable {
    let date: Date
    let value: Double
    var id: Date { date }
}

enum RecoverySignal: String, CaseIterable {
    case hrvSDNN
    case restingHeartRate
}

enum SignalAvailability: Equatable {
    case available
    case missingMeasurement
    case insufficientHistory(requiredDays: Int, actualDays: Int)
    case staleMeasurement(ageHours: Double)
    case invalidMeasurement
}

struct NormalizedRecoverySignal {
    let signal: RecoverySignal
    let latestValue: Double
    let latestDate: Date
    let personalMedian: Double
    let robustScale: Double
    let normalizedDeviation: Double?
    let availability: SignalAvailability
}

enum BodyBatteryModelV1 {
    static let version = "0.1.0-precalibration"
    static let minimumHistoryDays = 14
    static let referenceWindowDays = 30
    static let maximumMeasurementAge: TimeInterval = 48 * 60 * 60

    /// One shared threshold for every personal-baseline presentation and model assessment.
    static func hasSufficientHistory(completedDays: Int) -> Bool {
        completedDays >= minimumHistoryDays
    }

    /// Selects the newest finite, positive, non-future measurement.
    /// Staleness is intentionally assessed later by normalize(), so an old
    /// but valid reading can still be reported as stale instead of missing.
    static func latestValidMeasurement(
        from readings: [LatestQuantityReading],
        now: Date = .now
    ) -> LatestQuantityReading? {
        guard now.timeIntervalSince1970.isFinite else { return nil }
        return readings
            .filter {
                $0.value.isFinite && $0.value > 0 &&
                $0.date.timeIntervalSince1970.isFinite &&
                $0.date <= now
            }
            .max { $0.date < $1.date }
    }

    /// Builds a reference from completed calendar days before the latest
    /// measurement day, preventing today's value from influencing its own baseline.
    /// Multiple records on one day are collapsed to that day's median.
    static func normalize(
        signal: RecoverySignal,
        history: [RecoveryHistoryPoint],
        latest: LatestQuantityReading,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> NormalizedRecoverySignal {
        func median(_ sorted: [Double]) -> Double {
            MedianStatistics.median(ofSorted: sorted)
        }

        let age = now.timeIntervalSince(latest.date)
        guard now.timeIntervalSince1970.isFinite,
              latest.date.timeIntervalSince1970.isFinite,
              age.isFinite,
              latest.value.isFinite, latest.value > 0, age >= 0 else {
            return NormalizedRecoverySignal(
                signal: signal, latestValue: latest.value, latestDate: latest.date,
                personalMedian: 0, robustScale: 0, normalizedDeviation: nil,
                availability: .invalidMeasurement
            )
        }

        guard age <= maximumMeasurementAge else {
            return NormalizedRecoverySignal(
                signal: signal, latestValue: latest.value, latestDate: latest.date,
                personalMedian: 0, robustScale: 0, normalizedDeviation: nil,
                availability: .staleMeasurement(ageHours: age / 3600)
            )
        }

        let latestDay = calendar.startOfDay(for: latest.date)
        let windowStart = calendar.date(
            byAdding: .day, value: -referenceWindowDays, to: latestDay
        ) ?? latestDay
        let grouped = Dictionary(grouping: history.filter {
            $0.value.isFinite && $0.value > 0 &&
            $0.date.timeIntervalSince1970.isFinite &&
            $0.date >= windowStart && $0.date < latestDay && $0.date <= now
        }) { calendar.startOfDay(for: $0.date) }

        let values = grouped.values
            .map { dayPoints in median(dayPoints.map(\.value).sorted()) }
            .sorted()
        let center = values.isEmpty ? 0 : median(values)

        guard values.count >= minimumHistoryDays else {
            return NormalizedRecoverySignal(
                signal: signal, latestValue: latest.value, latestDate: latest.date,
                personalMedian: center, robustScale: 0, normalizedDeviation: nil,
                availability: .insufficientHistory(requiredDays: minimumHistoryDays, actualDays: values.count)
            )
        }

        let deviations = values.map { abs($0 - center) }.sorted()
        let mad = median(deviations)
        let scale = mad * 1.4826
        guard scale.isFinite, scale > max(abs(center) * 0.0001, 0.000001) else {
            return NormalizedRecoverySignal(
                signal: signal, latestValue: latest.value, latestDate: latest.date,
                personalMedian: center, robustScale: scale, normalizedDeviation: nil,
                availability: .invalidMeasurement
            )
        }

        let z = (latest.value - center) / scale
        guard z.isFinite else {
            return NormalizedRecoverySignal(
                signal: signal, latestValue: latest.value, latestDate: latest.date,
                personalMedian: center, robustScale: scale, normalizedDeviation: nil,
                availability: .invalidMeasurement
            )
        }
        return NormalizedRecoverySignal(
            signal: signal, latestValue: latest.value, latestDate: latest.date,
            personalMedian: center, robustScale: scale, normalizedDeviation: z,
            availability: .available
        )
    }
}

struct RecoverySignalAssessment {
    let signal: RecoverySignal
    let availability: SignalAvailability
    let latestDate: Date?
    let normalizedDeviation: Double?
    let completedHistoryDays: Int
}

enum RecoveryTrendDirection: Equatable {
    case increased
    case decreased
    case unchanged
    case insufficientCoverage
}

struct RecoveryTrendAssessment {
    let signal: RecoverySignal
    let direction: RecoveryTrendDirection
    let earlierMedian: Double?
    let recentMedian: Double?
    let change: Double?
    let earlierDays: Int
    let recentDays: Int
}

struct SourceRecoveryHistoryPoint {
    let date: Date
    let value: Double
    let sourceIdentifier: String
}

struct SleepRecoverySleepDay {
    let wakeDate: Date
    let sleepDuration: TimeInterval
}

struct SleepRecoveryObservation {
    let wakeDate: Date
    let sleepDurationHours: Double
    let recoveryValue: Double
}

enum SleepRecoveryAssociationAvailability: Equatable {
    case available
    case insufficientPairs(required: Int, actual: Int)
    case noVariation
}

struct SleepRecoveryAssociation {
    let availability: SleepRecoveryAssociationAvailability
    let spearmanRho: Double?
    let pairedNights: Int
}

enum RecoverySignalRelationship: Equatable {
    case noComparableSignals
    case hrvOnly
    case restingHeartRateOnly
    case bothAbovePersonalMedian
    case bothBelowPersonalMedian
    case opposingDirections
    case oneAtPersonalMedian
}

struct BodyBatteryInputAssessment {
    let hrv: RecoverySignalAssessment
    let restingHeartRate: RecoverySignalAssessment

    var availableSignalCount: Int {
        [hrv, restingHeartRate].filter { $0.availability == .available }.count
    }

    var hasBothRecoverySignals: Bool {
        availableSignalCount == RecoverySignal.allCases.count
    }

    /// Describes only the direction of each valid deviation from its own median.
    /// It deliberately makes no claim that either direction is good or bad.
    var signalRelationship: RecoverySignalRelationship {
        let hrvAvailable = hrv.availability == .available
        let restingAvailable = restingHeartRate.availability == .available

        guard hrvAvailable, restingAvailable else {
            if hrvAvailable { return .hrvOnly }
            if restingAvailable { return .restingHeartRateOnly }
            return .noComparableSignals
        }

        guard let hrvDeviation = hrv.normalizedDeviation,
              let restingDeviation = restingHeartRate.normalizedDeviation else {
            return .noComparableSignals
        }

        if hrvDeviation == 0 || restingDeviation == 0 {
            return .oneAtPersonalMedian
        }
        if hrvDeviation > 0 && restingDeviation > 0 {
            return .bothAbovePersonalMedian
        }
        if hrvDeviation < 0 && restingDeviation < 0 {
            return .bothBelowPersonalMedian
        }
        return .opposingDirections
    }

    /// User-facing description of how the two signals compare with their own baselines.
    /// This describes direction only; it does not label either direction as healthy or unhealthy.
    var relationshipSummary: String {
        switch signalRelationship {
        case .noComparableSignals:
            return "Det finns ännu inte tillräckligt med jämförbara personliga mätvärden."
        case .hrvOnly:
            return "HRV kan jämföras med din personliga median. Vilopuls saknar tillräckligt underlag."
        case .restingHeartRateOnly:
            return "Vilopuls kan jämföras med din personliga median. HRV saknar tillräckligt underlag."
        case .bothAbovePersonalMedian:
            return "Både HRV och vilopuls ligger över sina respektive personliga medianer."
        case .bothBelowPersonalMedian:
            return "Både HRV och vilopuls ligger under sina respektive personliga medianer."
        case .opposingDirections:
            return "HRV och vilopuls avviker åt olika håll jämfört med sina personliga medianer."
        case .oneAtPersonalMedian:
            return "En signal ligger vid sin personliga median medan den andra avviker."
        }
    }
}

extension BodyBatteryModelV1 {
    /// Produces one daily value while giving each contributing HealthKit source
    /// equal influence: first median within each source/day, then median across
    /// source medians for that day. Empty source identifiers are rejected.
    static func aggregateSourceBalancedDailyMedians(
        _ samples: [SourceRecoveryHistoryPoint],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [RecoveryHistoryPoint] {
        func median(_ values: [Double]) -> Double {
            MedianStatistics.median(of: values)
        }

        let valid = samples.filter {
            !$0.sourceIdentifier.isEmpty &&
            $0.value.isFinite && $0.value > 0 &&
            $0.date.timeIntervalSince1970.isFinite &&
            $0.date <= now && now.timeIntervalSince1970.isFinite
        }
        let byDay = Dictionary(grouping: valid) {
            calendar.startOfDay(for: $0.date)
        }
        return byDay.keys.sorted().compactMap { day in
            guard let daySamples = byDay[day] else { return nil }
            let bySource = Dictionary(grouping: daySamples, by: \.sourceIdentifier)
            let sourceMedians = bySource.values.compactMap { sourceSamples -> Double? in
                let values = sourceSamples.map(\.value)
                return values.isEmpty ? nil : median(values)
            }
            guard !sourceMedians.isEmpty else { return nil }
            return RecoveryHistoryPoint(date: day, value: median(sourceMedians))
        }
    }
}

extension BodyBatteryModelV1 {
    /// Joins sleep sessions to recovery daily medians only when their local
    /// calendar-day keys match exactly. It does not shift readings to the
    /// preceding night or infer an overnight measurement window.
    static func pairSleepWithSameDateRecovery(
        sleepDays: [SleepRecoverySleepDay],
        recoveryHistory: [RecoveryHistoryPoint],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [SleepRecoveryObservation] {
        let sleepByDay = Dictionary(grouping: sleepDays.filter {
            $0.sleepDuration.isFinite && $0.sleepDuration > 0 &&
            $0.wakeDate.timeIntervalSince1970.isFinite &&
            $0.wakeDate <= now && now.timeIntervalSince1970.isFinite
        }) { calendar.startOfDay(for: $0.wakeDate) }
        let recoveryByDay = Dictionary(grouping: recoveryHistory.filter {
            $0.value.isFinite && $0.value > 0 &&
            $0.date.timeIntervalSince1970.isFinite &&
            $0.date <= now && now.timeIntervalSince1970.isFinite
        }) { calendar.startOfDay(for: $0.date) }

        return sleepByDay.keys.sorted().compactMap { day in
            guard let sleepEntries = sleepByDay[day],
                  let recoveryEntries = recoveryByDay[day],
                  !sleepEntries.isEmpty, !recoveryEntries.isEmpty else {
                return nil
            }
            let sleepValues = sleepEntries.map { $0.sleepDuration / 3600 }.sorted()
            let recoveryValues = recoveryEntries.map(\.value).sorted()
            func median(_ values: [Double]) -> Double {
                MedianStatistics.median(ofSorted: values)
            }
            return SleepRecoveryObservation(
                wakeDate: day,
                sleepDurationHours: median(sleepValues),
                recoveryValue: median(recoveryValues)
            )
        }
    }

    static let minimumSleepRecoveryPairs = 10

    /// Estimates rank-based co-variation between nightly sleep duration and a
    /// same-wake-date recovery daily median. This is descriptive association,
    /// not causation or a clinical interpretation.
    static func assessSleepRecoveryAssociation(
        observations: [SleepRecoveryObservation],
        through referenceDate: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> SleepRecoveryAssociation {
        func median(_ values: [Double]) -> Double {
            MedianStatistics.median(of: values)
        }

        func averageRanks(_ values: [Double]) -> [Double] {
            let ordered = values.enumerated().sorted { $0.element < $1.element }
            var ranks = Array(repeating: 0.0, count: values.count)
            var start = 0
            while start < ordered.count {
                var end = start + 1
                while end < ordered.count && ordered[end].element == ordered[start].element {
                    end += 1
                }
                let averageRank = (Double(start + 1) + Double(end)) / 2
                for index in start..<end {
                    ranks[ordered[index].offset] = averageRank
                }
                start = end
            }
            return ranks
        }

        guard referenceDate.timeIntervalSince1970.isFinite,
              now.timeIntervalSince1970.isFinite,
              referenceDate <= now else {
            return SleepRecoveryAssociation(
                availability: .insufficientPairs(
                    required: minimumSleepRecoveryPairs, actual: 0
                ),
                spearmanRho: nil, pairedNights: 0
            )
        }
        let endDay = calendar.startOfDay(for: referenceDate)
        guard endDay.timeIntervalSince1970.isFinite,
              let startDay = calendar.date(
                byAdding: .day, value: -referenceWindowDays, to: endDay
              ),
              startDay.timeIntervalSince1970.isFinite else {
            return SleepRecoveryAssociation(
                availability: .insufficientPairs(
                    required: minimumSleepRecoveryPairs, actual: 0
                ),
                spearmanRho: nil, pairedNights: 0
            )
        }
        let valid = observations.filter {
            $0.sleepDurationHours.isFinite && $0.sleepDurationHours > 0 &&
            $0.recoveryValue.isFinite && $0.recoveryValue > 0 &&
            $0.wakeDate.timeIntervalSince1970.isFinite &&
            $0.wakeDate >= startDay && $0.wakeDate < endDay &&
            $0.wakeDate <= now
        }
        let grouped = Dictionary(grouping: valid) {
            calendar.startOfDay(for: $0.wakeDate)
        }
        let paired = grouped.keys.sorted().compactMap { day -> (Double, Double)? in
            guard let entries = grouped[day], !entries.isEmpty else { return nil }
            return (
                median(entries.map(\.sleepDurationHours)),
                median(entries.map(\.recoveryValue))
            )
        }

        guard paired.count >= minimumSleepRecoveryPairs else {
            return SleepRecoveryAssociation(
                availability: .insufficientPairs(
                    required: minimumSleepRecoveryPairs, actual: paired.count
                ),
                spearmanRho: nil, pairedNights: paired.count
            )
        }

        let sleepRanks = averageRanks(paired.map(\.0))
        let recoveryRanks = averageRanks(paired.map(\.1))
        let sleepMean = sleepRanks.reduce(0, +) / Double(sleepRanks.count)
        let recoveryMean = recoveryRanks.reduce(0, +) / Double(recoveryRanks.count)
        let covariance = zip(sleepRanks, recoveryRanks).reduce(0.0) {
            $0 + ($1.0 - sleepMean) * ($1.1 - recoveryMean)
        }
        let sleepVariance = sleepRanks.reduce(0.0) { $0 + pow($1 - sleepMean, 2) }
        let recoveryVariance = recoveryRanks.reduce(0.0) { $0 + pow($1 - recoveryMean, 2) }
        guard sleepVariance > 0, recoveryVariance > 0 else {
            return SleepRecoveryAssociation(
                availability: .noVariation, spearmanRho: nil,
                pairedNights: paired.count
            )
        }

        let rho = covariance / sqrt(sleepVariance * recoveryVariance)
        return SleepRecoveryAssociation(
            availability: .available,
            spearmanRho: min(1, max(-1, rho)),
            pairedNights: paired.count
        )
    }

    /// Compares daily medians in two adjacent seven-calendar-day windows.
    /// Requires four observed days in each window and reports arithmetic
    /// direction only; it is not a good/bad or clinical interpretation.
    static func assessTrend(
        signal: RecoverySignal,
        history: [RecoveryHistoryPoint],
        through referenceDate: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> RecoveryTrendAssessment {
        func median(_ values: [Double]) -> Double {
            MedianStatistics.median(of: values)
        }

        guard referenceDate.timeIntervalSince1970.isFinite,
              now.timeIntervalSince1970.isFinite,
              referenceDate <= now else {
            return RecoveryTrendAssessment(
                signal: signal, direction: .insufficientCoverage,
                earlierMedian: nil, recentMedian: nil, change: nil,
                earlierDays: 0, recentDays: 0
            )
        }
        let referenceDay = calendar.startOfDay(for: referenceDate)
        guard let recentStart = calendar.date(byAdding: .day, value: -7, to: referenceDay),
              let earlierStart = calendar.date(byAdding: .day, value: -14, to: referenceDay) else {
            return RecoveryTrendAssessment(
                signal: signal, direction: .insufficientCoverage,
                earlierMedian: nil, recentMedian: nil, change: nil,
                earlierDays: 0, recentDays: 0
            )
        }

        let valid = history.filter {
            $0.value.isFinite && $0.value > 0 &&
            $0.date.timeIntervalSince1970.isFinite &&
            $0.date >= earlierStart && $0.date < referenceDay && $0.date <= now
        }
        let daily = Dictionary(grouping: valid) {
            calendar.startOfDay(for: $0.date)
        }.mapValues { median($0.map(\.value)) }

        let earlierValues = daily.compactMap { day, value in
            day >= earlierStart && day < recentStart ? value : nil
        }
        let recentValues = daily.compactMap { day, value in
            day >= recentStart && day < referenceDay ? value : nil
        }

        guard earlierValues.count >= 4, recentValues.count >= 4 else {
            return RecoveryTrendAssessment(
                signal: signal, direction: .insufficientCoverage,
                earlierMedian: earlierValues.isEmpty ? nil : median(earlierValues),
                recentMedian: recentValues.isEmpty ? nil : median(recentValues),
                change: nil, earlierDays: earlierValues.count,
                recentDays: recentValues.count
            )
        }

        let earlierMedian = median(earlierValues)
        let recentMedian = median(recentValues)
        let change = recentMedian - earlierMedian
        let direction: RecoveryTrendDirection = change > 0
            ? .increased : (change < 0 ? .decreased : .unchanged)

        return RecoveryTrendAssessment(
            signal: signal, direction: direction,
            earlierMedian: earlierMedian, recentMedian: recentMedian,
            change: change, earlierDays: earlierValues.count,
            recentDays: recentValues.count
        )
    }

    /// Assesses both recovery signals independently. Missing one signal never
    /// makes the other appear unavailable or changes its reference statistics.
    static func assess(
        hrvHistory: [RecoveryHistoryPoint],
        hrvLatest: LatestQuantityReading?,
        restingHeartRateHistory: [RecoveryHistoryPoint],
        restingHeartRateLatest: LatestQuantityReading?,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> BodyBatteryInputAssessment {
        BodyBatteryInputAssessment(
            hrv: assessSignal(
                .hrvSDNN, history: hrvHistory, latest: hrvLatest,
                now: now, calendar: calendar
            ),
            restingHeartRate: assessSignal(
                .restingHeartRate, history: restingHeartRateHistory,
                latest: restingHeartRateLatest, now: now, calendar: calendar
            )
        )
    }

    private static func assessSignal(
        _ signal: RecoverySignal,
        history: [RecoveryHistoryPoint],
        latest: LatestQuantityReading?,
        now: Date,
        calendar: Calendar
    ) -> RecoverySignalAssessment {
        let referenceDay = latest.map { calendar.startOfDay(for: $0.date) }
            ?? calendar.startOfDay(for: now)
        let windowStart = calendar.date(
            byAdding: .day, value: -referenceWindowDays, to: referenceDay
        ) ?? referenceDay
        let completedDays = Set(history.compactMap { point -> Date? in
            guard point.value.isFinite, point.value > 0,
                  point.date.timeIntervalSince1970.isFinite,
                  point.date >= windowStart, point.date <= now else { return nil }
            let day = calendar.startOfDay(for: point.date)
            guard day < referenceDay else { return nil }
            return day
        }).count

        guard let latest else {
            return RecoverySignalAssessment(
                signal: signal, availability: .missingMeasurement,
                latestDate: nil, normalizedDeviation: nil,
                completedHistoryDays: completedDays
            )
        }

        let result = normalize(
            signal: signal, history: history, latest: latest,
            now: now, calendar: calendar
        )
        return RecoverySignalAssessment(
            signal: signal, availability: result.availability,
            latestDate: result.latestDate,
            normalizedDeviation: result.normalizedDeviation,
            completedHistoryDays: completedDays
        )
    }
}


struct TrainingSessionRecord {
    let start: Date
    let end: Date
    let duration: TimeInterval
}

enum TrainingReadinessLevel: Equatable {
    case ready
    case moderate
    case recovery
    case insufficientData
}

struct TrainingReadinessAssessment {
    let level: TrainingReadinessLevel
    let recentLoadMinutes: Double
    let baselineWeeklyLoadMinutes: Double?
    let completedBaselineWeeks: Int
    let recentSessionCount: Int
}

enum TrainingReadinessModel {
    private struct SessionIdentity: Hashable {
        let start: Date
        let end: Date
        let duration: TimeInterval
    }

    static let recentWindowDays = 7
    static let baselineWindowDays = 28
    static let minimumBaselineWeeks = 3

    /// A transparent duration-based training-load proxy. It deliberately
    /// avoids pretending that workout minutes are a physiological stress score.
    static func assess(
        sessions: [TrainingSessionRecord],
        now: Date,
        calendar: Calendar
    ) -> TrainingReadinessAssessment {
        func unavailable(_ count: Int = 0) -> TrainingReadinessAssessment {
            TrainingReadinessAssessment(
                level: .insufficientData, recentLoadMinutes: 0,
                baselineWeeklyLoadMinutes: nil,
                completedBaselineWeeks: count, recentSessionCount: 0
            )
        }

        guard now.timeIntervalSince1970.isFinite else { return unavailable() }
        let today = calendar.startOfDay(for: now)
        guard today.timeIntervalSince1970.isFinite,
              let recentStart = calendar.date(byAdding: .day, value: -recentWindowDays, to: today),
              let baselineStart = calendar.date(byAdding: .day, value: -baselineWindowDays, to: today),
              recentStart < today, baselineStart < recentStart else { return unavailable() }

        var seenSessions = Set<SessionIdentity>()
        let valid = sessions.filter { session in
            guard session.start.timeIntervalSince1970.isFinite,
                  session.end.timeIntervalSince1970.isFinite,
                  session.duration.isFinite, session.duration > 0,
                  session.end > session.start, session.end <= now,
                  session.duration <= session.end.timeIntervalSince(session.start) + 60 else {
                return false
            }
            // Exact duplicate HealthKit records can be imported by more than
            // one source. Count an identical interval only once, while keeping
            // distinct or overlapping sessions intact.
            return seenSessions.insert(SessionIdentity(
                start: session.start, end: session.end, duration: session.duration
            )).inserted
        }
        let recent = valid.filter { $0.start >= recentStart && $0.start < now }
        var recentLoad = 0.0
        for session in recent {
            recentLoad += session.duration / 60
            guard recentLoad.isFinite else { return unavailable() }
        }

        // Use four rolling seven-calendar-day periods anchored to baselineStart.
        // Calendar intervals avoid week-of-year boundary and locale assumptions.
        let baseline = valid.filter { $0.start >= baselineStart && $0.start < recentStart }
        var weeklyTotals = Array(repeating: 0.0, count: 4)
        var weekStarts: [Date] = []
        for index in 0..<4 {
            guard let start = calendar.date(
                byAdding: .day, value: index * 7, to: baselineStart
            ) else { return unavailable() }
            weekStarts.append(start)
        }
        for session in baseline {
            guard let bucket = weekStarts.indices.first(where: { index in
                let end = index == 3 ? recentStart : weekStarts[index + 1]
                return session.start >= weekStarts[index] && session.start < end
            }) else { continue }
            weeklyTotals[bucket] += session.duration / 60
            guard weeklyTotals[bucket].isFinite else { return unavailable() }
        }
        let completedWeeks = weeklyTotals.filter { $0 > 0 }.count
        guard completedWeeks >= minimumBaselineWeeks else {
            return TrainingReadinessAssessment(
                level: .insufficientData, recentLoadMinutes: recentLoad,
                baselineWeeklyLoadMinutes: nil,
                completedBaselineWeeks: completedWeeks,
                recentSessionCount: recent.count
            )
        }
        // A successful HealthKit query covers all four calendar weeks.
        // Keep zero-workout weeks in the average: omitting them would inflate
        // the baseline and make recent activity look artificially ordinary.
        // Incremental mean avoids overflowing when weekly totals are very large.
        var baselineMean = 0.0
        for (index, weeklyTotal) in weeklyTotals.enumerated() {
            baselineMean += (weeklyTotal - baselineMean) / Double(index + 1)
        }
        guard baselineMean.isFinite, baselineMean > 0 else {
            return TrainingReadinessAssessment(
                level: .insufficientData, recentLoadMinutes: recentLoad,
                baselineWeeklyLoadMinutes: nil,
                completedBaselineWeeks: completedWeeks,
                recentSessionCount: recent.count
            )
        }

        let ratio = recentLoad / baselineMean
        let level: TrainingReadinessLevel
        if ratio <= 1.15 { level = .ready }
        else if ratio <= 1.5 { level = .moderate }
        else { level = .recovery }

        return TrainingReadinessAssessment(
            level: level, recentLoadMinutes: recentLoad,
            baselineWeeklyLoadMinutes: baselineMean,
            completedBaselineWeeks: completedWeeks,
            recentSessionCount: recent.count
        )
    }
}
