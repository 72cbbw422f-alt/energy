import Foundation
import Combine
import HealthKit

struct LatestQuantityReading {
    let value: Double
    let date: Date
}

struct RecoveryHistoryPoint: Identifiable {
    let date: Date
    let value: Double
    var id: Date { date }
}

struct SleepStageSegment: Identifiable {
    let id: String
    let start: Date
    let end: Date
    let stage: String
}

struct SleepSession {
    let start: Date
    let end: Date
    let asleepDuration: TimeInterval
    let timeInBed: TimeInterval?
}

struct SleepDaySummary: Identifiable {
    let date: Date
    let asleepDuration: TimeInterval?
    var id: Date { date }
}

/// Inputs and diagnostics for the future Body Battery calculation.
/// This layer deliberately does not produce an energy score.
enum RecoverySignal: String, CaseIterable {
    case hrvSDNN
    case restingHeartRate
}

enum SignalAvailability: Equatable {
    case available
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
    static let maximumMeasurementAge: TimeInterval = 48 * 60 * 60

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
            let middle = sorted.count / 2
            return sorted.count.isMultiple(of: 2)
                ? (sorted[middle - 1] + sorted[middle]) / 2
                : sorted[middle]
        }

        let age = now.timeIntervalSince(latest.date)
        guard latest.value.isFinite, latest.value > 0, age >= 0 else {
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
        let grouped = Dictionary(grouping: history.filter {
            $0.value.isFinite && $0.value > 0 &&
            $0.date < latestDay && $0.date <= now
        }) { calendar.startOfDay(for: $0.date) }

        let values = grouped.values
            .map { dayPoints in median(dayPoints.map(\\.value).sorted()) }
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
        return NormalizedRecoverySignal(
            signal: signal, latestValue: latest.value, latestDate: latest.date,
            personalMedian: center, robustScale: scale, normalizedDeviation: z,
            availability: .available
        )
    }
}

@MainActor
final class HealthStore: ObservableObject {
    @Published private(set) var bodyBattery: Int?
    @Published private(set) var sleepDurationText = "—"
    @Published private(set) var timeInBedText = "—"
    @Published private(set) var sleepSessionText = "No recent sleep session"
    @Published private(set) var sleepHistory: [SleepDaySummary] = []
    @Published private(set) var sleepAverage7Text = "—"
    @Published private(set) var sleepAverage30Text = "—"
    @Published private(set) var typicalBedtimeText = "—"
    @Published private(set) var typicalWakeTimeText = "—"
    @Published private(set) var sleepRegularityDetail = "Building a pattern from recorded nights."
    @Published private(set) var sleepStageSummary = "Sleep stages will appear when Health provides them."
    @Published private(set) var sleepStageSegments: [SleepStageSegment] = []
    @Published private(set) var hrvText = "—"
    @Published private(set) var restingHeartRateText = "—"
    @Published private(set) var hrvFreshnessText = "No recent sample"
    @Published private(set) var restingHeartRateFreshnessText = "No recent sample"
    @Published private(set) var hrvHistory: [RecoveryHistoryPoint] = []
    @Published private(set) var restingHeartRateHistory: [RecoveryHistoryPoint] = []
    @Published private(set) var hrvBaselineText = "Building baseline"
    @Published private(set) var restingHeartRateBaselineText = "Building baseline"
    @Published private(set) var hrvObservedRangeText = "Building observed range"
    @Published private(set) var restingHeartRateObservedRangeText = "Building observed range"
    @Published private(set) var hrvDeviationText = "Not enough history"
    @Published private(set) var restingHeartRateDeviationText = "Not enough history"
    @Published private(set) var recoveryCoverageText = "0/30 days with readings"
    @Published private(set) var recoveryText = "Awaiting data"
    @Published private(set) var insight = "Connect Apple Health to begin building your personal picture of sleep, recovery and daily energy."
    @Published private(set) var sleepMessage = "Your sleep story will appear here when LUMA has access to your Apple Health sleep analysis."
    @Published private(set) var recoveryMessage = "Recovery insights will become more meaningful as LUMA learns your personal baseline."
    @Published private(set) var lastUpdatedText = "NO DATA YET"
    @Published private(set) var hasHealthAccessFlowCompleted = false

    private let store = HKHealthStore()

    var isHealthDataAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAccessAndRefresh() async {
        guard isHealthDataAvailable else {
            insight = "Apple Health data is not available on this device."
            return
        }
        let identifiers: [HKObjectType?] = [
            HKObjectType.categoryType(forIdentifier: .sleepAnalysis),
            HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN),
            HKObjectType.quantityType(forIdentifier: .restingHeartRate),
            HKObjectType.quantityType(forIdentifier: .heartRate)
        ]
        let readTypes = Set(identifiers.compactMap { $0 })
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            hasHealthAccessFlowCompleted = true
            await refresh()
        } catch {
            insight = "Health access could not be requested. You can try again in Settings."
        }
    }

    func refresh() async {
        let sleepSession = await latestSleepSession()
        let stages = await latestSleepStages(for: sleepSession)
        let history = await sleepHistoryDays(days: 30)
        let regularity = await sleepRegularity(days: 30)
        async let hrv = latestQuantity(.heartRateVariabilitySDNN, unit: HKUnit.secondUnit(with: .milli))
        async let resting = latestQuantity(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()))
        async let hrvHistory = dailyQuantityMedians(.heartRateVariabilitySDNN, unit: HKUnit.secondUnit(with: .milli), days: 30)
        async let restingHistory = dailyQuantityMedians(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), days: 30)
        let results = await (hrv, resting, hrvHistory, restingHistory)

        if let session = sleepSession {
            sleepDurationText = durationText(session.asleepDuration)
            timeInBedText = session.timeInBed.map(durationText) ?? "—"
            sleepSessionText = "\(session.start.formatted(date: .omitted, time: .shortened)) – \(session.end.formatted(date: .omitted, time: .shortened))"
            sleepMessage = "Latest detected sleep session. Recorded asleep time and time in bed are kept separate; missing time-in-bed data is not estimated."
        } else {
            sleepDurationText = "—"
            timeInBedText = "—"
            sleepSessionText = "No recent sleep session"
            sleepMessage = "No sleep session was found in the latest 36 hours. Missing data is not treated as zero."
        }

        sleepHistory = history
        sleepAverage7Text = averageSleepText(history: history, days: 7)
        sleepAverage30Text = averageSleepText(history: history, days: 30)
        typicalBedtimeText = regularity.bedtime
        typicalWakeTimeText = regularity.wakeTime
        sleepRegularityDetail = regularity.detail

        sleepStageSegments = stages
        let stageTotals = Dictionary(grouping: stages, by: { $0.stage }).mapValues { $0.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } }
        sleepStageSummary = stageTotals.isEmpty
            ? "Sleep stages are not available in the latest Health samples."
            : stageTotals.keys.sorted().map { "\($0): \(Int(((stageTotals[$0] ?? 0) / 60).rounded())) min" }.joined(separator: "  ·  ")

        hrvText = results.0.map { "\(Int($0.value.rounded())) ms" } ?? "—"
        restingHeartRateText = results.1.map { "\(Int($0.value.rounded())) bpm" } ?? "—"
        hrvFreshnessText = results.0.map { sampleAgeText($0.date) } ?? "No recent sample"
        restingHeartRateFreshnessText = results.1.map { sampleAgeText($0.date) } ?? "No recent sample"

        hrvHistory = results.2
        restingHeartRateHistory = results.3
        let hrvDailyValues = results.2.map(\.value)
        let restingDailyValues = results.3.map(\.value)
        hrvBaselineText = baselineDescription(samples: hrvDailyValues, unit: "ms")
        restingHeartRateBaselineText = baselineDescription(samples: restingDailyValues, unit: "bpm")
        hrvObservedRangeText = observedRangeDescription(samples: hrvDailyValues, unit: "ms")
        restingHeartRateObservedRangeText = observedRangeDescription(samples: restingDailyValues, unit: "bpm")
        hrvDeviationText = deviationDescription(latest: results.0?.value, baselineSamples: hrvDailyValues, unit: "ms")
        restingHeartRateDeviationText = deviationDescription(latest: results.1?.value, baselineSamples: restingDailyValues, unit: "bpm")
        recoveryCoverageText = "HRV \(results.2.count)/30 days · Resting HR \(results.3.count)/30 days"

        let hasRecovery = results.0 != nil || results.1 != nil || !results.2.isEmpty || !results.3.isEmpty
        let hasAnyPersonalBaseline = results.2.count >= 7 || results.3.count >= 7
        let hasBothPersonalBaselines = results.2.count >= 7 && results.3.count >= 7
        recoveryText = hasAnyPersonalBaseline
            ? (hasBothPersonalBaselines ? "Personal baselines available" : "Partial baseline available")
            : hasRecovery ? "Building personal baseline" : "Awaiting data"
        recoveryMessage = hasRecovery
            ? (hasBothPersonalBaselines
                ? "Both HRV and resting-heart-rate histories have enough recorded days for provisional personal comparisons. These are descriptive trends, not clinical assessments."
                : hasAnyPersonalBaseline
                    ? "One recovery signal has enough recorded days for a provisional personal comparison. The other signal is still building its history."
                    : "These are your available readings. LUMA needs at least seven distinct days for a provisional personal comparison and will not fill gaps with invented values.")
            : "No HRV or resting-heart-rate history was found in the selected period. LUMA will not invent values when data is missing."

        insight = hasRecovery || sleepSession != nil
            ? "Your health signals are connected. LUMA is collecting a consistent history before calculating a meaningful energy estimate."
            : "LUMA is ready. Allow Apple Health access and wear your Apple Watch to begin building your personal picture."

        // Deliberately unavailable until the baseline and energy model are validated.
        bodyBattery = nil
        lastUpdatedText = "UPDATED \(Date.now.formatted(date: .omitted, time: .shortened).uppercased())"
    }

    private func averageSleepText(history: [SleepDaySummary], days: Int) -> String {
        let calendar = Calendar.current
        let cutoff = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -(days - 1), to: .now) ?? .now)
        let values = history.filter { $0.date >= cutoff }.compactMap(\.asleepDuration)
        guard !values.isEmpty else { return "—" }
        let average = values.reduce(0, +) / Double(values.count)
        return "\(durationText(average)) · \(values.count) nights"
    }

    /// Groups deduplicated asleep intervals into nights, assigning each complete
    /// session to the calendar date on which it ended (the wake date).
    private func sleepHistoryDays(days: Int) async -> [SleepDaySummary] {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [] }
        let calendar = Calendar.current
        let firstVisibleDay = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -(days - 1), to: .now) ?? .now)
        // Include an extra day so a sleep session that began before the visible
        // window can still be counted in full when it ends inside the window.
        let queryStart = calendar.date(byAdding: .day, value: -1, to: firstVisibleDay) ?? firstVisibleDay
        let predicate = HKQuery.predicateForSamples(withStart: queryStart, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let asleepValues: Set<Int> = [
                    HKCategoryValueSleepAnalysis.asleep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue
                ]
                let intervals = (samples as? [HKCategorySample] ?? [])
                    .filter { asleepValues.contains($0.value) && $0.endDate > $0.startDate }
                    .map { (start: $0.startDate, end: min($0.endDate, Date.now)) }
                    .filter { $0.end > $0.start }
                    .sorted { $0.start < $1.start }

                // First form the union of all intervals to remove duplicate records
                // from multiple Health sources without losing stage transitions.
                var merged: [(Date, Date)] = []
                for interval in intervals {
                    if let last = merged.last, interval.start <= last.1 {
                        merged[merged.count - 1] = (last.0, max(last.1, interval.end))
                    } else {
                        merged.append((interval.start, interval.end))
                    }
                }

                // A gap longer than 90 minutes marks a new sleep session.
                var sessions: [[(Date, Date)]] = []
                for interval in merged {
                    if let last = sessions.last?.last,
                       interval.0.timeIntervalSince(last.1) <= 90 * 60 {
                        sessions[sessions.count - 1].append(interval)
                    } else {
                        sessions.append([interval])
                    }
                }

                var nightlyTotals: [Date: TimeInterval] = [:]
                for session in sessions {
                    guard let finalInterval = session.last else { continue }
                    let wakeDate = calendar.startOfDay(for: finalInterval.1)
                    guard wakeDate >= firstVisibleDay else { continue }
                    let duration = session.reduce(0.0) { $0 + $1.1.timeIntervalSince($1.0) }
                    nightlyTotals[wakeDate, default: 0] += duration
                }

                let output = nightlyTotals.keys.sorted().map {
                    SleepDaySummary(date: $0, asleepDuration: nightlyTotals[$0])
                }
                continuation.resume(returning: output)
            }
            store.execute(query)
        }
    }

    /// Estimates typical sleep timing from complete, deduplicated sleep sessions.
    /// Bedtimes are normalized across midnight before taking the median.
    private func sleepRegularity(days: Int) async -> (bedtime: String, wakeTime: String, detail: String) {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return ("—", "—", "Sleep timing is unavailable.")
        }
        let calendar = Calendar.current
        let queryStart = calendar.date(byAdding: .day, value: -days, to: .now) ?? .now
        let predicate = HKQuery.predicateForSamples(withStart: queryStart, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let asleepValues: Set<Int> = [
                    HKCategoryValueSleepAnalysis.asleep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue
                ]
                let intervals = (samples as? [HKCategorySample] ?? [])
                    .filter { asleepValues.contains($0.value) && $0.endDate > $0.startDate }
                    .map { (start: $0.startDate, end: min($0.endDate, Date.now)) }
                    .filter { $0.end > $0.start }
                    .sorted { $0.start < $1.start }

                var merged: [(Date, Date)] = []
                for interval in intervals {
                    if let last = merged.last, interval.start <= last.1 {
                        merged[merged.count - 1] = (last.0, max(last.1, interval.end))
                    } else {
                        merged.append((interval.start, interval.end))
                    }
                }

                var sessions: [[(Date, Date)]] = []
                for interval in merged {
                    if let last = sessions.last?.last, interval.0.timeIntervalSince(last.1) <= 90 * 60 {
                        sessions[sessions.count - 1].append(interval)
                    } else {
                        sessions.append([interval])
                    }
                }

                // Exclude short naps; regularity describes the principal sleep period.
                let mainSessions = sessions.compactMap { session -> (Date, Date)? in
                    guard let first = session.first, let last = session.last else { return nil }
                    let duration = session.reduce(0.0) { $0 + $1.1.timeIntervalSince($1.0) }
                    return duration >= 3 * 60 * 60 ? (first.0, last.1) : nil
                }.filter { $0.1 >= queryStart }

                guard mainSessions.count >= 3 else {
                    continuation.resume(returning: ("—", "—", "\(mainSessions.count)/3 nights · building pattern"))
                    return
                }

                let bedMinutes = mainSessions.map { session -> Double in
                    let parts = calendar.dateComponents([.hour, .minute], from: session.0)
                    var minutes = Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
                    if minutes < 12 * 60 { minutes += 24 * 60 }
                    return minutes
                }.sorted()
                let wakeMinutes = mainSessions.map { session -> Double in
                    let parts = calendar.dateComponents([.hour, .minute], from: session.1)
                    return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
                }.sorted()

                func median(_ values: [Double]) -> Double {
                    let middle = values.count / 2
                    return values.count.isMultiple(of: 2)
                        ? (values[middle - 1] + values[middle]) / 2
                        : values[middle]
                }
                func clockText(_ rawMinutes: Double) -> String {
                    let minutes = (Int(rawMinutes.rounded()) % (24 * 60) + 24 * 60) % (24 * 60)
                    var components = DateComponents()
                    components.year = 2001
                    components.month = 1
                    components.day = 1
                    components.hour = minutes / 60
                    components.minute = minutes % 60
                    guard let date = calendar.date(from: components) else { return "—" }
                    return date.formatted(date: .omitted, time: .shortened)
                }

                continuation.resume(returning: (
                    clockText(median(bedMinutes)),
                    clockText(median(wakeMinutes)),
                    "Median timing from \(mainSessions.count) recorded nights · last \(days) days"
                ))
            }
            store.execute(query)
        }
    }

    private func durationText(_ interval: TimeInterval) -> String {
        let minutes = max(0, Int(interval / 60))
        return "\(minutes / 60)h \(minutes % 60)m"
    }

    private func latestSleepSession() async -> SleepSession? {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }
        let windowStart = Calendar.current.date(byAdding: .hour, value: -36, to: .now) ?? .now
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let asleepValues: Set<Int> = [
                    HKCategoryValueSleepAnalysis.asleep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue
                ]
                let categories = (samples as? [HKCategorySample] ?? []).filter { $0.endDate > $0.startDate }
                let asleep = categories
                    .filter { asleepValues.contains($0.value) }
                    .map { (start: max($0.startDate, windowStart), end: min($0.endDate, Date.now)) }
                    .filter { $0.end > $0.start }
                    .sorted { $0.start < $1.start }

                // Merge duplicates across sources, then split distinct sessions at gaps over 90 minutes.
                var merged: [(Date, Date)] = []
                for interval in asleep {
                    if let last = merged.last, interval.start <= last.1 {
                        merged[merged.count - 1] = (last.0, max(last.1, interval.end))
                    } else {
                        merged.append((interval.start, interval.end))
                    }
                }
                var groups: [[(Date, Date)]] = []
                for interval in merged {
                    if let last = groups.last?.last, interval.0.timeIntervalSince(last.1) <= 90 * 60 {
                        groups[groups.count - 1].append(interval)
                    } else {
                        groups.append([interval])
                    }
                }
                guard let latest = groups.max(by: { ($0.last?.1 ?? .distantPast) < ($1.last?.1 ?? .distantPast) }),
                      let first = latest.first, let last = latest.last else {
                    continuation.resume(returning: nil)
                    return
                }

                let asleepDuration = latest.reduce(0.0) { $0 + $1.1.timeIntervalSince($1.0) }
                let bedValue = HKCategoryValueSleepAnalysis.inBed.rawValue
                let bedIntervals = categories.filter { $0.value == bedValue }
                    .map { (start: $0.startDate, end: $0.endDate) }
                    .filter { $0.end > first.0 && $0.start < last.1 }
                let timeInBed: TimeInterval? = bedIntervals.isEmpty ? nil : {
                    // Preserve the full in-bed intervals: clipping to the first/last asleep
                    // sample would silently discard the time spent falling asleep or awake in bed.
                    let sortedBed = bedIntervals.sorted { $0.start < $1.start }
                    var total: TimeInterval = 0
                    var current = sortedBed[0]
                    for item in sortedBed.dropFirst() {
                        if item.start <= current.end {
                            current.end = max(current.end, item.end)
                        } else {
                            total += current.end.timeIntervalSince(current.start)
                            current = item
                        }
                    }
                    total += current.end.timeIntervalSince(current.start)
                    return total > 0 ? total : nil
                }()
                continuation.resume(returning: SleepSession(start: first.0, end: last.1, asleepDuration: asleepDuration, timeInBed: timeInBed))
            }
            store.execute(query)
        }
    }


    private func latestSleepStages(for session: SleepSession?) async -> [SleepStageSegment] {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis),
              let session else { return [] }
        let windowStart = session.start
        let windowEnd = session.end
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: windowEnd)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let stageNames: [Int: String] = [
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue: "Core",
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue: "Deep",
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue: "REM",
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue: "Unspecified"
                ]
                let stagedSamples = (samples as? [HKCategorySample] ?? []).compactMap { sample -> (String, Date, Date, String)? in
                    guard let stage = stageNames[sample.value], sample.endDate > sample.startDate else { return nil }
                    let clippedStart = max(sample.startDate, windowStart)
                    let clippedEnd = min(sample.endDate, windowEnd)
                    guard clippedEnd > clippedStart else { return nil }
                    return (stage, clippedStart, clippedEnd, sample.sourceRevision.source.bundleIdentifier)
                }

                // Select one source for the timeline. Combining sources can place different
                // stage labels over the same minutes and create a misleading hypnogram.
                let bySource = Dictionary(grouping: stagedSamples, by: { $0.3 })
                let selected = bySource.values.max { lhs, rhs in
                    let lhsDuration = lhs.reduce(0.0) { $0 + $1.2.timeIntervalSince($1.1) }
                    let rhsDuration = rhs.reduce(0.0) { $0 + $1.2.timeIntervalSince($1.1) }
                    if lhsDuration == rhsDuration {
                        return lhs.filter { $0.0 != "Unspecified" }.count < rhs.filter { $0.0 != "Unspecified" }.count
                    }
                    return lhsDuration < rhsDuration
                } ?? []

                let sorted = selected.sorted { $0.1 < $1.1 }
                var resolved: [SleepStageSegment] = []
                var occupiedUntil: Date?
                for item in sorted {
                    let segmentStart = max(item.1, occupiedUntil ?? item.1)
                    guard item.2 > segmentStart else { continue }
                    resolved.append(SleepStageSegment(
                        id: "\(segmentStart.timeIntervalSince1970)-\(item.0)",
                        start: segmentStart,
                        end: item.2,
                        stage: item.0
                    ))
                    occupiedUntil = item.2
                }
                continuation.resume(returning: resolved)
            }
            store.execute(query)
        }
    }


    /// Returns one median per calendar day, preventing days with many samples
    /// from carrying more weight in the provisional baseline than sparse days.
    private func dailyQuantityMedians(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, days: Int) async -> [RecoveryHistoryPoint] {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return [] }
        let start = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let calendar = Calendar.current
                let grouped = Dictionary(grouping: (samples as? [HKQuantitySample] ?? []).compactMap { sample -> (Date, Double)? in
                    let value = sample.quantity.doubleValue(for: unit)
                    guard value.isFinite && value > 0 else { return nil }
                    return (calendar.startOfDay(for: sample.endDate), value)
                }, by: { $0.0 })

                let medians = grouped.compactMap { date, daySamples -> RecoveryHistoryPoint? in
                    let sorted = daySamples.map { $0.1 }.sorted()
                    guard !sorted.isEmpty else { return nil }
                    let middle = sorted.count / 2
                    let median = sorted.count.isMultiple(of: 2)
                        ? (sorted[middle - 1] + sorted[middle]) / 2
                        : sorted[middle]
                    return RecoveryHistoryPoint(date: date, value: median)
                }.sorted { $0.date < $1.date }
                continuation.resume(returning: medians)
            }
            store.execute(query)
        }
    }

    /// Reports a neutral percentage difference from the rolling personal baseline.
    /// No positive/negative recovery interpretation is inferred from this number.
    private func deviationDescription(latest: Double?, baselineSamples: [Double], unit: String) -> String {
        guard baselineSamples.count >= 7,
              let latest,
              latest.isFinite,
              latest > 0 else {
            return "Not enough history"
        }
        let baseline = baselineSamples.reduce(0, +) / Double(baselineSamples.count)
        guard baseline > 0 else { return "Not enough history" }
        let difference = ((latest - baseline) / baseline) * 100
        let sign = difference > 0 ? "+" : ""
        return "\(sign)\(Int(difference.rounded()))% vs baseline"
    }

    private func baselineDescription(samples: [Double], unit: String) -> String {
        guard samples.count >= 7 else {
            return "\(samples.count)/30 days recorded · building"
        }
        let dailyMedianMean = samples.reduce(0, +) / Double(samples.count)
        return "\(samples.count)/30 days · daily median avg \(Int(dailyMedianMean.rounded())) \(unit)"
    }

    /// Describes the central 80% of observed daily medians; this is not a clinical reference range.
    private func observedRangeDescription(samples: [Double], unit: String) -> String {
        guard samples.count >= 14 else {
            return "\(samples.count)/14 days · building observed range"
        }
        let sorted = samples.sorted()
        func percentile(_ fraction: Double) -> Double {
            let position = Double(sorted.count - 1) * fraction
            let lower = Int(position.rounded(.down))
            let upper = Int(position.rounded(.up))
            let weight = position - Double(lower)
            return sorted[lower] * (1 - weight) + sorted[upper] * weight
        }
        let lower = Int(percentile(0.10).rounded())
        let upper = Int(percentile(0.90).rounded())
        return "Central observed 80% · \(lower)–\(upper) \(unit)"
    }

    private func sampleAgeText(_ date: Date) -> String {
        let elapsed = max(0, Int(Date.now.timeIntervalSince(date) / 60))
        if elapsed < 60 { return "Measured \(elapsed) min ago" }
        let hours = elapsed / 60
        if hours < 24 { return "Measured \(hours) h ago" }
        let days = hours / 24
        return "Measured \(days) d ago"
    }

    private func latestQuantity(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> LatestQuantityReading? {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return nil }
        let start = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        return await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 1, sortDescriptors: [sort]) { _, samples, _ in
                let sample = (samples as? [HKQuantitySample])?.first
                let value = sample?.quantity.doubleValue(for: unit)
                let reading = sample.flatMap { sample -> LatestQuantityReading? in
                    guard let value, value.isFinite, value > 0 else { return nil }
                    return LatestQuantityReading(value: value, date: sample.endDate)
                }
                continuation.resume(returning: reading)
            }
            store.execute(query)
        }
    }
}
