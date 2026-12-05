import Foundation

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
        return NormalizedRecoverySignal(
            signal: signal, latestValue: latest.value, latestDate: latest.date,
            personalMedian: center, robustScale: scale, normalizedDeviation: z,
            availability: .available
        )
    }
}
