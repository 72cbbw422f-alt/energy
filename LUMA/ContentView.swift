import SwiftUI
import UIKit
import UserNotifications

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var health = HealthStore()
    @State private var selectedTab = 0
    @State private var showingSettings = false

    var body: some View {
        ZStack {
            LumaPalette.background.ignoresSafeArea()

            TabView(selection: $selectedTab) {
                HomeView(health: health, showingSettings: $showingSettings)
                    .tabItem { Label("Today", systemImage: "sparkle") }
                    .tag(0)
                SleepView(health: health)
                    .tabItem { Label("Sleep", systemImage: "moon.zzz") }
                    .tag(1)
                RecoveryView(health: health)
                    .tabItem { Label("Recovery", systemImage: "waveform.path.ecg") }
                    .tag(2)
            }
            .tint(LumaPalette.amber)
        }
        .task { await health.requestAccessAndRefresh() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await health.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSSystemTimeZoneDidChange)) { _ in
            Task { await health.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            Task { await health.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            Task { await health.refresh() }
        }
        .sheet(isPresented: $showingSettings) { LumaSettingsView() }
    }
}

enum LumaPalette {
    static let background = Color(red: 0.035, green: 0.039, blue: 0.047)
    static let surface = Color(red: 0.085, green: 0.087, blue: 0.095)
    static let amber = Color(red: 1.0, green: 0.57, blue: 0.24)
    static let gold = Color(red: 1.0, green: 0.76, blue: 0.43)
    static let teal = Color(red: 0.22, green: 0.82, blue: 0.68)
    static let muted = Color(red: 0.62, green: 0.62, blue: 0.64)
}

struct HomeView: View {
    @ObservedObject var health: HealthStore
    @Binding var showingSettings: Bool

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                header

                EnergyOrb(score: health.bodyBattery)
                    .frame(height: 350)
                    .padding(.top, -2)

                HStack(spacing: 8) {
                    Image(systemName: "leaf.fill")
                        .foregroundStyle(LumaPalette.teal)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(health.bodyBattery == nil ? "Återhämtningsbilden byggs upp" : "Dagens återhämtning")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                        Text(health.bodyBattery == nil
                             ? "LUMA samlar in underlag innan ett energivärde visas."
                             : health.insight)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(.white.opacity(0.76))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 17)
                .padding(.vertical, 15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(colors: [
                        LumaPalette.teal.opacity(0.20),
                        Color.white.opacity(0.045),
                        LumaPalette.amber.opacity(0.10)
                    ], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 22)
                )
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.10), lineWidth: 1))

                HStack(alignment: .top, spacing: 10) {
                    HomeSignalCard(title: "SÖMN", value: health.sleepDurationText,
                                   detail: "Senaste registrerade natt", symbol: "bed.double.fill",
                                   tint: Color(red: 0.42, green: 0.78, blue: 0.88))
                    HomeSignalCard(title: "HRV", value: health.hrvText,
                                   detail: health.hrvFreshnessText, symbol: "waveform.path.ecg",
                                   tint: LumaPalette.amber)
                    HomeSignalCard(title: "VILOPULS", value: health.restingHeartRateText,
                                   detail: health.restingHeartRateFreshnessText, symbol: "heart",
                                   tint: Color(red: 1.0, green: 0.48, blue: 0.36))
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 9) {
                        ZStack {
                            Circle().fill(LumaPalette.amber.opacity(0.16)).frame(width: 38, height: 38)
                            Image(systemName: "scope").font(.system(size: 17, weight: .medium))
                                .foregroundStyle(LumaPalette.gold)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("DAGENS FOKUS")
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .tracking(1.7)
                                .foregroundStyle(LumaPalette.gold)
                            Text("En tydligare bild, dag för dag")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        Spacer()
                    }
                    Text(health.insight)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineSpacing(3)
                }
                .padding(17)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(colors: [
                        LumaPalette.surface,
                        LumaPalette.amber.opacity(0.15)
                    ], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 21)
                )
                .overlay(RoundedRectangle(cornerRadius: 21).stroke(.white.opacity(0.09), lineWidth: 1))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("LUMA")
                            .tracking(2.6)
                        Spacer()
                        Text(health.lastUpdatedText)
                    }
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(LumaPalette.muted)

                    Text(health.dataQueryStatusText)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(health.dataQueryStatusText.contains("failed")
                            ? LumaPalette.amber
                            : LumaPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)

                    if health.dataQueryStatusText.contains("failed") {
                        Button {
                            Task { await health.refresh() }
                        } label: {
                            Label("Försök hämta HealthKit igen", systemImage: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(LumaPalette.gold)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(LumaPalette.amber.opacity(0.10), in: Capsule())
                                .overlay(Capsule().stroke(LumaPalette.amber.opacity(0.22), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 30)
        }
        .background(
            ZStack {
                LumaPalette.background
                LinearGradient(colors: [
                    Color(red: 0.10, green: 0.11, blue: 0.15).opacity(0.70),
                    .clear,
                    LumaPalette.amber.opacity(0.045)
                ], startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
        )
    }

    private var header: some View {
        HStack {
            Spacer()
            HStack(spacing: 9) {
                Image(systemName: "waveform.path")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(LumaPalette.amber)
                Text("L U M A")
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .tracking(2.8)
                    .foregroundStyle(.white.opacity(0.94))
            }
            Spacer()
            Button { showingSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.86))
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.075), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.10), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .overlay(alignment: .leading) {
            Text(Date.now.formatted(.dateTime.hour().minute()))
                .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(LumaPalette.muted)
        }
        .padding(.vertical, 5)
    }
}

private struct HomeSignalCard: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(tint)
                .frame(height: 22)
            Text(title)
                .font(.system(size: 8, weight: .semibold, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(LumaPalette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(value)
                .font(.system(size: 19, weight: .light, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(detail)
                .font(.system(size: 9, weight: .regular))
                .foregroundStyle(LumaPalette.muted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
        .background(
            LinearGradient(colors: [.white.opacity(0.085), .white.opacity(0.025)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.085), lineWidth: 1))
    }
}

struct SleepView: View {
    @ObservedObject var health: HealthStore
    var body: some View {
        DetailScaffold(title: "Sleep", subtitle: "Your night, in a new light.") {
            EnergyOrb(score: health.bodyBattery, compact: true).frame(height: 230)
            LumaMetric(title: "TIME ASLEEP", value: health.sleepDurationText, detail: "Latest detected sleep session", symbol: "moon.stars")
            HStack(spacing: 12) {
                LumaMetric(title: "TIME IN BED", value: health.timeInBedText, detail: "Only when recorded", symbol: "bed.double")
                LumaMetric(title: "SLEEP WINDOW", value: health.sleepSessionText, detail: "Start – end", symbol: "clock")
            }
            VStack(alignment: .leading, spacing: 14) {
                Text("SLEEP HISTORY")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(LumaPalette.muted)
                HStack(spacing: 12) {
                    historyAverage(title: "7-DAY AVG", value: health.sleepAverage7Text)
                    historyAverage(title: "30-DAY AVG", value: health.sleepAverage30Text)
                }
                if !health.sleepHistory.isEmpty {
                    SleepHistoryBars(days: health.sleepHistory)
                        .frame(height: 76)
                    Text("The longest qualifying sleep session is shown for each wake date; shorter naps are excluded. Empty days indicate missing records, not zero sleep.")
                        .font(.system(size: 10))
                        .foregroundStyle(LumaPalette.muted)
                } else {
                    Text("Sleep history will appear when Health provides recorded sleep samples.")
                        .font(.system(size: 12))
                        .foregroundStyle(LumaPalette.muted)
                }
            }
            .padding(18)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.07), lineWidth: 1))
            VStack(alignment: .leading, spacing: 14) {
                Text("SLEEP REGULARITY")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(LumaPalette.muted)
                HStack(spacing: 12) {
                    historyAverage(title: "TYPICAL BEDTIME", value: health.typicalBedtimeText)
                    historyAverage(title: "TYPICAL WAKE", value: health.typicalWakeTimeText)
                }
                Text(health.sleepRegularityDetail)
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
                Text("Based on the median start and end times of recorded main sleep sessions. Short naps are excluded.")
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
            }
            .padding(18)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.07), lineWidth: 1))
            VStack(alignment: .leading, spacing: 12) {
                Text("SLEEP STAGES")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(LumaPalette.muted)
                if health.sleepStageSegments.isEmpty {
                    Text(health.sleepStageSummary)
                        .font(.system(size: 15, weight: .regular, design: .rounded))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineSpacing(5)
                } else {
                    SleepStageTimeline(segments: health.sleepStageSegments)
                    Text(health.sleepStageSummary)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineSpacing(4)
                }
                Text("Timeline shows the latest detected session and uses one Health source to avoid conflicting stage records.")
                    .font(.system(size: 11))
                    .foregroundStyle(LumaPalette.muted)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.07), lineWidth: 1))
            Text(health.sleepMessage)
                .font(.system(size: 16, design: .serif))
                .foregroundStyle(.white.opacity(0.8))
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

private func historyAverage(title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
        Text(title)
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .tracking(1.1)
            .foregroundStyle(LumaPalette.muted)
        Text(value)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(LumaPalette.gold)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
}

struct SleepHistoryBars: View {
    let days: [SleepDaySummary]

    private var visibleDates: [Date] {
        let calendar = Calendar.current
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: -(6 - offset), to: calendar.startOfDay(for: .now))
        }
    }

    private var maximum: TimeInterval {
        max(days.compactMap(\.asleepDuration).max() ?? 1, 1)
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(visibleDates, id: \.self) { date in
                let duration = days.first(where: { Calendar.current.isDate($0.date, inSameDayAs: date) })?.asleepDuration
                VStack(spacing: 5) {
                    Group {
                        if let duration {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(LumaPalette.amber.opacity(0.9))
                                .frame(height: max(4, CGFloat(duration / maximum) * 52))
                        } else {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(.white.opacity(0.07))
                                .frame(height: 4)
                        }
                    }
                    Text(date.formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(LumaPalette.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .accessibilityLabel(duration.map {
                    "\(date.formatted(date: .abbreviated, time: .omitted)): \(Int($0 / 60)) minutes"
                } ?? "\(date.formatted(date: .abbreviated, time: .omitted)): no sleep record")
            }
        }
    }
}

struct SleepStageTimeline: View {
    let segments: [SleepStageSegment]

    private var rangeStart: Date { segments.map(\.start).min() ?? .now }
    private var rangeEnd: Date { segments.map(\.end).max() ?? .now }
    private var totalDuration: TimeInterval { max(rangeEnd.timeIntervalSince(rangeStart), 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.055))
                    ForEach(segments) { segment in
                        let leading = CGFloat(segment.start.timeIntervalSince(rangeStart) / totalDuration) * proxy.size.width
                        let width = max(3, CGFloat(segment.end.timeIntervalSince(segment.start) / totalDuration) * proxy.size.width)
                        Capsule()
                            .fill(color(for: segment.stage))
                            .frame(width: min(width, proxy.size.width - leading), height: 22)
                            .offset(x: leading)
                    }
                }
            }
            .frame(height: 22)

            HStack {
                Text(rangeStart.formatted(date: .omitted, time: .shortened))
                Spacer()
                Text(rangeEnd.formatted(date: .omitted, time: .shortened))
            }
            .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
            .foregroundStyle(LumaPalette.muted)

            HStack(spacing: 12) {
                legend("Deep", color: color(for: "Deep"))
                legend("Core", color: color(for: "Core"))
                legend("REM", color: color(for: "REM"))
                legend("Other", color: color(for: "Unspecified"))
            }
        }
    }

    private func color(for stage: String) -> Color {
        switch stage {
        case "Deep": return Color(red: 0.72, green: 0.34, blue: 0.22)
        case "Core": return LumaPalette.amber
        case "REM": return LumaPalette.gold
        default: return LumaPalette.muted.opacity(0.8)
        }
    }

    private func legend(_ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(LumaPalette.muted)
        }
    }
}

struct RecoveryView: View {
    @ObservedObject var health: HealthStore
    var body: some View {
        DetailScaffold(title: "Recovery", subtitle: "Listen to what your body is telling you.") {
            HStack(spacing: 12) {
                LumaMetric(title: "HRV", value: health.hrvText, detail: health.hrvFreshnessText, symbol: "waveform.path")
                LumaMetric(title: "RESTING HEART", value: health.restingHeartRateText, detail: health.restingHeartRateFreshnessText, symbol: "heart")
            }
            VStack(alignment: .leading, spacing: 10) {
                RecoveryHistoryBars(title: "HRV · 30 DAYS", points: health.hrvHistory, tint: LumaPalette.amber)
                RecoveryHistoryBars(title: "RESTING HEART RATE · 30 DAYS", points: health.restingHeartRateHistory, tint: LumaPalette.gold)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("SLEEP & RECOVERY · EXPERIMENTAL")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(LumaPalette.muted)
                baselineLine(title: "SLEEP ↔ HRV · SAME DATE", value: health.sleepHRVAssociationText)
                baselineLine(title: "SLEEP ↔ RESTING HR · SAME DATE", value: health.sleepRestingHeartRateAssociationText)
                Text("Descriptive association across matching calendar dates only. Daily recovery medians may include readings from any time of day; this does not show that sleep caused a recovery change.")
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
                    .lineSpacing(3)
            }
            .padding(18)
            .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.06), lineWidth: 1))

            VStack(alignment: .leading, spacing: 16) {
                Text("PERSONAL BASELINE")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(LumaPalette.muted)
                baselineLine(title: "HRV · SDNN", value: health.hrvBaselineText)
                baselineLine(title: "HRV OBSERVED RANGE", value: health.hrvObservedRangeText)
                Rectangle().fill(.white.opacity(0.07)).frame(height: 1)
                baselineLine(title: "RESTING HEART RATE", value: health.restingHeartRateBaselineText)
                baselineLine(title: "RESTING HR OBSERVED RANGE", value: health.restingHeartRateObservedRangeText)
                baselineLine(title: "HRV VS PERSONAL AVG", value: health.hrvDeviationText)
                Rectangle().fill(.white.opacity(0.07)).frame(height: 1)
                baselineLine(title: "RESTING HR VS AVG", value: health.restingHeartRateDeviationText)
                Text(health.recoveryCoverageText)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(LumaPalette.muted)

                Text("LUMA needs repeated readings before comparing your recovery with your own normal range.")
                    .font(.system(size: 11))
                    .foregroundStyle(LumaPalette.muted)
                    .lineSpacing(3)
            }
            .padding(18)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.07), lineWidth: 1))
            Text(health.recoveryMessage)
                .font(.system(size: 16, design: .serif))
                .foregroundStyle(.white.opacity(0.8))
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

struct RecoveryHistoryBars: View {
    let title: String
    let points: [RecoveryHistoryPoint]
    let tint: Color

    private var visibleDates: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return (0..<30).compactMap { offset in
            calendar.date(byAdding: .day, value: -(29 - offset), to: today)
        }
    }

    private var maximum: Double {
        max(points.map(\.value).max() ?? 1, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(title)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(LumaPalette.muted)
                Spacer()
                Text("\(points.count)/30 DAYS")
                    .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(LumaPalette.muted)
            }

            HStack(alignment: .bottom, spacing: 3) {
                ForEach(visibleDates, id: \.self) { date in
                    let point = points.first { Calendar.current.isDate($0.date, inSameDayAs: date) }
                    RoundedRectangle(cornerRadius: 2)
                        .fill(point == nil ? Color.white.opacity(0.07) : tint.opacity(0.88))
                        .frame(maxWidth: .infinity)
                        .frame(height: point.map { max(4, CGFloat($0.value / maximum) * 54) } ?? 3)
                        .accessibilityLabel(point.map {
                            "\(date.formatted(date: .abbreviated, time: .omitted)): \(Int($0.value.rounded()))"
                        } ?? "\(date.formatted(date: .abbreviated, time: .omitted)): no reading")
                }
            }
            .frame(height: 56, alignment: .bottom)

            HStack {
                Text(visibleDates.first?.formatted(.dateTime.day().month(.abbreviated)) ?? "")
                Spacer()
                Text("TODAY")
            }
            .font(.system(size: 9, weight: .medium, design: .rounded))
            .foregroundStyle(LumaPalette.muted)
        }
        .padding(16)
        .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.06), lineWidth: 1))
    }
}

private func baselineLine(title: String, value: String) -> some View {
    HStack(alignment: .firstTextBaseline) {
        Text(title)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .tracking(0.8)
            .foregroundStyle(LumaPalette.muted)
        Spacer()
        Text(value)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(LumaPalette.gold)
            .multilineTextAlignment(.trailing)
    }
}

struct DetailScaffold<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(title).font(.system(size: 34, weight: .regular, design: .serif))
                    Text(subtitle).font(.system(size: 14)).foregroundStyle(LumaPalette.muted)
                }
                content
            }
            .padding(22)
            .padding(.top, 20)
        }
        .background(LumaPalette.background.ignoresSafeArea())
    }
}


struct LumaSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("luma.morningEnabled") private var morningEnabled = true
    @AppStorage("luma.afternoonEnabled") private var afternoonEnabled = false
    @AppStorage("luma.eveningEnabled") private var eveningEnabled = true
    @State private var permissionMessage = "Notifications are optional and can be changed at any time."

    var body: some View {
        NavigationStack {
            ZStack {
                LumaPalette.background.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 22) {
                    Text("DAILY RITUALS")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(LumaPalette.muted)
                    notificationRow("Morning briefing", detail: "Sleep and overnight recovery", time: "07:00", isOn: $morningEnabled)
                    notificationRow("Energy check-in", detail: "A gentle afternoon pulse", time: "14:00", isOn: $afternoonEnabled)
                    notificationRow("Evening reflection", detail: "Daily load and wind-down", time: "21:00", isOn: $eveningEnabled)
                    Text(permissionMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(LumaPalette.muted)
                        .padding(.top, 4)
                    Button {
                        Task { await saveNotifications() }
                    } label: {
                        Text("Save notification schedule")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(LumaPalette.gold, in: Capsule())
                    }
                    .padding(.top, 8)
                    Spacer()
                }
                .padding(24)
            }
            .navigationTitle("LUMA")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.tint(LumaPalette.gold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func notificationRow(_ title: String, detail: String, time: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 16, weight: .medium))
                Text(detail).font(.system(size: 12)).foregroundStyle(LumaPalette.muted)
            }
            Spacer()
            Text(time).font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(LumaPalette.gold)
            Toggle(title, isOn: isOn).labelsHidden().tint(LumaPalette.amber)
        }
        .padding(16)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 18))
    }

    @MainActor
    private func saveNotifications() async {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            guard granted else {
                permissionMessage = "Notifications are disabled in iOS Settings. You can enable them there whenever you like."
                return
            }
            let identifiers = ["luma.morning", "luma.afternoon", "luma.evening"]
            center.removePendingNotificationRequests(withIdentifiers: identifiers)
            let schedules: [(Bool, Int, Int, String, String, String)] = [
                (morningEnabled, 7, 0, "A new day begins", "Your sleep and overnight recovery are ready to explore.", "luma.morning"),
                (afternoonEnabled, 14, 0, "Check in with your energy", "Take a moment to notice how your day is unfolding.", "luma.afternoon"),
                (eveningEnabled, 21, 0, "Time to wind down", "Reflect on today and make space for recovery.", "luma.evening")
            ]
            for (enabled, hour, minute, title, body, identifier) in schedules where enabled {
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = body
                content.sound = .default
                var components = DateComponents()
                components.hour = hour
                components.minute = minute
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            }
            permissionMessage = "Your notification schedule has been saved on this device."
        } catch {
            permissionMessage = "LUMA could not save notifications. Please try again."
        }
    }
}
