import Foundation

@main
struct BodyBatteryModelChecks {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let anchor = date(2026, 1, 1, 12, calendar: calendar)

        let dailyMedianHistory = [
            RecoveryHistoryPoint(date: anchor, value: 100),
            RecoveryHistoryPoint(date: anchor.addingTimeInterval(3600), value: 200),
            RecoveryHistoryPoint(date: anchor.addingTimeInterval(86400), value: 50),
            RecoveryHistoryPoint(date: anchor.addingTimeInterval(3 * 86400), value: 900),
            RecoveryHistoryPoint(date: Date(timeIntervalSince1970: .nan), value: 700)
        ]
        let dailyMedians = DailyRecoveryAggregation.medians(
            from: dailyMedianHistory,
            startingAt: calendar.startOfDay(for: anchor),
            endingBefore: calendar.date(byAdding: .day, value: 3, to: anchor)!,
            now: calendar.date(byAdding: .day, value: 2, to: anchor)!,
            calendar: calendar
        )
        check(
            "Long-range recovery aggregation counts unique days and collapses duplicates to a median",
            dailyMedians.count == 2 && dailyMedians[0] == 150 && dailyMedians[1] == 50
        )

        let reversedDailyMedians = DailyRecoveryAggregation.medians(
            from: Array(dailyMedianHistory.reversed()),
            startingAt: calendar.startOfDay(for: anchor),
            endingBefore: calendar.date(byAdding: .day, value: 3, to: anchor)!,
            now: calendar.date(byAdding: .day, value: 2, to: anchor)!,
            calendar: calendar
        )
        check(
            "Long-range recovery aggregation is independent of HealthKit sample order",
            reversedDailyMedians == dailyMedians
        )

        let invalidDailyMedianHistory = dailyMedianHistory + [
            RecoveryHistoryPoint(date: anchor.addingTimeInterval(2 * 86400), value: 0),
            RecoveryHistoryPoint(date: anchor.addingTimeInterval(2 * 86400), value: -10),
            RecoveryHistoryPoint(date: anchor.addingTimeInterval(2 * 86400), value: .infinity)
        ]
        let invalidFilteredDailyMedians = DailyRecoveryAggregation.medians(
            from: invalidDailyMedianHistory,
            startingAt: calendar.startOfDay(for: anchor),
            endingBefore: calendar.date(byAdding: .day, value: 3, to: anchor)!,
            now: calendar.date(byAdding: .day, value: 2, to: anchor)!,
            calendar: calendar
        )
        check(
            "Long-range recovery aggregation rejects zero, negative and infinite values",
            invalidFilteredDailyMedians == dailyMedians
        )

        check(
            "Long-range recovery aggregation rejects an invalid time window",
            DailyRecoveryAggregation.medians(
                from: dailyMedianHistory,
                startingAt: Date(timeIntervalSince1970: .nan),
                endingBefore: anchor,
                now: calendar.date(byAdding: .day, value: 2, to: anchor)!,
                calendar: calendar
            ).isEmpty
        )

        let sixtyDayHistory = (0..<60).map { offset in
            RecoveryHistoryPoint(
                date: calendar.date(byAdding: .day, value: offset - 60, to: anchor)!,
                value: offset < 30 ? 100 : 120
            )
        } + [
            RecoveryHistoryPoint(date: anchor.addingTimeInterval(3600), value: 999)
        ]
        let earlierThirtyDays = DailyRecoveryAggregation.medians(
            from: sixtyDayHistory,
            startingAt: calendar.date(byAdding: .day, value: -60, to: anchor)!,
            endingBefore: calendar.date(byAdding: .day, value: -30, to: anchor)!,
            now: anchor.addingTimeInterval(12 * 3600),
            calendar: calendar
        )
        let recentThirtyDays = DailyRecoveryAggregation.medians(
            from: sixtyDayHistory,
            startingAt: calendar.date(byAdding: .day, value: -30, to: anchor)!,
            endingBefore: anchor,
            now: anchor.addingTimeInterval(12 * 3600),
            calendar: calendar
        )
        check(
            "Long-range comparison separates two complete 30-day windows",
            earlierThirtyDays.count == 30 &&
            recentThirtyDays.count == 30 &&
            earlierThirtyDays.allSatisfy { $0 == 100 } &&
            recentThirtyDays.allSatisfy { $0 == 120 }
        )

        check(
            "Even-sized median does not overflow for large finite values",
            MedianStatistics.median(of: [Double.greatestFiniteMagnitude, Double.greatestFiniteMagnitude]) == Double.greatestFiniteMagnitude
        )

        check(
            "Sleep clock median treats times across midnight as adjacent",
            SleepClockAggregation.typicalMinuteOfDay(from: [23 * 60 + 50, 10]) == 0
        )
        check(
            "Sleep clock median handles a three-night midnight crossing",
            SleepClockAggregation.typicalMinuteOfDay(from: [23 * 60 + 40, 5, 15]) == 5
        )
        check(
            "Sleep clock aggregation ignores invalid minute values",
            SleepClockAggregation.typicalMinuteOfDay(from: [-1, 25 * 60, 7 * 60 + 30]) == 7 * 60 + 30
        )
        check(
            "Sleep clock aggregation returns nil without valid times",
            SleepClockAggregation.typicalMinuteOfDay(from: [-1, 24 * 60]) == nil
        )
        check(
            "Sleep clock variability treats midnight crossings as adjacent",
            SleepClockAggregation.medianAbsoluteDeviationMinutes(from: [23 * 60 + 50, 0, 10]) == 10
        )
        check(
            "Sleep clock median treats observations around noon as adjacent",
            SleepClockAggregation.typicalMinuteOfDay(from: [11 * 60 + 50, 12 * 60, 12 * 60 + 10]) == 12 * 60
        )
        check(
            "Sleep clock variability treats noon crossings as adjacent",
            SleepClockAggregation.medianAbsoluteDeviationMinutes(from: [11 * 60 + 50, 12 * 60, 12 * 60 + 10]) == 10
        )
        check(
            "Sleep clock variability rejects fewer than three nights",
            SleepClockAggregation.medianAbsoluteDeviationMinutes(from: [23 * 60 + 50, 10]) == nil
        )
        check(
            "Sleep clock variability ignores invalid clock values",
            SleepClockAggregation.medianAbsoluteDeviationMinutes(from: [-1, 25 * 60, 7 * 60, 7 * 60 + 10, 7 * 60 + 20]) == 10
        )

        let midnightClockSamples = [23 * 60 + 50, 0, 10, 6 * 60]
        check(
            "Sleep clock variability remains robust to one unusually shifted night",
            SleepClockAggregation.medianAbsoluteDeviationMinutes(from: midnightClockSamples) == 10
        )
        check(
            "Sleep clock aggregation is independent of sample order",
            SleepClockAggregation.typicalMinuteOfDay(from: midnightClockSamples) ==
                SleepClockAggregation.typicalMinuteOfDay(from: midnightClockSamples.reversed().map { $0 }) &&
            SleepClockAggregation.medianAbsoluteDeviationMinutes(from: midnightClockSamples) ==
                SleepClockAggregation.medianAbsoluteDeviationMinutes(from: midnightClockSamples.reversed().map { $0 })
        )


        let overflowingPrincipalSession = [[
            SleepInterval(
                start: Date(timeIntervalSince1970: -Double.greatestFiniteMagnitude),
                end: Date(timeIntervalSince1970: Double.greatestFiniteMagnitude)
            )
        ]]
        check(
            "Principal sleep selection rejects an overflowing session duration",
            SleepSessionSelection.representativeSessionsPerWakeDate(
                from: overflowingPrincipalSession, calendar: calendar
            ).isEmpty
        )


        let exactMergeGapSessions = SleepIntervalProcessing.sessions(
            from: [
                SleepInterval(start: anchor, end: anchor.addingTimeInterval(2 * 3600)),
                SleepInterval(
                    start: anchor.addingTimeInterval(3.5 * 3600),
                    end: anchor.addingTimeInterval(5.5 * 3600)
                )
            ],
            maximumGap: 90 * 60
        )
        check(
            "Sleep intervals separated by exactly 90 minutes remain one session",
            exactMergeGapSessions.count == 1 && exactMergeGapSessions[0].count == 2
        )
        let beyondMergeGapSessions = SleepIntervalProcessing.sessions(
            from: [
                SleepInterval(start: anchor, end: anchor.addingTimeInterval(2 * 3600)),
                SleepInterval(
                    start: anchor.addingTimeInterval(3.5 * 3600 + 1),
                    end: anchor.addingTimeInterval(5.5 * 3600)
                )
            ],
            maximumGap: 90 * 60
        )
        check(
            "Sleep intervals separated by more than 90 minutes split into sessions",
            beyondMergeGapSessions.count == 2
        )
        let shortNap = [[
            SleepInterval(start: anchor, end: anchor.addingTimeInterval(2 * 3600))
        ]]
        check(
            "A two-hour nap is not selected as principal sleep",
            SleepSessionSelection.latestMainSession(from: shortNap) == nil &&
            SleepSessionSelection.representativeSessionsPerWakeDate(
                from: shortNap, calendar: calendar
            ).isEmpty
        )
        check(
            "A two-hour nap remains available to general sleep history",
            SleepHistoryAggregation.totals(
                for: shortNap, calendar: calendar,
                firstVisibleDay: calendar.startOfDay(for: anchor)
            ).count == 1
        )

        let malformedWakeDate = [[
            SleepInterval(
                start: anchor,
                end: Date(timeIntervalSince1970: .nan)
            )
        ]]
        check(
            "General sleep history rejects non-finite wake dates before calendar grouping",
            SleepHistoryAggregation.totals(
                for: malformedWakeDate, calendar: calendar, firstVisibleDay: anchor
            ).isEmpty
        )
        let malformedBoundarySession = [[
            SleepInterval(
                start: Date(timeIntervalSince1970: .nan),
                end: anchor.addingTimeInterval(4 * 3600)
            )
        ]]
        check(
            "Latest principal sleep rejects a non-finite session boundary",
            SleepSessionSelection.latestMainSession(
                from: malformedBoundarySession, minimumAsleepDuration: 0
            ) == nil
        )

        let latestDate = calendar.date(byAdding: .day, value: 14, to: anchor)!
        let now = latestDate.addingTimeInterval(60 * 60)
        let history = (0..<14).map { day in
            RecoveryHistoryPoint(
                date: calendar.date(byAdding: .day, value: day, to: anchor)!,
                value: 50 + Double(day)
            )
        }
        let latest = LatestQuantityReading(value: 58, date: latestDate)

        let validReadingSelection = BodyBatteryModelV1.latestValidMeasurement(
            from: [
                LatestQuantityReading(value: 55, date: latestDate.addingTimeInterval(-3600)),
                LatestQuantityReading(value: .nan, date: latestDate),
                LatestQuantityReading(value: 0, date: latestDate.addingTimeInterval(1800)),
                LatestQuantityReading(value: 999, date: now.addingTimeInterval(60))
            ],
            now: now
        )
        check(
            "Latest valid measurement skips invalid and future-dated newer records",
            validReadingSelection?.value == 55 &&
            validReadingSelection?.date == latestDate.addingTimeInterval(-3600)
        )
        check(
            "Latest valid measurement returns nil when the reference clock is invalid",
            BodyBatteryModelV1.latestValidMeasurement(
                from: [latest], now: Date(timeIntervalSince1970: .nan)
            ) == nil
        )

        check(
            "14 completed days produce a normalized signal",
            BodyBatteryModelV1.normalize(
                signal: .hrvSDNN, history: history, latest: latest,
                now: now, calendar: calendar
            ).availability == .available
        )

        let thirteenDays = Array(history.prefix(13))
        let shortHistory = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: thirteenDays, latest: latest,
            now: now, calendar: calendar
        )
        check(
            "13 completed days remain insufficient",
            shortHistory.availability == .insufficientHistory(requiredDays: 14, actualDays: 13)
        )

        check(
            "Personal-baseline presentation uses the same 14-day threshold as normalization",
            !BodyBatteryModelV1.hasSufficientHistory(completedDays: 13) &&
            BodyBatteryModelV1.hasSufficientHistory(completedDays: 14)
        )

        let olderThanWindow = (0..<14).map { day in
            RecoveryHistoryPoint(
                date: calendar.date(byAdding: .day, value: day - 50, to: latestDate)!,
                value: 50 + Double(day)
            )
        }
        let windowLimited = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: olderThanWindow, latest: latest,
            now: now, calendar: calendar
        )
        check(
            "History older than the rolling 30-day window cannot satisfy coverage",
            windowLimited.availability == .insufficientHistory(requiredDays: 14, actualDays: 0)
        )

        let duplicateHeavy = thirteenDays + (0..<20).map { _ in
            RecoveryHistoryPoint(date: thirteenDays[0].date, value: 500)
        }
        let duplicateResult = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: duplicateHeavy, latest: latest,
            now: now, calendar: calendar
        )
        check(
            "Repeated records on one day do not inflate history coverage",
            duplicateResult.availability == .insufficientHistory(requiredDays: 14, actualDays: 13)
        )

        let sameDayContamination = history + [
            RecoveryHistoryPoint(date: latestDate.addingTimeInterval(30 * 60), value: 900)
        ]
        let clean = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: history, latest: latest,
            now: now, calendar: calendar
        )
        let contaminated = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: sameDayContamination, latest: latest,
            now: now, calendar: calendar
        )
        check(
            "Latest calendar day cannot leak into its own reference",
            clean.personalMedian == contaminated.personalMedian &&
            clean.robustScale == contaminated.robustScale
        )

        var outlierHistory = (0..<14).map { day in
            RecoveryHistoryPoint(
                date: calendar.date(byAdding: .day, value: day, to: anchor)!,
                value: 50 + Double(day)
            )
        }
        outlierHistory[0] = RecoveryHistoryPoint(date: outlierHistory[0].date, value: 10_000)
        let outlierResult = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: outlierHistory, latest: latest,
            now: now, calendar: calendar
        )
        check(
            "Median reference remains robust to one extreme historical day",
            outlierResult.availability == .available && outlierResult.personalMedian < 100
        )

        let staleLatest = LatestQuantityReading(
            value: 58, date: now.addingTimeInterval(-BodyBatteryModelV1.maximumMeasurementAge - 1)
        )
        let staleResult = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: history, latest: staleLatest,
            now: now, calendar: calendar
        )
        if case .staleMeasurement = staleResult.availability {
            check("Measurements older than 48 hours are marked stale", true)
        } else {
            check("Measurements older than 48 hours are marked stale", false)
        }

        let futureLatest = LatestQuantityReading(value: 58, date: now.addingTimeInterval(60))
        let futureResult = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: history, latest: futureLatest,
            now: now, calendar: calendar
        )
        check("Future-dated latest measurements are rejected", futureResult.availability == .invalidMeasurement)

        let nonFiniteNowResult = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: history, latest: latest,
            now: Date(timeIntervalSince1970: .nan), calendar: calendar
        )
        check(
            "A non-finite reference time cannot produce a normalized signal",
            nonFiniteNowResult.availability == .invalidMeasurement
        )

        let nonFiniteHistory = history + [
            RecoveryHistoryPoint(date: Date(timeIntervalSince1970: .nan), value: 99_999)
        ]
        let nonFiniteHistoryResult = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: nonFiniteHistory, latest: latest,
            now: now, calendar: calendar
        )
        check(
            "A non-finite historical timestamp cannot alter the personal baseline",
            nonFiniteHistoryResult.personalMedian == clean.personalMedian &&
            nonFiniteHistoryResult.robustScale == clean.robustScale
        )

        let flatHistory = history.map {
            RecoveryHistoryPoint(date: $0.date, value: 60)
        }
        let flatResult = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN, history: flatHistory, latest: latest,
            now: now, calendar: calendar
        )
        check("Flat personal history does not divide by zero", flatResult.availability == .invalidMeasurement)

        let lowMagnitudeHistory = (0..<14).map { day in
            RecoveryHistoryPoint(
                date: calendar.date(byAdding: .day, value: day, to: anchor)!,
                value: 0.001 + Double(day) * 0.000001
            )
        }
        let overflowingDeviation = BodyBatteryModelV1.normalize(
            signal: .hrvSDNN,
            history: lowMagnitudeHistory,
            latest: LatestQuantityReading(value: Double.greatestFiniteMagnitude, date: latestDate),
            now: now,
            calendar: calendar
        )
        check(
            "A finite input that overflows its normalized deviation is rejected",
            overflowingDeviation.availability == .invalidMeasurement &&
            overflowingDeviation.normalizedDeviation == nil
        )

        let independent = BodyBatteryModelV1.assess(
            hrvHistory: history,
            hrvLatest: latest,
            restingHeartRateHistory: [],
            restingHeartRateLatest: nil,
            now: now,
            calendar: calendar
        )
        check(
            "Available HRV remains usable when resting heart rate is missing",
            independent.hrv.availability == .available &&
            independent.restingHeartRate.availability == .missingMeasurement &&
            independent.availableSignalCount == 1 &&
            !independent.hasBothRecoverySignals
        )
        check(
            "Signal coverage is reported independently",
            independent.hrv.completedHistoryDays == 14 &&
            independent.restingHeartRate.completedHistoryDays == 0
        )

        let invalidTimestampCoverage = BodyBatteryModelV1.assess(
            hrvHistory: history + [
                RecoveryHistoryPoint(date: Date(timeIntervalSince1970: .nan), value: 900_000)
            ],
            hrvLatest: latest,
            restingHeartRateHistory: [],
            restingHeartRateLatest: nil,
            now: now,
            calendar: calendar
        )
        check(
            "Non-finite history timestamps cannot inflate completed-day coverage",
            invalidTimestampCoverage.hrv.completedHistoryDays == 14
        )
        check(
            "A single available signal is described without inventing a comparison",
            independent.signalRelationship == .hrvOnly
        )

        let opposing = BodyBatteryModelV1.assess(
            hrvHistory: history,
            hrvLatest: LatestQuantityReading(value: 58, date: latestDate),
            restingHeartRateHistory: history,
            restingHeartRateLatest: LatestQuantityReading(value: 52, date: latestDate),
            now: now,
            calendar: calendar
        )
        check(
            "Opposing normalized directions are explicitly identified",
            opposing.signalRelationship == .opposingDirections
        )
        check(
            "Opposing signals receive a neutral user-facing explanation",
            opposing.relationshipSummary == "HRV och vilopuls avviker åt olika håll jämfört med sina personliga medianer."
        )
        check(
            "One-signal relationship summary explains missing resting heart-rate history",
            independent.relationshipSummary == "HRV kan jämföras med din personliga median. Vilopuls saknar tillräckligt underlag."
        )
        let restingOnly = BodyBatteryModelV1.assess(
            hrvHistory: [],
            hrvLatest: nil,
            restingHeartRateHistory: history,
            restingHeartRateLatest: latest,
            now: now,
            calendar: calendar
        )
        check(
            "Resting-heart-rate-only relationship summary does not imply an HRV comparison",
            restingOnly.relationshipSummary == "Vilopuls kan jämföras med din personliga median. HRV saknar tillräckligt underlag."
        )
        let noComparableSignals = BodyBatteryModelV1.assess(
            hrvHistory: [], hrvLatest: nil,
            restingHeartRateHistory: [], restingHeartRateLatest: nil,
            now: now, calendar: calendar
        )
        check(
            "Missing signals produce an explicit no-comparison summary",
            noComparableSignals.relationshipSummary == "Det finns ännu inte tillräckligt med jämförbara personliga mätvärden."
        )
        let oneAtMedian = BodyBatteryModelV1.assess(
            hrvHistory: history,
            hrvLatest: LatestQuantityReading(value: 56.5, date: latestDate),
            restingHeartRateHistory: history,
            restingHeartRateLatest: LatestQuantityReading(value: 52, date: latestDate),
            now: now,
            calendar: calendar
        )
        check(
            "A signal at its personal median is described without directional bias",
            oneAtMedian.signalRelationship == .oneAtPersonalMedian &&
            oneAtMedian.relationshipSummary == "En signal ligger vid sin personliga median medan den andra avviker."
        )

        let bothAbove = BodyBatteryModelV1.assess(
            hrvHistory: history,
            hrvLatest: LatestQuantityReading(value: 58, date: latestDate),
            restingHeartRateHistory: history,
            restingHeartRateLatest: LatestQuantityReading(value: 58, date: latestDate),
            now: now,
            calendar: calendar
        )
        check(
            "Matching positive deviations are described neutrally",
            bothAbove.signalRelationship == .bothAbovePersonalMedian
        )

        let bothBelow = BodyBatteryModelV1.assess(
            hrvHistory: history,
            hrvLatest: LatestQuantityReading(value: 52, date: latestDate),
            restingHeartRateHistory: history,
            restingHeartRateLatest: LatestQuantityReading(value: 52, date: latestDate),
            now: now,
            calendar: calendar
        )
        check(
            "Matching negative deviations are described neutrally",
            bothBelow.signalRelationship == .bothBelowPersonalMedian
        )

        let risingTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: history,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Two-week trend detects a higher recent median",
            risingTrend.direction == .increased &&
            risingTrend.earlierDays == 7 && risingTrend.recentDays == 7 &&
            (risingTrend.change ?? 0) > 0
        )

        let shuffledTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: Array(history.reversed()),
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Two-week trend is independent of HealthKit sample order",
            shuffledTrend.direction == risingTrend.direction &&
            shuffledTrend.earlierDays == risingTrend.earlierDays &&
            shuffledTrend.recentDays == risingTrend.recentDays &&
            shuffledTrend.earlierMedian == risingTrend.earlierMedian &&
            shuffledTrend.recentMedian == risingTrend.recentMedian &&
            shuffledTrend.change == risingTrend.change
        )

        let trendWithInvalidValues = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN,
            history: history + [
                RecoveryHistoryPoint(date: history[0].date, value: 0),
                RecoveryHistoryPoint(date: history[1].date, value: -1),
                RecoveryHistoryPoint(date: history[2].date, value: .infinity),
                RecoveryHistoryPoint(date: Date(timeIntervalSince1970: .nan), value: 999_999)
            ],
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Zero, negative and non-finite samples cannot distort two-week trends",
            trendWithInvalidValues.direction == risingTrend.direction &&
            trendWithInvalidValues.earlierDays == risingTrend.earlierDays &&
            trendWithInvalidValues.recentDays == risingTrend.recentDays &&
            trendWithInvalidValues.change == risingTrend.change
        )

        let futureReferenceTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: history,
            through: now.addingTimeInterval(24 * 3600),
            now: now, calendar: calendar
        )
        check(
            "Trend analysis rejects a future reference date",
            futureReferenceTrend.direction == .insufficientCoverage &&
            futureReferenceTrend.change == nil
        )

        let trendWithDuplicateAndIncompleteDay = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN,
            history: history + [
                RecoveryHistoryPoint(date: history[0].date, value: history[0].value),
                RecoveryHistoryPoint(date: latestDate, value: 1_000_000),
                RecoveryHistoryPoint(date: now.addingTimeInterval(60), value: 1_000_000)
            ],
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Duplicate samples and incomplete/future days cannot distort trend coverage",
            trendWithDuplicateAndIncompleteDay.direction == risingTrend.direction &&
            trendWithDuplicateAndIncompleteDay.earlierDays == 7 &&
            trendWithDuplicateAndIncompleteDay.recentDays == 7 &&
            trendWithDuplicateAndIncompleteDay.change == risingTrend.change
        )

        let flatTrendHistory = history.map {
            RecoveryHistoryPoint(date: $0.date, value: 60)
        }
        let flatTrend = BodyBatteryModelV1.assessTrend(
            signal: .restingHeartRate, history: flatTrendHistory,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Equal period medians produce an unchanged trend",
            flatTrend.direction == .unchanged && flatTrend.change == 0
        )

        let sparseTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: Array(history.prefix(3)),
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Trend is withheld when a period has fewer than four days",
            sparseTrend.direction == .insufficientCoverage &&
            sparseTrend.change == nil
        )

        let threeRecentDays = history.filter {
            $0.date < calendar.date(byAdding: .day, value: 10, to: anchor)!
        }
        let oneSidedTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: threeRecentDays,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Strong earlier coverage cannot compensate for only three recent days",
            oneSidedTrend.direction == .insufficientCoverage &&
            oneSidedTrend.earlierDays == 7 &&
            oneSidedTrend.recentDays == 3 &&
            oneSidedTrend.change == nil
        )

        let fourPerWindow = history.enumerated().compactMap { index, point in
            index % 7 < 4 ? point : nil
        }
        let minimumCoverageTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: fourPerWindow,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Exactly four observed days in each seven-day window are sufficient",
            minimumCoverageTrend.direction == .increased &&
            minimumCoverageTrend.earlierDays == 4 &&
            minimumCoverageTrend.recentDays == 4
        )

        let invalidReferenceTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: history,
            through: Date(timeIntervalSince1970: .nan),
            now: now, calendar: calendar
        )
        check(
            "A non-finite trend reference time returns insufficient coverage",
            invalidReferenceTrend.direction == .insufficientCoverage &&
            invalidReferenceTrend.change == nil
        )

        // Calendar-day trend windows must remain seven local dates each
        // when the reference period crosses the spring daylight-saving change.
        var stockholmTrendCalendar = Calendar(identifier: .gregorian)
        stockholmTrendCalendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let springTrendReference = date(2026, 4, 5, 12, calendar: stockholmTrendCalendar)
        let springTrendHistory = (-14..<0).map { offset in
            RecoveryHistoryPoint(
                date: stockholmTrendCalendar.date(
                    byAdding: .day, value: offset, to: springTrendReference
                )!,
                value: offset < -7 ? 50 : 60
            )
        }
        let springTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: springTrendHistory,
            through: springTrendReference, now: springTrendReference,
            calendar: stockholmTrendCalendar
        )
        check(
            "Seven-day trend windows preserve local calendar coverage across spring daylight-saving time",
            springTrend.direction == .increased &&
            springTrend.earlierDays == 7 &&
            springTrend.recentDays == 7 &&
            springTrend.change == 10
        )

        // The autumn clock change repeats one local hour; trend windows
        // must still count seven distinct local calendar dates on each side.
        let autumnTrendReference = date(2026, 11, 1, 12, calendar: stockholmTrendCalendar)
        let autumnTrendHistory = (-14..<0).map { offset in
            RecoveryHistoryPoint(
                date: stockholmTrendCalendar.date(
                    byAdding: .day, value: offset, to: autumnTrendReference
                )!,
                value: offset < -7 ? 80 : 70
            )
        }
        let autumnTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: autumnTrendHistory,
            through: autumnTrendReference, now: autumnTrendReference,
            calendar: stockholmTrendCalendar
        )
        check(
            "Seven-day trend windows preserve local calendar coverage across autumn daylight-saving time",
            autumnTrend.direction == .decreased &&
            autumnTrend.earlierDays == 7 &&
            autumnTrend.recentDays == 7 &&
            autumnTrend.change == -10
        )

        let stageWindow = SleepInterval(start: anchor, end: anchor.addingTimeInterval(8 * 3600))
        let stageRecords = [
            SleepStageRecord(stage: "Core", start: anchor, end: anchor.addingTimeInterval(4 * 3600), sourceIdentifier: "overlap-heavy"),
            SleepStageRecord(stage: "REM", start: anchor, end: anchor.addingTimeInterval(4 * 3600), sourceIdentifier: "overlap-heavy"),
            SleepStageRecord(stage: "Core", start: anchor, end: anchor.addingTimeInterval(3 * 3600), sourceIdentifier: "complete"),
            SleepStageRecord(stage: "Deep", start: anchor.addingTimeInterval(3 * 3600), end: anchor.addingTimeInterval(5 * 3600), sourceIdentifier: "complete"),
            SleepStageRecord(stage: "REM", start: anchor.addingTimeInterval(5 * 3600), end: anchor.addingTimeInterval(7 * 3600), sourceIdentifier: "complete"),
            SleepStageRecord(stage: "Unspecified", start: anchor.addingTimeInterval(7 * 3600), end: anchor.addingTimeInterval(8 * 3600), sourceIdentifier: "complete")
        ]
        let selectedStages = SleepStageSourceSelection.resolve(stageRecords, within: stageWindow)
        let tiedStageSources = [
            SleepStageRecord(
                stage: "REM", start: stageWindow.start, end: stageWindow.end,
                sourceIdentifier: "zeta-source"
            ),
            SleepStageRecord(
                stage: "Core", start: stageWindow.start, end: stageWindow.end,
                sourceIdentifier: "alpha-source"
            )
        ]
        let tiedStageSelection = SleepStageSourceSelection.resolve(
            tiedStageSources, within: stageWindow
        )
        let reversedTiedStageSelection = SleepStageSourceSelection.resolve(
            Array(tiedStageSources.reversed()), within: stageWindow
        )
        check(
            "Equal sleep-stage source coverage uses a stable source tie-break independent of input order",
            tiedStageSelection.count == 1 &&
            tiedStageSelection[0].stage == "Core" &&
            tiedStageSelection[0].start == stageWindow.start &&
            tiedStageSelection[0].end == stageWindow.end &&
            reversedTiedStageSelection.count == tiedStageSelection.count &&
            reversedTiedStageSelection.first?.stage == tiedStageSelection.first?.stage &&
            reversedTiedStageSelection.first?.start == tiedStageSelection.first?.start &&
            reversedTiedStageSelection.first?.end == tiedStageSelection.first?.end
        )
        check(
            "A non-finite sleep-stage analysis window is rejected",
            SleepStageSourceSelection.resolve(
                stageRecords,
                within: SleepInterval(start: Date(timeIntervalSince1970: .nan), end: stageWindow.end)
            ).isEmpty
        )
        check(
            "Sleep-stage source selection uses union coverage rather than duplicated overlap duration",
            selectedStages.count == 4 &&
            selectedStages.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } == 8 * 3600 &&
            selectedStages.map(\.stage) == ["Core", "Deep", "REM", "Unspecified"]
        )


        let extremeStageWindow = SleepInterval(
            start: Date(timeIntervalSince1970: -1.0e308),
            end: Date(timeIntervalSince1970: 1.0e308)
        )
        let extremeStageRecords = [
            SleepStageRecord(
                stage: "Unspecified",
                start: extremeStageWindow.start,
                end: extremeStageWindow.end,
                sourceIdentifier: "overflow-source"
            ),
            SleepStageRecord(
                stage: "Core",
                start: anchor,
                end: anchor.addingTimeInterval(3600),
                sourceIdentifier: "finite-source"
            )
        ]
        let extremeCoverageSelection = SleepStageSourceSelection.resolve(
            extremeStageRecords, within: extremeStageWindow
        )
        check(
            "Overflowing sleep-stage coverage cannot outrank finite valid coverage",
            extremeCoverageSelection.count == 1 &&
            extremeCoverageSelection.first?.stage == "Core"
        )

        let clippedStageWindow = SleepInterval(
            start: anchor.addingTimeInterval(2 * 3600),
            end: anchor.addingTimeInterval(6 * 3600)
        )
        let clippedStageRecords = [
            SleepStageRecord(
                stage: "Core", start: anchor, end: anchor.addingTimeInterval(3 * 3600),
                sourceIdentifier: "clip-source"
            ),
            SleepStageRecord(
                stage: "Deep", start: anchor.addingTimeInterval(3 * 3600),
                end: anchor.addingTimeInterval(7 * 3600), sourceIdentifier: "clip-source"
            ),
            SleepStageRecord(
                stage: "REM", start: anchor.addingTimeInterval(7 * 3600),
                end: anchor.addingTimeInterval(8 * 3600), sourceIdentifier: "clip-source"
            )
        ]
        let clippedStages = SleepStageSourceSelection.resolve(
            clippedStageRecords, within: clippedStageWindow
        )
        check(
            "Sleep-stage intervals are clipped to the selected sleep-session window",
            clippedStages.count == 2 &&
            clippedStages.first?.start == clippedStageWindow.start &&
            clippedStages.last?.end == clippedStageWindow.end
        )
        check(
            "Resolved sleep stages never overlap and remain inside the session window",
            clippedStages.allSatisfy {
                $0.start >= clippedStageWindow.start && $0.end <= clippedStageWindow.end &&
                $0.end > $0.start
            } &&
            zip(clippedStages, clippedStages.dropFirst()).allSatisfy { pair in
                pair.0.end <= pair.1.start
            }
        )

        let overlapAnchor = anchor.addingTimeInterval(20 * 3600)
        let overlappingStageRecords = [
            SleepStageRecord(stage: "REM", start: overlapAnchor, end: overlapAnchor.addingTimeInterval(2 * 3600), sourceIdentifier: "single-source"),
            SleepStageRecord(stage: "Core", start: overlapAnchor, end: overlapAnchor.addingTimeInterval(3 * 3600), sourceIdentifier: "single-source"),
            SleepStageRecord(stage: "Deep", start: overlapAnchor.addingTimeInterval(2 * 3600), end: overlapAnchor.addingTimeInterval(4 * 3600), sourceIdentifier: "single-source")
        ]
        let overlapResolved = SleepStageSourceSelection.resolve(
            overlappingStageRecords,
            within: SleepInterval(start: overlapAnchor, end: overlapAnchor.addingTimeInterval(4 * 3600))
        )
        check(
            "Overlapping stage records resolve to a deterministic non-overlapping timeline",
            overlapResolved.count == 2 &&
            overlapResolved[0].stage == "Core" &&
            overlapResolved[0].start == overlapAnchor &&
            overlapResolved[0].end == overlapAnchor.addingTimeInterval(3 * 3600) &&
            overlapResolved[1].stage == "Deep" &&
            overlapResolved[1].start == overlapAnchor.addingTimeInterval(3 * 3600) &&
            overlapResolved[1].end == overlapAnchor.addingTimeInterval(4 * 3600)
        )

        let reversedOverlapResolved = SleepStageSourceSelection.resolve(
            Array(overlappingStageRecords.reversed()),
            within: SleepInterval(start: overlapAnchor, end: overlapAnchor.addingTimeInterval(4 * 3600))
        )
        check(
            "Sleep-stage resolution is independent of HealthKit sample input order",
            reversedOverlapResolved.map(\.stage) == overlapResolved.map(\.stage) &&
            reversedOverlapResolved.map(\.start) == overlapResolved.map(\.start) &&
            reversedOverlapResolved.map(\.end) == overlapResolved.map(\.end)
        )

        let inBedAnchor = date(2026, 1, 1, 22, calendar: calendar)
        let inBedUnion = SleepDurationAggregation.unionDuration(of: [
            SleepInterval(start: inBedAnchor, end: inBedAnchor.addingTimeInterval(4 * 3600)),
            SleepInterval(start: inBedAnchor.addingTimeInterval(2 * 3600), end: inBedAnchor.addingTimeInterval(5 * 3600)),
            SleepInterval(start: inBedAnchor.addingTimeInterval(5 * 3600), end: inBedAnchor.addingTimeInterval(6 * 3600)),
            SleepInterval(start: Date(timeIntervalSince1970: .nan), end: inBedAnchor.addingTimeInterval(8 * 3600))
        ])
        check(
            "Overlapping and contiguous in-bed intervals count their union once",
            inBedUnion == 6 * 3600
        )
        check(
            "In-bed union rejects an overflowing total",
            SleepDurationAggregation.unionDuration(of: [
                SleepInterval(start: Date(timeIntervalSince1970: -1.2e308), end: Date(timeIntervalSince1970: 0)),
                SleepInterval(start: Date(timeIntervalSince1970: 1), end: Date(timeIntervalSince1970: 1.2e308))
            ]) == nil
        )

        let overflowingInterval = SleepInterval(
            start: Date(timeIntervalSince1970: -1.0e308),
            end: Date(timeIntervalSince1970: 1.0e308)
        )
        check(
            "Sleep duration aggregation rejects an overflowing interval duration",
            SleepDurationAggregation.sumPositiveFiniteIntervals([overflowingInterval]) == nil &&
            SleepSessionSelection.latestMainSession(
                from: [[overflowingInterval]], minimumAsleepDuration: 0
            ) == nil
        )

        let overflowingSession = [
            SleepInterval(start: Date(timeIntervalSince1970: -1.2e308), end: Date(timeIntervalSince1970: 0)),
            SleepInterval(start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 1.2e308))
        ]
        check(
            "Sleep duration aggregation rejects an overflowing sum of finite intervals",
            SleepDurationAggregation.sumPositiveFiniteIntervals(overflowingSession) == nil &&
            SleepSessionSelection.latestMainSession(
                from: [overflowingSession], minimumAsleepDuration: 0
            ) == nil
        )

        let sleepIntervals = [
            SleepInterval(start: anchor, end: anchor.addingTimeInterval(4 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(2 * 3600), end: anchor.addingTimeInterval(6 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(6 * 3600), end: anchor.addingTimeInterval(7 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(12 * 3600), end: anchor.addingTimeInterval(13 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(13 * 3600), end: anchor.addingTimeInterval(14 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(15 * 3600), end: anchor.addingTimeInterval(15 * 3600))
        ]
        let processedSleep = SleepIntervalProcessing.sessions(from: sleepIntervals)
        check(
            "A non-finite sleep-session merge gap is rejected",
            SleepIntervalProcessing.sessions(from: sleepIntervals, maximumGap: .nan).isEmpty
        )
        check(
            "A negative sleep-session merge gap is rejected",
            SleepIntervalProcessing.sessions(from: sleepIntervals, maximumGap: -1).isEmpty
        )
        let duplicateSourceIntervals = [
            SleepInterval(start: anchor, end: anchor.addingTimeInterval(4 * 3600)),
            SleepInterval(start: anchor, end: anchor.addingTimeInterval(4 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(60 * 60), end: anchor.addingTimeInterval(3 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(3 * 3600), end: anchor.addingTimeInterval(5 * 3600))
        ]
        let deduplicatedSources = SleepIntervalProcessing.sessions(from: duplicateSourceIntervals)
        let deduplicatedDuration = deduplicatedSources.flatMap { $0 }.reduce(0.0) {
            $0 + $1.end.timeIntervalSince($1.start)
        }
        check(
            "Duplicate and nested samples from multiple sources do not inflate asleep duration",
            deduplicatedSources.count == 1 &&
            deduplicatedSources[0].count == 1 &&
            deduplicatedDuration == 5 * 3600
        )
        let reversedDeduplicatedSources = SleepIntervalProcessing.sessions(from: Array(duplicateSourceIntervals.reversed()))
        let reversedDeduplicatedDuration = reversedDeduplicatedSources.flatMap { $0 }.reduce(0.0) {
            $0 + $1.end.timeIntervalSince($1.start)
        }
        check(
            "Cross-source sleep de-duplication is independent of sample order",
            reversedDeduplicatedDuration == deduplicatedDuration &&
            reversedDeduplicatedSources.count == deduplicatedSources.count
        )

        let sleepCutoff = anchor.addingTimeInterval(8 * 3600)
        let completeAndOngoing = [
            SleepInterval(start: anchor, end: anchor.addingTimeInterval(7 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(7 * 3600), end: anchor.addingTimeInterval(9 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(9 * 3600), end: anchor.addingTimeInterval(10 * 3600))
        ]
        let completedOnly = SleepIntervalProcessing.completedIntervals(
            from: completeAndOngoing, through: sleepCutoff
        )
        check(
            "Only fully ended sleep intervals enter completed-night aggregation",
            completedOnly.count == 1 &&
            completedOnly[0].start == anchor &&
            completedOnly[0].end == anchor.addingTimeInterval(7 * 3600)
        )
        check(
            "An interval ending exactly at the cutoff is considered complete",
            SleepIntervalProcessing.completedIntervals(
                from: [SleepInterval(start: anchor, end: sleepCutoff)],
                through: sleepCutoff
            ).count == 1
        )
        check(
            "An in-progress interval is not shortened and promoted to a completed interval",
            SleepIntervalProcessing.completedIntervals(
                from: [SleepInterval(start: anchor, end: sleepCutoff.addingTimeInterval(1))],
                through: sleepCutoff
            ).isEmpty
        )
        check(
            "Sleep intervals merge overlaps, preserve contiguous transitions and split gaps over 90 minutes",
            processedSleep.count == 2 &&
            processedSleep[0].count == 2 &&
            processedSleep[0][0].start == anchor &&
            processedSleep[0][0].end == anchor.addingTimeInterval(6 * 3600) &&
            processedSleep[0][1].start == anchor.addingTimeInterval(6 * 3600) &&
            processedSleep[0][1].end == anchor.addingTimeInterval(7 * 3600) &&
            processedSleep[1].count == 2
        )


        let wakeCalendar: Calendar = {
            var value = Calendar(identifier: .gregorian)
            value.timeZone = TimeZone(identifier: "Europe/Stockholm")!
            value.locale = Locale(identifier: "en_US_POSIX")
            return value
        }()
        let midnight = date(2026, 1, 2, 0, calendar: wakeCalendar)
        let sameWakeDateSessions = [
            [SleepInterval(start: date(2026, 1, 1, 22, calendar: wakeCalendar),
                           end: date(2026, 1, 2, 2, calendar: wakeCalendar))],
            [SleepInterval(start: date(2026, 1, 2, 4, calendar: wakeCalendar),
                           end: date(2026, 1, 2, 6, calendar: wakeCalendar))]
        ]
        let sameDayTotals = SleepHistoryAggregation.totals(
            for: sameWakeDateSessions, calendar: wakeCalendar, firstVisibleDay: midnight
        )
        check(
            "Separate sleep sessions ending on the same wake date are summed",
            sameDayTotals.count == 1 && sameDayTotals[0].duration == 6 * 3600
        )

        let principalSameDayTotals = SleepHistoryAggregation.principalTotals(
            for: sameWakeDateSessions, calendar: wakeCalendar, firstVisibleDay: midnight
        )
        check(
            "Night history keeps the longest qualifying session and excludes a shorter same-day nap",
            principalSameDayTotals.count == 1 &&
            principalSameDayTotals[0].duration == 4 * 3600
        )
        let napOnlyTotals = SleepHistoryAggregation.principalTotals(
            for: [[SleepInterval(start: date(2026, 1, 2, 10, calendar: wakeCalendar),
                                 end: date(2026, 1, 2, 12, calendar: wakeCalendar))]],
            calendar: wakeCalendar, firstVisibleDay: midnight
        )
        check(
            "Nap-only dates do not become recorded principal-sleep nights",
            napOnlyTotals.isEmpty
        )

        let averageWindowNow = date(2026, 1, 8, 12, calendar: wakeCalendar)
        let averageInputs = [
            SleepWakeDayTotal(date: date(2026, 1, 2, 0, calendar: wakeCalendar), duration: 6 * 3600),
            SleepWakeDayTotal(date: date(2026, 1, 4, 0, calendar: wakeCalendar), duration: 8 * 3600),
            SleepWakeDayTotal(date: date(2026, 1, 4, 0, calendar: wakeCalendar), duration: 10 * 3600),
            SleepWakeDayTotal(date: date(2026, 1, 9, 0, calendar: wakeCalendar), duration: 12 * 3600),
            SleepWakeDayTotal(date: date(2026, 1, 5, 0, calendar: wakeCalendar), duration: 0)
        ]
        let averageSummary = SleepAverageAggregation.summary(
            from: averageInputs, days: 7, now: averageWindowNow, calendar: wakeCalendar
        )
        check(
            "Sleep averages omit missing dates, reject invalid/future values and count each wake date once",
            averageSummary?.recordedWakeDates == 2 &&
            averageSummary?.averageDuration == 8 * 3600
        )
        check(
            "Sleep average rejects an empty or invalid calendar window",
            SleepAverageAggregation.summary(
                from: averageInputs, days: 0, now: averageWindowNow, calendar: wakeCalendar
            ) == nil
        )

        let malformedDateAverage = SleepAverageAggregation.summary(
            from: averageInputs + [
                SleepWakeDayTotal(date: Date(timeIntervalSince1970: .nan), duration: 24 * 3600),
                SleepWakeDayTotal(date: Date(timeIntervalSince1970: .infinity), duration: 24 * 3600)
            ],
            days: 7, now: averageWindowNow, calendar: wakeCalendar
        )
        check(
            "Non-finite sleep wake dates are excluded from average coverage",
            malformedDateAverage?.recordedWakeDates == averageSummary?.recordedWakeDates &&
            malformedDateAverage?.averageDuration == averageSummary?.averageDuration
        )
        check(
            "Sleep average rejects a non-finite reference clock",
            SleepAverageAggregation.summary(
                from: averageInputs, days: 7,
                now: Date(timeIntervalSince1970: .nan), calendar: wakeCalendar
            ) == nil
        )

        let extremeSleepAverage = SleepAverageAggregation.summary(
            from: [
                SleepWakeDayTotal(date: date(2026, 1, 2, 0, calendar: wakeCalendar),
                                  duration: Double.greatestFiniteMagnitude),
                SleepWakeDayTotal(date: date(2026, 1, 3, 0, calendar: wakeCalendar),
                                  duration: Double.greatestFiniteMagnitude)
            ],
            days: 7, now: averageWindowNow, calendar: wakeCalendar
        )
        check(
            "Sleep average remains finite when the sum of valid durations would overflow",
            extremeSleepAverage?.averageDuration == Double.greatestFiniteMagnitude &&
            extremeSleepAverage?.recordedWakeDates == 2
        )

        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var losAngelesCalendar = Calendar(identifier: .gregorian)
        losAngelesCalendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let timezoneSessionEnd = date(2026, 1, 2, 0, calendar: utcCalendar).addingTimeInterval(30 * 60)
        let timezoneSession = [[
            SleepInterval(start: timezoneSessionEnd.addingTimeInterval(-8 * 3600),
                          end: timezoneSessionEnd)
        ]]
        let utcWakeDate = SleepHistoryAggregation.principalTotals(
            for: timezoneSession, calendar: utcCalendar,
            firstVisibleDay: utcCalendar.startOfDay(for: timezoneSessionEnd)
        ).first?.date
        let losAngelesWakeDate = SleepHistoryAggregation.principalTotals(
            for: timezoneSession, calendar: losAngelesCalendar,
            firstVisibleDay: losAngelesCalendar.startOfDay(for: timezoneSessionEnd)
        ).first?.date
        check(
            "The same absolute sleep session is reassigned to the correct local wake date after a timezone change",
            utcWakeDate.map { utcCalendar.component(.day, from: $0) } == 2 &&
            losAngelesWakeDate.map { losAngelesCalendar.component(.day, from: $0) } == 1
        )

        let midnightBoundarySession = [[
            SleepInterval(start: date(2026, 1, 1, 23, calendar: wakeCalendar),
                          end: date(2026, 1, 2, 0, calendar: wakeCalendar))
        ]]
        let midnightTotals = SleepHistoryAggregation.totals(
            for: midnightBoundarySession, calendar: wakeCalendar,
            firstVisibleDay: midnight
        )
        check(
            "A session ending exactly at midnight belongs to the new calendar date",
            midnightTotals.count == 1 && midnightTotals[0].date == midnight &&
            midnightTotals[0].duration == 3600
        )

        let springStart = date(2026, 3, 28, 23, calendar: wakeCalendar)
        let springEnd = date(2026, 3, 29, 7, calendar: wakeCalendar)
        let springTotals = SleepHistoryAggregation.totals(
            for: [[SleepInterval(start: springStart, end: springEnd)]],
            calendar: wakeCalendar,
            firstVisibleDay: wakeCalendar.startOfDay(for: springEnd)
        )
        check(
            "Spring daylight-saving transition uses local wake date and elapsed duration",
            springTotals.count == 1 &&
            wakeCalendar.component(.day, from: springTotals[0].date) == 29 &&
            springTotals[0].duration == springEnd.timeIntervalSince(springStart)
        )

        let autumnStart = date(2026, 10, 24, 23, calendar: wakeCalendar)
        let autumnEnd = date(2026, 10, 25, 7, calendar: wakeCalendar)
        let autumnTotals = SleepHistoryAggregation.totals(
            for: [[SleepInterval(start: autumnStart, end: autumnEnd)]],
            calendar: wakeCalendar,
            firstVisibleDay: wakeCalendar.startOfDay(for: autumnEnd)
        )
        check(
            "Autumn daylight-saving transition preserves the local wake-date boundary",
            autumnTotals.count == 1 &&
            wakeCalendar.component(.day, from: autumnTotals[0].date) == 25 &&
            autumnTotals[0].duration == autumnEnd.timeIntervalSince(autumnStart)
        )


        let napMorning = anchor.addingTimeInterval(10 * 3600)
        let mainNight = [
            SleepInterval(start: anchor, end: anchor.addingTimeInterval(4 * 3600)),
            SleepInterval(start: anchor.addingTimeInterval(5 * 3600), end: anchor.addingTimeInterval(8 * 3600))
        ]
        let laterNap = [
            SleepInterval(start: napMorning, end: napMorning.addingTimeInterval(45 * 60))
        ]
        let mainSleepSelection = SleepSessionSelection.latestMainSession(
            from: [mainNight, laterNap]
        )
        check(
            "A later short nap does not replace the latest principal sleep session",
            mainSleepSelection?.start == anchor &&
            mainSleepSelection?.asleepDuration == 7 * 3600
        )
        check(
            "Nap-only data does not fabricate a principal sleep session",
            SleepSessionSelection.latestMainSession(from: [laterNap]) == nil
        )
        let twoMainNights = [
            mainNight,
            [SleepInterval(start: anchor.addingTimeInterval(12 * 3600),
                           end: anchor.addingTimeInterval(18 * 3600))]
        ]
        let latestMain = SleepSessionSelection.latestMainSession(from: twoMainNights)
        check(
            "The latest qualifying main sleep is selected by end time",
            latestMain?.start == anchor.addingTimeInterval(12 * 3600)
        )

        let sameWakeDateCandidates = [
            [SleepInterval(start: anchor, end: anchor.addingTimeInterval(4 * 3600))],
            [SleepInterval(start: anchor.addingTimeInterval(10 * 3600),
                           end: anchor.addingTimeInterval(14 * 3600))],
            [SleepInterval(start: anchor.addingTimeInterval(24 * 3600),
                           end: anchor.addingTimeInterval(30 * 3600))],
            [SleepInterval(start: anchor.addingTimeInterval(32 * 3600),
                           end: anchor.addingTimeInterval(32 * 3600 + 45 * 60))]
        ]
        let representativeNights = SleepSessionSelection.representativeSessionsPerWakeDate(
            from: sameWakeDateCandidates, calendar: calendar
        )
        check(
            "Sleep regularity keeps only one qualifying session per local wake date",
            representativeNights.count == 2 &&
            representativeNights[0].start == anchor &&
            representativeNights[1].start == anchor.addingTimeInterval(24 * 3600)
        )
        let tiedWakeDateCandidates = [
            [SleepInterval(start: anchor, end: anchor.addingTimeInterval(4 * 3600))],
            [SleepInterval(start: anchor.addingTimeInterval(5 * 3600),
                           end: anchor.addingTimeInterval(9 * 3600))]
        ]
        let tiedRepresentative = SleepSessionSelection.representativeSessionsPerWakeDate(
            from: tiedWakeDateCandidates, calendar: calendar
        )
        check(
            "Equal-duration sessions on one wake date use the later end time",
            tiedRepresentative.count == 1 &&
            tiedRepresentative[0].start == anchor.addingTimeInterval(5 * 3600)
        )

        let sourceSamples = [
            SourceRecoveryHistoryPoint(date: anchor, value: 40, sourceIdentifier: "watch"),
            SourceRecoveryHistoryPoint(date: anchor, value: 42, sourceIdentifier: "watch"),
            SourceRecoveryHistoryPoint(date: anchor, value: 100, sourceIdentifier: "phone"),
            SourceRecoveryHistoryPoint(date: now.addingTimeInterval(60), value: 999, sourceIdentifier: "future-source"),
            SourceRecoveryHistoryPoint(date: anchor, value: 500, sourceIdentifier: "")
        ]
        let sourceBalanced = BodyBatteryModelV1.aggregateSourceBalancedDailyMedians(
            sourceSamples, now: now, calendar: calendar
        )
        check(
            "Daily recovery median gives each source one vote and rejects invalid source records",
            sourceBalanced.count == 1 && sourceBalanced[0].value == 70.5
        )

        let nonFiniteSourceSamples = sourceSamples + [
            SourceRecoveryHistoryPoint(
                date: Date(timeIntervalSince1970: .nan),
                value: 1_000_000,
                sourceIdentifier: "invalid-time"
            )
        ]
        let nonFiniteSourceBalanced = BodyBatteryModelV1.aggregateSourceBalancedDailyMedians(
            nonFiniteSourceSamples, now: now, calendar: calendar
        )
        check(
            "A non-finite source timestamp cannot contaminate daily recovery medians",
            nonFiniteSourceBalanced.count == sourceBalanced.count &&
            zip(nonFiniteSourceBalanced, sourceBalanced).allSatisfy {
                $0.date == $1.date && $0.value == $1.value
            }
        )

        let sleepDays = (0..<12).map { day in
            SleepRecoverySleepDay(
                wakeDate: calendar.date(byAdding: .day, value: day, to: anchor)!,
                sleepDuration: Double(6 + day % 3) * 3600
            )
        }
        let recoveryDays = (0..<12).compactMap { day -> RecoveryHistoryPoint? in
            guard day != 4 else { return nil }
            return RecoveryHistoryPoint(
                date: calendar.date(byAdding: .day, value: day, to: anchor)!.addingTimeInterval(10 * 3600),
                value: 40 + Double(day)
            )
        } + [
            RecoveryHistoryPoint(
                date: calendar.date(byAdding: .day, value: 12, to: anchor)!,
                value: 999
            )
        ]
        let sameDatePairs = BodyBatteryModelV1.pairSleepWithSameDateRecovery(
            sleepDays: sleepDays, recoveryHistory: recoveryDays,
            now: now, calendar: calendar
        )
        check(
            "Sleep pairs only with recovery recorded on the exact same calendar date",
            sameDatePairs.count == 11 &&
            !sameDatePairs.contains { calendar.isDate($0.wakeDate, inSameDayAs: sleepDays[4].wakeDate) } &&
            sameDatePairs.allSatisfy { pair in
                recoveryDays.contains { calendar.isDate($0.date, inSameDayAs: pair.wakeDate) }
            }
        )

        var overnightCalendar = Calendar(identifier: .gregorian)
        overnightCalendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let overnightSleep = [
            SleepRecoverySleepDay(
                wakeDate: date(2026, 1, 2, 0, calendar: overnightCalendar).addingTimeInterval(2 * 3600),
                sleepDuration: 7 * 3600
            )
        ]
        let overnightRecovery = [
            RecoveryHistoryPoint(
                date: date(2026, 1, 1, 23, calendar: overnightCalendar),
                value: 10
            ),
            RecoveryHistoryPoint(
                date: date(2026, 1, 2, 8, calendar: overnightCalendar),
                value: 80
            )
        ]
        let overnightPairs = BodyBatteryModelV1.pairSleepWithSameDateRecovery(
            sleepDays: overnightSleep, recoveryHistory: overnightRecovery,
            now: date(2026, 1, 2, 12, calendar: overnightCalendar),
            calendar: overnightCalendar
        )
        check(
            "A night crossing midnight pairs with recovery on its wake date, not its bedtime date",
            overnightPairs.count == 1 &&
            overnightCalendar.component(.day, from: overnightPairs[0].wakeDate) == 2 &&
            overnightPairs[0].recoveryValue == 80
        )

        let invalidPairInputs = BodyBatteryModelV1.pairSleepWithSameDateRecovery(
            sleepDays: sleepDays + [
                SleepRecoverySleepDay(wakeDate: Date(timeIntervalSince1970: .nan), sleepDuration: 8 * 3600),
                SleepRecoverySleepDay(wakeDate: now.addingTimeInterval(60), sleepDuration: 8 * 3600),
                SleepRecoverySleepDay(wakeDate: sleepDays[0].wakeDate, sleepDuration: .infinity)
            ],
            recoveryHistory: recoveryDays + [
                RecoveryHistoryPoint(date: Date(timeIntervalSince1970: .nan), value: 1_000_000),
                RecoveryHistoryPoint(date: now.addingTimeInterval(60), value: 1_000_000)
            ],
            now: now, calendar: calendar
        )
        check(
            "Non-finite and future sleep/recovery records cannot contaminate same-date pairs",
            invalidPairInputs.count == sameDatePairs.count &&
            zip(invalidPairInputs, sameDatePairs).allSatisfy {
                $0.wakeDate == $1.wakeDate &&
                $0.sleepDurationHours == $1.sleepDurationHours &&
                $0.recoveryValue == $1.recoveryValue
            }
        )

        let duplicatePairInputs = BodyBatteryModelV1.pairSleepWithSameDateRecovery(
            sleepDays: sleepDays + [
                SleepRecoverySleepDay(wakeDate: sleepDays[0].wakeDate.addingTimeInterval(3600), sleepDuration: 8 * 3600)
            ],
            recoveryHistory: recoveryDays + [
                RecoveryHistoryPoint(date: sleepDays[0].wakeDate.addingTimeInterval(8 * 3600), value: 100)
            ],
            now: now, calendar: calendar
        )
        check(
            "Duplicate same-day sleep and recovery records collapse to daily medians",
            duplicatePairInputs.first?.sleepDurationHours == 7 &&
            duplicatePairInputs.first?.recoveryValue == 70
        )

        let boundaryObservations = (0..<10).map { offset in
            SleepRecoveryObservation(
                wakeDate: calendar.date(byAdding: .day, value: offset - 30, to: latestDate)!,
                sleepDurationHours: 6 + Double(offset) * 0.1,
                recoveryValue: 40 + Double(offset)
            )
        } + [
            SleepRecoveryObservation(
                wakeDate: calendar.date(byAdding: .day, value: -31, to: latestDate)!,
                sleepDurationHours: 9, recoveryValue: 99
            ),
            SleepRecoveryObservation(
                wakeDate: latestDate,
                sleepDurationHours: 9, recoveryValue: 99
            )
        ]
        let boundaryAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: boundaryObservations,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Association includes the 30-day boundary but excludes older and current dates",
            boundaryAssociation.availability == .available &&
            boundaryAssociation.pairedNights == 10
        )

        let futureReferenceAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: boundaryObservations,
            through: now.addingTimeInterval(24 * 3600),
            now: now, calendar: calendar
        )
        check(
            "Sleep/recovery association rejects a future reference date",
            futureReferenceAssociation.availability == .insufficientPairs(required: 10, actual: 0) &&
            futureReferenceAssociation.pairedNights == 0
        )

        let pairedObservations = (0..<12).map { day in
            SleepRecoveryObservation(
                wakeDate: calendar.date(byAdding: .day, value: day, to: anchor)!,
                sleepDurationHours: 5 + Double(day) * 0.25,
                recoveryValue: 40 + Double(day) * 2
            )
        }
        let positiveAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: pairedObservations,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Sleep/recovery association detects matching ranks",
            positiveAssociation.availability == .available &&
            positiveAssociation.pairedNights == 12 &&
            (positiveAssociation.spearmanRho ?? 0) > 0.99
        )

        let shuffledAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: Array(pairedObservations.reversed()),
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Sleep/recovery association is independent of input sample order",
            shuffledAssociation.availability == positiveAssociation.availability &&
            shuffledAssociation.pairedNights == positiveAssociation.pairedNights &&
            abs((shuffledAssociation.spearmanRho ?? 0) - (positiveAssociation.spearmanRho ?? 0)) < 0.000001
        )

        let tiedRankObservations = (0..<10).map { day in
            SleepRecoveryObservation(
                wakeDate: calendar.date(byAdding: .day, value: day, to: anchor)!,
                sleepDurationHours: 6 + Double(day / 2),
                recoveryValue: 40 + Double(day)
            )
        }
        let tiedRankAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: tiedRankObservations,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Tied sleep durations use average ranks without producing invalid coefficients",
            tiedRankAssociation.availability == .available &&
            tiedRankAssociation.pairedNights == 10 &&
            (tiedRankAssociation.spearmanRho ?? 0) > 0.9 &&
            (tiedRankAssociation.spearmanRho ?? 2) <= 1
        )

        let inverseObservations = pairedObservations.map {
            SleepRecoveryObservation(
                wakeDate: $0.wakeDate,
                sleepDurationHours: $0.sleepDurationHours,
                recoveryValue: 100 - $0.recoveryValue
            )
        }
        let inverseAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: inverseObservations,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Inverse sleep/recovery ranks produce a negative association",
            (inverseAssociation.spearmanRho ?? 0) < -0.99
        )

        let duplicateWakeDate = pairedObservations + [
            SleepRecoveryObservation(
                wakeDate: pairedObservations[0].wakeDate,
                sleepDurationHours: 10,
                recoveryValue: 100
            )
        ]
        let deduplicatedAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: duplicateWakeDate,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Multiple records for one wake date count as one paired night",
            deduplicatedAssociation.pairedNights == 12
        )

        let sparseAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: Array(pairedObservations.prefix(9)),
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Sleep/recovery association requires ten paired nights",
            sparseAssociation.availability == .insufficientPairs(required: 10, actual: 9) &&
            sparseAssociation.spearmanRho == nil
        )

        let invalidReferenceAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: pairedObservations,
            through: Date(timeIntervalSince1970: .nan),
            now: now, calendar: calendar
        )
        check(
            "A non-finite association reference time cannot produce a coefficient",
            invalidReferenceAssociation.availability == .insufficientPairs(required: 10, actual: 0) &&
            invalidReferenceAssociation.spearmanRho == nil
        )

        let malformedAssociationDates = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: pairedObservations + [
                SleepRecoveryObservation(
                    wakeDate: Date(timeIntervalSince1970: .nan),
                    sleepDurationHours: 9, recoveryValue: 100
                ),
                SleepRecoveryObservation(
                    wakeDate: Date(timeIntervalSince1970: .infinity),
                    sleepDurationHours: 9, recoveryValue: 100
                )
            ],
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Non-finite sleep wake dates cannot enter the association sample",
            malformedAssociationDates.pairedNights == positiveAssociation.pairedNights &&
            malformedAssociationDates.spearmanRho == positiveAssociation.spearmanRho
        )

        let noVariationObservations = pairedObservations.map {
            SleepRecoveryObservation(
                wakeDate: $0.wakeDate,
                sleepDurationHours: 7,
                recoveryValue: $0.recoveryValue
            )
        }
        let noVariationAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: noVariationObservations,
            through: latestDate, now: now, calendar: calendar
        )
        check(
            "Constant sleep duration does not produce a misleading coefficient",
            noVariationAssociation.availability == .noVariation &&
            noVariationAssociation.spearmanRho == nil
        )

        let trainingNow = date(2026, 2, 1, 12, calendar: calendar)
        let baselineTrainingSessions = [-25, -24, -23, -18, -17, -16, -11, -10, -9].map { offset in
            let start = calendar.date(byAdding: .day, value: offset, to: trainingNow)!
            return TrainingSessionRecord(
                start: start, end: start.addingTimeInterval(3600),
                duration: 3600
            )
        }
        let recentTrainingSessions = [-5, -3, -1].map { offset in
            let start = calendar.date(byAdding: .day, value: offset, to: trainingNow)!
            return TrainingSessionRecord(
                start: start, end: start.addingTimeInterval(3600),
                duration: 3600
            )
        }
        let trainingSessions = baselineTrainingSessions + recentTrainingSessions
        let balancedTraining = TrainingReadinessModel.assess(
            sessions: trainingSessions, now: trainingNow, calendar: calendar
        )
        check(
            "Training readiness requires and recognizes a multiweek personal baseline",
            balancedTraining.level == .moderate &&
            balancedTraining.completedBaselineWeeks == 3 &&
            balancedTraining.recentLoadMinutes == 180 &&
            abs((balancedTraining.baselineWeeklyLoadMinutes ?? 0) - 135) < 0.001
        )

        let baselineBoundaryStart = calendar.date(
            byAdding: .day, value: -28, to: calendar.startOfDay(for: trainingNow)
        )!
        let recentBoundaryStart = calendar.date(
            byAdding: .day, value: -7, to: calendar.startOfDay(for: trainingNow)
        )!
        let boundaryTraining = TrainingReadinessModel.assess(
            sessions: trainingSessions + [
                TrainingSessionRecord(
                    start: baselineBoundaryStart,
                    end: baselineBoundaryStart.addingTimeInterval(3600),
                    duration: 3600
                ),
                TrainingSessionRecord(
                    start: recentBoundaryStart,
                    end: recentBoundaryStart.addingTimeInterval(3600),
                    duration: 3600
                )
            ],
            now: trainingNow, calendar: calendar
        )
        check(
            "Training window boundaries assign sessions to the correct seven-day period",
            boundaryTraining.completedBaselineWeeks == 3 &&
            boundaryTraining.recentSessionCount == 4 &&
            boundaryTraining.recentLoadMinutes == 240 &&
            abs((boundaryTraining.baselineWeeklyLoadMinutes ?? 0) - 150) < 0.001
        )

        let duplicateTraining = TrainingReadinessModel.assess(
            sessions: trainingSessions + [recentTrainingSessions[0]],
            now: trainingNow, calendar: calendar
        )
        check(
            "Identical imported workout records are counted only once",
            duplicateTraining.recentLoadMinutes == balancedTraining.recentLoadMinutes &&
            duplicateTraining.recentSessionCount == balancedTraining.recentSessionCount
        )

        let overlappingTrainingSession = TrainingSessionRecord(
            start: recentTrainingSessions[0].start,
            end: recentTrainingSessions[0].end.addingTimeInterval(1800),
            duration: 5400
        )
        let distinctOverlappingTraining = TrainingReadinessModel.assess(
            sessions: trainingSessions + [overlappingTrainingSession],
            now: trainingNow, calendar: calendar
        )
        check(
            "Distinct overlapping workout records remain separate",
            distinctOverlappingTraining.recentSessionCount == balancedTraining.recentSessionCount + 1 &&
            distinctOverlappingTraining.recentLoadMinutes == balancedTraining.recentLoadMinutes + 90
        )

        let overloadedTraining = TrainingReadinessModel.assess(
            sessions: trainingSessions + (0..<5).map { index in
                let start = calendar.date(byAdding: .day, value: -index - 1, to: trainingNow)!
                return TrainingSessionRecord(
                    start: start, end: start.addingTimeInterval(7200),
                    duration: 7200
                )
            },
            now: trainingNow, calendar: calendar
        )
        check(
            "A sharp rise in recent training minutes increases recovery demand",
            overloadedTraining.level == .recovery &&
            overloadedTraining.recentLoadMinutes > (balancedTraining.baselineWeeklyLoadMinutes ?? 0) * 1.5
        )

        let sparseTraining = TrainingReadinessModel.assess(
            sessions: Array(recentTrainingSessions),
            now: trainingNow, calendar: calendar
        )
        check(
            "Training readiness is withheld without enough baseline weeks",
            sparseTraining.level == .insufficientData &&
            sparseTraining.baselineWeeklyLoadMinutes == nil
        )

        let invalidTraining = TrainingReadinessModel.assess(
            sessions: trainingSessions + [
                TrainingSessionRecord(
                    start: Date(timeIntervalSince1970: .nan),
                    end: trainingNow, duration: 999_999
                )
            ],
            now: trainingNow, calendar: calendar
        )
        check(
            "Invalid workout timestamps cannot distort training readiness",
            invalidTraining.level == balancedTraining.level &&
            invalidTraining.recentLoadMinutes == balancedTraining.recentLoadMinutes
        )

        var stockholmCalendar = Calendar(identifier: .gregorian)
        stockholmCalendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        for dstDate in [
            date(2026, 4, 5, 12, calendar: stockholmCalendar),
            date(2026, 11, 1, 12, calendar: stockholmCalendar)
        ] {
            let dstBaseline = [-25, -24, -23, -18, -17, -16, -11, -10, -9].map { offset -> TrainingSessionRecord in
                let start = stockholmCalendar.date(
                    byAdding: .day, value: offset, to: dstDate
                )!
                return TrainingSessionRecord(
                    start: start, end: start.addingTimeInterval(3600),
                    duration: 3600
                )
            }
            let dstRecent = [-5, -3, -1].map { offset -> TrainingSessionRecord in
                let start = stockholmCalendar.date(
                    byAdding: .day, value: offset, to: dstDate
                )!
                return TrainingSessionRecord(
                    start: start, end: start.addingTimeInterval(3600),
                    duration: 3600
                )
            }
            let dstAssessment = TrainingReadinessModel.assess(
                sessions: dstBaseline + dstRecent,
                now: dstDate, calendar: stockholmCalendar
            )
            check(
                "Training baseline uses stable rolling calendar windows across DST",
                dstAssessment.level == .moderate &&
                dstAssessment.completedBaselineWeeks == 3 &&
                dstAssessment.recentLoadMinutes == 180 &&
                abs((dstAssessment.baselineWeeklyLoadMinutes ?? 0) - 135) < 0.001
            )
        }

        var activityCalendar = Calendar(identifier: .gregorian)
        activityCalendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        for reference in [
            date(2026, 4, 5, 12, calendar: activityCalendar),
            date(2026, 11, 1, 12, calendar: activityCalendar)
        ] {
            let start = StepHistoryWindow.startDate(
                days: 30, referenceDate: reference, calendar: activityCalendar
            )
            let expectedStart = activityCalendar.date(
                byAdding: .day, value: -29,
                to: activityCalendar.startOfDay(for: reference)
            )
            let inclusiveEnd = start.flatMap {
                activityCalendar.date(byAdding: .day, value: 29, to: $0)
            }
            check(
                "Thirty-day activity window uses local calendar days across DST",
                start == expectedStart &&
                inclusiveEnd == activityCalendar.startOfDay(for: reference) &&
                start.map { activityCalendar.component(.hour, from: $0) == 0 } == true
            )
        }
        check(
            "Step history preserves measured zero and missing values",
            StepHistoryWindow.normalizedCount(0) == 0 &&
            StepHistoryWindow.normalizedCount(nil) == nil
        )
        check(
            "Step history rejects negative and non-finite daily totals",
            StepHistoryWindow.normalizedCount(-1) == nil &&
            StepHistoryWindow.normalizedCount(.nan) == nil &&
            StepHistoryWindow.normalizedCount(.infinity) == nil
        )
        check(
            "Activity history coverage counts valid zero days but excludes missing and invalid days",
            StepHistoryWindow.observedDayCount([0, 1200, nil, -1, .nan, .infinity, 800]) == 3
        )
        check(
            "Activity average uses only days with valid recorded values",
            StepHistoryWindow.averageObservedCount([1000, nil, 3000, -1, .nan]) == 2000
        )
        check(
            "Activity average is nil when no valid days are recorded",
            StepHistoryWindow.averageObservedCount([nil, -1, .infinity]) == nil
        )
        check(
            "Activity maximum ignores missing and invalid days",
            StepHistoryWindow.maximumObservedCount([0, nil, 4500, -1, .nan]) == 4500
        )
        check(
            "Complete activity total requires every day and remains finite",
            StepHistoryWindow.completeTotal([1000, 0, 3000]) == 4000 &&
            StepHistoryWindow.completeTotal([1000, nil, 3000]) == nil &&
            StepHistoryWindow.completeTotal([Double.greatestFiniteMagnitude, Double.greatestFiniteMagnitude]) == nil
        )
        check(
            "Activity history rejects empty and invalid windows",
            StepHistoryWindow.startDate(days: 0, referenceDate: Date(), calendar: activityCalendar) == nil &&
            StepHistoryWindow.startDate(days: -1, referenceDate: Date(), calendar: activityCalendar) == nil &&
            StepHistoryWindow.startDate(
                days: 30, referenceDate: Date(timeIntervalSince1970: .nan),
                calendar: activityCalendar
            ) == nil
        )
    }

    private static func date(
        _ year: Int, _ month: Int, _ day: Int, _ hour: Int,
        calendar: Calendar
    ) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour
        ))!
    }

    private static func check(_ name: String, _ passed: Bool) {
        print("\(passed ? "PASS" : "FAIL"): \(name)")
        if !passed {
            fatalError("Validation failed: \(name)")
        }
    }
}
