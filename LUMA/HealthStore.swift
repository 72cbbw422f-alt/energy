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
    let asleepDuration: TimeInterval?
    var id: Date { date }
}

struct StepDaySummary: Identifiable {
    let date: Date
    let count: Double?
    var id: Date { date }
}

@MainActor
final class HealthStore: ObservableObject {
    @Published private(set) var bodyBattery: Int?
    @Published private(set) var hrvModelStatusText = "Väntar på HRV-underlag"
    @Published private(set) var restingHeartRateModelStatusText = "Väntar på vilopulsunderlag"
    @Published private(set) var recoveryRelationshipText = "Personlig jämförelse väntar på tillräckligt underlag."
    @Published private(set) var sleepDurationText = "—"
    @Published private(set) var timeInBedText = "—"
    @Published private(set) var sleepSessionText = "Ingen registrerad sömn ännu"
    @Published private(set) var sleepHistory: [SleepDaySummary] = []
    @Published private(set) var sleepHistoryUnavailable = false
    @Published private(set) var latestSleepUnavailable = false
    @Published private(set) var sleepStagesUnavailable = false
    @Published private(set) var sleepAverage7Text = "—"
    @Published private(set) var sleepAverage30Text = "—"
    @Published private(set) var typicalBedtimeText = "—"
    @Published private(set) var typicalWakeTimeText = "—"
    @Published private(set) var sleepRegularityDetail = "Sömnrytmen byggs upp från registrerade nätter."
    @Published private(set) var sleepRegularityVariabilityText = "Variation visas när minst tre nätter finns."
    @Published private(set) var sleepStageSummary = "Sömnstadier visas när Apple Hälsa har tillgängliga registreringar."
    @Published private(set) var sleepStageSegments: [SleepStageSegment] = []
    @Published private(set) var hrvText = "—"
    @Published private(set) var restingHeartRateText = "—"
    @Published private(set) var hrvFreshnessText = "Ingen aktuell mätning"
    @Published private(set) var restingHeartRateFreshnessText = "Ingen aktuell mätning"
    @Published private(set) var hrvHistory: [RecoveryHistoryPoint] = []
    @Published private(set) var restingHeartRateHistory: [RecoveryHistoryPoint] = []
    @Published private(set) var hrvLongHistory: [RecoveryHistoryPoint] = []
    @Published private(set) var restingHeartRateLongHistory: [RecoveryHistoryPoint] = []
    @Published private(set) var hrvHistoryUnavailable = false
    @Published private(set) var restingHeartRateHistoryUnavailable = false
    @Published private(set) var hrvBaselineText = "Personlig baslinje byggs"
    @Published private(set) var restingHeartRateBaselineText = "Personlig baslinje byggs"
    @Published private(set) var hrvObservedRangeText = "Observerat intervall byggs"
    @Published private(set) var restingHeartRateObservedRangeText = "Observerat intervall byggs"
    @Published private(set) var hrvDeviationText = "Otillräcklig historik"
    @Published private(set) var restingHeartRateDeviationText = "Otillräcklig historik"
    @Published private(set) var recoveryCoverageText = "0/30 dagar med mätvärden"
    @Published private(set) var sleepHRVAssociationText = "För få matchande dagar"
    @Published private(set) var sleepRestingHeartRateAssociationText = "För få matchande dagar"
    @Published private(set) var hrvTrendText = "Trend byggs upp från registrerade dagar."
    @Published private(set) var restingHeartRateTrendText = "Trend byggs upp från registrerade dagar."
    @Published private(set) var hrvLongTrendText = "60-dagars jämförelse byggs upp från registrerade dagar."
    @Published private(set) var restingHeartRateLongTrendText = "60-dagars jämförelse byggs upp från registrerade dagar."
    @Published private(set) var recoveryText = "Väntar på hälsodata"
    @Published private(set) var insight = "Anslut Apple Hälsa för att börja bygga din personliga bild av sömn, återhämtning och energi."
    @Published private(set) var sleepMessage = "Sömninformationen visas när LUMA har tillgång till sömnanalysen i Apple Hälsa."
    @Published private(set) var recoveryMessage = "Återhämtningsbilden blir tydligare när LUMA har byggt upp din personliga baslinje."
    @Published private(set) var lastUpdatedText = "INGEN DATA ÄNNU"
    @Published private(set) var hasHealthAccessFlowCompleted = false
    @Published private(set) var healthHistoryAccessText = "Historikens åtkomst har inte kontrollerats ännu"
    @Published private(set) var healthAuthorizationRequestStatusText = "Behörighetsstatus har inte kontrollerats"
    @Published private(set) var trainingLoadText = "Träningshistorik väntar på Apple Hälsa"
    @Published private(set) var trainingReadinessText = "Personlig träningsbaslinje byggs upp"
    @Published private(set) var stepCountText = "—"
    @Published private(set) var stepProgress = 0.0
    @Published private(set) var stepStatusText = "Steghistorik väntar på Apple Hälsa"
    @Published private(set) var walkingDistanceText = "—"
    @Published private(set) var stepHistory: [StepDaySummary] = []
    @Published private(set) var stepHistoryUnavailable = false
    @Published private(set) var stepHistory30: [StepDaySummary] = []
    @Published private(set) var stepHistory30Unavailable = false
    private static let defaultDailyStepGoal = 8000.0
    @Published private(set) var dailyStepGoal: Double = {
        let stored = UserDefaults.standard.double(forKey: "luma.dailyStepGoal")
        guard stored.isFinite, stored > 0 else { return defaultDailyStepGoal }
        let bounded = min(max(stored, 2000), 30000)
        return (bounded / 500).rounded() * 500
    }()
    private var latestStepCount: Double?

    private let store = HKHealthStore()
    private var accessRequestInProgress = false
    private var refreshInProgress = false
    private var refreshAgainRequested = false
    private var healthObservers: [HKObserverQuery] = []
    private var backgroundObserversStarted = false
    private var backgroundDeliveryFailures = Set<String>()
    private var backgroundDeliveryConfigured = Set<String>()
    private var backgroundDeliveryInFlight = Set<String>()
    @Published private(set) var healthUpdateMonitoringText = "Bakgrundsuppdatering av Hälsa är inte konfigurerad"
    @Published private(set) var dataQueryStatusText = "Hälsodata har inte hämtats ännu"
    private var failedHealthQueries = Set<String>()
    private var activeRefreshGeneration = UUID()

    func setDailyStepGoal(_ value: Double) {
        let bounded = min(max(value, 2000), 30000)
        let rounded = (bounded / 500).rounded() * 500
        guard rounded != dailyStepGoal else { return }
        dailyStepGoal = rounded
        UserDefaults.standard.set(rounded, forKey: "luma.dailyStepGoal")
        updateStepProgress()
    }

    private func updateStepProgress() {
        guard let latestStepCount, latestStepCount.isFinite else {
            stepProgress = 0
            return
        }
        stepProgress = min(max(latestStepCount / dailyStepGoal, 0), 1)
        stepStatusText = latestStepCount >= dailyStepGoal
            ? "Dagens stegmål är uppnått"
            : "\(String(format: "%.0f", max(dailyStepGoal - latestStepCount, 0))) steg kvar till målet"
    }

    var isHealthDataAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAccessAndRefresh() async {
        guard isHealthDataAvailable else {
            insight = "Apple Hälsa är inte tillgängligt på den här enheten."
            return
        }
        // Prevent rapid repeated taps from starting overlapping authorization
        // requests while the system permission sheet is being handled.
        guard !accessRequestInProgress else { return }
        accessRequestInProgress = true
        defer { accessRequestInProgress = false }
        let identifiers: [HKObjectType?] = [
            HKObjectType.categoryType(forIdentifier: .sleepAnalysis),
            HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN),
            HKObjectType.quantityType(forIdentifier: .restingHeartRate),
            HKObjectType.quantityType(forIdentifier: .heartRate),
            HKObjectType.workoutType(),
            HKObjectType.quantityType(forIdentifier: .stepCount),
            HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning)
        ]
        let readTypes = Set(identifiers.compactMap { $0 })
        do {
            // This status predicts whether HealthKit will present its sheet;
            // it does not disclose whether read access was granted.
            let requestStatus: HKAuthorizationRequestStatus = await withCheckedContinuation { continuation in
                store.getRequestStatusForAuthorization(toShare: [], read: readTypes) { status, error in
                    continuation.resume(returning: error == nil ? status : .unknown)
                }
            }
            switch requestStatus {
            case .shouldRequest:
                healthAuthorizationRequestStatusText = "iOS anger att en behörighetsdialog behövs"
            case .unnecessary:
                healthAuthorizationRequestStatusText = "iOS anger att behörighetsfrågan redan har hanterats"
            case .unknown:
                healthAuthorizationRequestStatusText = "iOS kunde inte avgöra om en ny behörighetsdialog behövs"
            @unknown default:
                healthAuthorizationRequestStatusText = "Okänd status från Apple Hälsa"
            }
            try await store.requestAuthorization(toShare: [], read: readTypes)
            hasHealthAccessFlowCompleted = true

            // HealthKit controls the selectable history window in its own
            // authorization UI. Read authorization itself is intentionally
            // opaque to apps, so do not infer full access or denial here.
            healthHistoryAccessText = "Historikens omfattning hanteras i Apple Hälsa"

            startHealthUpdateObservers(for: readTypes)
            await refresh()
        } catch {
            insight = "Åtkomst till Apple Hälsa kunde inte begäras. Försök igen."
            dataQueryStatusText = "Förfrågan om HealthKit-åtkomst misslyckades"
            lastUpdatedText = "INGEN DATA ÄNNU"
        }
    }

    /// Starts long-lived HealthKit observer queries once per HealthStore.
    /// Background delivery is best-effort and remains subject to iOS scheduling,
    /// HealthKit authorization, app capabilities and device state.
    private func startHealthUpdateObservers(for readTypes: Set<HKObjectType>) {
        guard isHealthDataAvailable else { return }

        let observedTypes = readTypes.compactMap { $0 as? HKSampleType }
        guard !observedTypes.isEmpty else {
            healthUpdateMonitoringText = "Inga hälsodatatyper är tillgängliga för bevakning"
            return
        }

        // Observer queries are installed once. Background-delivery registration
        // is tracked separately so failed registrations can be retried later.
        if !backgroundObserversStarted {
            backgroundObserversStarted = true
            for sampleType in observedTypes {
                let observer = HKObserverQuery(sampleType: sampleType, predicate: nil) { [weak self] _, completionHandler, error in
                    Task { @MainActor [weak self] in
                        defer { completionHandler() }
                        guard let self else { return }
                        guard error == nil else {
                            self.healthUpdateMonitoringText = "Bakgrundsbevakningen av hälsodata behöver kontrolleras"
                            return
                        }
                        await self.refresh(againIfBusy: true)
                    }
                }
                healthObservers.append(observer)
                store.execute(observer)
            }
        }

        let expectedIdentifiers = Set(observedTypes.map(\.identifier))
        for sampleType in observedTypes {
            let identifier = sampleType.identifier
            guard !backgroundDeliveryConfigured.contains(identifier),
                  !backgroundDeliveryInFlight.contains(identifier) else { continue }
            backgroundDeliveryInFlight.insert(identifier)
            healthUpdateMonitoringText = "Bakgrundsuppdatering av Hälsa konfigureras…"

            store.enableBackgroundDelivery(for: sampleType, frequency: .hourly) { [weak self] success, error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.backgroundDeliveryInFlight.remove(identifier)
                    if success && error == nil {
                        self.backgroundDeliveryConfigured.insert(identifier)
                        self.backgroundDeliveryFailures.remove(identifier)
                    } else {
                        self.backgroundDeliveryConfigured.remove(identifier)
                        self.backgroundDeliveryFailures.insert(identifier)
                    }

                    // A retry of one failed type must not make an old response
                    // count look like every HealthKit type has now responded.
                    // Report success only when every expected type is configured.
                    if expectedIdentifiers.isSubset(of: self.backgroundDeliveryConfigured) {
                        self.healthUpdateMonitoringText = "Hälsodata bevakas · iOS styr när uppdateringar levereras"
                    } else if self.backgroundDeliveryInFlight.isEmpty &&
                                !self.backgroundDeliveryFailures.isEmpty {
                        self.healthUpdateMonitoringText = "Vissa bakgrundsuppdateringar behöver försöka igen · uppdatering när appen används fungerar"
                    } else {
                        self.healthUpdateMonitoringText = "Bakgrundsuppdatering av Hälsa konfigureras…"
                    }
                }
            }
        }
    }

    private func configureHealthMonitoringIfNeeded() {
        guard hasHealthAccessFlowCompleted else { return }
        let identifiers: [HKObjectType?] = [
            HKObjectType.categoryType(forIdentifier: .sleepAnalysis),
            HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN),
            HKObjectType.quantityType(forIdentifier: .restingHeartRate),
            HKObjectType.quantityType(forIdentifier: .heartRate),
            HKObjectType.workoutType(),
            HKObjectType.quantityType(forIdentifier: .stepCount),
            HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning)
        ]
        startHealthUpdateObservers(for: Set(identifiers.compactMap { $0 }))
    }

    func refresh(againIfBusy: Bool = false) async {
        configureHealthMonitoringIfNeeded()
        if refreshInProgress {
            // App activation and the initial view task can arrive together.
            // Ignore duplicate lifecycle refreshes instead of immediately
            // running the full HealthKit query batch a second time. HealthKit
            // observer events still request one follow-up refresh.
            if againIfBusy { refreshAgainRequested = true }
            return
        }

        refreshInProgress = true
        // Keep the coordinator recoverable if this async operation exits early.
        // Normal completion still drains every coalesced refresh request below.
        defer { refreshInProgress = false }

        var observedCalendarIdentifier = Calendar.current.identifier
        var observedTimeZone = Calendar.current.timeZone
        var observedDay = Calendar.current.startOfDay(for: .now)
        repeat {
            refreshAgainRequested = false
            await performRefresh()

            // HealthKit samples are absolute timestamps, but sleep-history keys
            // are local wake dates. If the calendar context changes during the
            // asynchronous queries, discard that mixed-context snapshot and
            // fetch again using the new local calendar.
            let currentCalendar = Calendar.current
            let currentDay = currentCalendar.startOfDay(for: .now)
            if currentCalendar.identifier != observedCalendarIdentifier ||
                currentCalendar.timeZone.identifier != observedTimeZone.identifier ||
                currentCalendar.timeZone.secondsFromGMT(for: .now) != observedTimeZone.secondsFromGMT(for: .now) ||
                currentDay != observedDay {
                refreshAgainRequested = true
                observedCalendarIdentifier = currentCalendar.identifier
                observedTimeZone = currentCalendar.timeZone
                observedDay = currentDay
            }
        } while refreshAgainRequested
    }

    private func performRefresh() async {
        activeRefreshGeneration = UUID()
        failedHealthQueries.removeAll()
        sleepHistoryUnavailable = false
        latestSleepUnavailable = false
        sleepStagesUnavailable = false
        hrvHistoryUnavailable = false
        restingHeartRateHistoryUnavailable = false
        stepHistoryUnavailable = false
        stepHistory30Unavailable = false
        dataQueryStatusText = "Hämtar hälsodata…"
        // One clock and calendar snapshot governs every query in this refresh.
        // This prevents a refresh crossing midnight from mixing date windows.
        let refreshNow = Date.now
        let refreshCalendar = Calendar.current

        let sleepSession = await latestSleepSession(referenceDate: refreshNow, calendar: refreshCalendar)

        // These three reads do not depend on one another once the latest
        // principal sleep session is known. Run them concurrently so a slow
        // history query does not delay the sleep-stage and regularity results.
        sleepRegularityVariabilityText = "Variation visas när minst tre nätter finns."
        async let stagesTask = latestSleepStages(for: sleepSession)
        async let historyTask = sleepHistoryDays(days: 91, referenceDate: refreshNow, calendar: refreshCalendar)
        async let regularityTask = sleepRegularity(days: 30, referenceDate: refreshNow, calendar: refreshCalendar)
        async let workoutsTask = trainingSessions(days: 35, referenceDate: refreshNow, calendar: refreshCalendar)
        async let stepsTask = todayStepCount(referenceDate: refreshNow, calendar: refreshCalendar)
        async let distanceTask = todayWalkingDistance(referenceDate: refreshNow, calendar: refreshCalendar)
        async let stepHistoryTask = stepHistoryDays(days: 7, failureLabel: "step history", referenceDate: refreshNow, calendar: refreshCalendar)
        async let stepHistory30Task = stepHistoryDays(days: 30, failureLabel: "30-day step history", referenceDate: refreshNow, calendar: refreshCalendar)
        let (stages, history, regularity, workouts, steps, distance, stepDays, stepDays30) = await (
            stagesTask, historyTask, regularityTask, workoutsTask, stepsTask, distanceTask, stepHistoryTask, stepHistory30Task
        )
        stepHistory = stepDays
        stepHistoryUnavailable = failedHealthQueries.contains("step history")
        stepHistory30 = stepDays30
        stepHistory30Unavailable = failedHealthQueries.contains("30-day step history")
        if failedHealthQueries.contains("step count") {
            latestStepCount = nil
            stepCountText = "—"
            stepProgress = 0
            stepStatusText = "Steg kunde inte hämtas från Apple Hälsa"
        } else if let steps {
            latestStepCount = steps
            stepCountText = String(format: "%.0f", steps)
            updateStepProgress()
        } else {
            latestStepCount = nil
            stepCountText = "—"
            stepProgress = 0
            stepStatusText = "Ingen stegräkning tillgänglig idag"
        }
        if failedHealthQueries.contains("walking distance") {
            walkingDistanceText = "Kunde inte hämtas"
        } else if let distance, distance.isFinite, distance >= 0 {
            walkingDistanceText = distance >= 1_000
                ? String(format: "%.2f km", distance / 1_000)
                : String(format: "%.0f m", distance)
        } else {
            walkingDistanceText = "Ingen registrerad distans idag"
        }
        sleepRegularityVariabilityText = regularity.variability
        if failedHealthQueries.contains("workout history") {
            trainingLoadText = "Träningshistoriken kunde inte hämtas"
            trainingReadinessText = "Träningsjämförelsen kunde inte beräknas · träningshistoriken kunde inte hämtas"
        } else {
            let trainingAssessment = TrainingReadinessModel.assess(
                sessions: workouts, now: refreshNow, calendar: refreshCalendar
            )
            if workouts.isEmpty {
                trainingLoadText = "Ingen registrerad träningshistorik · 35 dagar"
            } else {
                trainingLoadText = "\(String(format: "%.0f", trainingAssessment.recentLoadMinutes)) min senaste 7 dagarna · \(trainingAssessment.recentSessionCount) pass"
            }
            let readinessLabel: String
            switch trainingAssessment.level {
            case .ready: readinessLabel = "Belastningen ligger nära din träningsbaslinje"
            case .moderate: readinessLabel = "Belastningen är högre än din vanliga nivå"
            case .recovery: readinessLabel = "Belastningen är tydligt högre än din baslinje"
            case .insufficientData: readinessLabel = "För lite historik för en personlig jämförelse"
            }
            if let baseline = trainingAssessment.baselineWeeklyLoadMinutes {
                trainingReadinessText = "\(readinessLabel) · baslinje \(String(format: "%.0f", baseline)) min/vecka · pass registrerade i \(trainingAssessment.completedBaselineWeeks) av 4 veckor"
            } else {
                trainingReadinessText = "\(readinessLabel) · pass registrerade i \(trainingAssessment.completedBaselineWeeks) av 4 baslinjeveckor · minst 3 krävs"
            }
        }
        async let hrv = latestQuantity(.heartRateVariabilitySDNN, unit: HKUnit.secondUnit(with: .milli), referenceDate: refreshNow, calendar: refreshCalendar)
        async let resting = latestQuantity(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), referenceDate: refreshNow, calendar: refreshCalendar)
        async let hrvHistorySamples = dailyQuantityMedians(.heartRateVariabilitySDNN, unit: HKUnit.secondUnit(with: .milli), days: 91, referenceDate: refreshNow, calendar: refreshCalendar)
        async let restingHistorySamples = dailyQuantityMedians(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), days: 91, referenceDate: refreshNow, calendar: refreshCalendar)
        let results = await (hrv, resting, hrvHistorySamples, restingHistorySamples)
        // Keep transport failures distinct from a successful query with no samples.
        sleepHistoryUnavailable = failedHealthQueries.contains("sleep history")
        latestSleepUnavailable = failedHealthQueries.contains("latest sleep")
        sleepStagesUnavailable = failedHealthQueries.contains("sleep stages")
        hrvHistoryUnavailable = failedHealthQueries.contains("HRV history")
        restingHeartRateHistoryUnavailable = failedHealthQueries.contains("resting heart rate history")

        if let session = sleepSession {
            sleepDurationText = durationText(session.asleepDuration)
            timeInBedText = session.timeInBed.map(durationText) ?? "—"
            sleepSessionText = "\(session.start.formatted(date: .omitted, time: .shortened)) – \(session.end.formatted(date: .omitted, time: .shortened))"
            sleepMessage = "Senast registrerade sömnsession. Sovtid och tid i säng hålls isär; saknad tid i säng uppskattas inte."
        } else {
            sleepDurationText = "—"
            timeInBedText = "—"
            sleepSessionText = "Ingen registrerad sömn"
            sleepMessage = latestSleepUnavailable
                ? "Senaste sömnsessionen kunde inte hämtas från Apple Hälsa. Det går därför inte att avgöra om en registrering saknas."
                : "Ingen sömnsession hittades under de senaste 36 timmarna. Saknade data tolkas inte som noll."
        }

        sleepHistory = history
        sleepAverage7Text = sleepHistoryUnavailable
            ? "Kan inte beräknas"
            : averageSleepText(history: history, days: 7, referenceDate: refreshNow, calendar: refreshCalendar)
        sleepAverage30Text = sleepHistoryUnavailable
            ? "Kan inte beräknas"
            : averageSleepText(history: history, days: 30, referenceDate: refreshNow, calendar: refreshCalendar)
        typicalBedtimeText = regularity.bedtime
        typicalWakeTimeText = regularity.wakeTime
        sleepRegularityDetail = regularity.detail

        sleepStageSegments = stages
        let groupedStages = Dictionary(grouping: stages, by: { $0.stage })
        var stageTotals: [String: Double] = [:]
        var stageTotalsValid = true
        for (stage, segments) in groupedStages {
            var total = 0.0
            for segment in segments {
                let duration = segment.end.timeIntervalSince(segment.start)
                guard duration.isFinite, duration > 0,
                      total <= Double.greatestFiniteMagnitude - duration else {
                    stageTotalsValid = false
                    break
                }
                total += duration
            }
            guard stageTotalsValid else { break }
            stageTotals[stage] = total
        }
        let stageLabels = ["Core": "Lätt sömn", "Deep": "Djupsömn", "REM": "REM", "Unspecified": "Ej specificerat"]
        var recordedStageDuration = 0.0
        if stageTotalsValid {
            for duration in stageTotals.values {
                guard duration.isFinite, duration >= 0,
                      recordedStageDuration <= Double.greatestFiniteMagnitude - duration else {
                    stageTotalsValid = false
                    break
                }
                recordedStageDuration += duration
            }
        }
        if latestSleepUnavailable {
            sleepStageSummary = "Sömnstadierna kunde inte bedömas eftersom den senaste sömnsessionen inte kunde hämtas från Apple Hälsa."
        } else if sleepStagesUnavailable {
            sleepStageSummary = "Sömnstadierna kunde inte hämtas från Apple Hälsa. En tom tidslinje betyder därför inte att registreringar saknas."
        } else if !stageTotalsValid {
            sleepStageSummary = "Sömnstadiernas sammanlagda varaktighet ligger utanför visningsområdet."
        } else if stageTotals.isEmpty {
            sleepStageSummary = sleepSession == nil
                ? "Inga sömnstadier eller någon sömnsession kunde visas för den senaste perioden."
                : "Sömnsessionen finns registrerad, men inga sömnstadier är tillgängliga från den valda Health-källan."
        } else {
            let totalsText = stageTotals.keys.sorted().map { stage in
                let minutes = roundedInteger((stageTotals[stage] ?? 0) / 60)
                return "\(stageLabels[stage] ?? stage): \(minutes.map(String.init) ?? "utanför visningsområdet") min"
            }.joined(separator: "  ·  ")
            sleepStageSummary = "Registrerade fasintervall: \(durationText(recordedStageDuration)). \(totalsText). Luckor i registreringen lämnas tomma."
        }

        hrvText = results.0.flatMap { roundedInteger($0.value).map { "\($0) ms" } } ?? "—"
        restingHeartRateText = results.1.flatMap { roundedInteger($0.value).map { "\($0) bpm" } } ?? "—"
        hrvFreshnessText = results.0.map { sampleAgeText($0.date) } ?? "Ingen aktuell mätning"
        restingHeartRateFreshnessText = results.1.map { sampleAgeText($0.date) } ?? "Ingen aktuell mätning"

        // Keep 31 dates for analysis: 30 completed dates before today plus
        // today for same-date sleep pairing. The visible charts remain 30 dates.
        let recoveryCalendar = refreshCalendar
        let recoveryToday = recoveryCalendar.startOfDay(for: refreshNow)
        let chartStart = recoveryCalendar.date(byAdding: .day, value: -29, to: recoveryToday) ?? recoveryToday
        let baselineStart = recoveryCalendar.date(byAdding: .day, value: -30, to: recoveryToday) ?? chartStart
        let hrvBaselineHistory = results.2.filter { $0.date >= baselineStart && $0.date < recoveryToday }
        let restingBaselineHistory = results.3.filter { $0.date >= baselineStart && $0.date < recoveryToday }
        hrvHistory = results.2.filter { $0.date >= chartStart }
        restingHeartRateHistory = results.3.filter { $0.date >= chartStart }
        let longChartStart = recoveryCalendar.date(byAdding: .day, value: -89, to: recoveryToday) ?? baselineStart
        hrvLongHistory = results.2.filter { $0.date >= longChartStart }
        restingHeartRateLongHistory = results.3.filter { $0.date >= longChartStart }

        // Trend compares two adjacent seven-day windows and requires at least
        // four observed days in each. It reports direction, not a score.
        let hrvTrend = BodyBatteryModelV1.assessTrend(
            signal: .hrvSDNN, history: results.2, through: refreshNow,
            now: refreshNow, calendar: refreshCalendar
        )
        let restingTrend = BodyBatteryModelV1.assessTrend(
            signal: .restingHeartRate, history: results.3, through: refreshNow,
            now: refreshNow, calendar: refreshCalendar
        )
        let hrvHistoryFailed = failedHealthQueries.contains("HRV history")
        let restingHistoryFailed = failedHealthQueries.contains("resting heart rate history")
        hrvTrendText = hrvHistoryFailed
            ? "HRV-trenddata kunde inte hämtas från Apple Hälsa."
            : trendDescription(hrvTrend)
        restingHeartRateTrendText = restingHistoryFailed
            ? "Vilopulsens trenddata kunde inte hämtas från Apple Hälsa."
            : trendDescription(restingTrend)
        hrvLongTrendText = hrvHistoryFailed
            ? "HRV:s 60-dagars historik kunde inte hämtas."
            : longRangeTrendDescription(history: results.2, now: refreshNow, calendar: refreshCalendar, unit: "ms")
        restingHeartRateLongTrendText = restingHistoryFailed
            ? "Vilopulsens 60-dagars historik kunde inte hämtas."
            : longRangeTrendDescription(history: results.3, now: refreshNow, calendar: refreshCalendar, unit: "bpm")

        let sleepPairInputs = history.compactMap { day -> SleepRecoverySleepDay? in
            guard let duration = day.asleepDuration else { return nil }
            return SleepRecoverySleepDay(wakeDate: day.date, sleepDuration: duration)
        }
        let hrvPairs = BodyBatteryModelV1.pairSleepWithSameDateRecovery(
            sleepDays: sleepPairInputs, recoveryHistory: results.2,
            now: refreshNow, calendar: refreshCalendar
        )
        let restingPairs = BodyBatteryModelV1.pairSleepWithSameDateRecovery(
            sleepDays: sleepPairInputs, recoveryHistory: results.3,
            now: refreshNow, calendar: refreshCalendar
        )
        let hrvAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: hrvPairs, through: refreshNow,
            now: refreshNow, calendar: refreshCalendar
        )
        let restingAssociation = BodyBatteryModelV1.assessSleepRecoveryAssociation(
            observations: restingPairs, through: refreshNow,
            now: refreshNow, calendar: refreshCalendar
        )
        sleepHRVAssociationText = sleepHistoryUnavailable || hrvHistoryUnavailable
            ? "Kan inte beräknas · historik kunde inte hämtas"
            : associationDescription(hrvAssociation)
        sleepRestingHeartRateAssociationText = sleepHistoryUnavailable || restingHeartRateHistoryUnavailable
            ? "Kan inte beräknas · historik kunde inte hämtas"
            : associationDescription(restingAssociation)
        let hrvDailyValues = hrvBaselineHistory.map(\.value)
        let restingDailyValues = restingBaselineHistory.map(\.value)

        // Run the validated model assessment against the same HealthKit snapshot
        // used by the visible history and baseline summaries. This exposes
        // availability only; it does not manufacture a recovery score.
        let modelAssessment = BodyBatteryModelV1.assess(
            hrvHistory: results.2,
            hrvLatest: results.0,
            restingHeartRateHistory: results.3,
            restingHeartRateLatest: results.1,
            now: refreshNow,
            calendar: refreshCalendar
        )
        hrvModelStatusText = modelSignalStatus(
            modelAssessment.hrv,
            historyUnavailable: hrvHistoryFailed
        )
        restingHeartRateModelStatusText = modelSignalStatus(
            modelAssessment.restingHeartRate,
            historyUnavailable: restingHistoryFailed
        )
        recoveryRelationshipText = modelAssessment.relationshipSummary
        hrvBaselineText = hrvHistoryUnavailable ? "Historik kunde inte hämtas" : baselineDescription(samples: hrvDailyValues, unit: "ms")
        restingHeartRateBaselineText = restingHeartRateHistoryUnavailable ? "Historik kunde inte hämtas" : baselineDescription(samples: restingDailyValues, unit: "bpm")
        hrvObservedRangeText = hrvHistoryUnavailable ? "Historik kunde inte hämtas" : observedRangeDescription(samples: hrvDailyValues, unit: "ms")
        restingHeartRateObservedRangeText = restingHeartRateHistoryUnavailable ? "Historik kunde inte hämtas" : observedRangeDescription(samples: restingDailyValues, unit: "bpm")
        hrvDeviationText = hrvHistoryUnavailable ? "Kan inte jämföras · historik saknas" : deviationDescription(latest: results.0?.value, baselineSamples: hrvDailyValues)
        restingHeartRateDeviationText = restingHeartRateHistoryUnavailable ? "Kan inte jämföras · historik saknas" : deviationDescription(latest: results.1?.value, baselineSamples: restingDailyValues)
        let hrvHistoryCoverage = failedHealthQueries.contains("HRV history")
            ? "HRV: hämtning misslyckades"
            : "HRV: \(hrvHistory.count)/30 dagar"
        let restingHistoryCoverage = failedHealthQueries.contains("resting heart rate history")
            ? "Vilopuls: hämtning misslyckades"
            : "Vilopuls: \(restingHeartRateHistory.count)/30 dagar"
        recoveryCoverageText = "\(hrvHistoryCoverage) · \(restingHistoryCoverage)"

        let hasRecovery = results.0 != nil || results.1 != nil || !results.2.isEmpty || !results.3.isEmpty
        let hasAnyPersonalBaseline = BodyBatteryModelV1.hasSufficientHistory(completedDays: hrvBaselineHistory.count) || BodyBatteryModelV1.hasSufficientHistory(completedDays: restingBaselineHistory.count)
        let hasBothPersonalBaselines = BodyBatteryModelV1.hasSufficientHistory(completedDays: hrvBaselineHistory.count) && BodyBatteryModelV1.hasSufficientHistory(completedDays: restingBaselineHistory.count)
        let anyRecoveryHistoryFailed = hrvHistoryFailed || restingHistoryFailed
        let failedHistorySignals = [
            hrvHistoryFailed ? "HRV" : nil,
            restingHistoryFailed ? "vilopuls" : nil
        ].compactMap { $0 }
        recoveryText = hasAnyPersonalBaseline
            ? (hasBothPersonalBaselines ? "Personliga referensvärden tillgängliga" : "Delvis personligt referensvärde tillgängligt")
            : anyRecoveryHistoryFailed ? "Historiken kunde inte hämtas"
            : hasRecovery ? "Personlig baslinje byggs upp" : "Väntar på hälsodata"
        let recoveryMessageBase = hasRecovery
            ? (hasBothPersonalBaselines
                ? "Både HRV och vilopuls har tillräckligt många registrerade dagar för preliminära personliga jämförelser. Detta är beskrivande trender, inte medicinska bedömningar."
                : hasAnyPersonalBaseline
                    ? "En återhämtningssignal har tillräckligt många registrerade dagar för en preliminär personlig jämförelse. Den andra behöver mer historik."
                    : "Det här är dina tillgängliga mätvärden. LUMA behöver minst 14 olika dagar för en personlig jämförelse och fyller aldrig luckor med påhittade värden.")
            : anyRecoveryHistoryFailed
                ? "LUMA kunde inte avgöra om HRV- eller vilopulshistorik finns eftersom hämtningen misslyckades."
                : "Ingen historik för HRV eller vilopuls hittades under den valda perioden. LUMA hittar inte på värden när data saknas."
        recoveryMessage = anyRecoveryHistoryFailed
            ? "\(recoveryMessageBase) Hämtningen misslyckades för: \(failedHistorySignals.joined(separator: " och "))."
            : recoveryMessageBase

        let hrvDaysForInsight = hrvBaselineHistory.count
        let restingDaysForInsight = restingBaselineHistory.count
        let requiredDaysForInsight = BodyBatteryModelV1.minimumHistoryDays
        let hrvReadyForInsight = BodyBatteryModelV1.hasSufficientHistory(completedDays: hrvDaysForInsight)
        let restingReadyForInsight = BodyBatteryModelV1.hasSufficientHistory(completedDays: restingDaysForInsight)

        if anyRecoveryHistoryFailed {
            insight = "Återhämtningshistoriken kunde inte hämtas helt från Apple Hälsa. Senaste värden visas separat, men jämförelsen kan vara ofullständig."
        } else if hrvReadyForInsight && restingReadyForInsight {
            let sleepContext = sleepSession.map { "Senaste sömn: \(durationText($0.asleepDuration))." } ?? "Senaste sömnsession saknas."
            let sleepAverageContext = sleepAverage7Text == "—" ? "" : " 7-nätters snitt: \(sleepAverage7Text)."
            insight = "\(sleepContext)\(sleepAverageContext) HRV: \(hrvDeviationText). Vilopuls: \(restingHeartRateDeviationText). \(modelAssessment.relationshipSummary)"
        } else if hrvReadyForInsight {
            let sleepContext = sleepSession.map { "Senaste sömn: \(durationText($0.asleepDuration)). " } ?? ""
            insight = "\(sleepContext)HRV kan jämföras med din personliga median (\(hrvDeviationText)). Vilopulsen behöver fler registrerade dagar: \(min(restingDaysForInsight, requiredDaysForInsight))/\(requiredDaysForInsight)."
        } else if restingReadyForInsight {
            let sleepContext = sleepSession.map { "Senaste sömn: \(durationText($0.asleepDuration)). " } ?? ""
            insight = "\(sleepContext)Vilopulsen kan jämföras med din personliga median (\(restingHeartRateDeviationText)). HRV behöver fler registrerade dagar: \(min(hrvDaysForInsight, requiredDaysForInsight))/\(requiredDaysForInsight)."
        } else if hasRecovery || sleepSession != nil {
            insight = "Din hälsodata är ansluten. Personliga jämförelser byggs upp: HRV \(min(hrvDaysForInsight, requiredDaysForInsight))/\(requiredDaysForInsight) dagar · vilopuls \(min(restingDaysForInsight, requiredDaysForInsight))/\(requiredDaysForInsight) dagar."
        } else {
            insight = "LUMA väntar på hälsodata. Anslut Apple Hälsa och registrera sömn och hjärtmätningar för att börja bygga din personliga historik."
        }

        // Every query-error path records its diagnostic on MainActor before
        // resuming its continuation, so no scheduling yield is needed here.

        if failedHealthQueries.contains("latest sleep") {
            sleepSessionText = "Sömndata kunde inte hämtas"
            sleepDurationText = "—"
            timeInBedText = "—"
            sleepMessage = "Apple Hälsa kunde inte lämna den senaste sömndatan. Det är ett hämtningsfel, inte ett tecken på att sömn saknas."
            sleepStageSummary = "Sömnstadier kunde inte bedömas eftersom den senaste sömnsessionen inte kunde hämtas."
        } else if failedHealthQueries.contains("sleep history") {
            sleepMessage += " Sömnhistoriken kunde inte uppdateras eftersom en HealthKit-fråga misslyckades."
        }

        if failedHealthQueries.contains("sleep stages") {
            sleepStageSummary = "Sömnstadier kunde inte hämtas från Apple Hälsa. Det är ett hämtningsfel, inte bevis på att registrering saknas."
        }
        if failedHealthQueries.contains("sleep regularity") {
            sleepRegularityDetail = "Sömnrytmen kunde inte beräknas eftersom en HealthKit-fråga misslyckades."
        }

        let failedRecoveryFetches = [
            failedHealthQueries.contains("HRV history") ? "HRV-historik" : nil,
            failedHealthQueries.contains("latest HRV reading") ? "senaste HRV-värdet" : nil,
            failedHealthQueries.contains("resting heart rate history") ? "vilopulshistorik" : nil,
            failedHealthQueries.contains("latest resting heart rate reading") ? "senaste vilopulsvärdet" : nil
        ].compactMap { $0 }
        if !failedRecoveryFetches.isEmpty {
            recoveryMessage = "Kunde inte hämta: \(failedRecoveryFetches.joined(separator: ", ")). Övriga tillgängliga återhämtningsvärden visas separat. Ett hämtningsfel är inte bevis på att registrering saknas."
            if failedHealthQueries.contains("latest HRV reading"), results.0 == nil {
                hrvFreshnessText = "HealthKit-fråga misslyckades"
            }
            if failedHealthQueries.contains("latest resting heart rate reading"), results.1 == nil {
                restingHeartRateFreshnessText = "HealthKit-fråga misslyckades"
            }
        }

        // Deliberately unavailable until the baseline and energy model are validated.
        bodyBattery = nil
        let updateTime = Date.now.formatted(date: .omitted, time: .shortened).uppercased()
        if failedHealthQueries.isEmpty {
            dataQueryStatusText = "Hälsodata uppdaterad"
            lastUpdatedText = "UPPDATERAD \(updateTime)"
        } else {
            lastUpdatedText = "DELVIS · \(updateTime)"
        }
    }

    private var localizedFailureLabels: String {
        let labels = failedHealthQueries.sorted().map { label -> String in
            switch label {
            case "latest sleep": return "senaste sömn"
            case "sleep history": return "sömnhistorik"
            case "sleep regularity": return "sömnrutiner"
            case "sleep stages": return "sömnstadier"
            case "HRV history": return "HRV-historik"
            case "resting heart rate history": return "vilopulshistorik"
            case "latest HRV reading": return "senaste HRV-värdet"
            case "latest resting heart rate reading": return "senaste vilopulsvärdet"
            case "workout history": return "träningshistorik"
            case "step count": return "steg"
            case "walking distance": return "gångdistans"
            case "step history": return "steghistorik"
            case "30-day step history": return "30-dagars steghistorik"
            default: return label
            }
        }
        return labels.joined(separator: ", ")
    }

    /// Reads workouts from the previous 35 local calendar days. The window
    /// covers the model's 28-day baseline and its separate 7-day recent load.
    private func trainingSessions(days: Int, referenceDate: Date, calendar: Calendar) async -> [TrainingSessionRecord] {
        let queryGeneration = activeRefreshGeneration
        let type = HKObjectType.workoutType()
        guard days > 0, referenceDate.timeIntervalSince1970.isFinite,
              let start = calendar.date(byAdding: .day, value: -days, to: referenceDate),
              start.timeIntervalSince1970.isFinite else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: referenceDate)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type, predicate: predicate,
                limit: HKObjectQueryNoLimit, sortDescriptors: nil
            ) { [weak self] _, samples, error in
                if error != nil {
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure("workout history", generation: queryGeneration)
                        continuation.resume(returning: [])
                    }
                    return
                }
                let sessions = (samples as? [HKWorkout] ?? []).map {
                    TrainingSessionRecord(start: $0.startDate, end: $0.endDate, duration: $0.duration)
                }
                continuation.resume(returning: sessions)
            }
            store.execute(query)
        }
    }

    /// Reads the cumulative step count for the current local calendar day.
    /// A missing HealthKit sum is kept distinct from a measured zero.
    private func todayStepCount(referenceDate: Date, calendar: Calendar) async -> Double? {
        let queryGeneration = activeRefreshGeneration
        guard let type = HKObjectType.quantityType(forIdentifier: .stepCount) else {
            recordHealthQueryFailure("step count", generation: queryGeneration)
            return nil
        }
        let start = calendar.startOfDay(for: referenceDate)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: referenceDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { [weak self] _, statistics, error in
                if error != nil {
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure("step count", generation: queryGeneration)
                        continuation.resume(returning: nil)
                    }
                    return
                }
                let total = statistics?.sumQuantity()?.doubleValue(for: .count())
                continuation.resume(returning: total?.isFinite == true ? total : nil)
            }
            store.execute(query)
        }
    }

    /// Reads cumulative daily steps over a local-calendar window.
    /// Days without a HealthKit sum remain nil; query failures remain unavailable.
    private func stepHistoryDays(days: Int, failureLabel: String, referenceDate: Date, calendar: Calendar) async -> [StepDaySummary] {
        let queryGeneration = activeRefreshGeneration
        guard let firstDay = StepHistoryWindow.startDate(
                  days: days, referenceDate: referenceDate, calendar: calendar
              ),
              let type = HKObjectType.quantityType(forIdentifier: .stepCount) else {
            recordHealthQueryFailure(failureLabel, generation: queryGeneration)
            return []
        }
        var interval = DateComponents()
        interval.day = 1
        let predicate = HKQuery.predicateForSamples(withStart: firstDay, end: referenceDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: calendar.startOfDay(for: referenceDate),
                intervalComponents: interval
            )
            query.initialResultsHandler = { [weak self] _, collection, error in
                if error != nil {
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure(failureLabel, generation: queryGeneration)
                        continuation.resume(returning: [])
                    }
                    return
                }
                var days: [StepDaySummary] = []
                collection?.enumerateStatistics(from: firstDay, to: referenceDate) { statistics, _ in
                    let count = statistics.sumQuantity()?.doubleValue(for: .count())
                    days.append(StepDaySummary(
                        date: statistics.startDate,
                        count: StepHistoryWindow.normalizedCount(count)
                    ))
                }
                continuation.resume(returning: days.sorted { $0.date < $1.date })
            }
            store.execute(query)
        }
    }

    /// Reads Apple's recorded walking/running distance for the current local day.
    /// This deliberately uses HealthKit distance rather than estimating from steps.
    private func todayWalkingDistance(referenceDate: Date, calendar: Calendar) async -> Double? {
        let queryGeneration = activeRefreshGeneration
        guard let type = HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning) else {
            recordHealthQueryFailure("walking distance", generation: queryGeneration)
            return nil
        }
        let start = calendar.startOfDay(for: referenceDate)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: referenceDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { [weak self] _, statistics, error in
                if error != nil {
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure("walking distance", generation: queryGeneration)
                        continuation.resume(returning: nil)
                    }
                    return
                }
                let total = statistics?.sumQuantity()?.doubleValue(for: .meter())
                continuation.resume(returning: total?.isFinite == true ? total : nil)
            }
            store.execute(query)
        }
    }

    private func recordHealthQueryFailure(_ label: String, generation: UUID) {
        // Ignore callbacks from an older refresh once a newer refresh has started.
        guard generation == activeRefreshGeneration else { return }
        failedHealthQueries.insert(label)
        dataQueryStatusText = "HealthKit misslyckades · \(localizedFailureLabels)"
    }

    private func associationDescription(_ result: SleepRecoveryAssociation) -> String {
        guard let rho = result.spearmanRho else {
            switch result.availability {
            case .insufficientPairs(let required, let actual):
                return "\(actual)/\(required) matchande dagar · bygger underlag"
            case .noVariation:
                return "\(result.pairedNights) matchande dagar · ingen variation"
            case .available:
                return "Samband kan inte beräknas"
            }
        }
        let sign = rho > 0 ? "+" : ""
        return "Spearman ρ \(sign)\(String(format: "%.2f", rho)) · \(result.pairedNights) matchande dagar"
    }

    private func averageSleepText(history: [SleepDaySummary], days: Int, referenceDate: Date, calendar: Calendar) -> String {
        let totals = history.compactMap { day -> SleepWakeDayTotal? in
            guard let duration = day.asleepDuration else { return nil }
            return SleepWakeDayTotal(date: day.date, duration: duration)
        }
        guard let summary = SleepAverageAggregation.summary(
            from: totals, days: days, now: referenceDate, calendar: calendar
        ) else { return "—" }
        return "\(durationText(summary.averageDuration)) · \(summary.recordedWakeDates) nätter"
    }

    /// Groups deduplicated asleep intervals into nights, assigning each complete
    /// session to the calendar date on which it ended (the wake date).
    private func sleepHistoryDays(days: Int, referenceDate: Date, calendar: Calendar) async -> [SleepDaySummary] {
        let queryGeneration = activeRefreshGeneration
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [] }
        let queryNow = referenceDate
        guard days > 0, queryNow.timeIntervalSince1970.isFinite,
              let firstVisibleDate = calendar.date(
                byAdding: .day, value: -(days - 1), to: queryNow
              ) else { return [] }
        let firstVisibleDay = calendar.startOfDay(for: firstVisibleDate)
        guard firstVisibleDay.timeIntervalSince1970.isFinite,
              let queryStart = calendar.date(byAdding: .day, value: -1, to: firstVisibleDay),
              queryStart.timeIntervalSince1970.isFinite else { return [] }
        // Include the previous local calendar day so a night that started
        // before the visible window is counted in full on its wake date.
        let predicate = HKQuery.predicateForSamples(withStart: queryStart, end: queryNow)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { [weak self] _, samples, error in
                if error != nil {
                    // Record the failure before resuming the awaiting refresh.
                    // This removes the race where an empty result was interpreted
                    // before the MainActor diagnostic task had executed.
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure("sleep history", generation: queryGeneration)
                        continuation.resume(returning: [])
                    }
                    return
                }
                let asleepValues: Set<Int> = [
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue
                ]
                let rawIntervals = (samples as? [HKCategorySample] ?? [])
                    .filter { asleepValues.contains($0.value) && $0.endDate > $0.startDate }
                    .map { SleepInterval(start: $0.startDate, end: $0.endDate) }
                let completedIntervals = SleepIntervalProcessing.completedIntervals(
                    from: rawIntervals, through: queryNow
                )
                let sessions = SleepIntervalProcessing.sessions(from: completedIntervals)

                let dailyTotals = SleepHistoryAggregation.principalTotals(
                    for: sessions, calendar: calendar, firstVisibleDay: firstVisibleDay
                )
                let output = dailyTotals.map {
                    SleepDaySummary(date: $0.date, asleepDuration: $0.duration)
                }
                continuation.resume(returning: output)
            }
            store.execute(query)
        }
    }

    /// Estimates typical sleep timing from complete, deduplicated sleep sessions.
    /// Bedtimes are normalized across midnight before taking the median.
    private func sleepRegularity(days: Int, referenceDate: Date, calendar: Calendar) async -> (bedtime: String, wakeTime: String, detail: String, variability: String) {
        let queryGeneration = activeRefreshGeneration
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return ("—", "—", "Sömntider är inte tillgängliga.", "Variation visas när minst tre nätter finns.")
        }
        let queryNow = referenceDate
        guard days > 0, queryNow.timeIntervalSince1970.isFinite,
              let queryStart = calendar.date(byAdding: .day, value: -days, to: queryNow),
              queryStart.timeIntervalSince1970.isFinite else {
            return ("—", "—", "Sömnfönstret kunde inte beräknas.", "Variation kunde inte beräknas.")
        }
        let predicate = HKQuery.predicateForSamples(withStart: queryStart, end: queryNow)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { [weak self] _, samples, error in
                if error != nil {
                    // Record the failure before resuming the awaiting refresh.
                    // This removes the race where an empty result was interpreted
                    // before the MainActor diagnostic task had executed.
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure("sleep regularity", generation: queryGeneration)
                        continuation.resume(returning: ("—", "—", "Sömntider kunde inte hämtas från Apple Hälsa.", "Variation kunde inte hämtas."))
                    }
                    return
                }
                let asleepValues: Set<Int> = [
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue
                ]
                let rawIntervals = (samples as? [HKCategorySample] ?? [])
                    .filter { asleepValues.contains($0.value) && $0.endDate > $0.startDate }
                    .map { SleepInterval(start: $0.startDate, end: $0.endDate) }
                let completedIntervals = SleepIntervalProcessing.completedIntervals(
                    from: rawIntervals, through: queryNow
                )
                let sessions = SleepIntervalProcessing.sessions(from: completedIntervals)

                // Keep one qualifying principal session per local wake date.
                // This prevents a second long sleep period on the same date
                // from counting as another regularity observation.
                let mainSessions = SleepSessionSelection.representativeSessionsPerWakeDate(
                    from: sessions, calendar: calendar
                ).filter { $0.end >= queryStart }

                guard mainSessions.count >= 3 else {
                    continuation.resume(returning: ("—", "—", "\(mainSessions.count)/3 nätter · mönster byggs upp", "Variation visas när minst tre nätter finns."))
                    return
                }

                let bedMinutes = mainSessions.compactMap { session -> Int? in
                    let parts = calendar.dateComponents([.hour, .minute], from: session.start)
                    guard let hour = parts.hour, let minute = parts.minute,
                          (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
                    return hour * 60 + minute
                }
                let wakeMinutes = mainSessions.compactMap { session -> Int? in
                    let parts = calendar.dateComponents([.hour, .minute], from: session.end)
                    guard let hour = parts.hour, let minute = parts.minute,
                          (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
                    return hour * 60 + minute
                }
                guard let typicalBedtime = SleepClockAggregation.typicalMinuteOfDay(from: bedMinutes),
                      let typicalWakeTime = SleepClockAggregation.typicalMinuteOfDay(from: wakeMinutes) else {
                    continuation.resume(returning: ("—", "—", "För få giltiga sömntider för att beräkna ett mönster.", "Variation kräver minst tre giltiga nätter."))
                    return
                }

                func clockText(_ minutes: Int) -> String {
                    var components = DateComponents()
                    components.year = 2001
                    components.month = 1
                    components.day = 1
                    components.hour = minutes / 60
                    components.minute = minutes % 60
                    guard let date = calendar.date(from: components) else { return "—" }
                    return date.formatted(date: .omitted, time: .shortened)
                }

                let bedtimeMAD = SleepClockAggregation.medianAbsoluteDeviationMinutes(from: bedMinutes)
                let wakeTimeMAD = SleepClockAggregation.medianAbsoluteDeviationMinutes(from: wakeMinutes)
                let variabilityParts = [
                    bedtimeMAD.map { "läggtid ±\($0) min" },
                    wakeTimeMAD.map { "uppvaknande ±\($0) min" }
                ].compactMap { $0 }
                let variability = variabilityParts.isEmpty
                    ? "Variation kräver minst tre giltiga nätter."
                    : "Median absolut avvikelse (MAD): " + variabilityParts.joined(separator: " · ")

                continuation.resume(returning: (
                    clockText(typicalBedtime),
                    clockText(typicalWakeTime),
                    "Median för läggtid och uppvaknande från \(mainSessions.count) registrerade nätter · senaste \(days) dagarna",
                    variability
                ))
            }
            store.execute(query)
        }
    }

    private func modelSignalStatus(
        _ assessment: RecoverySignalAssessment,
        historyUnavailable: Bool
    ) -> String {
        if historyUnavailable {
            return "Historiken kunde inte hämtas"
        }
        switch assessment.availability {
        case .available:
            return "Jämförbar med personlig baslinje"
        case .missingMeasurement:
            return "Ingen aktuell mätning"
        case .insufficientHistory(let required, let actual):
            return "Bygger baslinje · \(actual)/\(required) dagar"
        case .staleMeasurement:
            return "Senaste mätningen är inaktuell"
        case .invalidMeasurement:
            return "Underlaget kan inte jämföras"
        }
    }


    /// Compares the median of the most recent 30 completed days with the
    /// preceding 30 completed days. Requires at least 10 observed days in
    /// each window; missing days are never treated as zero.
    private func longRangeTrendDescription(
        history: [RecoveryHistoryPoint],
        now: Date,
        calendar: Calendar,
        unit: String
    ) -> String {
        guard now.timeIntervalSince1970.isFinite else {
            return "60-dagars jämförelse kunde inte beräknas."
        }
        let today = calendar.startOfDay(for: now)
        guard today.timeIntervalSince1970.isFinite,
              let recentStart = calendar.date(byAdding: .day, value: -30, to: today),
              let earlierStart = calendar.date(byAdding: .day, value: -60, to: today),
              recentStart.timeIntervalSince1970.isFinite,
              earlierStart.timeIntervalSince1970.isFinite else {
            return "60-dagars jämförelse kunde inte beräknas."
        }
        // Count observed calendar days, not raw samples. Duplicate HealthKit
        // records on one date are collapsed to a daily median.
        let recent = DailyRecoveryAggregation.medians(
            from: history, startingAt: recentStart, endingBefore: today,
            now: now, calendar: calendar
        )
        let earlier = DailyRecoveryAggregation.medians(
            from: history, startingAt: earlierStart, endingBefore: recentStart,
            now: now, calendar: calendar
        )
        guard recent.count >= 10, earlier.count >= 10 else {
            return "För få registrerade dagar · \(earlier.count)/30 tidigare och \(recent.count)/30 senaste."
        }
        func median(_ values: [Double]) -> Double {
            let sorted = values.sorted()
            let middle = sorted.count / 2
            return sorted.count.isMultiple(of: 2)
                ? sorted[middle - 1] / 2 + sorted[middle] / 2
                : sorted[middle]
        }
        let previousMedian = median(earlier)
        let currentMedian = median(recent)
        guard previousMedian.isFinite, previousMedian > 0,
              currentMedian.isFinite else {
            return "60-dagars jämförelse kunde inte beräknas."
        }
        let difference = currentMedian - previousMedian
        let percentage = abs(difference / previousMedian) * 100
        guard difference.isFinite,
              percentage.isFinite,
              let rounded = roundedInteger(percentage),
              let previousDisplay = roundedInteger(previousMedian),
              let currentDisplay = roundedInteger(currentMedian) else {
            return "60-dagars jämförelse kunde inte beräknas."
        }
        if abs(difference) < max(previousMedian * 0.02, 0.01) {
            return "Stabilt · medianen är ungefär oförändrad mellan perioderna (\(previousDisplay) \(unit))."
        }
        let direction = difference > 0 ? "högre" : "lägre"
        return "\(rounded)% \(direction) än föregående 30 dagar · median \(currentDisplay) \(unit) mot \(previousDisplay) \(unit)."
    }

    private func trendDescription(_ assessment: RecoveryTrendAssessment) -> String {
        switch assessment.direction {
        case .increased:
            return "Ökat · \(assessment.earlierDays)/7 till \(assessment.recentDays)/7 dagar"
        case .decreased:
            return "Minskat · \(assessment.earlierDays)/7 till \(assessment.recentDays)/7 dagar"
        case .unchanged:
            return "Oförändrat · \(assessment.earlierDays)/7 till \(assessment.recentDays)/7 dagar"
        case .insufficientCoverage:
            return "För få registrerade dagar · \(assessment.earlierDays)/7 och \(assessment.recentDays)/7"
        }
    }

    private func roundedInteger(_ value: Double) -> Int? {
        guard value.isFinite,
              value >= Double(Int.min),
              value < Double(Int.max) else { return nil }
        return Int(value.rounded())
    }

    private func durationText(_ interval: TimeInterval) -> String {
        guard interval.isFinite, interval >= 0,
              interval / 60 < Double(Int.max) else {
            return "Kan inte visas · ogiltig varaktighet"
        }
        let minutes = Int(interval / 60)
        return "\(minutes / 60) tim \(minutes % 60) min"
    }

    private func latestSleepSession(referenceDate: Date, calendar: Calendar) async -> SleepSession? {
        let queryGeneration = activeRefreshGeneration
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }
        guard referenceDate.timeIntervalSince1970.isFinite,
              let windowStart = calendar.date(byAdding: .hour, value: -36, to: referenceDate),
              windowStart.timeIntervalSince1970.isFinite else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: referenceDate)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { [weak self] _, samples, error in
                if error != nil {
                    // Record the failure before resuming the awaiting refresh.
                    // This removes the race where an empty result was interpreted
                    // before the MainActor diagnostic task had executed.
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure("latest sleep", generation: queryGeneration)
                        continuation.resume(returning: nil)
                    }
                    return
                }
                let asleepValues: Set<Int> = [
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue
                ]
                let categories = (samples as? [HKCategorySample] ?? []).filter { $0.endDate > $0.startDate }
                let queryNow = referenceDate
                let rawAsleep = categories
                    .filter { asleepValues.contains($0.value) }
                    .map { SleepInterval(start: max($0.startDate, windowStart), end: $0.endDate) }
                let completedAsleep = SleepIntervalProcessing.completedIntervals(
                    from: rawAsleep, through: queryNow
                )
                let groups = SleepIntervalProcessing.sessions(from: completedAsleep)
                guard let latest = SleepSessionSelection.latestMainSession(from: groups) else {
                    continuation.resume(returning: nil)
                    return
                }
                let bedValue = HKCategoryValueSleepAnalysis.inBed.rawValue
                let bedIntervals = categories.filter { $0.value == bedValue }
                    .map { (start: $0.startDate, end: $0.endDate) }
                    .filter { $0.end > latest.start && $0.start < latest.end }
                // Keep full overlapping in-bed samples so sleep-onset and
                // wake-in-bed time remain included, but count their union only once.
                let timeInBed = SleepDurationAggregation.unionDuration(
                    of: bedIntervals.map { SleepInterval(start: $0.start, end: $0.end) }
                )
                continuation.resume(returning: SleepSession(start: latest.start, end: latest.end, asleepDuration: latest.asleepDuration, timeInBed: timeInBed))
            }
            store.execute(query)
        }
    }


    private func latestSleepStages(for session: SleepSession?) async -> [SleepStageSegment] {
        let queryGeneration = activeRefreshGeneration
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis),
              let session else { return [] }
        let windowStart = session.start
        let windowEnd = session.end
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: windowEnd)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { [weak self] _, samples, error in
                if error != nil {
                    // Record the failure before resuming the awaiting refresh.
                    // This removes the race where an empty result was interpreted
                    // before the MainActor diagnostic task had executed.
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure("sleep stages", generation: queryGeneration)
                        continuation.resume(returning: [])
                    }
                    return
                }
                let stageNames: [Int: String] = [
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue: "Core",
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue: "Deep",
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue: "REM",
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue: "Unspecified"
                ]
                let records = (samples as? [HKCategorySample] ?? []).compactMap { sample -> SleepStageRecord? in
                    guard let stage = stageNames[sample.value] else { return nil }
                    return SleepStageRecord(
                        stage: stage, start: sample.startDate, end: sample.endDate,
                        sourceIdentifier: sample.sourceRevision.source.bundleIdentifier
                    )
                }
                let resolved = SleepStageSourceSelection.resolve(
                    records,
                    within: SleepInterval(start: windowStart, end: windowEnd)
                ).map { item in
                    SleepStageSegment(
                        id: "\(item.start.timeIntervalSince1970)-\(item.stage)",
                        start: item.start, end: item.end, stage: item.stage
                    )
                }
                continuation.resume(returning: resolved)
            }
            store.execute(query)
        }
    }


    /// Returns one median per calendar day, preventing days with many samples
    /// from carrying more weight in the provisional baseline than sparse days.
    private func dailyQuantityMedians(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, days: Int, referenceDate: Date, calendar: Calendar) async -> [RecoveryHistoryPoint] {
        let queryGeneration = activeRefreshGeneration
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return [] }
        // Use inclusive local calendar-day boundaries. Callers may request
        // 31 dates so the model can use 30 completed dates before today while
        // the chart separately presents its 30-date display window.
        let today = calendar.startOfDay(for: referenceDate)
        guard days > 0, today.timeIntervalSince1970.isFinite,
              let firstVisibleDay = calendar.date(byAdding: .day, value: -(days - 1), to: today),
              firstVisibleDay.timeIntervalSince1970.isFinite else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: firstVisibleDay, end: referenceDate)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { [weak self] _, samples, error in
                if error != nil {
                    // Record the failure before resuming the awaiting refresh.
                    // This removes the race where an empty result was interpreted
                    // before the MainActor diagnostic task had executed.
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure(
                            identifier == .heartRateVariabilitySDNN
                                ? "HRV history" : "resting heart rate history",
                            generation: queryGeneration
                        )
                        continuation.resume(returning: [])
                    }
                    return
                }
                let sourceSamples = (samples as? [HKQuantitySample] ?? []).compactMap { sample -> SourceRecoveryHistoryPoint? in
                    let startTimestamp = sample.startDate.timeIntervalSince1970
                    let endTimestamp = sample.endDate.timeIntervalSince1970
                    guard startTimestamp.isFinite, endTimestamp.isFinite,
                          sample.endDate >= sample.startDate else { return nil }
                    return SourceRecoveryHistoryPoint(
                        date: sample.endDate,
                        value: sample.quantity.doubleValue(for: unit),
                        sourceIdentifier: sample.sourceRevision.source.bundleIdentifier
                    )
                }
                let medians = BodyBatteryModelV1.aggregateSourceBalancedDailyMedians(
                    sourceSamples,
                    now: referenceDate,
                    calendar: calendar
                )
                continuation.resume(returning: medians)
            }
            store.execute(query)
        }
    }

    /// Reports a neutral percentage difference from the rolling personal baseline.
    /// No positive/negative recovery interpretation is inferred from this number.
    private func deviationDescription(latest: Double?, baselineSamples: [Double]) -> String {
        let values = baselineSamples.filter { $0.isFinite && $0 > 0 }.sorted()
        guard BodyBatteryModelV1.hasSufficientHistory(completedDays: values.count),
              let latest,
              latest.isFinite,
              latest > 0 else {
            return "Otillräcklig historik"
        }
        let baseline = MedianStatistics.median(ofSorted: values)
        guard baseline.isFinite, baseline > 0 else { return "Otillräcklig historik" }
        let difference = ((latest / baseline) - 1) * 100
        // HealthKit values are normally within physiological ranges, but keep
        // presentation safe even if a finite source value is extraordinarily large.
        guard difference.isFinite,
              difference >= Double(Int.min),
              difference < Double(Int.max) else {
            return "Kan inte visas · avvikelse utanför visningsområdet"
        }
        let roundedDifference = Int(difference.rounded())
        let sign = roundedDifference > 0 ? "+" : ""
        return "\(sign)\(roundedDifference)% jämfört med personlig median"
    }

    private func baselineDescription(samples: [Double], unit: String) -> String {
        let values = samples.filter { $0.isFinite && $0 > 0 }.sorted()
        guard BodyBatteryModelV1.hasSufficientHistory(completedDays: values.count) else {
            return "\(values.count)/14 dagar registrerade · bygger personlig baslinje"
        }
        let personalMedian = MedianStatistics.median(ofSorted: values)
        guard let displayedMedian = roundedInteger(personalMedian) else {
            return "Baslinjen ligger utanför visningsområdet"
        }
        return "\(values.count)/30 dagar · personlig median \(displayedMedian) \(unit)"
    }

    /// Describes the central 80% of observed daily medians; this is not a clinical reference range.
    private func observedRangeDescription(samples: [Double], unit: String) -> String {
        // Keep this presentation layer defensive even though HealthKit aggregation
        // already filters invalid values. A malformed value must not poison sorting,
        // percentile interpolation or the displayed coverage count.
        let sorted = samples.filter { $0.isFinite && $0 > 0 }.sorted()
        guard sorted.count >= 14 else {
            return "\(sorted.count)/14 dagar · bygger observerat intervall"
        }
        func percentile(_ fraction: Double) -> Double {
            let position = Double(sorted.count - 1) * fraction
            let lowerIndex = Int(position.rounded(.down))
            let upperIndex = Int(position.rounded(.up))
            let weight = position - Double(lowerIndex)
            return sorted[lowerIndex] * (1 - weight) + sorted[upperIndex] * weight
        }
        guard let lower = roundedInteger(percentile(0.10)),
              let upper = roundedInteger(percentile(0.90)) else {
            return "Observerat intervall ligger utanför visningsområdet"
        }
        return "Centrala 80 % av mätningarna · \(lower)–\(upper) \(unit)"
    }

    private func sampleAgeText(_ date: Date) -> String {
        let now = Date.now
        let timestamp = date.timeIntervalSince1970
        guard timestamp.isFinite else { return "Ogiltig tidsstämpel" }
        guard date <= now else { return "Framtidsdaterad mätning" }

        let elapsedSeconds = now.timeIntervalSince(date)
        guard elapsedSeconds.isFinite, elapsedSeconds >= 0 else {
            return "Mätningens ålder kan inte beräknas"
        }
        let elapsedMinutes = elapsedSeconds / 60
        // Date values can be finite yet still exceed Int's representable
        // range. Avoid a trapping Double-to-Int conversion for corrupt data.
        guard elapsedMinutes < Double(Int.max) else {
            return "Inaktuell · mycket gammal mätning"
        }
        let elapsed = Int(elapsedMinutes)
        let ageDescription: String
        if elapsed < 60 {
            ageDescription = "uppmätt för \(elapsed) min sedan"
        } else if elapsed / 60 < 24 {
            ageDescription = "uppmätt för \(elapsed / 60) tim sedan"
        } else {
            ageDescription = "uppmätt för \(elapsed / 1440) dagar sedan"
        }

        // Keep older readings visible for transparency, but never present them
        // as fresh recovery signals. The model's own freshness limit is 48 h.
        return elapsedSeconds > 48 * 60 * 60
            ? "Inaktuell · \(ageDescription)"
            : ageDescription
    }

    private func latestQuantity(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, referenceDate: Date, calendar: Calendar) async -> LatestQuantityReading? {
        let queryGeneration = activeRefreshGeneration
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return nil }
        let queryNow = referenceDate
        guard queryNow.timeIntervalSince1970.isFinite,
              let start = calendar.date(byAdding: .day, value: -7, to: queryNow),
              start.timeIntervalSince1970.isFinite else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: queryNow)
        return await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            // Fetch the complete recent window so an invalid newest record
            // cannot hide an older, valid measurement behind limit: 1.
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { [weak self] _, samples, error in
                if error != nil {
                    // Record the failure before resuming the awaiting refresh.
                    // This removes the race where an empty result was interpreted
                    // before the MainActor diagnostic task had executed.
                    Task { @MainActor [weak self] in
                        self?.recordHealthQueryFailure(
                            identifier == .heartRateVariabilitySDNN
                                ? "latest HRV reading" : "latest resting heart rate reading",
                            generation: queryGeneration
                        )
                        continuation.resume(returning: nil)
                    }
                    return
                }
                let readings = (samples as? [HKQuantitySample] ?? []).compactMap { sample -> LatestQuantityReading? in
                    let value = sample.quantity.doubleValue(for: unit)
                    let startTimestamp = sample.startDate.timeIntervalSince1970
                    let endTimestamp = sample.endDate.timeIntervalSince1970
                    guard value.isFinite, value > 0,
                          startTimestamp.isFinite, endTimestamp.isFinite,
                          sample.endDate >= sample.startDate else { return nil }
                    return LatestQuantityReading(value: value, date: sample.endDate)
                }
                continuation.resume(
                    returning: BodyBatteryModelV1.latestValidMeasurement(from: readings, now: queryNow)
                )
            }
            store.execute(query)
        }
    }
}
