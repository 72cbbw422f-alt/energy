import Foundation
import Combine
import HealthKit

@MainActor
final class HealthStore: ObservableObject {
    @Published private(set) var bodyBattery: Int?
    @Published private(set) var sleepDurationText = "—"
    @Published private(set) var sleepStageSummary = "Sleep stages will appear when Health provides them."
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
        async let sleep = latestSleep()
        async let stages = latestSleepStages()
        async let hrv = latestQuantity(.heartRateVariabilitySDNN, unit: HKUnit.secondUnit(with: .milli))
        async let resting = latestQuantity(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()))
        async let hrvHistory = dailyQuantityMedians(.heartRateVariabilitySDNN, unit: HKUnit.secondUnit(with: .milli), days: 30)
        async let restingHistory = dailyQuantityMedians(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), days: 30)
        let results = await (sleep, stages, hrv, resting, hrvHistory, restingHistory)

        if let seconds = results.0 {
            let hours = Int(seconds) / 3600
            let minutes = (Int(seconds) % 3600) / 60
            sleepDurationText = "\(hours)h \(minutes)m"
            sleepMessage = "LUMA found \(sleepDurationText) of recorded asleep time in the last 36 hours. This is a raw total, not yet a classified overnight sleep session."
        } else {
            sleepDurationText = "—"
            sleepMessage = "No sleep samples were found in the latest 36 hours. Missing data is not treated as zero."
        }

        sleepStageSummary = results.1.isEmpty
            ? "Sleep stages are not available in the latest Health samples."
            : results.1.map { "\($0.key): \(Int(($0.value / 60).rounded())) min" }.joined(separator: "  ·  ")

        hrvText = results.2.map { "\(Int($0.rounded())) ms" } ?? "—"
        restingHeartRateText = results.3.map { "\(Int($0.rounded())) bpm" } ?? "—"

        hrvBaselineText = baselineDescription(samples: results.4, unit: "ms")
        restingHeartRateBaselineText = baselineDescription(samples: results.5, unit: "bpm")

        let hasRecovery = results.2 != nil || results.3 != nil
        let hasBaseline = results.4.count >= 7 && results.5.count >= 7
        recoveryText = hasBaseline ? "Baseline forming" : hasRecovery ? "Signals found" : "Awaiting data"
        recoveryMessage = hasRecovery
            ? "These are your latest available readings. LUMA will establish a personal baseline before presenting a recovery score."
            : "No recent HRV or resting-heart-rate samples were found. LUMA will not invent values when data is missing."

        insight = hasRecovery || results.0 != nil
            ? "Your health signals are connected. LUMA is collecting a consistent history before calculating a meaningful energy estimate."
            : "LUMA is ready. Allow Apple Health access and wear your Apple Watch to begin building your personal picture."

        // Deliberately unavailable until the baseline and energy model are validated.
        bodyBattery = nil
        lastUpdatedText = "UPDATED \(Date.now.formatted(date: .omitted, time: .shortened).uppercased())"
    }

    private func latestSleep() async -> TimeInterval? {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }
        let start = Calendar.current.date(byAdding: .hour, value: -36, to: .now) ?? .now
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let asleepValues: Set<Int> = [
                    HKCategoryValueSleepAnalysis.asleep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue
                ]
                // HealthKit can return overlapping sleep samples from multiple sources.
                // Merge asleep intervals before summing so the same minute is never counted twice.
                let intervals = (samples as? [HKCategorySample] ?? [])
                    .filter { asleepValues.contains($0.value) && $0.endDate > $0.startDate }
                    .map { (start: max($0.startDate, start), end: min($0.endDate, Date.now)) }
                    .filter { $0.end > $0.start }
                    .sorted { $0.start < $1.start }

                var mergedDuration: TimeInterval = 0
                var currentStart: Date?
                var currentEnd: Date?
                for interval in intervals {
                    if let end = currentEnd, interval.start <= end {
                        currentEnd = max(end, interval.end)
                    } else {
                        if let beginning = currentStart, let end = currentEnd {
                            mergedDuration += end.timeIntervalSince(beginning)
                        }
                        currentStart = interval.start
                        currentEnd = interval.end
                    }
                }
                if let beginning = currentStart, let end = currentEnd {
                    mergedDuration += end.timeIntervalSince(beginning)
                }
                continuation.resume(returning: mergedDuration > 0 ? mergedDuration : nil)
            }
            store.execute(query)
        }
    }


    private func latestSleepStages() async -> [String: TimeInterval] {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [:] }
        let start = Calendar.current.date(byAdding: .hour, value: -36, to: .now) ?? .now
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let stageNames: [Int: String] = [
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue: "Core",
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue: "Deep",
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue: "REM",
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue: "Unspecified"
                ]
                let grouped = Dictionary(grouping: (samples as? [HKCategorySample] ?? []).compactMap { sample -> (String, Date, Date)? in
                    guard let name = stageNames[sample.value], sample.endDate > sample.startDate else { return nil }
                    return (name, max(sample.startDate, start), min(sample.endDate, Date.now))
                }.filter { $0.2 > $0.1 }, by: { $0.0 })

                var totals: [String: TimeInterval] = [:]
                for (name, entries) in grouped {
                    let intervals = entries.map { (start: $0.1, end: $0.2) }.sorted { $0.start < $1.start }
                    var cursorStart: Date?
                    var cursorEnd: Date?
                    var total: TimeInterval = 0
                    for interval in intervals {
                        if let end = cursorEnd, interval.start <= end {
                            cursorEnd = max(end, interval.end)
                        } else {
                            if let first = cursorStart, let last = cursorEnd { total += last.timeIntervalSince(first) }
                            cursorStart = interval.start
                            cursorEnd = interval.end
                        }
                    }
                    if let first = cursorStart, let last = cursorEnd { total += last.timeIntervalSince(first) }
                    if total > 0 { totals[name] = total }
                }
                continuation.resume(returning: totals)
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
