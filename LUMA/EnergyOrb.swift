import SwiftUI

struct EnergyOrb: View {
    let score: Int?
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    private var progress: CGFloat { CGFloat(score ?? 0) / 100 }

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height) * (compact ? 0.78 : 0.88)
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [
                        LumaPalette.amber.opacity(0.30),
                        LumaPalette.amber.opacity(0.10),
                        .clear
                    ], center: .center, startRadius: 4, endRadius: diameter * 0.82))
                    .frame(width: diameter * 1.8, height: diameter * 1.8)
                    .blur(radius: 26)
                    .offset(y: 12)

                // Atmospheric horizon: a warm sunrise behind layered mountain silhouettes.
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.09, green: 0.12, blue: 0.18),
                                Color(red: 0.30, green: 0.17, blue: 0.13),
                                Color(red: 0.92, green: 0.43, blue: 0.18).opacity(0.88),
                                Color(red: 0.08, green: 0.09, blue: 0.12)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: diameter * 0.94, height: diameter * 0.94)
                    .overlay {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [LumaPalette.gold.opacity(0.72), LumaPalette.amber.opacity(0.20), .clear],
                                    center: .init(x: 0.52, y: 0.70),
                                    startRadius: 2,
                                    endRadius: diameter * 0.46
                                )
                            )
                    }
                    .overlay {
                        MountainRidge()
                            .fill(Color(red: 0.035, green: 0.055, blue: 0.075).opacity(0.96))
                            .scaleEffect(x: 1, y: 0.82, anchor: .bottom)
                            .offset(y: diameter * 0.18)
                    }
                    .overlay {
                        MountainRidge()
                            .fill(Color(red: 0.018, green: 0.028, blue: 0.040).opacity(0.96))
                            .scaleEffect(x: 1.12, y: 0.54, anchor: .bottom)
                            .offset(y: diameter * 0.29)
                    }
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white.opacity(0.14), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.55), radius: 26, y: 16)

                // Fine atmospheric wave lines sit beneath the central information.
                ForEach(0..<5) { index in
                    Ellipse()
                        .stroke(
                            LinearGradient(colors: [
                                LumaPalette.gold.opacity(0.20 - Double(index) * 0.025),
                                .white.opacity(0.025),
                                LumaPalette.amber.opacity(0.18 - Double(index) * 0.02)
                            ], startPoint: .leading, endPoint: .trailing),
                            lineWidth: 0.8
                        )
                        .frame(width: diameter * (1.10 + CGFloat(index) * 0.12),
                               height: diameter * (0.36 + CGFloat(index) * 0.055))
                        .rotationEffect(.degrees(Double(index) * 17 - 35 + (animate ? 3 : -3)))
                        .offset(y: diameter * 0.43)
                        .blur(radius: index == 4 ? 0.7 : 0)
                }

                Circle()
                    .stroke(.white.opacity(0.16), lineWidth: compact ? 2 : 2.5)
                    .frame(width: diameter * 1.08, height: diameter * 1.08)

                if let score {
                    Circle()
                        .trim(from: 0.04, to: 0.04 + 0.92 * progress)
                        .stroke(
                            AngularGradient(colors: [LumaPalette.amber.opacity(0.16), LumaPalette.gold, LumaPalette.amber],
                                            center: .center),
                            style: StrokeStyle(lineWidth: compact ? 3 : 4, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: diameter * 1.08, height: diameter * 1.08)
                        .shadow(color: LumaPalette.amber.opacity(0.72), radius: 11)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 1.3), value: score)
                } else {
                    Circle()
                        .trim(from: 0.04, to: 0.30)
                        .stroke(
                            AngularGradient(colors: [LumaPalette.amber.opacity(0.12), LumaPalette.gold.opacity(0.85), LumaPalette.amber.opacity(0.12)],
                                            center: .center),
                            style: StrokeStyle(lineWidth: compact ? 2.5 : 3.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: diameter * 1.08, height: diameter * 1.08)
                        .shadow(color: LumaPalette.amber.opacity(0.38), radius: 8)
                }

                VStack(spacing: compact ? 5 : 8) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: compact ? 14 : 22, weight: .medium))
                        .foregroundStyle(LumaPalette.gold)
                        .shadow(color: LumaPalette.amber.opacity(0.75), radius: 12)
                    Text(score == nil ? "ÅTERHÄMTNING" : "KROPPSBATTERI")
                        .font(.system(size: compact ? 8 : 10, weight: .semibold, design: .rounded))
                        .tracking(2.2)
                        .foregroundStyle(.white.opacity(0.72))
                    Text(score.map(String.init) ?? "—")
                        .font(.system(size: compact ? 48 : 68, weight: .ultraLight, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .shadow(color: LumaPalette.gold.opacity(0.22), radius: 16)
                    Text(score == nil ? "PERSONLIG BASLINJE BYGGS" : score! >= 75 ? "HÖG ENERGI" : score! >= 45 ? "HITTA DIN RYTM" : "DAGS ATT ÅTERHÄMTA")
                        .font(.system(size: compact ? 7 : 9, weight: .semibold, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(LumaPalette.gold)
                }
                .padding(.horizontal, 12)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onAppear { updateAnimation(for: reduceMotion) }
            .onChange(of: reduceMotion) { _, isReduced in
                updateAnimation(for: isReduced)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.map { "Kroppsbatteri \($0) av 100" } ?? "Återhämtning, personlig baslinje byggs")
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
