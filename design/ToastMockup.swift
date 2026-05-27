//
//  ToastMockup.swift
//  claude-toast — design reference (v5: Blueprint / Spine + Idle Motion)
//
//  Self-contained SwiftUI mockup. Drop into Sources/ as-is.
//  Target: macOS 13+
//
//  Public API (UNCHANGED from v1/v2/v3/v4):
//    ToastView(title:body:level:iconSystemName:progress:meta:onDismiss:)
//    ToastLevel { info, success, warning, error }
//
//  Identity (v5):
//    - All v4 identity preserved (bracket frame, corner registration ticks,
//      spine wordmark, industrial chip with dot-matrix accent column,
//      bracketed [ I·NN ] registration mark, dashed dividers).
//    - NEW: continuous idle micro-motion driven by a single shared
//      TimelineView ticker (~30Hz). Per-level character:
//        * info     — calm 12s tick sweep, slow descending dot scan, gentle
//                     chip-sheen breathe, no dash drift
//        * success  — confirming 8s sweep, ascending dot scan, breathing chip,
//                     slow dash drift, spine shimmer
//        * warning  — urgent 4s sweep, synced dot pulse, dash drift @ 12pt/s
//        * error    — alarming 2s sweep, synced dot pulse, dash drift @ 22pt/s
//      Universal: live registration counter (NN ticks once per second);
//                 footer accent dot breathes at low amplitude; barber-pole
//                 stripes drift across the progress fill when progress < 1.0.
//    - All motion gated by accessibilityReduceMotion. Reduce-motion path is
//      a fully static v4 toast.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

// MARK: - Public API

public enum ToastLevel: String, CaseIterable, Sendable {
    case info, success, warning, error
}

public struct ToastView: View {

    // MARK: Props
    private let title: String
    private let bodyText: String?
    private let level: ToastLevel
    private let iconSystemName: String?
    private let progress: Double?
    private let meta: String?
    private let onDismiss: (() -> Void)?

    private let timestamp: String
    private let registrationBase: Int   // second-of-minute at init (0..59)

    // MARK: State
    @State private var hasAppeared = false
    @State private var isHovering = false
    @State private var isPressed = false
    @State private var appearedAt: Date = Date()

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    // MARK: Init (PUBLIC API — DO NOT CHANGE)
    public init(
        title: String,
        body: String? = nil,
        level: ToastLevel = .info,
        iconSystemName: String? = nil,
        progress: Double? = nil,
        meta: String? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.title = title
        self.bodyText = body
        self.level = level
        self.iconSystemName = iconSystemName
        self.progress = progress
        self.meta = meta
        self.onDismiss = onDismiss

        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        self.timestamp = f.string(from: Date())

        self.registrationBase = Calendar.current.component(.second, from: Date())
    }

    // MARK: Body
    public var body: some View {
        let tokens = ToastTokens.tokens(for: level)
        let highContrast = (contrast == .increased)

        // ONE shared timeline drives ALL idle motion.
        // 30Hz target; under reduce-motion the schedule effectively never fires.
        TimelineView(.periodic(from: appearedAt,
                               by: reduceMotion ? 3600 : 1.0 / 30.0)) { ctx in
            let elapsed: Double = reduceMotion
                ? 0
                : max(0, ctx.date.timeIntervalSince(appearedAt))

            ZStack(alignment: .topLeading) {
                shellLayer(tokens: tokens, highContrast: highContrast)

                blueprintFrame(tokens: tokens,
                               highContrast: highContrast,
                               elapsed: elapsed)
                    .allowsHitTesting(false)

                spineWordmark(tokens: tokens,
                              highContrast: highContrast,
                              elapsed: elapsed)
                    .allowsHitTesting(false)

                subcard(tokens: tokens,
                        highContrast: highContrast,
                        elapsed: elapsed)
                    .padding(EdgeInsets(
                        top: 10,
                        leading: hasSpine ? 22 : 10,
                        bottom: 10,
                        trailing: 10
                    ))
            }
            .frame(width: 360)
            .frame(minHeight: 92)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(currentScale)
            .offset(x: hasAppeared ? 0 : 420)
            .opacity(hasAppeared ? 1 : 0)
            .shadow(
                color: .black.opacity(isHovering ? 0.26 : 0.22),
                radius: isHovering ? 8 : 6,
                x: 0,
                y: isHovering ? 5 : 4
            )
        }
        .onAppear(perform: handleAppear)
        .onHover { hovering in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isHovering = hovering
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        withAnimation(.easeOut(duration: 0.08)) { isPressed = true }
                    }
                }
                .onEnded { _ in
                    withAnimation(.easeOut(duration: 0.12)) { isPressed = false }
                    onDismiss?()
                }
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(level.rawValue) notification: \(title)"))
        .accessibilityHint(Text(bodyText ?? ""))
    }

    private var hasSpine: Bool {
        guard let meta else { return false }
        return !meta.isEmpty
    }

    private var currentScale: CGFloat {
        if isPressed { return 0.985 }
        if isHovering && !reduceMotion { return 1.012 }
        return 1.0
    }

    // Per-level sweep period (seconds for one full circuit of the 4 corners).
    private var sweepPeriod: Double {
        switch level {
        case .info:    return 12.0
        case .success: return 8.0
        case .warning: return 4.0
        case .error:   return 2.0
        }
    }

    // Per-level dot-scan period (seconds for the 4-dot column to cycle).
    private var dotScanPeriod: Double {
        switch level {
        case .info:    return 4.0
        case .success: return 2.4
        case .warning: return 1.6
        case .error:   return 1.0
        }
    }

    // Per-level dashed-divider drift speed (pt/sec, positive = →).
    private var dashDrift: Double {
        switch level {
        case .info:    return 0.0   // info: divider holds still (calm)
        case .success: return 6.0
        case .warning: return 12.0
        case .error:   return 22.0
        }
    }

    // MARK: - Shell

    @ViewBuilder
    private func shellLayer(tokens: LevelTokens, highContrast: Bool) -> some View {
        let outer = RoundedRectangle(cornerRadius: 16, style: .continuous)

        ZStack {
            outer.fill(
                LinearGradient(
                    colors: [
                        ToastTokens.shellTop,
                        highContrast ? .black : ToastTokens.shellBottom
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            outer
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(isHovering ? 0.12 : 0.08), location: 0.0),
                            .init(color: Color.white.opacity(0.02), location: 0.22),
                            .init(color: .clear, location: 0.45)
                        ],
                        startPoint: UnitPoint(x: 0.0, y: 0.0),
                        endPoint: UnitPoint(x: 0.85, y: 0.55)
                    )
                )
                .blendMode(.plusLighter)
                .opacity(highContrast ? 0.0 : 1.0)

            if !highContrast {
                NoiseOverlay()
                    .clipShape(outer)
                    .opacity(0.03)
                    .blendMode(.overlay)
                    .allowsHitTesting(false)
            }

            outer
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(highContrast ? 0.38 : 0.12),
                            Color.black.opacity(0.55)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: highContrast ? 1.25 : 0.75
                )
        }
        .compositingGroup()
    }

    // MARK: - Blueprint frame (with corner-tick sweep)

    @ViewBuilder
    private func blueprintFrame(tokens: LevelTokens,
                                highContrast: Bool,
                                elapsed: Double) -> some View {
        let inset: CGFloat = 6
        let tickLen: CGFloat = 5
        let lineColor = Color.white.opacity(highContrast ? 0.22 : 0.085)

        let baseAlpha: Double = highContrast ? 0.85 : 0.55
        let peakBoost: Double = highContrast ? 0.15 : 0.40

        // Sweep head position in [0,4); brightens corner whose index is nearest.
        // Corner order TL=0, TR=1, BR=2, BL=3 (clockwise).
        let head: Double = reduceMotion
            ? -1
            : (elapsed / sweepPeriod).truncatingRemainder(dividingBy: 1.0) * 4.0

        func cornerAlpha(_ idx: Int) -> Double {
            if reduceMotion { return baseAlpha }
            var d = abs(head - Double(idx))
            if d > 2.0 { d = 4.0 - d }
            let bump = max(0.0, 1.0 - (d / 0.35))
            return min(1.0, baseAlpha + peakBoost * bump)
        }

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let r: CGFloat = 12

            ZStack {
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .inset(by: inset)
                    .stroke(lineColor, style: StrokeStyle(lineWidth: 0.5))

                // TL
                Path { p in
                    p.move(to: CGPoint(x: inset - tickLen, y: inset + r))
                    p.addLine(to: CGPoint(x: inset + tickLen, y: inset + r))
                    p.move(to: CGPoint(x: inset + r, y: inset - tickLen))
                    p.addLine(to: CGPoint(x: inset + r, y: inset + tickLen))
                }
                .stroke(tokens.accent.opacity(cornerAlpha(0)), lineWidth: 0.6)

                // TR
                Path { p in
                    p.move(to: CGPoint(x: w - inset - tickLen, y: inset + r))
                    p.addLine(to: CGPoint(x: w - inset + tickLen, y: inset + r))
                    p.move(to: CGPoint(x: w - inset - r, y: inset - tickLen))
                    p.addLine(to: CGPoint(x: w - inset - r, y: inset + tickLen))
                }
                .stroke(tokens.accent.opacity(cornerAlpha(1)), lineWidth: 0.6)

                // BR
                Path { p in
                    p.move(to: CGPoint(x: w - inset - tickLen, y: h - inset - r))
                    p.addLine(to: CGPoint(x: w - inset + tickLen, y: h - inset - r))
                    p.move(to: CGPoint(x: w - inset - r, y: h - inset - tickLen))
                    p.addLine(to: CGPoint(x: w - inset - r, y: h - inset + tickLen))
                }
                .stroke(tokens.accent.opacity(cornerAlpha(2)), lineWidth: 0.6)

                // BL
                Path { p in
                    p.move(to: CGPoint(x: inset - tickLen, y: h - inset - r))
                    p.addLine(to: CGPoint(x: inset + tickLen, y: h - inset - r))
                    p.move(to: CGPoint(x: inset + r, y: h - inset - tickLen))
                    p.addLine(to: CGPoint(x: inset + r, y: h - inset + tickLen))
                }
                .stroke(tokens.accent.opacity(cornerAlpha(3)), lineWidth: 0.6)
            }
        }
    }

    // MARK: - Spine wordmark (with shimmer pass)

    @ViewBuilder
    private func spineWordmark(tokens: LevelTokens,
                               highContrast: Bool,
                               elapsed: Double) -> some View {
        if hasSpine, let meta {
            let baseColor = tokens.accent.opacity(highContrast ? 1.0 : 0.92)
            let spineText = meta.uppercased()

            HStack(spacing: 0) {
                ZStack {
                    Text(spineText)
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .tracking(2.4)
                        .foregroundStyle(baseColor)
                        .lineLimit(1)
                        .fixedSize()
                        .rotationEffect(.degrees(-90))

                    // Shimmer band passes vertically along the spine.
                    if !reduceMotion && !highContrast {
                        shimmerBand(spineText: spineText,
                                    elapsed: elapsed)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: 12)
                .padding(.vertical, 16)

                Spacer(minLength: 0)
            }
            .padding(.leading, 10)
        }
    }

    @ViewBuilder
    private func shimmerBand(spineText: String, elapsed: Double) -> some View {
        // Shimmer period per level.
        let period: Double = {
            switch level {
            case .info:    return 7.0
            case .success: return 6.0
            case .warning: return 4.5
            case .error:   return 3.0
            }
        }()
        let phase = (elapsed / period).truncatingRemainder(dividingBy: 1.0)

        GeometryReader { geo in
            // The column is 12pt wide, but the rotated text is taller-than-wide
            // in this column's local space. Drive the band along the column's
            // Y axis from -20% to 120%.
            let h = geo.size.height
            let bandH = max(18, h * 0.22)
            let centerY = (phase * 1.4 - 0.2) * h

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: Color.white.opacity(0.55), location: 0.5),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: bandH)
            .offset(y: centerY - bandH / 2)
            .blendMode(.plusLighter)
            .mask(
                Text(spineText)
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .tracking(2.4)
                    .lineLimit(1)
                    .fixedSize()
                    .rotationEffect(.degrees(-90))
                    .frame(width: geo.size.width, height: geo.size.height)
            )
        }
    }

    // MARK: - Sub-card

    @ViewBuilder
    private func subcard(tokens: LevelTokens,
                         highContrast: Bool,
                         elapsed: Double) -> some View {
        let card = RoundedRectangle(cornerRadius: 12, style: .continuous)

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                iconChip(tokens: tokens,
                         highContrast: highContrast,
                         elapsed: elapsed)
                textColumn(tokens: tokens,
                           highContrast: highContrast,
                           elapsed: elapsed)
                    .padding(.top, 1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 12)
            .padding(.trailing, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // Drifting dashed rule above footer
            DriftingDashedRule(phase: reduceMotion ? 0 : (elapsed * dashDrift))
                .stroke(Color.white.opacity(highContrast ? 0.26 : 0.12),
                        style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
                .frame(height: 0.5)

            footerRow(tokens: tokens, highContrast: highContrast, elapsed: elapsed)
                .padding(.horizontal, 14)
                .frame(height: 22)
        }
        .background(
            ZStack {
                card.fill(
                    LinearGradient(
                        colors: [
                            ToastTokens.subcardTop,
                            ToastTokens.subcardBottom
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                card
                    .inset(by: 0.5)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(highContrast ? 0.30 : 0.20),
                                Color.white.opacity(0.03)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                card.stroke(Color.black.opacity(highContrast ? 0.90 : 0.70), lineWidth: 0.5)
            }
        )
        .clipShape(card)
    }

    // MARK: - Industrial chip

    @ViewBuilder
    private func iconChip(tokens: LevelTokens,
                          highContrast: Bool,
                          elapsed: Double) -> some View {
        let chipShape = AsymRoundedRect(
            topLeading: 10, topTrailing: 1.5,
            bottomTrailing: 10, bottomLeading: 1.5
        )

        // Breathing sheen translation (very small amplitude, per-level period).
        let breathePhase: Double = {
            guard !reduceMotion else { return 0 }
            switch level {
            case .info:    return sin(elapsed * .pi * 2.0 / 7.0)
            case .success: return sin(elapsed * .pi * 2.0 / 5.0)
            case .warning: return sin(elapsed * .pi * 2.0 / 3.0)
            case .error:   return sin(elapsed * .pi * 2.0 / 2.0)
            }
        }()
        let sheenDx: CGFloat = CGFloat(breathePhase) * 2.0
        let sheenDy: CGFloat = CGFloat(breathePhase) * 1.2

        ZStack {
            chipShape.fill(
                LinearGradient(
                    colors: [
                        ToastTokens.iconTileTop,
                        ToastTokens.iconTileBottom
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            chipShape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.14), location: 0.0),
                            .init(color: .clear, location: 0.55)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .blendMode(.plusLighter)
                .offset(x: sheenDx, y: sheenDy)

            chipShape
                .inset(by: 0.5)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(highContrast ? 0.30 : 0.16),
                            Color.white.opacity(0.02)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.5
                )

            // Dot-matrix accent column with per-dot scan / pulse.
            VStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { i in
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [tokens.accent, tokens.accentDeep],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: highContrast ? 3.5 : 2.5,
                               height: highContrast ? 3.5 : 2.5)
                        .opacity(dotOpacity(index: i, elapsed: elapsed))
                }
            }
            .frame(maxHeight: .infinity)
            .padding(.vertical, 6)
            .padding(.leading, 4)
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: iconSystemName ?? defaultIcon(for: level))
                .font(.system(size: 18, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tokens.accent)
                .offset(x: 3)

            chipShape
                .stroke(Color.black.opacity(highContrast ? 0.85 : 0.70), lineWidth: 0.5)
        }
        .frame(width: 44, height: 44)
        .clipShape(chipShape)
    }

    /// Per-dot opacity. Reduce-motion → flat 1.0.
    /// info     — descending traveling scan (top → bottom).
    /// success  — ascending traveling scan (bottom → top).
    /// warning  — synchronized pulse 1.0 ↔ 0.65 @ 1.6s.
    /// error    — synchronized pulse 1.0 ↔ 0.50 @ 1.0s.
    private func dotOpacity(index: Int, elapsed: Double) -> Double {
        guard !reduceMotion else { return 1.0 }
        switch level {
        case .info:
            let frac = (elapsed / dotScanPeriod).truncatingRemainder(dividingBy: 1.0)
            let head = frac * 4.0
            var d = abs(head - Double(index))
            if d > 2.0 { d = 4.0 - d }
            let bump = max(0.0, 1.0 - (d / 0.7))
            return 0.55 + 0.45 * bump
        case .success:
            let frac = (elapsed / dotScanPeriod).truncatingRemainder(dividingBy: 1.0)
            let head = (1.0 - frac) * 4.0
            var d = abs(head - Double(index))
            if d > 2.0 { d = 4.0 - d }
            let bump = max(0.0, 1.0 - (d / 0.7))
            return 0.55 + 0.45 * bump
        case .warning:
            let t = 0.5 + 0.5 * sin(elapsed * .pi * 2.0 / 1.6)
            return 0.65 + 0.35 * t
        case .error:
            let t = 0.5 + 0.5 * sin(elapsed * .pi * 2.0 / 1.0)
            return 0.50 + 0.50 * t
        }
    }

    // MARK: - Text column

    @ViewBuilder
    private func textColumn(tokens: LevelTokens,
                            highContrast: Bool,
                            elapsed: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(level.rawValue.uppercased())
                    .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(tokens.accent)

                Spacer(minLength: 6)

                HStack(spacing: 3) {
                    Text("[")
                        .font(.system(size: 9, weight: .regular, design: .monospaced))
                        .foregroundStyle(tokens.textTertiary)
                    Text("\(levelGlyphLetter)\u{00B7}\(currentRegistrationString(elapsed: elapsed))")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .tracking(0.6)
                        .foregroundStyle(tokens.textTertiary)
                        .monospacedDigit()
                    Text("]")
                        .font(.system(size: 9, weight: .regular, design: .monospaced))
                        .foregroundStyle(tokens.textTertiary)
                }
            }
            .padding(.bottom, 5)

            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .tracking(-0.15)
                .foregroundStyle(tokens.textPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if let bodyText, !bodyText.isEmpty {
                DriftingDashedRule(phase: reduceMotion ? 0 : (elapsed * dashDrift))
                    .stroke(Color.white.opacity(highContrast ? 0.22 : 0.10),
                            style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
                    .frame(height: 0.5)
                    .padding(.vertical, 8)

                Text(bodyText)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(tokens.textSecondary.opacity(highContrast ? 1.0 : 0.94))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.black.opacity(0.36))
                            .padding(.horizontal, -4)
                            .padding(.vertical, -2)
                    )
            }

            if let progress {
                progressTrough(value: progress, tokens: tokens, elapsed: elapsed)
                    .padding(.top, 12)
            }
        }
    }

    /// Live registration: NN advances once per second.
    /// Reduce-motion freezes at initial second-of-minute.
    private func currentRegistrationString(elapsed: Double) -> String {
        let n: Int
        if reduceMotion {
            n = registrationBase % 100
        } else {
            n = (registrationBase + Int(elapsed)) % 100
        }
        return String(format: "%02d", n)
    }

    // MARK: - Progress trough (with barber-pole when < 1.0)

    @ViewBuilder
    private func progressTrough(value: Double,
                                tokens: LevelTokens,
                                elapsed: Double) -> some View {
        let clamped = max(0, min(1, value))
        let showBarberPole = !reduceMotion && clamped < 1.0

        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color.black.opacity(0.50))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .inset(by: 0.25)
                            .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
                    )

                ZStack {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tokens.accent, tokens.accentDeep],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )

                    if showBarberPole {
                        BarberPole(phase: elapsed * 18.0)
                            .fill(Color.white.opacity(0.18))
                            .blendMode(.plusLighter)
                    }

                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .inset(by: 0.25)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.35),
                                    Color.white.opacity(0.04)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.5
                        )
                }
                .frame(width: clamped * geo.size.width)
                .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                .animation(.easeOut(duration: 0.35), value: value)
            }
        }
        .frame(height: 4)
    }

    // MARK: - Footer

    @ViewBuilder
    private func footerRow(tokens: LevelTokens,
                           highContrast: Bool,
                           elapsed: Double) -> some View {
        let dotOpacity: Double = {
            guard !reduceMotion else { return 1.0 }
            let t = 0.5 + 0.5 * sin(elapsed * .pi * 2.0 / 3.0)
            switch level {
            case .info:    return 0.78 + 0.22 * t
            case .success: return 0.80 + 0.20 * t
            case .warning: return 0.70 + 0.30 * t
            case .error:   return 0.55 + 0.45 * t
            }
        }()

        HStack(spacing: 0) {
            ZStack {
                Circle().fill(tokens.accent.opacity(dotOpacity))
                Circle()
                    .inset(by: 0.5)
                    .stroke(tokens.accentInk.opacity(0.6), lineWidth: 0.5)
            }
            .frame(width: 5, height: 5)

            Spacer().frame(width: 8)

            Text(footerLabel)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .tracking(0.6)
                .foregroundStyle(tokens.textTertiary)

            Spacer(minLength: 8)

            Text(timestamp)
                .font(.system(size: 10, weight: .regular, design: .monospaced))
                .tracking(0.4)
                .foregroundStyle(tokens.textTertiary)
        }
    }

    private var footerLabel: String {
        if !hasSpine, let meta, !meta.isEmpty {
            return meta.uppercased()
        }
        if !hasSpine {
            return "CLAUDE\u{00B7}TOAST"
        }
        return "CH\u{00B7}\(level.rawValue.uppercased())"
    }

    private var levelGlyphLetter: String {
        switch level {
        case .info:    return "I"
        case .success: return "S"
        case .warning: return "W"
        case .error:   return "E"
        }
    }

    // MARK: - Lifecycle

    private func handleAppear() {
        appearedAt = Date()
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.18)) { hasAppeared = true }
        } else {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.72, blendDuration: 0.1)) {
                hasAppeared = true
            }
        }
    }

    private func defaultIcon(for level: ToastLevel) -> String {
        switch level {
        case .info:    return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error:   return "xmark.octagon.fill"
        }
    }
}

// MARK: - Drifting dashed rule
//
// Implementation note: SwiftUI's StrokeStyle has a `dashPhase` parameter, but
// when used through `Shape.stroke(style:)` it doesn't animate cleanly with a
// time-driven value. Instead we shift the path's horizontal start by
// `phase mod period` and extend it beyond both edges, so the dash pattern
// "marches" visually within the visible frame.

private struct DriftingDashedRule: Shape {
    var phase: Double
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let y = rect.midY
        // Dash period for [2,2] is 4pt. Shift start so the pattern marches.
        let period: CGFloat = 4
        let dx = CGFloat(phase.truncatingRemainder(dividingBy: Double(period)))
        // Extend the line well beyond rect on both ends so the moving phase
        // never reveals an endpoint inside the visible band.
        let startX = rect.minX - period * 2 + dx
        let endX = rect.maxX + period * 2 + dx
        p.move(to: CGPoint(x: startX, y: y))
        p.addLine(to: CGPoint(x: endX, y: y))
        return p
    }
}

// MARK: - Barber-pole shape for in-progress fill

private struct BarberPole: Shape {
    var phase: Double
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let stripeWidth: CGFloat = 4
        let gap: CGFloat = 4
        let period = stripeWidth + gap
        let slant: CGFloat = rect.height
        let offset = CGFloat(phase.truncatingRemainder(dividingBy: Double(period)))
        var x: CGFloat = -slant + offset - period
        while x < rect.maxX + slant {
            var sub = Path()
            sub.move(to: CGPoint(x: x, y: rect.maxY))
            sub.addLine(to: CGPoint(x: x + stripeWidth, y: rect.maxY))
            sub.addLine(to: CGPoint(x: x + stripeWidth + slant, y: rect.minY))
            sub.addLine(to: CGPoint(x: x + slant, y: rect.minY))
            sub.closeSubpath()
            p.addPath(sub)
            x += period
        }
        return p
    }
}

// MARK: - Asymmetric rounded rect — InsettableShape

private struct AsymRoundedRect: InsettableShape {
    let topLeading: CGFloat
    let topTrailing: CGFloat
    let bottomTrailing: CGFloat
    let bottomLeading: CGFloat
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> AsymRoundedRect {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let maxR = max(0, min(r.width, r.height) / 2)
        let tl = min(max(0, topLeading), maxR)
        let tr = min(max(0, topTrailing), maxR)
        let br = min(max(0, bottomTrailing), maxR)
        let bl = min(max(0, bottomLeading), maxR)

        var p = Path()
        p.move(to: CGPoint(x: r.minX + tl, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - tr, y: r.minY))
        p.addArc(
            center: CGPoint(x: r.maxX - tr, y: r.minY + tr),
            radius: tr, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false
        )
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - br))
        p.addArc(
            center: CGPoint(x: r.maxX - br, y: r.maxY - br),
            radius: br, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false
        )
        p.addLine(to: CGPoint(x: r.minX + bl, y: r.maxY))
        p.addArc(
            center: CGPoint(x: r.minX + bl, y: r.maxY - bl),
            radius: bl, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false
        )
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + tl))
        p.addArc(
            center: CGPoint(x: r.minX + tl, y: r.minY + tl),
            radius: tl, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false
        )
        p.closeSubpath()
        return p
    }
}

// MARK: - Noise overlay (procedural grain)

private struct NoiseOverlay: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 0x9E3779B97F4A7C15
            func next() -> Double {
                seed &+= 0x9E3779B97F4A7C15
                var z = seed
                z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
                z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
                z = z ^ (z >> 31)
                return Double(z & 0xFFFFFF) / Double(0xFFFFFF)
            }
            let dots = Int((size.width * size.height) / 6.0)
            for _ in 0..<dots {
                let x = next() * size.width
                let y = next() * size.height
                let a = 0.04 + next() * 0.10
                let rect = CGRect(x: x, y: y, width: 1, height: 1)
                ctx.fill(Path(rect), with: .color(Color.white.opacity(a)))
            }
        }
        .drawingGroup()
    }
}

// MARK: - Tokens

private struct LevelTokens {
    let accent: Color
    let accentDeep: Color
    let accentInk: Color
    let textPrimary: Color
    let textSecondary: Color
    let textTertiary: Color
}

private enum ToastTokens {
    static let shellTop       = hex(0x0B0B0E)
    static let shellBottom    = hex(0x050507)
    static let subcardTop     = hex(0x0E0F13)
    static let subcardBottom  = hex(0x06070A)
    static let iconTileTop    = hex(0x16181F)
    static let iconTileBottom = hex(0x0A0B10)

    static func tokens(for level: ToastLevel) -> LevelTokens {
        switch level {
        case .info:
            return LevelTokens(
                accent:        hex(0x5AC8FA),
                accentDeep:    hex(0x0A84FF),
                accentInk:     hex(0x0540A8),
                textPrimary:   hex(0xF4F8FF),
                textSecondary: hex(0xB8C7DC),
                textTertiary:  hex(0x6E7C92)
            )
        case .success:
            return LevelTokens(
                accent:        hex(0x34E5A2),
                accentDeep:    hex(0x00B26F),
                accentInk:     hex(0x004A2E),
                textPrimary:   hex(0xF0FFF7),
                textSecondary: hex(0xB3D9C4),
                textTertiary:  hex(0x647C70)
            )
        case .warning:
            return LevelTokens(
                accent:        hex(0xFFB340),
                accentDeep:    hex(0xE0721C),
                accentInk:     hex(0x5A2A05),
                textPrimary:   hex(0xFFF6E8),
                textSecondary: hex(0xDCC7A6),
                textTertiary:  hex(0x8C7860)
            )
        case .error:
            return LevelTokens(
                accent:        hex(0xFF6B7E),
                accentDeep:    hex(0xD31345),
                accentInk:     hex(0x5C0420),
                textPrimary:   hex(0xFFF0F3),
                textSecondary: hex(0xE5BFC8),
                textTertiary:  hex(0x8E666D)
            )
        }
    }

    static func hex(_ value: UInt32) -> Color {
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}

// MARK: - Preview host

private struct ToastPreviewHost<Content: View>: View {
    let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.10, blue: 0.16),
                    Color(red: 0.18, green: 0.10, blue: 0.22),
                    Color(red: 0.05, green: 0.14, blue: 0.20)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ForEach(0..<6, id: \.self) { i in
                Circle()
                    .fill(Color.white.opacity(0.04))
                    .frame(width: CGFloat(80 + i * 40))
                    .offset(x: CGFloat(i * 30 - 100), y: CGFloat(i * 25 - 80))
            }

            content
                .padding(40)
        }
        .frame(width: 520, height: 260)
    }
}

// MARK: - Previews

#Preview("info — calm sweep, slow descending dot scan") {
    ToastPreviewHost {
        ToastView(
            title: "Build complete",
            body: "claude-toast compiled in 4.2s. 0 warnings, 0 errors.",
            level: .info,
            meta: "claude-toast \u{00B7} a1b2c3d4"
        )
    }
}

#Preview("success — ascending dot scan, slow dash drift") {
    ToastPreviewHost {
        ToastView(
            title: "Deploy succeeded",
            body: "Pushed to production. 14 files changed, 312 insertions.",
            level: .success,
            meta: "vercel-app \u{00B7} 9f3e21aa"
        )
    }
}

#Preview("warning — urgent sweep, dash drift, barber-pole progress") {
    ToastPreviewHost {
        ToastView(
            title: "Token budget at 82%",
            body: "Consider summarizing the conversation to free up context.",
            level: .warning,
            progress: 0.82,
            meta: "research-agent \u{00B7} 7c0d44b1"
        )
    }
}

#Preview("error — alarming fast sweep & pulse") {
    ToastPreviewHost {
        ToastView(
            title: "Connection lost",
            body: "Couldn't reach api.anthropic.com. Retrying in 3s...",
            level: .error,
            meta: "claude-toast \u{00B7} a1b2c3d4"
        )
    }
}
