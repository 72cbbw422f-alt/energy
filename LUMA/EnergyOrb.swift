import SwiftUI

struct EnergyOrb: View {
    let score: Int?
    var statusText: String = "Personlig baslinje byggs upp"
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: CGFloat { CGFloat(score ?? 0) / 100 }

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height) * (compact ? 0.78 : 0.88)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [
                        LumaPalette.violet.opacity(0.30),
                        LumaPalette.cyan.opacity(0.10),
                        .clear
                    ], center: .center, startRadius: 4, endRadius: diameter * 0.82))
                    .frame(width: diameter * 1.8, height: diameter * 1.8)
                    .blur(radius: 26)
                    .offset(y: 12)

                // Keep the gauge transparent so the full-screen LUMA landscape
                // remains visible through the ring, matching the approved reference.
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [LumaPalette.violet.opacity(0.13), .clear],
                            center: .center,
                            startRadius: diameter * 0.12,
                            endRadius: diameter * 0.62
                        )
                    )
                    .frame(width: diameter * 1.28, height: diameter * 1.28)
                    .blur(radius: 18)

                // Keep decorative motion isolated from the score, ring and text.
                EnergyOrbAtmosphere(diameter: diameter)

                Circle()
                    .stroke(.white.opacity(0.16), lineWidth: compact ? 2 : 2.5)
                    .frame(width: diameter * 1.08, height: diameter * 1.08)

                if let score {
                    Circle()
                        .trim(from: 0.04, to: 0.04 + 0.92 * progress)
                        .stroke(
                            AngularGradient(colors: [LumaPalette.teal.opacity(0.22), LumaPalette.cyan, LumaPalette.violet, LumaPalette.magenta],
                                            center: .center),
                            style: StrokeStyle(lineWidth: compact ? 3 : 4, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: diameter * 1.08, height: diameter * 1.08)
                        .shadow(color: LumaPalette.violet.opacity(0.48), radius: 9)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 1.3), value: score)
                } else {
                    Circle()
                        .trim(from: 0.04, to: 0.30)
                        .stroke(
                            AngularGradient(colors: [LumaPalette.violet.opacity(0.12), LumaPalette.cyan.opacity(0.85), LumaPalette.teal.opacity(0.18)],
                                            center: .center),
                            style: StrokeStyle(lineWidth: compact ? 2.5 : 3.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: diameter * 1.08, height: diameter * 1.08)
                        .shadow(color: LumaPalette.cyan.opacity(0.28), radius: 7)
                }

                VStack(spacing: compact ? 5 : 8) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: compact ? 14 : 22, weight: .medium))
                        .foregroundStyle(LumaPalette.cyan)
                        .shadow(color: LumaPalette.cyan.opacity(0.72), radius: 12)
                    Text(score == nil ? "PERSONLIG ÅTERHÄMTNING" : "KROPPSBATTERI")
                        .font(.system(size: compact ? 8 : 10, weight: .semibold, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(.white.opacity(0.72))
                    if let score {
                        HStack(alignment: .firstTextBaseline, spacing: 1) {
                            Text(String(score))
                                .font(.system(size: compact ? 48 : 68, weight: .ultraLight, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .shadow(color: LumaPalette.cyan.opacity(0.22), radius: 16)
                            Text("%")
                                .font(.system(size: compact ? 19 : 27, weight: .light, design: .rounded))
                                .foregroundStyle(.white.opacity(0.92))
                        }
                    } else {
                        Text("Din rytm, över tid")
                            .font(.system(size: compact ? 10 : 15, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.82))
                            .padding(.vertical, compact ? 2 : 7)
                    }
                    Text(score == nil ? statusText.uppercased() : score! >= 75 ? "HÖG ENERGI" : score! >= 45 ? "HITTA DIN RYTM" : "DAGS ATT ÅTERHÄMTA")
                        .font(.system(size: compact ? 7 : 9, weight: .semibold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(LumaPalette.teal)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.72)
                }
                .padding(.horizontal, 12)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.map { "Kroppsbatteri \($0) av 100" } ?? "Personlig återhämtning. Ingen sammanvägd poäng visas ännu. \(statusText)")
    }

}

private struct MountainRidge: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height * 0.78))
        path.addLine(to: CGPoint(x: rect.width * 0.12, y: rect.height * 0.60))
        path.addLine(to: CGPoint(x: rect.width * 0.23, y: rect.height * 0.70))
        path.addLine(to: CGPoint(x: rect.width * 0.39, y: rect.height * 0.34))
        path.addLine(to: CGPoint(x: rect.width * 0.48, y: rect.height * 0.49))
        path.addLine(to: CGPoint(x: rect.width * 0.63, y: rect.height * 0.26))
        path.addLine(to: CGPoint(x: rect.width * 0.78, y: rect.height * 0.63))
        path.addLine(to: CGPoint(x: rect.width * 0.90, y: rect.height * 0.48))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height * 0.68))
        path.addLine(to: CGPoint(x: rect.width, y: rect.maxY))
        path.addLine(to: CGPoint(x: 0, y: rect.maxY))
        path.closeSubpath()
        return path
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
    var tint: Color = LumaPalette.cyan

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: symbol).foregroundStyle(tint)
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
        .overlay(RoundedRectangle(cornerRadius: 19).stroke(tint.opacity(0.18), lineWidth: 1))
        .organicGlass(radius: 19, tint: tint)
    }
}


private struct EnergyOrbAtmosphere: View {
    let diameter: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        ForEach(0..<5) { index in
            Ellipse()
                .stroke(
                    LinearGradient(colors: [
                        LumaPalette.cyan.opacity(0.30 - Double(index) * 0.035),
                        LumaPalette.violet.opacity(0.10),
                        LumaPalette.teal.opacity(0.24 - Double(index) * 0.025)
                    ], startPoint: .leading, endPoint: .trailing),
                    lineWidth: 0.8
                )
                .frame(width: diameter * (1.10 + CGFloat(index) * 0.12),
                       height: diameter * (0.36 + CGFloat(index) * 0.055))
                .rotationEffect(.degrees(Double(index) * 17 - 35 + (animate ? 3 : -3)))
                .offset(y: diameter * 0.43)
                .blur(radius: index == 4 ? 0.7 : 0)
        }
        .onAppear { updateAnimation(for: reduceMotion) }
        .onChange(of: reduceMotion) { _, isReduced in
            updateAnimation(for: isReduced)
        }
    }

    private func updateAnimation(for isReduced: Bool) {
        guard !isReduced else {
            animate = false
            return
        }
        withAnimation(.easeInOut(duration: 8).repeatForever(autoreverses: true)) {
            animate = true
        }
    }
}
