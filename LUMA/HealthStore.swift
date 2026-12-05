import Foundation
import Combine
import HealthKit

@MainActor
final class HealthStore: ObservableObject {
    @Published private(set) var bodyBattery: Int?
    @Published private(set) var sleepDurationText = "—"
    @Published private(set) var hrvText = "—"
    @Published private(set) var restingHeartRateText = "—"
    @Published private(set) var recoveryText = "—"
    @Published private(set) var insight = "Connect Apple Health to begin building your personal picture of sleep, recovery and daily energy."
    @Published private(set) var sleepMessage = "Your sleep story will appear here when LUMA has access to your Apple Health sleep analysis."
    @Published private(set) var recoveryMessage = "Recovery insights will become more meaningful as LUMA learns your personal baseline."
    @Published private(set) var lastUpdatedText = "NO DATA YET"

    private let store = HKHealthStore()

    func requestAccessAndRefresh() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let readTypes: Set<HKObjectType> = [
            HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!,
            HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!,
            HKObjectType.quantityType(forIdentifier: .restingHeartRate)!,
            HKObjectType.quantityType(forIdentifier: .heartRate)!
        ]
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            await refresh()
        } catch {
            insight = "Health data access is not available yet. You can enable it later in Apple Health."
        }
    }

    func refresh() async {
        async let sleep = latestSleep()
        async let hrv = latestQuantity(.heartRateVariabilitySDNN, unit: HKUnit.secondUnit(with: .milli))
        async let resting = latestQuantity(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()))
        let results = await (sleep, hrv, resting)

        if let seconds = results.0 {
            let hours = Int(seconds) / 3600
            let minutes = (Int(seconds) % 3600) / 60
            sleepDurationText = "\(hours)h \(minutes)m"
            sleepMessage = "You logged \(sleepDurationText) of sleep. LUMA will build a more complete picture as more nights are recorded."
        }
        if let value = results.1 { hrvText = "\(Int(value.rounded())) ms" }
        if let value = results.2 { restingHeartRateText = "\(Int(value.rounded())) bpm" }

        let hasRecovery = results.1 != nil || results.2 != nil
        recoveryText = hasRecovery ? "Tracking" : "Awaiting data"
        if hasRecovery {
            recoveryMessage = "Your latest available readings are shown above. A personal recovery score will appear after enough consistent history has been collected."
        }
        // Do not fabricate a body-battery score before a validated personal-baseline model exists.
        bodyBattery = nil
        lastUpdatedText = "UPDATED \(Date.now.formatted(date: .omitted, time: .shortened).uppercased())"
    }

    private func latestSleep() async -> TimeInterval? {
        let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        let predicate = HKQuery.predicateForSamples(withStart: Calendar.current.date(byAdding: .day, value: -1, to: .now), end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let total = (samples as? [HKCategorySample] ?? [])
                    .filter { $0.value != HKCategoryValueSleepAnalysis.inBed.rawValue }
                    .reduce(0.0) { $0 + $1.endDate.timeIntervalSince($1.startDate) }
                continuation.resume(returning: total > 0 ? total : nil)
            }
            store.execute(query)
        }
    }

    private func latestQuantity(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: Calendar.current.date(byAdding: .day, value: -7, to: .now), end: .now)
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
