import Foundation
import Combine
import HealthKit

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
    let asleepDuration: TimeInterval
    var id: Date { date }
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
    @Published private(set) var sleepStageSummary = "Sleep stages will appear when Health provides them."
    @Published private(set) var sleepStageSegments: [SleepStageSegment] = []
    @Published private(set) var hrvText = "—"
    @Published private(set) var restingHeartRateText = "—"
    @Published private(set) var hrvBaselineText = "Building baseline"
    @Published private(set) var restingHeartRateBaselineText = "Building baseline"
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

        sleepStageSegments = stages
        let stageTotals = Dictionary(grouping: stages, by: { $0.stage }).mapValues { $0.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } }
        sleepStageSummary = stageTotals.isEmpty
            ? "Sleep stages are not available in the latest Health samples."
            : stageTotals.keys.sorted().map { "\($0): \(Int(((stageTotals[$0] ?? 0) / 60).rounded())) min" }.joined(separator: "  ·  ")

        hrvText = results.0.map { "\(Int($0.rounded())) ms" } ?? "—"
        restingHeartRateText = results.1.map { "\(Int($0.rounded())) bpm" } ?? "—"

        hrvBaselineText = baselineDescription(samples: results.2, unit: "ms")
        restingHeartRateBaselineText = baselineDescription(samples: results.3, unit: "bpm")

        let hasRecovery = results.0 != nil || results.1 != nil
        let hasBaseline = results.2.count >= 7 && results.3.count >= 7
        recoveryText = hasBaseline ? "Baseline forming" : hasRecovery ? "Signals found" : "Awaiting data"
        recoveryMessage = hasRecovery
            ? "These are your latest available readings. LUMA will establish a personal baseline before presenting a recovery score."
            : "No recent HRV or resting-heart-rate samples were found. LUMA will not invent values when data is missing."

        insight = hasRecovery || sleepSession != nil
            ? "Your health signals are connected. LUMA is collecting a consistent history before calculating a meaningful energy estimate."
            : "LUMA is ready. Allow Apple Health access and wear your Apple Watch to begin building your personal picture."

        // Deliberately unavailable until the baseline and energy model are validated.
        bodyBattery = nil
        lastUpdatedText = "UPDATED \(Date.now.formatted(date: .omitted, time: .shortened).uppercased())"
    }

    private func averageSleepText(history: [SleepDaySummary], days: Int) -> String {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
        let values = history.filter { $0.date >= cutoff }.map(\\.asleepDuration)
        guard !values.isEmpty else { return "—" }
        let average = values.reduce(0, +) / Double(values.count)
        return "\\(durationText(average)) · \\(values.count) nights"
    }

    /// Builds daily totals from the union of asleep intervals. Overlapping records
    /// from multiple Health sources are merged before being split at midnight.
    private func sleepHistoryDays(days: Int) async -> [SleepDaySummary] {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [] }
        let windowStart = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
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
                let intervals = (samples as? [HKCategorySample] ?? [])
                    .filter { asleepValues.contains($0.value) && $0.endDate > $0.startDate }
                    .map { (start: max($0.startDate, windowStart), end: min($0.endDate, Date.now)) }
                    .filter { $0.end > $0.start }
                    .sorted { $0.start < $1.start }

                let calendar = Calendar.current
                var daily: [Date: TimeInterval] = [:]
                for interval in intervals {
                    var cursor = interval.start
                    while cursor < interval.end {
                        guard let dayInterval = calendar.dateInterval(of: .day, for: cursor) else { break }
                        let sliceEnd = min(interval.end, dayInterval.end)
                        daily[dayInterval.start, default: 0] += sliceEnd.timeIntervalSince(cursor)
                        cursor = sliceEnd
                    }
                }

                // Merge duplicates per day after splitting at midnight.
                let keys = daily.keys.sorted()
                var mergedDaily: [Date: TimeInterval] = [:]
                let groupedIntervals = Dictionary(grouping: intervals.flatMap { interval -> [(Date, Date, Date)] in
                    var cursor = interval.start
                    var slices: [(Date, Date, Date)] = []
                    while cursor < interval.end, let day = calendar.dateInterval(of: .day, for: cursor) {
                        let end = min(interval.end, day.end)
                        slices.append((day.start, cursor, end))
                        cursor = end
                    }
                    return slices
                }, by: { $0.0 })
                for (day, slices) in groupedIntervals {
                    let sorted = slices.sorted { $0.1 < $1.1 }
                    var total: TimeInterval = 0
                    var currentStart: Date?
                    var currentEnd: Date?
                    for slice in sorted {
                        if let end = currentEnd, slice.1 <= end {
                            currentEnd = max(end, slice.2)
                        } else {
                            if let start = currentStart, let end = currentEnd { total += end.timeIntervalSince(start) }
                            currentStart = slice.1
                            currentEnd = slice.2
                        }
                    }
                    if let start = currentStart, let end = currentEnd { total += end.timeIntervalSince(start) }
                    mergedDaily[day] = total
                }
                let output = mergedDaily.keys.sorted().map { SleepDaySummary(date: $0, asleepDuration: mergedDaily[$0] ?? 0) }
                continuation.resume(returning: output)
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
    private func dailyQuantityMedians(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, days: Int) async -> [Double] {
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

                let medians = grouped.values.compactMap { daySamples -> Double? in
                    let sorted = daySamples.map { $0.1 }.sorted()
                    guard !sorted.isEmpty else { return nil }
                    let middle = sorted.count / 2
                    if sorted.count.isMultiple(of: 2) {
                        return (sorted[middle - 1] + sorted[middle]) / 2
                    }
                    return sorted[middle]
                }
                continuation.resume(returning: medians.sorted())
            }
            store.execute(query)
        }
    }

    private func baselineDescription(samples: [Double], unit: String) -> String {
        guard samples.count >= 7 else {
            return "\(samples.count)/30 days recorded · building"
        }
        let dailyMedianMean = samples.reduce(0, +) / Double(samples.count)
        return "\(samples.count)/30 days · daily median avg \(Int(dailyMedianMean.rounded())) \(unit)"
    }

    private func latestQuantity(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return nil }
        let start = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        return await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 1, sortDescriptors: [sort]) { _, samples, _ in
                let value = (samples as? [HKQuantitySample])?.first?.quantity.doubleValue(for: unit)
                continuation.resume(returning: value)
            }
            store.execute(query)
        }
    }
}
