import SwiftUI

struct EnergyOrb: View {
    let score: Int?
    var compact = false
    @State private var animate = false

    private var progress: CGFloat { CGFloat(score ?? 0) / 100 }

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height) * (compact ? 0.72 : 0.78)
            ZStack {
                // Atmospheric amber bloom, deliberately extending beyond the central form.
                Circle()
                    .fill(RadialGradient(colors: [
                        LumaPalette.amber.opacity(0.23),
                        LumaPalette.amber.opacity(0.085),
                        .clear
                    ], center: .center, startRadius: 4, endRadius: diameter * 0.82))
                    .frame(width: diameter * 1.95, height: diameter * 1.95)
                    .blur(radius: 28)
                    .offset(y: 8)

                // Fine orbital contours create depth without turning the visual into a gauge.
                ForEach(0..<4) { index in
                    Ellipse()
                        .stroke(
                            LinearGradient(colors: [
                                LumaPalette.gold.opacity(0.23 - Double(index) * 0.035),
                                .white.opacity(0.025),
                                LumaPalette.amber.opacity(0.16 - Double(index) * 0.025)
                            ], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 0.8
                        )
                        .frame(
                            width: diameter * (1.12 + CGFloat(index) * 0.16),
                            height: diameter * (0.46 + CGFloat(index) * 0.075)
                        )
                        .rotationEffect(.degrees(Double(index) * 31 - 43 + (animate ? 5 : -5)))
                        .blur(radius: index == 3 ? 0.8 : 0)
                }

                Circle()
                    .fill(RadialGradient(colors: [
                        Color(red: 0.34, green: 0.17, blue: 0.095),
                        Color(red: 0.13, green: 0.085, blue: 0.07),
                        LumaPalette.background
                    ], center: .init(x: 0.36, y: 0.28), startRadius: 2, endRadius: diameter * 0.62))
                    .frame(width: diameter, height: diameter)
                    .overlay(Circle().stroke(.white.opacity(0.13), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.7), radius: 30, y: 18)

                // Slow liquid light moving through the core.
                ZStack {
                    LiquidWave(phase: animate ? 1 : 0, amplitude: 0.11, baseline: 0.56)
                        .fill(
                            LinearGradient(colors: [
                                LumaPalette.gold.opacity(0.42),
                                LumaPalette.amber.opacity(0.20),
                                LumaPalette.amber.opacity(0.025)
                            ], startPoint: .top, endPoint: .bottom)
                        )
                        .blur(radius: 5)
                    LiquidWave(phase: animate ? 0 : 1, amplitude: 0.075, baseline: 0.64)
                        .fill(LumaPalette.amber.opacity(0.16))
                        .blur(radius: 2)
                }
                .frame(width: diameter * 0.91, height: diameter * 0.91)
                .clipShape(Circle())
                .allowsHitTesting(false)

                Circle()
                    .trim(from: 0.04, to: 0.04 + 0.92 * progress)
                    .stroke(
                        AngularGradient(colors: [
                            LumaPalette.amber.opacity(0.12),
                            LumaPalette.gold,
                            LumaPalette.amber.opacity(0.82)
                        ], center: .center),
                        style: StrokeStyle(lineWidth: compact ? 3 : 3.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: diameter * 1.08, height: diameter * 1.08)
                    .shadow(color: LumaPalette.amber.opacity(0.65), radius: 10)
                    .animation(.easeInOut(duration: 1.3), value: score)

                VStack(spacing: 7) {
                    Text("BODY BATTERY")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .tracking(2.8)
                        .foregroundStyle(.white.opacity(0.56))
                    Text(score.map(String.init) ?? "—")
                        .font(.system(size: compact ? 54 : 67, weight: .ultraLight, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .shadow(color: LumaPalette.gold.opacity(0.18), radius: 16)
                    Text(score == nil ? "LEARNING YOUR RHYTHM" : score! >= 75 ? "ENERGY IS HIGH" : score! >= 45 ? "FIND YOUR RHYTHM" : "TIME TO RESTORE")
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .tracking(1.7)
                        .foregroundStyle(LumaPalette.gold)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .onAppear {
                withAnimation(.easeInOut(duration: 7).repeatForever(autoreverses: true)) {
                    animate = true
                }
            }
        }
    }
}

private struct LiquidWave: Shape {
    var phase: CGFloat
    var amplitude: CGFloat
    var baseline: CGFloat

    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let shift = phase * .pi * 2
        let mid = rect.height * baseline
        path.move(to: CGPoint(x: 0, y: mid))
        for step in 0...48 {
            let x = rect.width * CGFloat(step) / 48
            let relative = CGFloat(step) / 48
            let wave = sin(relative * .pi * 2 + shift) * rect.height * amplitude
            let secondary = sin(relative * .pi * 4 - shift * 0.65) * rect.height * amplitude * 0.24
            path.addLine(to: CGPoint(x: x, y: mid + wave + secondary))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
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
                Text(title)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(LumaPalette.muted)
            }
            Text(value)
                .font(.system(size: 25, weight: .light, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(detail)
                .font(.system(size: 10))
                .foregroundStyle(LumaPalette.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [.white.opacity(0.075), .white.opacity(0.025)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 19)
        )
        .overlay(RoundedRectangle(cornerRadius: 19).stroke(.white.opacity(0.075), lineWidth: 1))
    }
}
