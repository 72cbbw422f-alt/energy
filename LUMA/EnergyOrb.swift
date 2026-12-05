import SwiftUI

struct EnergyOrb: View {
    let score: Int?
    var compact = false
    @State private var animate = false

    private var progress: Double { Double(score ?? 0) / 100 }

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height) * (compact ? 0.78 : 0.88)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [LumaPalette.amber.opacity(0.20), LumaPalette.amber.opacity(0.055), .clear], center: .center, startRadius: 8, endRadius: diameter * 0.66))
                    .frame(width: diameter * 1.55, height: diameter * 1.55)
                    .blur(radius: 18)

                Circle().stroke(.white.opacity(0.055), lineWidth: 1).frame(width: diameter * 1.08)
                Circle().stroke(.white.opacity(0.08), lineWidth: 1).frame(width: diameter * 0.91)

                Circle()
                    .trim(from: 0.08, to: 0.08 + 0.84 * progress)
                    .stroke(AngularGradient(colors: [LumaPalette.amber.opacity(0.35), LumaPalette.gold, LumaPalette.amber], center: .center), style: StrokeStyle(lineWidth: compact ? 7 : 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: diameter, height: diameter)
                    .shadow(color: LumaPalette.amber.opacity(0.55), radius: 14)
                    .animation(.easeInOut(duration: 1.2), value: score)

                Circle()
                    .fill(LinearGradient(colors: [Color(red: 0.25, green: 0.16, blue: 0.12), Color(red: 0.08, green: 0.075, blue: 0.08), LumaPalette.background], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Circle().stroke(.white.opacity(0.10), lineWidth: 1))
                    .frame(width: diameter * 0.79, height: diameter * 0.79)
                    .shadow(color: .black.opacity(0.7), radius: 25, y: 12)

                VStack(spacing: 5) {
                    Text("BODY BATTERY")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .tracking(2.5)
                        .foregroundStyle(LumaPalette.muted)
                    Text(score.map(String.init) ?? "—")
                        .font(.system(size: compact ? 54 : 68, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text(score == nil ? "AWAITING DATA" : score! >= 75 ? "ENERGY IS HIGH" : score! >= 45 ? "FIND YOUR RHYTHM" : "TIME TO RESTORE")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .tracking(1.7)
                        .foregroundStyle(LumaPalette.gold)
                }

                ForEach(0..<3) { index in
                    Ellipse()
                        .stroke(LumaPalette.amber.opacity(0.15 - Double(index) * 0.035), lineWidth: 1)
                        .frame(width: diameter * (1.18 + CGFloat(index) * 0.09), height: diameter * (0.32 + CGFloat(index) * 0.045))
                        .rotationEffect(.degrees(Double(index) * 24 - 24))
                        .blur(radius: 1)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .scaleEffect(animate ? 1 : 0.985)
            .onAppear { withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { animate = true } }
        }
    }
}

struct LumaMetric: View {
    let title: String
    let value: String
    let detail: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: symbol).foregroundStyle(LumaPalette.amber)
                Spacer()
                Text(title).font(.system(size: 9, weight: .semibold, design: .rounded)).tracking(1.5).foregroundStyle(LumaPalette.muted)
            }
            Text(value).font(.system(size: 25, weight: .light, design: .rounded)).foregroundStyle(.white).minimumScaleFactor(0.7).lineLimit(1)
            Text(detail).font(.system(size: 10)).foregroundStyle(LumaPalette.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [.white.opacity(0.075), .white.opacity(0.025)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).stroke(.white.opacity(0.075), lineWidth: 1))
    }
}
