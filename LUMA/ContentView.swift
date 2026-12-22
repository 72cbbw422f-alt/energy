import SwiftUI
import UIKit
import UserNotifications

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var health = HealthStore()
    @State private var selectedTab = 0
    @State private var showingSettings = false

    var body: some View {
        ZStack {
            OrganicFutureAtmosphere()
                .ignoresSafeArea()

            TabView(selection: $selectedTab) {
                HomeView(health: health, showingSettings: $showingSettings, selectedTab: $selectedTab)
                    .tabItem { Label("Hem", systemImage: "house.fill") }
                    .tag(0)
                SleepView(health: health)
                    .tabItem { Label("Sömn", systemImage: "moon.zzz") }
                    .tag(1)
                RecoveryView(health: health)
                    .tabItem { Label("Återhämtning", systemImage: "waveform.path.ecg") }
                    .tag(2)
                TrendsView(health: health)
                    .tabItem { Label("Trender", systemImage: "chart.bar.xaxis") }
                    .tag(3)
                MoreView(health: health, showingSettings: $showingSettings)
                    .tabItem { Label("Mer", systemImage: "square.grid.2x2") }
                    .tag(4)
            }
            .tint(LumaPalette.cyan)
        }
        .task { await health.refresh() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await health.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSSystemTimeZoneDidChange)) { _ in
            Task { await health.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            Task { await health.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            Task { await health.refresh() }
        }
        .sheet(isPresented: $showingSettings) { LumaSettingsView(health: health) }
    }
}

enum LumaPalette {
    // Organic Future: deep petrol/navy foundations with luminous spectral accents.
    static let background = Color(red: 0.012, green: 0.025, blue: 0.065)
    static let surface = Color(red: 0.035, green: 0.075, blue: 0.135)
    static let amber = Color(red: 1.0, green: 0.43, blue: 0.25)
    static let gold = Color(red: 1.0, green: 0.68, blue: 0.42)
    static let teal = Color(red: 0.08, green: 0.88, blue: 0.82)
    static let cyan = Color(red: 0.12, green: 0.76, blue: 1.0)
    static let violet = Color(red: 0.56, green: 0.34, blue: 1.0)
    static let magenta = Color(red: 0.88, green: 0.30, blue: 0.92)
    static let muted = Color(red: 0.62, green: 0.72, blue: 0.82)
}

/// Lightweight, static spectral lighting shared by every primary screen.
/// Uses a small number of blurred gradients rather than animated layers so
/// the new visual identity does not add continuous rendering work.
private struct OrganicFutureAtmosphere: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LumaPalette.background
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [LumaPalette.teal.opacity(0.19), .clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 230
                        )
                    )
                    .frame(width: 460, height: 460)
                    .position(x: proxy.size.width * 0.06, y: proxy.size.height * 0.20)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [LumaPalette.violet.opacity(0.20), .clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 250
                        )
                    )
                    .frame(width: 500, height: 500)
                    .position(x: proxy.size.width * 0.96, y: proxy.size.height * 0.52)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [LumaPalette.cyan.opacity(0.10), .clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 210
                        )
                    )
                    .frame(width: 420, height: 420)
                    .position(x: proxy.size.width * 0.28, y: proxy.size.height * 0.96)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

struct HomeView: View {
    // Cache the bundled backdrop once instead of reopening it on every SwiftUI redraw.
    private static let landscapeImage = UIImage(
        contentsOfFile: Bundle.main.path(forResource: "LumaLandscape", ofType: "PNG") ?? ""
    )

    let health: HealthStore
    @Binding var showingSettings: Bool
    @Binding var selectedTab: Int
    @State private var isRetryingHealthData = false
    @State private var showingActivityDetails = false

    var body: some View {
        ZStack {
            atmosphereBackground

            ScrollView(showsIndicators: false) {
                VStack(spacing: 13) {
                    header
                        .padding(.top, 7)

                    greeting

                    Button {
                        selectedTab = 2
                    } label: {
                        EnergyOrb(score: health.bodyBattery, statusText: health.recoveryText)
                            .frame(height: 280)
                            .padding(.top, -5)
                            .padding(.bottom, -2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Öppna återhämtningsdetaljer")
                    .accessibilityHint("Visar HRV, vilopuls och personlig historik")

                    recoveryStatus
                    stepsCard

                    HStack(alignment: .top, spacing: 9) {
                        HomeSignalCard(
                            title: "SÖMN",
                            value: health.sleepDurationText,
                            detail: "Senaste natten",
                            symbol: "bed.double.fill",
                            tint: Color(red: 0.42, green: 0.82, blue: 0.94),
                            action: { selectedTab = 1 }
                        )
                        HomeSignalCard(
                            title: "HRV",
                            value: health.hrvText,
                            detail: health.hrvFreshnessText,
                            symbol: "heart.text.square",
                            tint: LumaPalette.cyan,
                            action: { selectedTab = 2 }
                        )
                        HomeSignalCard(
                            title: "VILOPULS",
                            value: health.restingHeartRateText,
                            detail: health.restingHeartRateFreshnessText,
                            symbol: "heart",
                            tint: LumaPalette.magenta,
                            action: { selectedTab = 2 }
                        )
                    }

                    dailyFocus

                    LumaWaveField()
                        .frame(height: 112)
                        .padding(.top, -8)
                        .padding(.bottom, -4)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(health.dataQueryStatusText)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(health.dataQueryStatusText.contains("misslyckades")
                                ? LumaPalette.gold : .white.opacity(0.62))
                            .fixedSize(horizontal: false, vertical: true)
                        if health.dataQueryStatusText.contains("misslyckades") {
                            Button {
                                Task { await retryHealthData() }
                            } label: {
                                Label(isRetryingHealthData ? "Hämtar hälsodata…" : "Försök igen",
                                      systemImage: "arrow.clockwise")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(LumaPalette.gold)
                            }
                            .disabled(isRetryingHealthData)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, -5)
                }
                .padding(.horizontal, 17)
                .padding(.top, 8)
                .padding(.bottom, 22)
            }
            .safeAreaPadding(.top, 28)
            .safeAreaPadding(.bottom, 76)
        }
        .background(LumaPalette.background)
    }

    // Keep the minute-based clock dependency inside these small views. The
    // scrolling dashboard no longer sits inside a TimelineView that invalidates
    // its entire view hierarchy every minute.
    private var atmosphereBackground: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let atmosphere = LumaAtmosphere.forDate(timeline.date)
            GeometryReader { proxy in
                ZStack {
                    if let landscapeImage = Self.landscapeImage {
                        Image(uiImage: landscapeImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .clipped()
                            .overlay(atmosphere.tint.opacity(atmosphere.tintOpacity))
                            .overlay(
                                LinearGradient(
                                    stops: [
                                        .init(color: .black.opacity(0.52), location: 0.0),
                                        .init(color: .black.opacity(0.10), location: 0.24),
                                        .init(color: .clear, location: 0.48),
                                        .init(color: .black.opacity(0.48), location: 0.76),
                                        .init(color: .black.opacity(0.97), location: 1.0)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    } else {
                        LinearGradient(
                            colors: [LumaPalette.background, LumaPalette.surface, LumaPalette.background],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .ignoresSafeArea()
        }
    }

    private var greeting: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let atmosphere = LumaAtmosphere.forDate(timeline.date)
            HStack(spacing: 4) {
                Text(atmosphere.greeting).foregroundStyle(.white)
                Text("Niklas").foregroundStyle(LinearGradient(colors: [LumaPalette.cyan, LumaPalette.violet], startPoint: .leading, endPoint: .trailing))
            }
            .font(.system(size: 24, weight: .regular, design: .rounded))
            .frame(maxWidth: .infinity)
            .padding(.top, 1)
        }
    }

    private var recoveryStatus: some View {
        Button {
            selectedTab = 2
        } label: {
            HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(LumaPalette.teal.opacity(0.15))
                    .frame(width: 48, height: 48)
                Image(systemName: health.bodyBattery == nil ? "moon.stars.fill" : "leaf.fill")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(health.bodyBattery == nil ? LumaPalette.gold : LumaPalette.teal)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(health.bodyBattery == nil
                        ? (health.recoveryText == "Personliga referensvärden tillgängliga"
                            ? "Personliga referensvärden tillgängliga"
                            : health.recoveryText == "Delvis personligt referensvärde tillgängligt"
                                ? "Personlig jämförelse delvis klar"
                                : "Personlig återhämtning byggs upp")
                        : (health.bodyBattery ?? 0) >= 75 ? "Hög återhämtning" :
                            (health.bodyBattery ?? 0) >= 45 ? "Återhämtning pågår" : "Prioritera återhämtning")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(health.insight)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            LinearGradient(colors: [
                LumaPalette.teal.opacity(0.24),
                Color.white.opacity(0.075),
                Color(red: 0.10, green: 0.20, blue: 0.25).opacity(0.48)
            ], startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(LumaPalette.teal.opacity(0.24), lineWidth: 1))
        .organicGlass(radius: 22, tint: LumaPalette.teal)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Personlig återhämtning")
        .accessibilityHint("Öppnar HRV, vilopuls och personlig historik")
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "figure.walk")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(LumaPalette.teal)
                    .frame(width: 43, height: 43)
                    .background(LumaPalette.teal.opacity(0.13), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("STEG IDAG")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(LumaPalette.muted)
                    Text(health.stepCountText)
                        .font(.system(size: 29, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("MÅL")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(LumaPalette.muted)
                    Text("\(Int(health.dailyStepGoal))")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(LumaPalette.cyan)
                    Stepper(
                        "Ändra stegmål",
                        value: Binding(
                            get: { health.dailyStepGoal },
                            set: { health.setDailyStepGoal($0) }
                        ),
                        in: 2000...30000,
                        step: 500
                    )
                    .labelsHidden()
                    .tint(LumaPalette.cyan)
                    .scaleEffect(0.82, anchor: .trailing)
                }
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.09))
                    Capsule()
                        .fill(LinearGradient(
                            colors: [LumaPalette.teal, LumaPalette.cyan, LumaPalette.violet],
                            startPoint: .leading,
                            endPoint: .trailing
                        ))
                        .shadow(color: LumaPalette.cyan.opacity(0.35), radius: 8, x: 0, y: 0)
                        .frame(width: geometry.size.width * health.stepProgress)
                }
            }
            .frame(height: 7)
            HStack {
                Text(health.stepStatusText)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(LumaPalette.muted)
                Spacer()
                Text("\(Int(health.stepProgress * 100))%")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(LumaPalette.cyan)
                    .monospacedDigit()
            }
            HStack(spacing: 7) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    .foregroundStyle(LumaPalette.cyan)
                Text("Registrerad gångdistans")
                    .foregroundStyle(LumaPalette.muted)
                Spacer()
                Text(health.walkingDistanceText)
                    .foregroundStyle(.white.opacity(0.9))
                    .monospacedDigit()
            }
            .font(.system(size: 10, weight: .medium, design: .rounded))
            if !health.stepHistory.isEmpty {
                HStack(alignment: .bottom, spacing: 8) {
                    let peak = max(health.stepHistory.compactMap(\.count).max() ?? 0, 1)
                    ForEach(health.stepHistory) { day in
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(day.count == nil
                                    ? AnyShapeStyle(Color.white.opacity(0.12))
                                    : AnyShapeStyle(LinearGradient(
                                        colors: [LumaPalette.teal, LumaPalette.cyan, LumaPalette.violet],
                                        startPoint: .bottom,
                                        endPoint: .top
                                    )))
                                .frame(height: max(3, 35 * ((day.count ?? 0) / peak)))
                            Text(day.date.formatted(.dateTime.weekday(.narrow)))
                                .font(.system(size: 8, weight: .medium, design: .rounded))
                                .foregroundStyle(LumaPalette.muted)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 52, alignment: .bottom)
                .accessibilityLabel("Steghistorik för de senaste sju dagarna")
            }
            Button {
                showingActivityDetails = true
            } label: {
                HStack {
                    Text("Visa aktivitetsöversikt")
                    Spacer()
                    Image(systemName: "arrow.up.right")
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(LumaPalette.cyan)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showingActivityDetails) {
                ActivityDetailsView(health: health)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .padding(15)
        .background(
            LinearGradient(
                colors: [LumaPalette.teal.opacity(0.105), .white.opacity(0.035), LumaPalette.violet.opacity(0.085)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 21)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 21)
                .stroke(LumaPalette.teal.opacity(0.18), lineWidth: 1)
        )
        .organicGlass(radius: 21, tint: LumaPalette.teal)
    }

    private var dailyFocus: some View {
        Button {
            selectedTab = 2
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(LumaPalette.cyan.opacity(0.16))
                        .frame(width: 48, height: 48)
                    Circle()
                        .stroke(LumaPalette.violet.opacity(0.48), lineWidth: 1)
                        .frame(width: 34, height: 34)
                    Image(systemName: "scope")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(LumaPalette.cyan)
                        .shadow(color: LumaPalette.cyan.opacity(0.48), radius: 7)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Så samspelar dina signaler")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(health.recoveryRelationshipText)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 2)
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
            }
            .padding(14)
            .background(
                LinearGradient(colors: [
                    LumaPalette.teal.opacity(0.20),
                    LumaPalette.surface.opacity(0.96),
                    LumaPalette.violet.opacity(0.24)
                ], startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 21)
            )
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(LumaPalette.teal.opacity(0.22), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.teal)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dagens fokus. Öppna återhämtning")
    }

    @MainActor
    private func retryHealthData() async {
        guard !isRetryingHealthData else { return }
        isRetryingHealthData = true
        defer { isRetryingHealthData = false }
        await health.refresh()
    }

    private var header: some View {
        HStack {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(LumaPalette.cyan)
                .shadow(color: LumaPalette.cyan.opacity(0.55), radius: 10)
                .frame(width: 42, height: 42)
                .background(.white.opacity(0.055), in: Circle())

            Spacer()

            HStack(spacing: 8) {
                Image(systemName: "waveform.path")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(LumaPalette.teal)
                    .shadow(color: LumaPalette.teal.opacity(0.55), radius: 9)
                Text("L U M A")
                    .font(.system(size: 21, weight: .medium, design: .rounded))
                    .tracking(3.2)
                    .foregroundStyle(.white)
            }

            Spacer()

            Button { showingSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(LumaPalette.cyan)
                    .frame(width: 42, height: 42)
                    .background(LumaPalette.surface.opacity(0.88), in: Circle())
                    .overlay(Circle().stroke(LumaPalette.cyan.opacity(0.28), lineWidth: 1))
                    .shadow(color: LumaPalette.cyan.opacity(0.12), radius: 9, x: 0, y: 3)
            }
            .buttonStyle(.plain)
            .frame(width: 42)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct LumaWaveField: View {
    @State private var cachedSize: CGSize = .zero
    @State private var cachedPaths: [Path] = []

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                for (index, path) in cachedPaths.enumerated() {
                    let opacity = 0.18 + Double(6 - index) * 0.035
                    context.stroke(
                        path,
                        with: .linearGradient(
                            Gradient(colors: [
                                LumaPalette.teal.opacity(opacity * 0.48),
                                LumaPalette.cyan.opacity(opacity * 0.34),
                                LumaPalette.violet.opacity(opacity)
                            ]),
                            startPoint: .zero,
                            endPoint: CGPoint(x: size.width, y: 0)
                        ),
                        lineWidth: index == 3 ? 1.6 : 0.8
                    )
                }
            }
            .onAppear { updatePaths(for: geometry.size) }
            .onChange(of: geometry.size) { _, newSize in
                updatePaths(for: newSize)
            }
        }
        .overlay(
            LinearGradient(
                colors: [.clear, LumaPalette.background.opacity(0.18), LumaPalette.background.opacity(0.9)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func updatePaths(for size: CGSize) {
        guard size.width > 0, size.height > 0, size != cachedSize else { return }
        cachedSize = size
        cachedPaths = (0..<7).map { index in
            var path = Path()
            let baseline = size.height * (0.44 + CGFloat(index) * 0.055)
            for step in 0...100 {
                let x = size.width * CGFloat(step) / 100
                let progress = CGFloat(step) / 100
                let primary = sin(progress * .pi * 2.0 + CGFloat(index) * 0.42) * size.height * 0.13
                let secondary = sin(progress * .pi * 4.0 - CGFloat(index) * 0.30) * size.height * 0.045
                let point = CGPoint(x: x, y: baseline + primary + secondary)
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            return path
        }
    }
}

private struct LumaAtmosphere {

    let greeting: String
    let tint: Color
    let tintOpacity: Double

    static func forDate(_ date: Date) -> LumaAtmosphere {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<10:
            return LumaAtmosphere(greeting: "God morgon,", tint: Color(red: 1.0, green: 0.48, blue: 0.20), tintOpacity: 0.08)
        case 10..<16:
            return LumaAtmosphere(greeting: "God dag,", tint: Color(red: 0.30, green: 0.55, blue: 0.78), tintOpacity: 0.20)
        case 16..<21:
            return LumaAtmosphere(greeting: "God kväll,", tint: Color(red: 0.95, green: 0.28, blue: 0.12), tintOpacity: 0.18)
        default:
            return LumaAtmosphere(greeting: "God natt,", tint: Color(red: 0.06, green: 0.12, blue: 0.30), tintOpacity: 0.38)
        }
    }
}

private struct HomeSignalCard: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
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
            .organicGlass(radius: 18, tint: tint)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Öppnar motsvarande detaljvy")
    }
}

struct SleepView: View {
    let health: HealthStore

    var body: some View {
        DetailScaffold(title: "Sömn", subtitle: "Nattens rytm, återgiven med omsorg.", symbol: "bed.double.fill") {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("SENASTE NATTEN")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .tracking(1.8)
                            .foregroundStyle(LumaPalette.violet)
                        Text(health.sleepDurationText)
                            .font(.system(size: 38, weight: .light, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text(health.sleepSessionText)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(LumaPalette.muted)
                    }
                    Spacer()
                    ZStack {
                        Circle().fill(LumaPalette.violet.opacity(0.16)).frame(width: 76, height: 76)
                        Circle().stroke(LumaPalette.violet.opacity(0.34), lineWidth: 1).frame(width: 76, height: 76)
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 29, weight: .light))
                            .foregroundStyle(LumaPalette.cyan)
                            .shadow(color: LumaPalette.violet.opacity(0.42), radius: 10)
                    }
                }
                HStack(spacing: 0) {
                    sleepValue(title: "TID I SÄNG", value: health.timeInBedText)
                    Rectangle().fill(.white.opacity(0.10)).frame(width: 1, height: 38)
                    sleepValue(title: "7 DAGAR", value: health.sleepAverage7Text)
                    Rectangle().fill(.white.opacity(0.10)).frame(width: 1, height: 38)
                    sleepValue(title: "30 DAGAR", value: health.sleepAverage30Text)
                }
                .padding(.vertical, 15)
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 18))
                .organicGlass(radius: 18, tint: LumaPalette.violet)
            }
            .padding(18)
            .background(
                LinearGradient(colors: [
                    LumaPalette.surface.opacity(0.92),
                    LumaPalette.violet.opacity(0.18),
                    LumaPalette.teal.opacity(0.10),
                    LumaPalette.surface.opacity(0.86)
                ], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 24)
            )
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.09), lineWidth: 1))
            .organicGlass(radius: 24, tint: LumaPalette.violet)

            VStack(alignment: .leading, spacing: 14) {
                sectionEyebrow("SÖMNENS FASER")
                if health.sleepStageSegments.isEmpty {
                    Text(health.sleepStageSummary)
                        .font(.system(size: 14, weight: .regular, design: .serif))
                        .foregroundStyle(.white.opacity(0.82))
                        .lineSpacing(4)
                } else {
                    SleepStageTimeline(segments: health.sleepStageSegments)
                        .frame(height: 76)
                    Text(health.sleepStageSummary)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.76))
                }
                Text("Tidslinjen visar endast registrerade intervall från en vald Health-källa. Tomma partier betyder att fasdata saknas – de fylls inte ut eller uppskattas.")
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
            }
            .padding(18)
            .background(LinearGradient(colors: [.white.opacity(0.055), LumaPalette.violet.opacity(0.045), LumaPalette.cyan.opacity(0.025)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(LumaPalette.violet.opacity(0.16), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.violet)

            VStack(alignment: .leading, spacing: 14) {
                sectionEyebrow("SÖMNHISTORIK")
                HStack(spacing: 12) {
                    historyAverage(title: "7-DAGARS SNITT", value: health.sleepAverage7Text)
                    historyAverage(title: "30-DAGARS SNITT", value: health.sleepAverage30Text)
                }
                if health.sleepHistoryUnavailable {
                    Text("Sömnhistoriken kunde inte hämtas från Apple Hälsa. Diagrammet visas när hämtningen fungerar.")
                        .font(.system(size: 12))
                        .foregroundStyle(LumaPalette.gold)
                } else if !health.sleepHistory.isEmpty {
                    SleepHistoryBars(days: health.sleepHistory).frame(height: 84)
                } else {
                    Text("Ingen sömnhistorik registrerad under perioden.")
                        .font(.system(size: 12))
                        .foregroundStyle(LumaPalette.muted)
                }
                Text("Varje stapel visar den längsta kvalificerade huvudsömnen för respektive uppvakningsdag. Tupplurar räknas inte in.")
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
                    .lineSpacing(3)
            }
            .padding(18)
            .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(.white.opacity(0.07), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.cyan)

            VStack(alignment: .leading, spacing: 13) {
                sectionEyebrow("DIN SÖMNRYTM")
                HStack(spacing: 18) {
                    historyAverage(title: "VANLIG LÄGGDAGS", value: health.typicalBedtimeText)
                    historyAverage(title: "VANLIG VAKNING", value: health.typicalWakeTimeText)
                }
                Text(health.sleepRegularityDetail)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.78))
                Text(health.sleepRegularityVariabilityText)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(LumaPalette.gold)
                Text("MAD visar den typiska avvikelsen från medianen och är robust mot enstaka avvikande nätter. Minst tre registrerade huvudsömnpass krävs.")
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
            }
            .padding(18)
            .background(LinearGradient(colors: [.white.opacity(0.055), LumaPalette.cyan.opacity(0.035)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(LumaPalette.cyan.opacity(0.13), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.violet)

            Text(health.sleepMessage)
                .font(.system(size: 15, design: .serif))
                .foregroundStyle(.white.opacity(0.82))
                .padding(19)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LumaPalette.violet.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
                .organicGlass(radius: 20, tint: LumaPalette.violet)
        }
    }
}

private func sleepValue(title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
        Text(title).font(.system(size: 8, weight: .semibold, design: .rounded))
            .tracking(1).foregroundStyle(LumaPalette.muted)
        Text(value).font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
    }
    .frame(maxWidth: .infinity, alignment: .center)
}

private func sectionEyebrow(_ title: String) -> some View {
    Text(title)
        .font(.system(size: 9, weight: .bold, design: .rounded))
        .tracking(1.8)
        .foregroundStyle(LumaPalette.cyan.opacity(0.92))
        .accessibilityAddTraits(.isHeader)
}

private func historyAverage(title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
        Text(title)
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .tracking(1.1)
            .foregroundStyle(LumaPalette.muted)
        Text(value)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(LumaPalette.cyan)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
}

struct SleepHistoryBars: View {
    let days: [SleepDaySummary]
    var visibleDayCount: Int = 7

    private var calendar: Calendar { .current }

    private var visibleDates: [Date] {
        let count = min(90, max(1, visibleDayCount))
        let today = calendar.startOfDay(for: .now)
        return (0..<count).compactMap { offset in
            calendar.date(byAdding: .day, value: -(count - 1 - offset), to: today)
        }
    }

    // Build one local-day lookup for the complete chart render. Duplicate
    // daily summaries resolve to the longest valid principal-sleep duration.
    private var durationsByDay: [Date: TimeInterval] {
        days.reduce(into: [:]) { result, day in
            let timestamp = day.date.timeIntervalSince1970
            guard timestamp.isFinite,
                  let duration = day.asleepDuration,
                  duration.isFinite, duration > 0 else { return }
            let key = calendar.startOfDay(for: day.date)
            result[key] = max(result[key] ?? 0, duration)
        }
    }

    private func duration(for date: Date, in lookup: [Date: TimeInterval]) -> TimeInterval? {
        lookup[calendar.startOfDay(for: date)]
    }

    private func formattedDurationMinutes(_ value: TimeInterval) -> String {
        guard value.isFinite, value >= 0,
              value / 60 < Double(Int.max) else { return "Utanför visningsområdet" }
        return Int(value / 60).formatted()
    }

    private func formattedHours(_ value: TimeInterval) -> String {
        guard value.isFinite, value >= 0,
              value / 3600 < Double(Int.max) else { return "—" }
        return "\(Int(value / 3600))h"
    }

    var body: some View {
        let dates = visibleDates
        let lookup = durationsByDay
        let values = dates.map { duration(for: $0, in: lookup) }
        let maximum = max(values.compactMap { $0 }.max() ?? 1, 1)
        let recordedCount = values.compactMap { $0 }.count

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("SÖMN PER NATT · SENASTE \(dates.count) DAGAR")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(LumaPalette.cyan)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Text("\(recordedCount)/\(dates.count) NÄTTER")
                    .font(.system(size: 9, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(LumaPalette.violet)
                    .fixedSize()
            }

            HStack(alignment: .bottom, spacing: visibleDayCount > 30 ? 2 : 5) {
                ForEach(Array(dates.enumerated()), id: \.element) { index, date in
                    let value = values[index]
                    VStack(spacing: 5) {
                        if let value {
                            if visibleDayCount <= 14 {
                                Text(formattedHours(value))
                                    .font(.system(size: 8, weight: .medium, design: .rounded).monospacedDigit())
                                    .foregroundStyle(LumaPalette.gold)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        } else {
                            Text("—")
                                .font(.system(size: 8, weight: .medium))
                                .foregroundStyle(LumaPalette.muted)
                        }

                        RoundedRectangle(cornerRadius: 4)
                            .fill(value == nil
                                ? AnyShapeStyle(Color.white.opacity(0.07))
                                : AnyShapeStyle(LinearGradient(
                                    colors: [LumaPalette.violet, LumaPalette.cyan, LumaPalette.teal],
                                    startPoint: .bottom,
                                    endPoint: .top
                                )))
                            .overlay(alignment: .top) {
                                if value != nil {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(.white.opacity(0.24))
                                        .frame(height: 1)
                                }
                            }
                            .shadow(color: value == nil ? .clear : LumaPalette.violet.opacity(0.22), radius: 5, x: 0, y: 0)
                            .frame(height: value.map { min(48, max(4, CGFloat($0 / maximum) * 48)) } ?? 3)

                        if visibleDayCount <= 14 || (visibleDayCount <= 30 && calendar.component(.day, from: date) % 5 == 0) {
                            Text(visibleDayCount <= 14
                                ? date.formatted(.dateTime.weekday(.narrow))
                                : date.formatted(.dateTime.day()))
                                .font(.system(size: 8, weight: .medium, design: .rounded))
                                .foregroundStyle(LumaPalette.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(value.map {
                        "\(date.formatted(date: .abbreviated, time: .omitted)): \(formattedDurationMinutes($0)) minuter sömn"
                    } ?? "\(date.formatted(date: .abbreviated, time: .omitted)): ingen registrering")
                }
            }
            .frame(height: visibleDayCount > 30 ? 66 : 76)
        }
    }
}

struct SleepStageTimeline: View {
    let segments: [SleepStageSegment]

    private var orderedSegments: [SleepStageSegment] {
        segments.filter {
            let start = $0.start.timeIntervalSince1970
            let end = $0.end.timeIntervalSince1970
            let duration = $0.end.timeIntervalSince($0.start)
            return start.isFinite && end.isFinite && duration.isFinite && duration > 0
        }.sorted {
            if $0.start == $1.start { return $0.end < $1.end }
            return $0.start < $1.start
        }
    }

    var body: some View {
        // Resolve the filtered/sorted segments and their shared metadata once
        // per render instead of recomputing them for each dependent property.
        let segments = orderedSegments
        let startDate = segments.first?.start ?? .now
        let endDate = segments.map(\.end).max() ?? .now
        let duration = endDate.timeIntervalSince(startDate)
        let totalDuration = duration.isFinite && duration > 0 ? duration : 1
        let labels = [
            "Deep": "djupsömn",
            "Core": "lätt sömn",
            "REM": "REM-sömn",
            "Unspecified": "ospecificerat sömnstadium"
        ]
        let summary = segments.map { segment in
            let stage = labels[segment.stage] ?? "okänt sömnstadium"
            let start = segment.start.formatted(date: .omitted, time: .shortened)
            let end = segment.end.formatted(date: .omitted, time: .shortened)
            return "\(stage), \(start) till \(end)"
        }.joined(separator: ". ")

        return VStack(alignment: .leading, spacing: 12) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.055))
                    ForEach(segments) { segment in
                        let start = min(max(segment.start.timeIntervalSince(startDate), 0), totalDuration)
                        let end = min(max(segment.end.timeIntervalSince(startDate), 0), totalDuration)
                        let leading = CGFloat(start / totalDuration) * proxy.size.width
                        let width = max(0, CGFloat(end - start) / totalDuration * proxy.size.width)
                        if width > 0 {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            color(for: segment.stage).opacity(0.72),
                                            color(for: segment.stage),
                                            color(for: segment.stage).opacity(0.88)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .overlay {
                                    Capsule().stroke(.white.opacity(0.24), lineWidth: 0.8)
                                }
                                .shadow(color: color(for: segment.stage).opacity(0.38), radius: 5, x: 0, y: 0)
                                .frame(width: width, height: 22)
                                .offset(x: leading)
                        }
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 22)

            HStack {
                Text(startDate.formatted(date: .omitted, time: .shortened))
                Spacer()
                Text(endDate.formatted(date: .omitted, time: .shortened))
            }
            .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
            .foregroundStyle(LumaPalette.muted)

            HStack(spacing: 0) {
                legend("Djupsömn", color: color(for: "Deep"))
                Spacer(minLength: 5)
                legend("Lätt sömn", color: color(for: "Core"))
                Spacer(minLength: 5)
                legend("REM", color: color(for: "REM"))
                Spacer(minLength: 5)
                legend("Övrigt", color: color(for: "Unspecified"))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel("Tidslinje över registrerade sömnstadier")
        .accessibilityValue(summary.isEmpty
            ? "Inga giltiga sömnstadieintervall"
            : summary)
    }

    private func color(for stage: String) -> Color {
        switch stage {
        case "Deep": return LumaPalette.violet
        case "Core": return LumaPalette.cyan
        case "REM": return LumaPalette.magenta
        default: return LumaPalette.muted.opacity(0.8)
        }
    }

    private func legend(_ title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundStyle(LumaPalette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}

struct RecoveryView: View {
    let health: HealthStore

    var body: some View {
        DetailScaffold(title: "Återhämtning", subtitle: "Små signaler. Ett personligt sammanhang.", symbol: "heart.fill") {
            VStack(spacing: 12) {
                ZStack {
                    Circle().stroke(.white.opacity(0.07), lineWidth: 8).frame(width: 174, height: 174)
                    Circle()
                        .stroke(AngularGradient(colors: [LumaPalette.teal, LumaPalette.cyan, LumaPalette.violet, LumaPalette.magenta, LumaPalette.teal], center: .center), lineWidth: 1.8)
                        .frame(width: 174, height: 174)
                        .shadow(color: LumaPalette.violet.opacity(0.35), radius: 12)
                    Circle()
                        .stroke(.white.opacity(0.045), lineWidth: 8)
                        .frame(width: 158, height: 158)
                    VStack(spacing: 6) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 19))
                            .foregroundStyle(LinearGradient(colors: [LumaPalette.teal, LumaPalette.violet], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .shadow(color: LumaPalette.violet.opacity(0.5), radius: 8)
                        Text(health.hrvText)
                            .font(.system(size: 34, weight: .light, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text("HRV · SDNN")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .tracking(1.5)
                            .foregroundStyle(LumaPalette.muted)
                    }
                }
                Text("\(health.recoveryText). Ingen sammanvägd återhämtningspoäng visas ännu.")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(LumaPalette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                LinearGradient(colors: [LumaPalette.surface, LumaPalette.violet.opacity(0.22), LumaPalette.teal.opacity(0.10), Color.black.opacity(0.12)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 24)
            )
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(LumaPalette.violet.opacity(0.20), lineWidth: 1))
            .organicGlass(radius: 24, tint: LumaPalette.violet)

            HStack(spacing: 11) {
                RecoverySignalCard(title: "HRV", value: health.hrvText, detail: health.hrvFreshnessText, symbol: "waveform.path.ecg", tint: LumaPalette.cyan)
                RecoverySignalCard(title: "VILOPULS", value: health.restingHeartRateText, detail: health.restingHeartRateFreshnessText, symbol: "heart", tint: LumaPalette.magenta)
            }

            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 9) {
                    Image(systemName: "figure.run")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(LumaPalette.magenta)
                        .frame(width: 34, height: 34)
                        .background(LumaPalette.magenta.opacity(0.13), in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        sectionEyebrow("TRÄNING · SENASTE 7 DAGAR")
                        Text(health.trainingLoadText)
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Spacer(minLength: 0)
                }
                Text(health.trainingReadinessText)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(LumaPalette.magenta)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Jämförelsen bygger på träningspassens registrerade varaktighet och din egen historik. Den tar inte hänsyn till puls under passet, intensitet eller upplevd ansträngning och är inte en medicinsk rekommendation.")
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
                    .lineSpacing(3)
            }
            .padding(17)
            .background(LinearGradient(colors: [.white.opacity(0.055), LumaPalette.magenta.opacity(0.055)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(LumaPalette.magenta.opacity(0.16), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.magenta)

            RecoveryHistoryBars(title: "HRV · 30 DAGAR", points: health.hrvHistory, tint: LumaPalette.cyan, unit: "ms", historyUnavailable: health.hrvHistoryUnavailable)
            RecoveryHistoryBars(title: "VILOPULS · 30 DAGAR", points: health.restingHeartRateHistory, tint: LumaPalette.magenta, unit: "bpm", historyUnavailable: health.restingHeartRateHistoryUnavailable)

            VStack(alignment: .leading, spacing: 13) {
                sectionEyebrow("MODELLENS DATAGRUND")
                baselineLine(title: "HRV · BEDÖMNING", value: health.hrvModelStatusText)
                baselineLine(title: "VILOPULS · BEDÖMNING", value: health.restingHeartRateModelStatusText)
                baselineLine(title: "SIGNALERNAS SAMSPEL", value: health.recoveryRelationshipText)
                Text("Bedömningen visar om mätvärdena kan jämföras med din egen historik. Den är inte en medicinsk bedömning och innebär inte att en viss nivå är bra eller dålig.")
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
                    .lineSpacing(3)
            }
            .padding(18)
            .background(LinearGradient(colors: [.white.opacity(0.055), LumaPalette.violet.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(LumaPalette.violet.opacity(0.16), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.violet)

            VStack(alignment: .leading, spacing: 13) {
                sectionEyebrow("DIN PERSONLIGA REFERENS")
                baselineLine(title: "HRV · SDNN", value: health.hrvBaselineText)
                baselineLine(title: "HRV OBSERVERAT INTERVALL", value: health.hrvObservedRangeText)
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
                baselineLine(title: "VILOPULS", value: health.restingHeartRateBaselineText)
                baselineLine(title: "VILOPULS · OBSERVERAT INTERVALL", value: health.restingHeartRateObservedRangeText)
                baselineLine(title: "HRV MOT EGET SNITT", value: health.hrvDeviationText)
                baselineLine(title: "VILOPULS MOT EGET SNITT", value: health.restingHeartRateDeviationText)
                Text(health.recoveryCoverageText)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(LumaPalette.muted)
            }
            .padding(18)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(.white.opacity(0.07), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.cyan)

            VStack(alignment: .leading, spacing: 12) {
                sectionEyebrow("SÖMN & ÅTERHÄMTNING · EXPERIMENTELLT")
                baselineLine(title: "SÖMN ↔ HRV · SAMMA DATUM", value: health.sleepHRVAssociationText)
                baselineLine(title: "SÖMN ↔ VILOPULS · SAMMA DATUM", value: health.sleepRestingHeartRateAssociationText)
                Text("Beskrivande samband mellan matchande kalenderdagar. Dagens median kan innehålla mätningar från olika tidpunkter och visar inte att sömnen orsakat en förändring.")
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
                    .lineSpacing(3)
            }
            .padding(18)
            .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(.white.opacity(0.07), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.violet)

            Text(health.recoveryMessage)
                .font(.system(size: 15, design: .serif))
                .foregroundStyle(.white.opacity(0.82))
                .padding(19)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LumaPalette.violet.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
                .organicGlass(radius: 20, tint: LumaPalette.violet)
        }
    }
}

private struct RecoverySignalCard: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(tint)
            Text(title).font(.system(size: 9, weight: .semibold, design: .rounded))
                .tracking(1.2).foregroundStyle(LumaPalette.muted)
            Text(value).font(.system(size: 25, weight: .light, design: .rounded))
                .monospacedDigit().foregroundStyle(.white)
            Text(detail).font(.system(size: 9)).foregroundStyle(LumaPalette.muted)
                .lineLimit(2)
        }
        .padding(15)
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
        .background(LinearGradient(colors: [.white.opacity(0.065), tint.opacity(0.055)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).stroke(tint.opacity(0.22), lineWidth: 1))
        .organicGlass(radius: 19, tint: tint)
    }
}

struct TrendsView: View {
    let health: HealthStore

    var body: some View {
        DetailScaffold(title: "Trender", subtitle: "Mönster som växer fram över tid.", symbol: "chart.xyaxis.line") {
            VStack(alignment: .leading, spacing: 14) {
                sectionEyebrow("SÖMN · PERSONLIG UTVECKLING")
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("7-NÄTTERS SNITT")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(LumaPalette.muted)
                        Text(health.sleepAverage7Text)
                            .font(.system(size: 27, weight: .light, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("30-NÄTTERS SNITT")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(LumaPalette.muted)
                        Text(health.sleepAverage30Text)
                            .font(.system(size: 20, weight: .light, design: .rounded))
                            .foregroundStyle(LumaPalette.cyan)
                    }
                }
                if health.sleepHistoryUnavailable {
                    Text("Sömnhistoriken kunde inte hämtas från Apple Hälsa.")
                        .font(.system(size: 12)).foregroundStyle(LumaPalette.gold)
                } else if !health.sleepHistory.isEmpty {
                    SleepHistoryBars(days: health.sleepHistory, visibleDayCount: 30)
                        .frame(height: 90)
                    SleepHistoryBars(days: health.sleepHistory, visibleDayCount: 90)
                        .frame(height: 82)
                        .padding(.top, 5)
                } else {
                    Text("Ingen sömnhistorik registrerad under perioden.")
                        .font(.system(size: 12)).foregroundStyle(LumaPalette.muted)
                }
            }
            .padding(18)
            .background(LinearGradient(colors: [.white.opacity(0.055), LumaPalette.cyan.opacity(0.035), LumaPalette.violet.opacity(0.025)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(.white.opacity(0.075), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.cyan)

            RecoveryHistoryBars(title: "HRV · SENASTE 30 DAGAR", points: health.hrvHistory, tint: LumaPalette.cyan, unit: "ms", historyUnavailable: health.hrvHistoryUnavailable)
            RecoveryHistoryBars(title: "VILOPULS · SENASTE 30 DAGAR", points: health.restingHeartRateHistory, tint: LumaPalette.magenta, unit: "bpm", historyUnavailable: health.restingHeartRateHistoryUnavailable)

            VStack(alignment: .leading, spacing: 13) {
                sectionEyebrow("LÅNGSIKTIG HISTORIK · 90 DAGAR")
                Text("En längre vy gör det lättare att se om förändringar håller i sig över tid. Endast registrerade dagar får en stapel.")
                    .font(.system(size: 11))
                    .foregroundStyle(LumaPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                RecoveryHistoryBars(title: "HRV · 90 DAGAR", points: health.hrvLongHistory, tint: LumaPalette.cyan, unit: "ms", historyUnavailable: health.hrvHistoryUnavailable, days: 90)
                RecoveryHistoryBars(title: "VILOPULS · 90 DAGAR", points: health.restingHeartRateLongHistory, tint: LumaPalette.magenta, unit: "bpm", historyUnavailable: health.restingHeartRateHistoryUnavailable, days: 90)
            }
            .padding(18)
            .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(LumaPalette.violet.opacity(0.14), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.violet)

            VStack(alignment: .leading, spacing: 12) {
                sectionEyebrow("KORTSIKTIG UTVECKLING · 14 DAGAR")
                Text("KORTSIKTIGT · 14 DAGAR")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.3)
                    .foregroundStyle(LumaPalette.cyan)
                    .padding(.top, 5)
                baselineLine(title: "HRV", value: health.hrvTrendText)
                baselineLine(title: "VILOPULS", value: health.restingHeartRateTrendText)
                Text("LÅNGSIKTIGT · 60 DAGAR")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.3)
                    .foregroundStyle(LumaPalette.violet)
                    .padding(.top, 5)
                baselineLine(title: "HRV", value: health.hrvLongTrendText)
                baselineLine(title: "VILOPULS", value: health.restingHeartRateLongTrendText)
                Text("Den långsiktiga jämförelsen ställer de senaste 30 fullständiga dagarna mot de föregående 30. Minst tio registrerade dagar krävs i varje period. Riktningen är beskrivande, inte en medicinsk bedömning.")
                    .font(.system(size: 11))
                    .foregroundStyle(LumaPalette.muted)
            }
            .padding(18)
            .background(LinearGradient(colors: [.white.opacity(0.06), LumaPalette.violet.opacity(0.045), LumaPalette.cyan.opacity(0.025)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 21))
            .overlay(RoundedRectangle(cornerRadius: 21).stroke(LumaPalette.violet.opacity(0.16), lineWidth: 1))
            .organicGlass(radius: 21, tint: LumaPalette.violet)

            Text("Luckor i diagrammen betyder att det saknas registrerade mätvärden, inte att värdet varit noll.")
                .font(.system(size: 11))
                .foregroundStyle(LumaPalette.muted)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(LumaPalette.cyan.opacity(0.12), lineWidth: 1))
                .organicGlass(radius: 18, tint: LumaPalette.cyan)
        }
    }
}

struct MoreView: View {
    let health: HealthStore
    @Binding var showingSettings: Bool
    @State private var isRefreshing = false

    private var monitoringDescription: String {
        switch health.healthUpdateMonitoringText {
        case "Bakgrundsuppdatering av Hälsa är inte konfigurerad":
            return "Bakgrundsuppdatering är inte konfigurerad."
        case "Inga hälsodatatyper är tillgängliga för bevakning":
            return "Inga HealthKit-datakällor kunde bevakas."
        case "Bakgrundsbevakningen av hälsodata behöver kontrolleras":
            return "Bakgrundsbevakningen behöver kontrolleras."
        case "Vissa bakgrundsuppdateringar behöver försöka igen · uppdatering när appen används fungerar":
            return "Vissa bakgrundsuppdateringar behöver försökas igen. Hämtning när appen används är fortfarande aktiv."
        case "Hälsodata bevakas · iOS styr när uppdateringar levereras":
            return "HealthKit-bevakning är registrerad. iOS bestämmer när bakgrundsuppdateringar levereras."
        default:
            return health.healthUpdateMonitoringText
        }
    }

    var body: some View {
        DetailScaffold(title: "Mer", subtitle: "LUMA, inställningar och dina dagliga rutiner.", symbol: "slider.horizontal.3") {
            VStack(alignment: .leading, spacing: 12) {
                Text("APPLE HÄLSA")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(LumaPalette.cyan)
                Text(health.dataQueryStatusText)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(health.dataQueryStatusText.contains("misslyckades") ? LumaPalette.amber : .white)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Senaste hämtning: \(health.lastUpdatedText)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(LumaPalette.muted)
                Divider().overlay(.white.opacity(0.08))
                Text("UPPDATERING I BAKGRUNDEN")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(LumaPalette.violet)
                Text(monitoringDescription)
                    .font(.system(size: 11))
                    .foregroundStyle(LumaPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Bakgrundsleverans styrs av iOS och kan inte garanteras vid en viss tidpunkt.")
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Task { await refreshHealthData() }
                } label: {
                    HStack(spacing: 8) {
                        if isRefreshing {
                            ProgressView().tint(LumaPalette.cyan)
                            Text("Hämtar hälsodata…")
                        } else {
                            Label("Uppdatera hälsodata", systemImage: "arrow.clockwise")
                        }
                    }
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(LumaPalette.cyan)
                }
                .buttonStyle(.plain)
                .disabled(isRefreshing)
                .opacity(isRefreshing ? 0.72 : 1)
            }
            .padding(17)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [.white.opacity(0.06), LumaPalette.cyan.opacity(0.035)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(LumaPalette.cyan.opacity(0.14), lineWidth: 1))
            .organicGlass(radius: 20, tint: LumaPalette.cyan)

            Button { showingSettings = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 19)).foregroundStyle(LumaPalette.cyan)
                        .frame(width: 42, height: 42)
                        .background(LumaPalette.cyan.opacity(0.13), in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Inställningar").font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Aviseringar och dagliga rutiner").font(.system(size: 11))
                            .foregroundStyle(LumaPalette.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(LumaPalette.muted)
                }
                .padding(16)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(LumaPalette.violet.opacity(0.14), lineWidth: 1))
                .organicGlass(radius: 20, tint: LumaPalette.violet)
            }
            .buttonStyle(.plain)
        }
    }

    @MainActor
    private func refreshHealthData() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await health.refresh()
    }
}

struct RecoveryHistoryBars: View {
    let title: String
    let points: [RecoveryHistoryPoint]
    let tint: Color
    let unit: String
    var historyUnavailable = false
    var days: Int = 30

    private var visibleDates: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let count = min(90, max(1, days))
        return (0..<count).compactMap { offset in
            calendar.date(byAdding: .day, value: -(count - 1 - offset), to: today)
        }
    }

    // Index valid readings by local calendar day once, rather than scanning
    // the complete HealthKit result separately for every displayed bar.
    private func readingsByDay() -> [Date: Double] {
        let calendar = Calendar.current
        return points.reduce(into: [:]) { result, point in
            guard point.value.isFinite, point.value > 0 else { return }
            let key = calendar.startOfDay(for: point.date)
            // Preserve the previous first-match behavior if duplicate days exist.
            if result[key] == nil { result[key] = point.value }
        }
    }

    private func normalizedHeight(for value: Double, lowerBound: Double, upperBound: Double) -> CGFloat {
        guard value.isFinite, upperBound.isFinite, upperBound > 0 else { return 4 }
        let lower = lowerBound / upperBound
        let normalized = ((value / upperBound) - lower) / (1 - lower)
        guard normalized.isFinite else { return 4 }
        return min(54, max(4, CGFloat(normalized) * 54))
    }

    private func formattedValue(_ value: Double) -> String {
        guard value.isFinite,
              value >= Double(Int.min),
              value < Double(Int.max) else { return "Utanför visningsområdet" }
        return Int(value.rounded()).formatted()
    }

    var body: some View {
        let dates = visibleDates
        let lookup = readingsByDay()
        let readings = dates.map { lookup[Calendar.current.startOfDay(for: $0)] }
        let validValues = readings.compactMap { $0 }
        let minimum = validValues.min()
        let maximum = validValues.max()
        let lowerBound = minimum.map { max(0, $0 * 0.88) } ?? 0
        let paddedMaximum = (maximum ?? 1) > Double.greatestFiniteMagnitude / 1.12
            ? Double.greatestFiniteMagnitude
            : (maximum ?? 1) * 1.12
        let upperBound = max(paddedMaximum, lowerBound + 1)

        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(title)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(LumaPalette.cyan)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 6)
                Text(historyUnavailable ? "HÄMTNING MISSLYCKADES" : "\(validValues.count)/\(dates.count) DAGAR")
                    .font(.system(size: 9, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(historyUnavailable ? LumaPalette.gold : LumaPalette.violet)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if historyUnavailable {
                Text("Historiken kunde inte hämtas från Apple Hälsa. Tomma staplar visas därför inte som saknade mätningar.")
                    .font(.system(size: 11))
                    .foregroundStyle(LumaPalette.gold.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(Array(dates.enumerated()), id: \.element) { index, date in
                        let reading = readings[index]
                        RoundedRectangle(cornerRadius: 2)
                            .fill(
                                reading == nil
                                    ? AnyShapeStyle(Color.white.opacity(0.07))
                                    : AnyShapeStyle(
                                        LinearGradient(
                                            colors: [tint, LumaPalette.cyan, LumaPalette.violet],
                                            startPoint: .bottom,
                                            endPoint: .top
                                        )
                                    )
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: reading.map {
                                normalizedHeight(for: $0, lowerBound: lowerBound, upperBound: upperBound)
                            } ?? 3)
                            .accessibilityLabel(reading.map {
                                "\(date.formatted(date: .abbreviated, time: .omitted)): \(formattedValue($0)) \(unit)"
                            } ?? "\(date.formatted(date: .abbreviated, time: .omitted)): ingen mätning")
                    }
                }
                .frame(height: 56, alignment: .bottom)

                HStack {
                    Text(minimum.map { "\(formattedValue($0)) \(unit)" } ?? "—")
                    Spacer()
                    Text(maximum.map { "\(formattedValue($0)) \(unit)" } ?? "—")
                }
                .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(LumaPalette.muted)

                HStack {
                    Text(dates.first?.formatted(.dateTime.day().month(.abbreviated)) ?? "")
                    Spacer()
                    Text(dates.dropFirst(10).first?.formatted(.dateTime.day().month(.abbreviated)) ?? "")
                    Spacer()
                    Text(dates.dropFirst(20).first?.formatted(.dateTime.day().month(.abbreviated)) ?? "")
                    Spacer()
                    Text("IDAG")
                }
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundStyle(LumaPalette.muted)
            }
        }
        .padding(16)
        .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.06), lineWidth: 1))
        .organicGlass(radius: 18, tint: tint)
    }
}

private func baselineLine(title: String, value: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
        Text(title)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .tracking(0.65)
            .foregroundStyle(LumaPalette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
        Spacer(minLength: 8)
        Text(value)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(LumaPalette.cyan)
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(2)
    }
    .accessibilityElement(children: .combine)
}

private struct OrganicGlassPanel: ViewModifier {
    var radius: CGFloat = 22
    var tint: Color = LumaPalette.cyan

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.085),
                                tint.opacity(0.075),
                                LumaPalette.surface.opacity(0.72),
                                Color.white.opacity(0.025)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.24),
                                tint.opacity(0.26),
                                LumaPalette.violet.opacity(0.18),
                                Color.white.opacity(0.055)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
            .shadow(color: tint.opacity(0.055), radius: 12, x: 0, y: 5)
    }
}

extension View {
    func organicGlass(radius: CGFloat = 22, tint: Color = LumaPalette.cyan) -> some View {
        modifier(OrganicGlassPanel(radius: radius, tint: tint))
    }
}

struct DetailScaffold<Content: View>: View {
    let title: String
    let subtitle: String
    var symbol: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(LinearGradient(colors: [LumaPalette.teal, LumaPalette.violet], startPoint: .leading, endPoint: .trailing))
                                .frame(width: 6, height: 6)
                                .shadow(color: LumaPalette.teal.opacity(0.8), radius: 5)
                            Text("LUMA  /  ORGANIC FUTURE")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(2.0)
                                .foregroundStyle(LumaPalette.muted)
                        }
                        Text(title)
                            .font(.system(size: 32, weight: .semibold, design: .rounded))
                            .tracking(-0.8)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)
                            .accessibilityAddTraits(.isHeader)
                        Text(subtitle)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(LumaPalette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if let symbol {
                        ZStack {
                            RoundedRectangle(cornerRadius: 18)
                                .fill(LinearGradient(colors: [LumaPalette.teal.opacity(0.22), LumaPalette.violet.opacity(0.20), LumaPalette.magenta.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(LinearGradient(colors: [LumaPalette.cyan.opacity(0.55), LumaPalette.violet.opacity(0.42), .white.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                            Image(systemName: symbol)
                                .font(.system(size: 21, weight: .medium))
                                .foregroundStyle(LinearGradient(colors: [LumaPalette.cyan, LumaPalette.violet, .white], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .shadow(color: LumaPalette.violet.opacity(0.55), radius: 10)
                        }
                        .frame(width: 52, height: 52)
                    }
                }
                .padding(.bottom, 5)
                content
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 30)
        }
        .background(OrganicFutureAtmosphere().ignoresSafeArea())
        .toolbarBackground(.hidden, for: .tabBar)
    }
}


struct ActivityDetailsView: View {
    let health: HealthStore

    private func activityMetric(title: String, value: String, tint: Color = LumaPalette.cyan) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 8, weight: .semibold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(LumaPalette.muted)
            Text(value)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
    }

    private func monthMarker(for day: StepDaySummary, previousDay: StepDaySummary?) -> String {
        if let previousDay,
           Calendar.current.isDate(day.date, equalTo: previousDay.date, toGranularity: .month) {
            return ""
        }
        return day.date.formatted(.dateTime.month(.abbreviated)).uppercased()
    }

    var body: some View {
        DetailScaffold(title: "Aktivitet", subtitle: "Dina steg och din rörelse i vardagen.", symbol: "figure.walk") {
            // Resolve the shared seven- and thirty-day inputs once per body
            // evaluation. The summary cards and bar charts reuse these values.
            let sevenDayCounts = health.stepHistory.map(\.count)
            let thirtyDayCounts = health.stepHistory30.map(\.count)
            let weeklyTotal = health.stepHistoryUnavailable ? nil : StepHistoryWindow.completeTotal(sevenDayCounts)
            let dailyAverage = health.stepHistoryUnavailable ? nil : StepHistoryWindow.averageObservedCount(sevenDayCounts)
            let observedDays = health.stepHistoryUnavailable ? 0 : StepHistoryWindow.observedDayCount(sevenDayCounts)
            let goalDays = (!health.stepHistoryUnavailable && observedDays > 0)
                ? health.stepHistory.filter { ($0.count ?? -1) >= health.dailyStepGoal }.count
                : nil
            let bestDay = health.stepHistoryUnavailable ? nil : health.stepHistory
                .filter { $0.count?.isFinite == true }
                .max { ($0.count ?? 0) < ($1.count ?? 0) }
            let sevenDayPeak = max(health.stepHistory.compactMap(\.count).max() ?? 0, 1)
            let thirtyDayPeak = max(health.stepHistory30.compactMap(\.count).max() ?? 0, 1)
            let thirtyDayObserved = StepHistoryWindow.observedDayCount(thirtyDayCounts)
            let thirtyDayAverage = StepHistoryWindow.averageObservedCount(thirtyDayCounts)
            let thirtyDayMaximum = StepHistoryWindow.maximumObservedCount(thirtyDayCounts)

            VStack(alignment: .leading, spacing: 13) {
                sectionEyebrow("IDAG · STEG")
                HStack(alignment: .firstTextBaseline) {
                    Text(health.stepCountText).font(.system(size: 42, weight: .light, design: .rounded)).monospacedDigit().foregroundStyle(.white)
                    Spacer()
                    Text("Mål \(Int(health.dailyStepGoal))").font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(LumaPalette.cyan)
                }
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.09))
                        Capsule()
                            .fill(LinearGradient(
                                colors: [LumaPalette.teal, LumaPalette.cyan, LumaPalette.violet],
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                            .shadow(color: LumaPalette.cyan.opacity(0.30), radius: 7)
                            .frame(width: geometry.size.width * health.stepProgress)
                    }
                }.frame(height: 8)
                Text(health.stepStatusText).font(.system(size: 12, weight: .medium)).foregroundStyle(LumaPalette.muted)
            }.padding(17).background(LumaPalette.surface, in: RoundedRectangle(cornerRadius: 20)).organicGlass(radius: 20, tint: LumaPalette.teal)
            VStack(alignment: .leading, spacing: 13) {
                sectionEyebrow("SENASTE SJU DAGARNA")
                if health.stepHistoryUnavailable {
                    Label("Steghistoriken kunde inte hämtas från Apple Hälsa.", systemImage: "exclamationmark.triangle")
                        .font(.system(size: 11)).foregroundStyle(LumaPalette.muted)
                } else if health.stepHistory.isEmpty {
                    Text("Ingen steghistorik tillgänglig ännu.")
                        .font(.system(size: 11)).foregroundStyle(LumaPalette.muted)
                } else {
                    HStack(alignment: .firstTextBaseline) {
                        Text(weeklyTotal.map { String(format: "%.0f", $0) } ?? "—").font(.system(size: 29, weight: .light, design: .rounded)).monospacedDigit().foregroundStyle(.white)
                        Text("steg totalt").font(.system(size: 11)).foregroundStyle(LumaPalette.muted)
                    }
                    if weeklyTotal == nil {
                        Text("Totalen visas först när alla sju dagar har giltiga värden.")
                            .font(.system(size: 10)).foregroundStyle(LumaPalette.muted)
                    }
                    HStack(spacing: 0) {
                        activityMetric(title: "SNITT / REG. DAG", value: dailyAverage.map { String(format: "%.0f", $0) } ?? "—", tint: LumaPalette.cyan)
                        Spacer()
                        activityMetric(title: "MÅLDAGAR / REG.", value: goalDays.map { "\($0)/\(observedDays)" } ?? "—", tint: LumaPalette.teal)
                        Spacer()
                        activityMetric(
                            title: bestDay.map {
                                "BÄSTA · " + $0.date.formatted(.dateTime.weekday(.abbreviated).day()).uppercased()
                            } ?? "BÄSTA REG. DAG",
                            value: bestDay?.count.map { String(format: "%.0f", $0) } ?? "—"
                        )
                    }
                    HStack(alignment: .bottom, spacing: 10) {
                        let peak = sevenDayPeak
                        ForEach(health.stepHistory) { day in
                            VStack(spacing: 7) {
                                Text(day.count.map { String(format: "%.0f", $0) } ?? "—").font(.system(size: 8, weight: .medium, design: .rounded)).foregroundStyle(LumaPalette.muted).lineLimit(1).minimumScaleFactor(0.7)
                                RoundedRectangle(cornerRadius: 5)
                            .fill(day.count == nil
                                ? AnyShapeStyle(Color.white.opacity(0.12))
                                : AnyShapeStyle(LinearGradient(
                                    colors: [LumaPalette.teal, LumaPalette.cyan, LumaPalette.violet],
                                    startPoint: .bottom,
                                    endPoint: .top
                                )))
                            .shadow(color: day.count == nil ? .clear : LumaPalette.cyan.opacity(0.24), radius: 5)
                            .frame(height: max(4, 88 * ((day.count ?? 0) / peak)))
                                Text(day.date.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 9, weight: .medium, design: .rounded)).foregroundStyle(LumaPalette.muted)
                            }.frame(maxWidth: .infinity)
                        }
                    }.frame(height: 126, alignment: .bottom)
                    Text("Registrerade värden: \(observedDays)/\(health.stepHistory.count) dagar. Staplar utan registrerat värde visas nedtonade och räknas inte som noll steg.")
                        .font(.system(size: 10)).foregroundStyle(LumaPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.padding(17).background(LumaPalette.surface, in: RoundedRectangle(cornerRadius: 20)).organicGlass(radius: 20, tint: LumaPalette.cyan)
            VStack(alignment: .leading, spacing: 13) {
                sectionEyebrow("UTVECKLING · 30 DAGAR")
                if health.stepHistory30Unavailable {
                    Label("30-dagarshistoriken kunde inte hämtas från Apple Hälsa.", systemImage: "exclamationmark.triangle")
                        .font(.system(size: 11)).foregroundStyle(LumaPalette.muted)
                } else if health.stepHistory30.isEmpty {
                    Text("Ingen längre steghistorik tillgänglig ännu.")
                        .font(.system(size: 11)).foregroundStyle(LumaPalette.muted)
                } else {
                    let peak = thirtyDayPeak
                    Text("Daglig stegräkning · rulla i sidled för hela perioden")
                        .font(.system(size: 10)).foregroundStyle(LumaPalette.muted)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .bottom, spacing: 7) {
                            ForEach(Array(health.stepHistory30.enumerated()), id: \.element.id) { index, day in
                                let previousDay = index > 0 ? health.stepHistory30[index - 1] : nil
                                VStack(spacing: 6) {
                                    Text(monthMarker(for: day, previousDay: previousDay))
                                        .font(.system(size: 7, weight: .bold, design: .rounded))
                                        .foregroundStyle(LumaPalette.violet)
                                        .frame(width: 22, height: 9)
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(day.count == nil
                            ? AnyShapeStyle(Color.white.opacity(0.12))
                            : AnyShapeStyle(LinearGradient(
                                colors: [LumaPalette.violet, LumaPalette.cyan, LumaPalette.teal],
                                startPoint: .bottom,
                                endPoint: .top
                            )))
                                        .frame(width: 11, height: max(3, 74 * ((day.count ?? 0) / peak)))
                                    Text(day.date.formatted(.dateTime.day()))
                                        .font(.system(size: 8, weight: .medium, design: .rounded))
                                        .foregroundStyle(LumaPalette.muted)
                                }
                                .frame(width: 22, height: 106, alignment: .bottom)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(
                                    "\(day.date.formatted(date: .complete, time: .omitted)): \(day.count.map { String(format: "%.0f", $0) } ?? "saknas") steg"
                                )
                            }
                        }
                    }
                    Text("Registrerade värden: \(thirtyDayObserved)/\(health.stepHistory30.count) dagar.")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(LumaPalette.cyan)
                    HStack(spacing: 0) {
                        activityMetric(title: "SNITT / REGISTRERAD DAG", value: thirtyDayAverage.map { String(format: "%.0f", $0) } ?? "—", tint: LumaPalette.violet)
                        Spacer()
                        activityMetric(title: "HÖGSTA REGISTRERADE DAG", value: thirtyDayMaximum.map { String(format: "%.0f", $0) } ?? "—", tint: LumaPalette.cyan)
                    }
                    Text("Snittet räknas bara på dagar med giltiga värden. Dagar utan ett summerat värde markeras som saknade; det betyder inte säkert att du varit inaktiv.")
                        .font(.system(size: 10)).foregroundStyle(LumaPalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.padding(17).background(LumaPalette.surface, in: RoundedRectangle(cornerRadius: 20)).organicGlass(radius: 20, tint: LumaPalette.cyan)
            VStack(alignment: .leading, spacing: 12) {
                sectionEyebrow("DAGLIGT STEGMÅL")
                HStack { Text("Personligt mål").foregroundStyle(.white); Spacer(); Text("\(Int(health.dailyStepGoal)) steg").foregroundStyle(LumaPalette.cyan).monospacedDigit() }
                Stepper("Ändra stegmål", value: Binding(get: { health.dailyStepGoal }, set: { health.setDailyStepGoal($0) }), in: 2000...30000, step: 500).tint(LumaPalette.cyan)
                Text("Målet sparas på den här enheten och påverkar stegringen direkt.").font(.system(size: 10)).foregroundStyle(LumaPalette.muted)
            }.padding(17).background(LumaPalette.surface, in: RoundedRectangle(cornerRadius: 20)).organicGlass(radius: 20, tint: LumaPalette.violet)
            VStack(alignment: .leading, spacing: 9) {
                sectionEyebrow("DISTANS")
                HStack { Text("Registrerad gångdistans").font(.system(size: 12)).foregroundStyle(LumaPalette.muted); Spacer(); Text(health.walkingDistanceText).font(.system(size: 16, weight: .medium, design: .rounded)).foregroundStyle(.white) }
                Text("Distansen kommer från Apple Hälsa och uppskattas inte utifrån stegräkningen.").font(.system(size: 10)).foregroundStyle(LumaPalette.muted).fixedSize(horizontal: false, vertical: true)
            }.padding(17).background(LumaPalette.surface, in: RoundedRectangle(cornerRadius: 20)).organicGlass(radius: 20, tint: LumaPalette.cyan)
        }
    }
}
struct LumaSettingsView: View {
    let health: HealthStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("luma.morningEnabled") private var morningEnabled = true
    @AppStorage("luma.afternoonEnabled") private var afternoonEnabled = false
    @AppStorage("luma.eveningEnabled") private var eveningEnabled = true
    @AppStorage("luma.morningHour") private var morningHour = 7
    @AppStorage("luma.morningMinute") private var morningMinute = 0
    @AppStorage("luma.afternoonHour") private var afternoonHour = 14
    @AppStorage("luma.afternoonMinute") private var afternoonMinute = 0
    @AppStorage("luma.eveningHour") private var eveningHour = 21
    @AppStorage("luma.eveningMinute") private var eveningMinute = 0
    @State private var permissionMessage = "Aviseringar är frivilliga och kan ändras när du vill."
    @State private var isSaving = false
    @State private var isRequestingHealthAccess = false

    var body: some View {
        NavigationStack {
            ZStack {
                OrganicFutureAtmosphere()
                    .ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("DINA DAGLIGA RUTINER")
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .tracking(2.0)
                                .foregroundStyle(LumaPalette.cyan)
                            Text("Låt LUMA hitta rätt ögonblick.")
                                .font(.system(size: 25, weight: .regular, design: .serif))
                                .foregroundStyle(.white)
                            Text("Välj vilka stillsamma påminnelser du vill få under dagen.")
                                .font(.system(size: 12))
                                .foregroundStyle(LumaPalette.muted)
                                .lineSpacing(3)
                        }

                        VStack(spacing: 10) {
                            notificationRow(
                                title: "Morgonrapport",
                                detail: "Sömn och nattens återhämtning",
                                time: notificationTime(hour: $morningHour, minute: $morningMinute),
                                symbol: "sunrise.fill",
                                isOn: $morningEnabled
                            )
                            notificationRow(
                                title: "Eftermiddagskoll",
                                detail: "En kort avstämning av dagen",
                                time: notificationTime(hour: $afternoonHour, minute: $afternoonMinute),
                                symbol: "sun.max.fill",
                                isOn: $afternoonEnabled
                            )
                            notificationRow(
                                title: "Kvällsreflektion",
                                detail: "Dagens belastning och nedvarvning",
                                time: notificationTime(hour: $eveningHour, minute: $eveningMinute),
                                symbol: "moon.stars.fill",
                                isOn: $eveningEnabled
                            )
                        }

                        VStack(alignment: .leading, spacing: 9) {
                            HStack(spacing: 8) {
                                Image(systemName: "heart.text.square")
                                    .foregroundStyle(LumaPalette.cyan)
                                Text("APPLE HÄLSA")
                                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                                    .tracking(1.7)
                                    .foregroundStyle(LumaPalette.cyan)
                            }
                            Text("Anslut Apple Hälsa")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Ge LUMA möjlighet att läsa sömnanalys, HRV, vilopuls, puls och träningspass. Själva läsbehörigheten styrs alltid av Apple Hälsa.")
                                .font(.system(size: 11))
                                .foregroundStyle(LumaPalette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .lineSpacing(3)

                            HStack(spacing: 8) {
                                Image(systemName: health.hasHealthAccessFlowCompleted ? "checkmark.circle" : "info.circle")
                                    .foregroundStyle(health.hasHealthAccessFlowCompleted ? LumaPalette.teal : LumaPalette.gold)
                                Text(health.hasHealthAccessFlowCompleted
                                     ? "Behörighetsförfrågan genomförd · lässtatus visas inte av iOS"
                                     : "Inte begärt ännu · tryck för att ansluta")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.82))
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Button {
                                guard !isRequestingHealthAccess else { return }
                                isRequestingHealthAccess = true
                                Task {
                                    await health.requestAccessAndRefresh()
                                    isRequestingHealthAccess = false
                                }
                            } label: {
                                HStack(spacing: 9) {
                                    if isRequestingHealthAccess {
                                        ProgressView().tint(.black)
                                    } else {
                                        Image(systemName: "heart.text.square.fill")
                                    }
                                    Text(isRequestingHealthAccess ? "Ansluter…" : "Anslut / kontrollera Apple Hälsa")
                                }
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(LinearGradient(colors: [LumaPalette.teal, LumaPalette.cyan, LumaPalette.violet], startPoint: .leading, endPoint: .trailing), in: Capsule())
                            }
                            .disabled(isRequestingHealthAccess || !health.isHealthDataAvailable)

                            Text("Om inga värden visas: öppna appen Hälsa → din profilbild → Appar och tjänster → LUMA. Kontrollera att läsbehörigheterna är aktiverade. Apple visar inte för appar om läsning har nekats, så ett tomt värde kan också betyda att mätdata saknas.")
                                .font(.system(size: 10))
                                .foregroundStyle(LumaPalette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .lineSpacing(3)

                            Text("Behörighetskontroll: \(health.healthAuthorizationRequestStatusText)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(LumaPalette.cyan)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("Status: \(health.dataQueryStatusText) · Senaste hämtning: \(health.lastUpdatedText)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.82))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            LinearGradient(colors: [LumaPalette.cyan.opacity(0.08), LumaPalette.violet.opacity(0.035), .white.opacity(0.025)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 18)
                        )
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(LumaPalette.cyan.opacity(0.18), lineWidth: 1))
                        .organicGlass(radius: 18, tint: LumaPalette.cyan)

                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "info.circle")
                                .foregroundStyle(LumaPalette.gold)
                            Text(permissionMessage)
                                .font(.system(size: 11))
                                .foregroundStyle(LumaPalette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
                        .organicGlass(radius: 16, tint: LumaPalette.violet)

                        Button {
                            Task { await saveNotifications() }
                        } label: {
                            HStack(spacing: 9) {
                                if isSaving {
                                    ProgressView().tint(.black)
                                } else {
                                    Image(systemName: "checkmark")
                                }
                                Text(isSaving ? "Sparar…" : "Spara inställningar")
                            }
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(LinearGradient(colors: [LumaPalette.teal, LumaPalette.cyan, LumaPalette.violet], startPoint: .leading, endPoint: .trailing), in: Capsule())
                        }
                        .disabled(isSaving)
                    }
                    .padding(22)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("Inställningar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Klar") { dismiss() }.tint(LumaPalette.cyan)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func notificationTime(hour: Binding<Int>, minute: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { notificationDate(hour: hour.wrappedValue, minute: minute.wrappedValue) },
            set: { selectedDate in
                let components = Calendar.current.dateComponents([.hour, .minute], from: selectedDate)
                hour.wrappedValue = components.hour ?? hour.wrappedValue
                minute.wrappedValue = components.minute ?? minute.wrappedValue
            }
        )
    }

    private func notificationDate(hour: Int, minute: Int) -> Date {
        Calendar.current.date(
            bySettingHour: min(max(hour, 0), 23),
            minute: min(max(minute, 0), 59),
            second: 0,
            of: .now
        ) ?? .now
    }

    private func notificationRow(
        title: String,
        detail: String,
        time: Binding<Date>,
        symbol: String,
        isOn: Binding<Bool>
    ) -> some View {
        let accent = symbol == "sunrise.fill" ? LumaPalette.amber
            : symbol == "sun.max.fill" ? LumaPalette.cyan
            : LumaPalette.violet

        return HStack(spacing: 13) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 40, height: 40)
                .background(accent.opacity(0.13), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(LumaPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 6) {
                DatePicker(title, selection: time, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .tint(LumaPalette.cyan)
                    .environment(\.locale, Locale(identifier: "sv_SE"))
                Toggle(title, isOn: isOn)
                    .labelsHidden()
                    .tint(LumaPalette.violet)
                    .scaleEffect(0.88, anchor: .trailing)
            }
        }
        .padding(14)
        .background(
            LinearGradient(colors: [.white.opacity(0.065), .white.opacity(0.025)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.075), lineWidth: 1))
        .organicGlass(radius: 18, tint: LumaPalette.violet)
    }

    @MainActor
    private func saveNotifications() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }

        let center = UNUserNotificationCenter.current()
        do {
            let enabledCount = [morningEnabled, afternoonEnabled, eveningEnabled].filter { $0 }.count
            if enabledCount > 0 {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                guard granted else {
                    permissionMessage = "Aviseringar är avstängda i iOS. Aktivera dem i Inställningar om du vill använda LUMA:s påminnelser."
                    return
                }
            }

            // Adding a request with an existing identifier replaces that request.
            // Keep the previous schedule intact until every enabled replacement
            // has been accepted; remove disabled reminders only after that succeeds.
            let schedules: [(Bool, Date, String, String, String)] = [
                (morningEnabled, notificationDate(hour: morningHour, minute: morningMinute), "God morgon", "Din sömn och nattens återhämtning finns redo i LUMA.", "luma.morning"),
                (afternoonEnabled, notificationDate(hour: afternoonHour, minute: afternoonMinute), "Dags för en avstämning", "Ta en kort stund och känn efter hur dagen utvecklas.", "luma.afternoon"),
                (eveningEnabled, notificationDate(hour: eveningHour, minute: eveningMinute), "Dags att varva ner", "Summera dagen och ge plats för återhämtning.", "luma.evening")
            ]
            for (enabled, date, title, body, identifier) in schedules where enabled {
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = body
                content.sound = .default
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            }
            let disabledIdentifiers = schedules.filter { !$0.0 }.map { $0.4 }
            center.removePendingNotificationRequests(withIdentifiers: disabledIdentifiers)
            permissionMessage = enabledCount == 0
                ? "Alla aviseringar är avstängda. Inga nya påminnelser kommer att skickas."
                : "Dina aviseringar är sparade på den här enheten."
        } catch {
            permissionMessage = "LUMA kunde inte spara aviseringarna. Kontrollera inställningarna och försök igen."
        }
    }
}