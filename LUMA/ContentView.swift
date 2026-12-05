import SwiftUI

struct ContentView: View {
    @StateObject private var health = HealthStore()
    @State private var selectedTab = 0

    var body: some View {
        ZStack {
            LumaPalette.background.ignoresSafeArea()

            TabView(selection: $selectedTab) {
                HomeView(health: health)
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
    }
}

enum LumaPalette {
    static let background = Color(red: 0.035, green: 0.039, blue: 0.047)
    static let surface = Color(red: 0.085, green: 0.087, blue: 0.095)
    static let amber = Color(red: 1.0, green: 0.57, blue: 0.24)
    static let gold = Color(red: 1.0, green: 0.76, blue: 0.43)
    static let muted = Color(red: 0.62, green: 0.62, blue: 0.64)
}

struct HomeView: View {
    @ObservedObject var health: HealthStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                header
                EnergyOrb(score: health.bodyBattery)
                    .frame(height: 310)
                    .padding(.top, 4)

                HStack(spacing: 12) {
                    LumaMetric(title: "SLEEP", value: health.sleepDurationText, detail: "Last night", symbol: "moon.stars")
                    LumaMetric(title: "RECOVERY", value: health.recoveryText, detail: "Personal baseline", symbol: "waveform.path.ecg")
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("YOUR DAILY OUTLOOK")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(LumaPalette.muted)
                    Text(health.insight)
                        .font(.system(size: 17, weight: .regular, design: .serif))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineSpacing(5)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.07), lineWidth: 1))

                HStack {
                    Text("LUMA")
                        .tracking(3)
                    Spacer()
                    Text(health.lastUpdatedText)
                }
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(LumaPalette.muted)
                .padding(.top, 4)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 32)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(LumaPalette.muted)
                Text("Good morning.")
                    .font(.system(size: 30, weight: .regular, design: .serif))
                    .foregroundStyle(.white)
            }
            Spacer()
            Image(systemName: "sun.max.fill")
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(LumaPalette.gold)
                .frame(width: 42, height: 42)
                .background(.white.opacity(0.06), in: Circle())
        }
    }
}

struct SleepView: View {
    @ObservedObject var health: HealthStore
    var body: some View {
        DetailScaffold(title: "Sleep", subtitle: "Your night, in a new light.") {
            EnergyOrb(score: health.bodyBattery, compact: true).frame(height: 230)
            LumaMetric(title: "TIME ASLEEP", value: health.sleepDurationText, detail: "Latest sleep analysis", symbol: "moon.stars")
            Text(health.sleepMessage)
                .font(.system(size: 16, design: .serif))
                .foregroundStyle(.white.opacity(0.8))
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

struct RecoveryView: View {
    @ObservedObject var health: HealthStore
    var body: some View {
        DetailScaffold(title: "Recovery", subtitle: "Listen to what your body is telling you.") {
            HStack(spacing: 12) {
                LumaMetric(title: "HRV", value: health.hrvText, detail: "Latest sample", symbol: "waveform.path")
                LumaMetric(title: "RESTING HEART", value: health.restingHeartRateText, detail: "Latest sample", symbol: "heart")
            }
            Text(health.recoveryMessage)
                .font(.system(size: 16, design: .serif))
                .foregroundStyle(.white.opacity(0.8))
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 20))
        }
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
