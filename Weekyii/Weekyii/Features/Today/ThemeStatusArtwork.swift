import SwiftUI

enum ThemeStatusArtworkRenderingMode: Equatable {
    case animated
    case staticImage
}

/// Visual-only console I/O entry displayed inside `TerminalStatusScene` on the Today screen.
struct TerminalConsoleEntry: Identifiable, Equatable {
    enum Tone: Equatable {
        case cmd
        case ok
        case congrats
        case warn
    }

    let id: UUID
    let text: String
    let tone: Tone

    init(id: UUID = UUID(), text: String, tone: Tone = .cmd) {
        self.id = id
        self.text = text
        self.tone = tone
    }
}

/// Pure presentation snapshot driving live Terminal CMD I/O output & completion celebration.
struct TerminalArtworkState: Equatable {
    let entries: [TerminalConsoleEntry]
    let dayStatus: DayStatus
    let completedCount: Int

    var isCelebration: Bool {
        dayStatus == .completed
    }
}

/// A single entry point for the framed narrative artwork shown in Today status cards.
/// Business state stays in `TodayView`; this file owns theme-specific visual storytelling only.
struct ThemeStatusArtwork: View {
    let theme: WeekTheme
    let renderingMode: ThemeStatusArtworkRenderingMode
    var terminalState: TerminalArtworkState? = nil

    init(
        theme: WeekTheme,
        renderingMode: ThemeStatusArtworkRenderingMode = .animated,
        terminalState: TerminalArtworkState? = nil
    ) {
        self.theme = theme
        self.renderingMode = renderingMode
        self.terminalState = terminalState
    }

    var body: some View {
        Group {
            switch theme {
            case .sunset:
                SunsetStatusIllustration(renderingMode: renderingMode)
            case .lotr, .ring, .quenya:
                LotrStatusIllustration(renderingMode: renderingMode)
            case .astrolabe:
                AstrolabeStatusIllustration(renderingMode: renderingMode)
            case .cat:
                CatStatusIllustration(renderingMode: renderingMode)
            case .celadon:
                CeladonStatusIllustration(renderingMode: renderingMode)
            case .amber, .ocean, .forest, .rose, .lavender, .graphite, .mint, .midnight:
                NarrativeThemeStatusIllustration(theme: theme, renderingMode: renderingMode)
            case .brutal, .neon, .paper, .terminal, .blueprint:
                GeometricStatusIllustration(
                    theme: theme,
                    renderingMode: renderingMode,
                    terminalState: theme == .terminal ? terminalState : nil
                )
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

extension View {
    /// Clips the status artwork and draws its frame. Classic themes keep the given
    /// rounded clip (plus the 20 % white hairline when `hairline` is set); a
    /// personalised skin frames it like its own cards instead.
    func themeArtworkFrame(cornerRadius: CGFloat, hairline: Bool = true) -> some View {
        modifier(ThemeArtworkFrameModifier(cornerRadius: cornerRadius, hairline: hairline))
    }
}

private struct ThemeArtworkFrameModifier: ViewModifier {
    let cornerRadius: CGFloat
    let hairline: Bool
    @Environment(\.themeSkin) private var skin

    @ViewBuilder
    func body(content: Content) -> some View {
        if let card = skin.card {
            let shape = RoundedRectangle(cornerRadius: min(cornerRadius, max(0, card.cornerRadius - 4)), style: .continuous)
            content
                .clipShape(shape)
                .overlay(shape.strokeBorder(card.border.color, lineWidth: min(card.borderWidth, 2.5)))
        } else if hairline {
            content
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.20), lineWidth: 0.8)
                )
        } else {
            content
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

private struct NarrativeThemeStatusIllustration: View {
    let theme: WeekTheme
    let renderingMode: ThemeStatusArtworkRenderingMode

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shouldAnimate: Bool {
        renderingMode == .animated && !reduceMotion
    }

    @ViewBuilder
    var body: some View {
        if shouldAnimate {
            TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { timeline in
                GeometryReader { proxy in
                    scene(size: proxy.size, time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        } else {
            GeometryReader { proxy in
                scene(size: proxy.size, time: 0)
            }
        }
    }

    @ViewBuilder
    private func scene(size: CGSize, time: TimeInterval) -> some View {
        switch theme {
        case .amber:
            AmberWindowScene(size: size, time: time)
        case .ocean:
            OceanSailScene(size: size, time: time)
        case .forest:
            ForestPathScene(size: size, time: time)
        case .rose:
            RoseGardenScene(size: size, time: time)
        case .lavender:
            LavenderFieldScene(size: size, time: time)
        case .graphite:
            GraphiteRidgeScene(size: size, time: time)
        case .mint:
            MintGreenhouseScene(size: size, time: time)
        case .midnight:
            MidnightAuroraScene(size: size, time: time)
        case .sunset, .lotr, .cat, .quenya, .celadon, .astrolabe, .ring, .brutal, .neon, .paper, .terminal, .blueprint:
            Color.clear
        }
    }
}

// MARK: - Personalised theme artwork

/// Abstract artwork for the four personalised themes.
///
/// Each theme owns a different visual grammar rather than reusing one shape
/// set with a different palette: brutalism is flat and overprinted, neon is a
/// glowing signal field, paper is a layered print, and terminal is a compact
/// phosphor interface.
private struct ThemeArtworkPalette {
    let backgroundPrimary: Color
    let backgroundSecondary: Color
    let backgroundTertiary: Color
    let primary: Color
    let primaryLight: Color
    let accent: Color
    let accentLight: Color
    let textPrimary: Color
    let textSecondary: Color

    init(theme: WeekTheme, isDark: Bool) {
        let palette = theme.palette(for: .system, systemIsDark: isDark)
        backgroundPrimary = Color(hex: palette.backgroundPrimary)
        backgroundSecondary = Color(hex: palette.backgroundSecondary)
        backgroundTertiary = Color(hex: palette.backgroundTertiary)
        primary = Color(hex: palette.primary)
        primaryLight = Color(hex: palette.primaryLight)
        accent = Color(hex: palette.accentOrange)
        accentLight = Color(hex: palette.accentOrangeLight)
        textPrimary = Color(hex: palette.textPrimary)
        textSecondary = Color(hex: palette.textSecondary)
    }
}

private struct GeometricStatusIllustration: View {
    let theme: WeekTheme
    let renderingMode: ThemeStatusArtworkRenderingMode
    var terminalState: TerminalArtworkState? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shouldAnimate: Bool {
        renderingMode == .animated && !reduceMotion
    }

    @ViewBuilder
    var body: some View {
        if shouldAnimate {
            TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { timeline in
                scene(time: timeline.date.timeIntervalSinceReferenceDate)
            }
        } else {
            scene(time: 0)
        }
    }

    @ViewBuilder
    private func scene(time: TimeInterval) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            let palette = ThemeArtworkPalette(theme: theme, isDark: colorScheme == .dark)

            switch theme {
            case .brutal:
                BrutalStatusScene(size: size, time: time, palette: palette)
            case .neon:
                NeonStatusScene(size: size, time: time, palette: palette)
            case .paper:
                PaperStatusScene(size: size, time: time, palette: palette)
            case .terminal:
                TerminalStatusScene(
                    size: size,
                    time: time,
                    palette: palette,
                    terminalState: terminalState,
                    isAnimated: shouldAnimate
                )
            case .blueprint:
                DraftingStatusScene(size: size, time: time, palette: palette)
            default:
                Color.clear
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

// MARK: - Personalised theme scenes
//
// The four personalised scenes are drawn on a 260 × 88 design grid (the Today
// status card). Positions and flat bands stretch with the frame; round and square
// shapes use the smaller scale so they never turn into ovals in taller frames
// (Settings 112 pt, About 168 pt).

private struct ArtworkGrid {
    let size: CGSize

    var sx: CGFloat { size.width / 260 }
    var sy: CGFloat { size.height / 88 }
    /// Scale for shapes that must keep their proportions.
    var s: CGFloat { min(sx, sy) }

    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x * sx, y: y * sy)
    }

    func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x * sx, y: y * sy, width: width * sx, height: height * sy)
    }

    func circle(_ cx: CGFloat, _ cy: CGFloat, radius: CGFloat) -> Path {
        let center = point(cx, cy)
        let r = radius * s
        return Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
    }

    var bounds: CGRect { CGRect(origin: .zero, size: size) }
}

/// Architectural Swiss/Bauhaus monoliths: restrained stone/bone/ultramarine inks with subtle modular ticks.
private struct BrutalStatusScene: View {
    let size: CGSize
    let time: TimeInterval
    let palette: ThemeArtworkPalette

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = Color(hex: colorScheme == .dark ? "#ECEAE4" : "#14161D")
        let ultramarine = Color(hex: colorScheme == .dark ? "#89A3DC" : "#233C75")
        let bone = Color(hex: colorScheme == .dark ? "#2E323D" : "#DDD7CA")
        let rust = Color(hex: colorScheme == .dark ? "#D8765E" : "#B84930")
        let gridInk = ink.opacity(colorScheme == .dark ? 0.12 : 0.08)
        let shift = CGFloat(sin(time * 0.55)) * 1.2

        Canvas { context, canvas in
            let grid = ArtworkGrid(size: canvas)
            let line = max(1.5, 2.0 * grid.s)

            context.fill(Path(grid.bounds), with: .color(palette.backgroundSecondary))

            // Faint architectural grid rules
            var rules = Path()
            for x in stride(from: CGFloat(32), to: 250, by: 32) {
                rules.move(to: grid.point(x, 0))
                rules.addLine(to: grid.point(x, 88))
            }
            rules.move(to: grid.point(0, 44))
            rules.addLine(to: grid.point(260, 44))
            context.stroke(rules, with: .color(gridInk), lineWidth: 0.75)

            let block = Path(grid.rect(20, 16, 78, 52).offsetBy(dx: shift, dy: 0))
            context.fill(block, with: .color(ultramarine))
            context.stroke(block, with: .color(ink), lineWidth: line)

            let disc = grid.circle(136, 42, radius: 19)
            context.fill(disc, with: .color(bone))
            context.stroke(disc, with: .color(ink), lineWidth: line)

            let bar = Path(grid.rect(178, 22, 56, 20).offsetBy(dx: -shift * 0.6, dy: 0))
            context.fill(bar, with: .color(rust))
            context.stroke(bar, with: .color(ink), lineWidth: line)

            // Crisp architectural baseline + right-angle datum
            context.fill(Path(grid.rect(20, 74, 214, 3)), with: .color(ink))

            var datum = Path()
            datum.move(to: grid.point(224, 14))
            datum.addLine(to: grid.point(238, 14))
            datum.addLine(to: CGPoint(x: 238 * grid.sx, y: 14 * grid.sy + 14 * grid.s))
            context.stroke(datum, with: .color(ink), style: StrokeStyle(lineWidth: line, lineCap: .square, lineJoin: .miter))
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Precision Electro-Optical Lidar / Horizon Instrument for the Neon VIP theme.
private struct NeonStatusScene: View {
    let size: CGSize
    let time: TimeInterval
    let palette: ThemeArtworkPalette

    var body: some View {
        let obsidian = Color(hex: "#060D17")
        let cyan = Color(hex: "#00E5F5")
        let mint = Color(hex: "#3CE8B5")
        let rail = Color(hex: "#1C354D")
        let phase = time * 1.15

        Canvas { context, canvas in
            let grid = ArtworkGrid(size: canvas)
            let horizonY = 56 * grid.sy

            context.fill(Path(grid.bounds), with: .color(obsidian))

            // Fine calibrated optical reticle ticks
            var mesh = Path()
            for x in stride(from: CGFloat(20), to: 260, by: 24) {
                mesh.move(to: grid.point(x, 10))
                mesh.addLine(to: grid.point(x, 78))
            }
            for y in [22.0, 39.0, 72.0] {
                mesh.move(to: grid.point(12, CGFloat(y)))
                mesh.addLine(to: grid.point(248, CGFloat(y)))
            }
            context.stroke(mesh, with: .color(rail.opacity(0.65)), lineWidth: 0.6)

            // Dual calibrated optical waveforms
            var primaryWave = Path()
            var harmonicWave = Path()
            for step in 0...64 {
                let u = CGFloat(step) / 64.0
                let x = 14 * grid.sx + u * (232 * grid.sx)
                let env = sin(u * .pi)
                let y1 = (38 - sin(u * .pi * 3.0 + CGFloat(phase)) * 13 * env) * grid.sy
                let y2 = (44 - cos(u * .pi * 2.2 - CGFloat(phase * 0.7)) * 8 * env) * grid.sy
                if step == 0 {
                    primaryWave.move(to: CGPoint(x: x, y: y1))
                    harmonicWave.move(to: CGPoint(x: x, y: y2))
                } else {
                    primaryWave.addLine(to: CGPoint(x: x, y: y1))
                    harmonicWave.addLine(to: CGPoint(x: x, y: y2))
                }
            }
            context.stroke(harmonicWave, with: .color(mint.opacity(0.65)), lineWidth: 1.0)
            context.stroke(primaryWave, with: .color(cyan), lineWidth: 1.5)

            // Calibrated horizon datum + reticle target
            var datum = Path()
            datum.move(to: CGPoint(x: 12 * grid.sx, y: horizonY))
            datum.addLine(to: CGPoint(x: 248 * grid.sx, y: horizonY))
            context.stroke(datum, with: .color(cyan.opacity(0.55)), lineWidth: 0.9)

            let reticleCenter = grid.point(212, 26)
            let r = 8 * grid.s
            let ring = Path(ellipseIn: CGRect(x: reticleCenter.x - r, y: reticleCenter.y - r, width: r * 2, height: r * 2))
            context.stroke(ring, with: .color(cyan.opacity(0.85)), lineWidth: 1.0)
            context.fill(
                Path(ellipseIn: CGRect(x: reticleCenter.x - 2, y: reticleCenter.y - 2, width: 4, height: 4)),
                with: .color(Color(hex: "#E8FDFF"))
            )
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Cut-paper landscape: three layered hills, each casting a thin shadow on the
/// sheet behind it, under a red paper sun.
private struct PaperStatusScene: View {
    let size: CGSize
    let time: TimeInterval
    let palette: ThemeArtworkPalette

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let drift = CGFloat(sin(time * 0.40)) * 1.2
        let layers: [(Color, [CGFloat])] = [
            (Color(hex: "#D9AE72"), [0, 60, 40, 40, 70, 48, 110, 36, 150, 24, 190, 40, 260, 30]),
            (Color(hex: "#4A6C58"), [0, 70, 50, 52, 90, 64, 140, 50, 180, 40, 220, 58, 260, 52]),
            (Color(hex: "#B23A2E"), [0, 80, 60, 68, 110, 78, 160, 66, 200, 58, 230, 70, 260, 66])
        ]
        let sheetShadow = Color(hex: "#3A2A1A").opacity(colorScheme == .dark ? 0.30 : 0.16)

        Canvas { context, canvas in
            let grid = ArtworkGrid(size: canvas)

            context.fill(Path(grid.bounds), with: .color(palette.backgroundTertiary))

            let sun = grid.circle(196, 30, radius: 14).offsetBy(dx: 0, dy: drift)
            context.fill(sun, with: .color(Color(hex: "#B23A2E").opacity(0.85)))

            for (color, v) in layers {
                // M x0 y0  C c1 c2 p1  C c3 c4 p2  V 88  H 0  Z
                var hill = Path()
                hill.move(to: grid.point(v[0], v[1]))
                hill.addCurve(to: grid.point(v[6], v[7]), control1: grid.point(v[2], v[3]), control2: grid.point(v[4], v[5]))
                hill.addCurve(to: grid.point(v[12], v[13]), control1: grid.point(v[8], v[9]), control2: grid.point(v[10], v[11]))
                hill.addLine(to: CGPoint(x: canvas.width, y: canvas.height))
                hill.addLine(to: CGPoint(x: 0, y: canvas.height))
                hill.closeSubpath()

                context.fill(hill.offsetBy(dx: 0, dy: -1.2 * grid.sy), with: .color(sheetShadow))
                context.fill(hill, with: .color(color))
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Phosphor console: live CMD I/O log stream on Today interactions, completion celebration banner,
/// and a steady prompt fallback for static theme previews.
private struct TerminalStatusScene: View {
    let size: CGSize
    let time: TimeInterval
    let palette: ThemeArtworkPalette
    var terminalState: TerminalArtworkState? = nil
    var isAnimated: Bool = false

    @State private var typedCount: Int = 0
    @State private var typingTask: Task<Void, Never>?

    private var activeEntries: [TerminalConsoleEntry] {
        guard let state = terminalState else { return [] }
        if state.isCelebration {
            let latestNonCongrats = state.entries.last(where: { $0.tone != .congrats })
            let summary = TerminalConsoleEntry(
                id: latestNonCongrats?.id ?? UUID(),
                text: latestNonCongrats?.text ?? "[OK] done (\(state.completedCount)/\(state.completedCount))",
                tone: .ok
            )
            let congrats = TerminalConsoleEntry(
                id: UUID(),
                text: "* EXIT 0 // ALL DONE · CONGRATS!",
                tone: .congrats
            )
            return [
                TerminalConsoleEntry(text: "$ focus.summary --verify", tone: .cmd),
                summary,
                congrats
            ]
        }
        if state.entries.isEmpty {
            return [
                TerminalConsoleEntry(text: "> session.active", tone: .cmd),
                TerminalConsoleEntry(text: "> _ready", tone: .ok)
            ]
        }
        return Array(state.entries.suffix(3))
    }

    private var latestEntryId: UUID? {
        terminalState?.entries.last?.id
    }

    var body: some View {
        let grid = ArtworkGrid(size: size)
        let phosphor = Color(hex: "#33FF66")
        let bright = Color(hex: "#D6FFE1")
        let text = Color(hex: "#8CFFA8")
        let dim = Color(hex: "#699C7A")
        let amber = Color(hex: "#FFB000")
        let fontSize = max(9.5, min(11, 10.5 * grid.s))
        let cursorOn = (Int(time / 0.55) % 2) == 0
        let isCelebration = terminalState?.isCelebration == true
        let entries = activeEntries

        ZStack(alignment: .topLeading) {
            Color(hex: "#05100A")

            if let _ = terminalState {
                VStack(alignment: .leading, spacing: fontSize * 0.42) {
                    ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                        let isLast = index == entries.count - 1
                        let renderedText: String = {
                            guard isLast, isAnimated, typedCount > 0, typedCount < entry.text.count else {
                                return entry.text
                            }
                            return String(entry.text.prefix(typedCount))
                        }()

                        let lineColor: Color = {
                            if !isLast {
                                return index == 0 ? dim : text.opacity(0.82)
                            }
                            switch entry.tone {
                            case .cmd: return text
                            case .ok: return phosphor
                            case .congrats: return bright
                            case .warn: return amber
                            }
                        }()

                        HStack(spacing: 4) {
                            Text(verbatim: renderedText)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundColor(lineColor)
                                .fontWeight(entry.tone == .congrats ? .bold : .medium)

                            if isLast {
                                Rectangle()
                                    .fill(entry.tone == .congrats ? bright : phosphor)
                                    .frame(width: fontSize * 0.58, height: fontSize * 1.1)
                                    .opacity(cursorOn ? 1 : 0)
                            }
                        }
                    }
                }
                .font(.system(size: fontSize, weight: .medium, design: .monospaced))
                .padding(.horizontal, 12 * grid.s)
                .padding(.vertical, 10 * grid.s)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                if isCelebration {
                    let pulse = isAnimated ? (0.45 + 0.35 * sin(time * 2.8)) : 0.65
                    VStack {
                        HStack {
                            Spacer()
                            Text(verbatim: "[OK]")
                                .font(.system(size: max(8.5, fontSize - 1), weight: .bold, design: .monospaced))
                                .foregroundColor(phosphor.opacity(pulse))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .overlay(
                                    Rectangle()
                                        .stroke(phosphor.opacity(pulse * 0.8), lineWidth: 0.75)
                                )
                        }
                        Spacer()
                    }
                    .padding(8 * grid.s)
                }
            } else {
                VStack(alignment: .leading, spacing: fontSize * 0.75) {
                    Text(verbatim: "> session.active")
                        .foregroundColor(dim)
                    HStack(spacing: 4) {
                        Text(verbatim: "> _ready")
                        Rectangle()
                            .fill(phosphor)
                            .frame(width: fontSize * 0.62, height: fontSize * 1.15)
                            .opacity(cursorOn ? 1 : 0)
                    }
                }
                .font(.system(size: fontSize, weight: .medium, design: .monospaced))
                .foregroundColor(text)
                .padding(.horizontal, 12 * grid.s)
                .padding(.vertical, 12 * grid.s)
            }

            Canvas { context, canvas in
                var y: CGFloat = 0
                while y < canvas.height {
                    context.fill(Path(CGRect(x: 0, y: y, width: canvas.width, height: 1)), with: .color(phosphor.opacity(0.035)))
                    y += 3
                }
            }

            if isCelebration {
                Rectangle()
                    .strokeBorder(phosphor.opacity(0.45), lineWidth: 1)
            }
        }
        .frame(width: size.width, height: size.height)
        .onChange(of: latestEntryId) { _, _ in
            restartTypingAnimation()
        }
        .onDisappear {
            typingTask?.cancel()
            typingTask = nil
        }
    }

    private func restartTypingAnimation() {
        typingTask?.cancel()
        typingTask = nil
        guard isAnimated, let target = terminalState?.entries.last?.text else {
            typedCount = 0
            return
        }
        let total = target.count
        guard total > 1 else {
            typedCount = total
            return
        }
        typedCount = 1
        let stepNs: UInt64 = total > 24 ? 12_000_000 : 18_000_000
        typingTask = Task { @MainActor in
            for count in 2...total {
                try? await Task.sleep(nanoseconds: stepNs)
                guard !Task.isCancelled else { return }
                typedCount = count
            }
            typedCount = 0
        }
    }
}

/// Drafting sheet: a floor plan in hairlines, a door leaf swinging to its stop,
/// an architect's dimension rule and a title block. Flat ink, no elevation, one
/// construction-orange marker. It shows no numbers: the artwork has no access to
/// the day's real progress.
private struct DraftingStatusScene: View {
    let size: CGSize
    let time: TimeInterval
    let palette: ThemeArtworkPalette

    var body: some View {
        let grid = ArtworkGrid(size: size)
        let ink = palette.primary
        let soft = palette.primaryLight
        let marker = palette.accent
        let rule = palette.textSecondary
        let swing = CGFloat((sin(time * 0.45 - Double.pi / 2) + 1) / 2)
        let leafAngle = -CGFloat.pi / 2 - swing * CGFloat.pi / 2
        let labelSize = max(5, 6.5 * grid.s)

        ZStack(alignment: .topLeading) {
            Canvas { context, canvas in
                let grid = ArtworkGrid(size: canvas)
                let thin = max(0.6, 1 * grid.s)
                let wall = max(1.1, 1.5 * grid.s)

                context.fill(Path(grid.bounds), with: .color(palette.backgroundSecondary))

                // Sheet grid: 10-unit cells, a heavier rule every fifth.
                var minor = Path()
                for x in stride(from: CGFloat.zero, through: 260, by: 10) {
                    minor.addRect(grid.rect(x, 0, 0.5, 88))
                }
                for y in stride(from: CGFloat.zero, through: 88, by: 10) {
                    minor.addRect(grid.rect(0, y, 260, 0.5))
                }
                context.fill(minor, with: .color(soft.opacity(0.16)))

                var major = Path()
                for x in stride(from: CGFloat.zero, through: 260, by: 50) {
                    major.addRect(grid.rect(x, 0, 1, 88))
                }
                for y in stride(from: CGFloat.zero, through: 88, by: 50) {
                    major.addRect(grid.rect(0, y, 260, 1))
                }
                context.fill(major, with: .color(soft.opacity(0.3)))

                // Plan: an outer wall, a partition with a door opening, a window.
                var walls = Path()
                walls.addRect(grid.rect(22, 14, 96, 54))
                walls.move(to: grid.point(68, 14))
                walls.addLine(to: grid.point(68, 38))
                walls.move(to: grid.point(68, 52))
                walls.addLine(to: grid.point(68, 68))
                walls.move(to: grid.point(68, 44))
                walls.addLine(to: grid.point(118, 44))
                context.stroke(
                    walls,
                    with: .color(ink),
                    style: StrokeStyle(lineWidth: wall, lineCap: .square, lineJoin: .miter)
                )

                var window = Path()
                window.move(to: grid.point(34, 17.5))
                window.addLine(to: grid.point(58, 17.5))
                window.move(to: grid.point(34, 14))
                window.addLine(to: grid.point(34, 17.5))
                window.move(to: grid.point(58, 14))
                window.addLine(to: grid.point(58, 17.5))
                context.stroke(window, with: .color(soft), lineWidth: thin)

                // Door: the arc is the drawn geometry, the leaf sweeps to its stop.
                let hinge = grid.point(68, 52)
                let radius = 14 * grid.s
                var arc = Path()
                arc.addArc(
                    center: hinge,
                    radius: radius,
                    startAngle: .degrees(180),
                    endAngle: .degrees(270),
                    clockwise: false
                )
                context.stroke(arc, with: .color(soft.opacity(0.7)), lineWidth: thin)

                let tip = CGPoint(
                    x: hinge.x + cos(leafAngle) * radius,
                    y: hinge.y + sin(leafAngle) * radius
                )
                var leaf = Path()
                leaf.move(to: hinge)
                leaf.addLine(to: tip)
                context.stroke(leaf, with: .color(marker), style: StrokeStyle(lineWidth: wall, lineCap: .square))
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: tip.x - 1.6 * grid.s,
                        y: tip.y - 1.6 * grid.s,
                        width: 3.2 * grid.s,
                        height: 3.2 * grid.s
                    )),
                    with: .color(marker)
                )

                var centerMark = Path()
                centerMark.move(to: CGPoint(x: hinge.x - 3 * grid.s, y: hinge.y))
                centerMark.addLine(to: CGPoint(x: hinge.x + 3 * grid.s, y: hinge.y))
                centerMark.move(to: CGPoint(x: hinge.x, y: hinge.y - 3 * grid.s))
                centerMark.addLine(to: CGPoint(x: hinge.x, y: hinge.y + 3 * grid.s))
                context.stroke(centerMark, with: .color(rule.opacity(0.6)), lineWidth: thin)

                // Dimension rule with slash ticks under the plan.
                var dimension = Path()
                dimension.move(to: grid.point(22, 76))
                dimension.addLine(to: grid.point(118, 76))
                dimension.move(to: grid.point(22, 68))
                dimension.addLine(to: grid.point(22, 79))
                dimension.move(to: grid.point(118, 68))
                dimension.addLine(to: grid.point(118, 79))
                context.stroke(
                    dimension,
                    with: .color(rule.opacity(0.55)),
                    style: StrokeStyle(lineWidth: thin, lineCap: .square)
                )

                var ticks = Path()
                for x in [CGFloat(22), CGFloat(118)] {
                    ticks.move(to: grid.point(x - 2, 78))
                    ticks.addLine(to: grid.point(x + 2, 74))
                }
                context.stroke(
                    ticks,
                    with: .color(marker),
                    style: StrokeStyle(lineWidth: max(1, 1.4 * grid.s), lineCap: .square)
                )

                // Detail callout and title block.
                var leader = Path()
                leader.move(to: grid.point(187, 30))
                leader.addLine(to: grid.point(124, 30))
                leader.move(to: grid.point(124, 30))
                leader.addLine(to: grid.point(124, 34))
                context.stroke(
                    leader,
                    with: .color(rule.opacity(0.8)),
                    style: StrokeStyle(lineWidth: thin, lineCap: .square)
                )
                context.stroke(grid.circle(196, 30, radius: 9), with: .color(ink), lineWidth: thin)
                context.fill(grid.circle(124, 30, radius: 1.4), with: .color(marker))

                let callout = context.resolve(
                    Text(verbatim: "A")
                        .font(.system(size: max(6, 8 * grid.s), weight: .semibold, design: .monospaced))
                        .foregroundColor(ink)
                )
                context.draw(callout, at: grid.point(196, 30), anchor: .center)

                var block = Path()
                block.addRect(grid.rect(176, 62, 70, 20))
                block.move(to: grid.point(176, 72))
                block.addLine(to: grid.point(246, 72))
                block.move(to: grid.point(212, 72))
                block.addLine(to: grid.point(212, 82))
                context.stroke(block, with: .color(soft.opacity(0.85)), lineWidth: thin)
            }
            .frame(width: size.width, height: size.height)

            Text(verbatim: "WEEKYII")
                .tracking(1.4)
                .frame(width: 64 * grid.sx, alignment: .leading)
                .position(x: 211 * grid.sx, y: 67 * grid.sy)
            Text(verbatim: "PLAN 01")
                .frame(width: 32 * grid.sx, alignment: .leading)
                .position(x: 196 * grid.sx, y: 77 * grid.sy)
            Text(verbatim: "1:100")
                .frame(width: 32 * grid.sx, alignment: .leading)
                .position(x: 231 * grid.sx, y: 77 * grid.sy)
        }
        .font(.system(size: labelSize, weight: .medium, design: .monospaced))
        .foregroundColor(rule)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

private struct AmberWindowScene: View {
    let size: CGSize
    let time: TimeInterval

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let pulse = CGFloat((sin(time * 0.72) + 1) * 0.5)
        let flameSway = CGFloat(sin(time * 1.35)) * 3.4
        let windowX = size.width * 0.67
        let deskY = size.height * 0.70

        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(hex: "#21150D"), Color(hex: "#3A2412"), Color(hex: "#5A3516")]
                    : [Color(hex: "#F8D9A4"), Color(hex: "#E9A95C"), Color(hex: "#C9752D")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            UnevenRoundedRectangle(
                cornerRadii: .init(topLeading: 44, bottomLeading: 2, bottomTrailing: 2, topTrailing: 44),
                style: .continuous
            )
            .fill(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color(hex: "#D8953D").opacity(0.72), Color(hex: "#7C451B").opacity(0.45)]
                        : [Color(hex: "#FFF1C4"), Color(hex: "#E8B55F")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: size.width * 0.29, height: size.height * 0.76)
            .position(x: windowX, y: size.height * 0.43)

            Path { path in
                path.move(to: CGPoint(x: windowX, y: size.height * 0.08))
                path.addLine(to: CGPoint(x: windowX, y: size.height * 0.68))
                path.move(to: CGPoint(x: windowX - size.width * 0.14, y: size.height * 0.39))
                path.addLine(to: CGPoint(x: windowX + size.width * 0.14, y: size.height * 0.39))
            }
            .stroke(Color.white.opacity(colorScheme == .dark ? 0.15 : 0.30), lineWidth: 1)

            Rectangle()
                .fill(Color(hex: colorScheme == .dark ? "#17110D" : "#8A512A").opacity(colorScheme == .dark ? 0.92 : 0.62))
                .frame(height: size.height * 0.31)
                .position(x: size.width / 2, y: size.height * 0.89)

            Circle()
                .fill(Color(hex: "#FFBE62").opacity(0.12 + Double(pulse) * 0.16))
                .frame(width: 52 + pulse * 8, height: 52 + pulse * 8)
                .blur(radius: 9)
                .position(x: size.width * 0.34 + flameSway * 0.35, y: deskY - size.height * 0.27)

            Capsule()
                .fill(Color(hex: colorScheme == .dark ? "#F3B65E" : "#FFF0B2").opacity(0.72 + Double(pulse) * 0.24))
                .frame(width: 8, height: 15 + pulse * 5)
                .rotationEffect(.degrees(Double(flameSway) * 1.8))
                .position(x: size.width * 0.34 + flameSway, y: deskY - size.height * 0.27)

            Path { path in
                path.move(to: CGPoint(x: size.width * 0.27, y: deskY))
                path.addQuadCurve(
                    to: CGPoint(x: size.width * 0.41, y: deskY),
                    control: CGPoint(x: size.width * 0.34, y: deskY - size.height * 0.22)
                )
                path.move(to: CGPoint(x: size.width * 0.20, y: deskY + 2))
                path.addLine(to: CGPoint(x: size.width * 0.47, y: deskY + 2))
            }
            .stroke(Color(hex: colorScheme == .dark ? "#E1A353" : "#6E3A1E"), style: StrokeStyle(lineWidth: 2, lineCap: .round))

            RoundedRectangle(cornerRadius: 2)
                .fill(Color.white.opacity(colorScheme == .dark ? 0.16 : 0.54))
                .frame(width: size.width * 0.20, height: 3)
                .rotationEffect(.degrees(-3))
                .position(x: size.width * 0.52, y: deskY + 4)
        }
    }
}

private struct OceanSailScene: View {
    let size: CGSize
    let time: TimeInterval

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let horizonY = size.height * 0.52
        let sailX = size.width * 0.382
        let boatBob = CGFloat(sin(time * 0.92)) * 3.5
        let boatTilt = sin(time * 0.58) * 2.2

        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(hex: "#071A2B"), Color(hex: "#12344F"), Color(hex: "#245778")]
                    : [Color(hex: "#CDEEFF"), Color(hex: "#82C5E5"), Color(hex: "#4E96BF")],
                startPoint: .top,
                endPoint: .bottom
            )

            Rectangle()
                .fill(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color(hex: "#123B59"), Color(hex: "#061927")]
                            : [Color(hex: "#4A9EC4"), Color(hex: "#176C99")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: size.height * 0.51)
                .position(x: size.width / 2, y: size.height * 0.76)

            Canvas { context, canvas in
                for index in 0..<7 {
                    let progress = CGFloat(index) / 6
                    let y = horizonY + 6 + CGFloat(index) * max((canvas.height - horizonY - 8) / 7, 4)
                    let phase = time * 0.55 + Double(index) * 0.74
                    let drift = CGFloat(sin(phase)) * (5 + progress * 3)
                    var path = Path()
                    path.move(to: CGPoint(x: canvas.width * 0.06 + drift, y: y))
                    path.addQuadCurve(
                        to: CGPoint(x: canvas.width * 0.94 - drift, y: y),
                        control: CGPoint(x: canvas.width * 0.50, y: y + CGFloat(cos(phase)) * 4.2)
                    )
                    context.stroke(
                        path,
                        with: .color(Color.white.opacity(colorScheme == .dark ? 0.09 : 0.23 - Double(progress) * 0.08)),
                        style: StrokeStyle(lineWidth: max(0.6, 1.4 - progress * 0.5), lineCap: .round)
                    )
                }
            }

            Path { path in
                path.move(to: CGPoint(x: sailX, y: horizonY - 26))
                path.addLine(to: CGPoint(x: sailX, y: horizonY + 2))
                path.addLine(to: CGPoint(x: sailX - 19, y: horizonY + 1))
                path.closeSubpath()
            }
            .fill(Color.white.opacity(colorScheme == .dark ? 0.78 : 0.94))
            .offset(y: boatBob)
            .rotationEffect(.degrees(boatTilt), anchor: .bottom)

            Path { path in
                path.move(to: CGPoint(x: sailX - 23, y: horizonY + 3))
                path.addQuadCurve(
                    to: CGPoint(x: sailX + 17, y: horizonY + 3),
                    control: CGPoint(x: sailX - 3, y: horizonY + 11)
                )
            }
            .stroke(Color(hex: colorScheme == .dark ? "#B9DCEC" : "#174E70"), lineWidth: 2)
            .offset(y: boatBob)
            .rotationEffect(.degrees(boatTilt), anchor: .center)
        }
    }
}

private struct ForestPathScene: View {
    let size: CGSize
    let time: TimeInterval

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let mistOffset = CGFloat(sin(time * 0.24)) * 14
        let horizonY = size.height * 0.55

        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(hex: "#0E2017"), Color(hex: "#1D3B2A"), Color(hex: "#345B3E")]
                    : [Color(hex: "#D8F0DC"), Color(hex: "#9DC9A4"), Color(hex: "#5A9368")],
                startPoint: .top,
                endPoint: .bottom
            )

            ForestTreeLayer(size: size, baseline: horizonY + 8, tint: Color(hex: colorScheme == .dark ? "#274936" : "#4F8660"), scale: 0.72, offsetX: mistOffset * 0.75)
                .opacity(colorScheme == .dark ? 0.72 : 0.66)
            ForestTreeLayer(size: size, baseline: horizonY + 23, tint: Color(hex: colorScheme == .dark ? "#112A1D" : "#2F6544"), scale: 1.0, offsetX: -mistOffset * 0.28)

            Path { path in
                path.move(to: CGPoint(x: size.width * 0.44, y: horizonY + 3))
                path.addLine(to: CGPoint(x: size.width * 0.22, y: size.height + 8))
                path.addLine(to: CGPoint(x: size.width * 0.68, y: size.height + 8))
                path.addLine(to: CGPoint(x: size.width * 0.48, y: horizonY + 3))
                path.closeSubpath()
            }
            .fill(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color(hex: "#A0A67D").opacity(0.38), Color(hex: "#4D4B35").opacity(0.62)]
                        : [Color(hex: "#E5D7AA").opacity(0.76), Color(hex: "#A88A54").opacity(0.52)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            Capsule()
                .fill(Color.white.opacity(colorScheme == .dark ? 0.07 : 0.18))
                .frame(width: size.width * 0.72, height: 14)
                .blur(radius: 5)
                .offset(x: mistOffset, y: -4)
        }
    }
}

private struct ForestTreeLayer: View {
    let size: CGSize
    let baseline: CGFloat
    let tint: Color
    let scale: CGFloat
    let offsetX: CGFloat

    var body: some View {
        Canvas { context, canvas in
            let count = 15
            for index in 0..<count {
                let x = CGFloat(index) / CGFloat(count - 1) * canvas.width + offsetX
                let height = (22 + CGFloat((index * 13) % 25)) * scale
                var path = Path()
                path.move(to: CGPoint(x: x, y: baseline - height))
                path.addLine(to: CGPoint(x: x - height * 0.28, y: baseline))
                path.addLine(to: CGPoint(x: x + height * 0.28, y: baseline))
                path.closeSubpath()
                context.fill(path, with: .color(tint))
            }
        }
    }
}

private struct RoseGardenScene: View {
    let size: CGSize
    let time: TimeInterval

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let breeze = CGFloat(sin(time * 0.68)) * 7

        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(hex: "#28131E"), Color(hex: "#54243B"), Color(hex: "#7A3652")]
                    : [Color(hex: "#FFE1EA"), Color(hex: "#EFA5B9"), Color(hex: "#C96583")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, canvas in
                let centers = [
                    CGPoint(x: canvas.width * 0.72, y: canvas.height * 0.72),
                    CGPoint(x: canvas.width * 0.86, y: canvas.height * 0.64),
                    CGPoint(x: canvas.width * 0.58, y: canvas.height * 0.82)
                ]
                for (clusterIndex, center) in centers.enumerated() {
                    for petalIndex in 0..<5 {
                        let angle = Double(petalIndex) / 5 * Double.pi * 2 + Double(clusterIndex) * 0.22
                        let dx = CGFloat(cos(angle)) * 13
                        let dy = CGFloat(sin(angle)) * 8
                        let rect = CGRect(x: center.x + dx - 11, y: center.y + dy - 6, width: 22, height: 12)
                        context.fill(
                            Path(ellipseIn: rect),
                            with: .color(Color(hex: colorScheme == .dark ? "#C66A89" : "#F5CAD5").opacity(0.36 + Double(petalIndex) * 0.05))
                        )
                    }
                }

                var stem = Path()
                stem.move(to: CGPoint(x: canvas.width * 0.24, y: canvas.height))
                stem.addQuadCurve(
                    to: CGPoint(x: canvas.width * 0.36, y: canvas.height * 0.32),
                    control: CGPoint(x: canvas.width * 0.22, y: canvas.height * 0.56)
                )
                context.stroke(stem, with: .color(Color(hex: colorScheme == .dark ? "#8E6D78" : "#8F5368").opacity(0.7)), lineWidth: 2)

                for index in 0..<6 {
                    let progress = CGFloat(
                        (time * 0.12 + Double(index) * 0.19)
                            .truncatingRemainder(dividingBy: 1.0)
                    )
                    let baseX = canvas.width * (0.18 + CGFloat((index * 17) % 61) / 100)
                    let flutter = CGFloat(sin(time * 1.25 + Double(index) * 0.9)) * 11
                    let petal = CGRect(
                        x: baseX + flutter + progress * 16,
                        y: canvas.height * (0.08 + progress * 0.86),
                        width: 9,
                        height: 5
                    )
                    context.fill(
                        Path(ellipseIn: petal),
                        with: .color(Color(hex: colorScheme == .dark ? "#F0ADC1" : "#FFF0F4").opacity(0.58 + Double(index % 3) * 0.12))
                    )
                }
            }

            Capsule()
                .fill(Color(hex: colorScheme == .dark ? "#E2A6B9" : "#FFF2F5").opacity(0.72))
                .frame(width: 18, height: 9)
                .rotationEffect(.degrees(-24 + Double(breeze)))
                .position(x: size.width * 0.38 + breeze, y: size.height * 0.32 - breeze * 0.25)

            Rectangle()
                .fill(Color(hex: colorScheme == .dark ? "#170C12" : "#8E3F59").opacity(colorScheme == .dark ? 0.42 : 0.18))
                .frame(height: size.height * 0.18)
                .position(x: size.width / 2, y: size.height * 0.94)
        }
    }
}

private struct LavenderFieldScene: View {
    let size: CGSize
    let time: TimeInterval

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let horizonY = size.height * 0.48

        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(hex: "#171225"), Color(hex: "#39284F"), Color(hex: "#67457D")]
                    : [Color(hex: "#ECE2F7"), Color(hex: "#C7A8DB"), Color(hex: "#9871B1")],
                startPoint: .top,
                endPoint: .bottom
            )

            Circle()
                .fill(Color(hex: colorScheme == .dark ? "#E4DCF1" : "#FFF7DF").opacity(colorScheme == .dark ? 0.72 : 0.88))
                .frame(width: 28, height: 28)
                .position(x: size.width * 0.72, y: size.height * 0.25)

            Rectangle()
                .fill(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color(hex: "#4F3765"), Color(hex: "#20182D")]
                            : [Color(hex: "#9670AD"), Color(hex: "#5F4776")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: size.height * 0.54)
                .position(x: size.width / 2, y: size.height * 0.76)

            Canvas { context, canvas in
                let vanishing = CGPoint(x: canvas.width * 0.42, y: horizonY)
                for index in 0..<9 {
                    let bottomX = CGFloat(index) / 8 * canvas.width
                    let rowSway = CGFloat(sin(time * 0.82 + Double(index) * 0.48)) * 6
                    var row = Path()
                    row.move(to: vanishing)
                    row.addQuadCurve(
                        to: CGPoint(x: bottomX + rowSway, y: canvas.height + 2),
                        control: CGPoint(x: (vanishing.x + bottomX) * 0.5 + rowSway * 0.35, y: canvas.height * 0.73)
                    )
                    context.stroke(
                        row,
                        with: .color(Color(hex: colorScheme == .dark ? "#A786BF" : "#D8BCE9").opacity(0.38)),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                    )
                }
                for index in 0..<22 {
                    let x = CGFloat((index * 47) % 101) / 100 * canvas.width
                    let y = horizonY + CGFloat((index * 29) % 47) / 47 * (canvas.height - horizonY)
                    let flowerSway = CGFloat(sin(time * 0.82 + Double(index) * 0.31)) * 5
                    let rect = CGRect(x: x + flowerSway, y: y, width: 2.8, height: 7)
                    context.fill(Path(roundedRect: rect, cornerRadius: 1.2), with: .color(Color(hex: "#D8B6EA").opacity(0.56)))
                }
            }
        }
    }
}

private struct GraphiteRidgeScene: View {
    let size: CGSize
    let time: TimeInterval

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shift = CGFloat(sin(time * 0.34)) * 4
        let pulse = CGFloat((sin(time * 1.2) + 1) * 0.5)

        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(hex: "#101215"), Color(hex: "#252A30"), Color(hex: "#3C424A")]
                    : [Color(hex: "#F0F1F3"), Color(hex: "#CDD0D5"), Color(hex: "#A5AAB1")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, canvas in
                let ridgeY = canvas.height * 0.62
                var back = Path()
                back.move(to: CGPoint(x: -10, y: canvas.height))
                back.addLine(to: CGPoint(x: -10, y: ridgeY + 8))
                back.addLine(to: CGPoint(x: canvas.width * 0.22 + shift, y: ridgeY - 22))
                back.addLine(to: CGPoint(x: canvas.width * 0.43 + shift, y: ridgeY + 1))
                back.addLine(to: CGPoint(x: canvas.width * 0.67 + shift, y: ridgeY - 30))
                back.addLine(to: CGPoint(x: canvas.width + 10, y: ridgeY + 9))
                back.addLine(to: CGPoint(x: canvas.width + 10, y: canvas.height))
                back.closeSubpath()
                context.fill(back, with: .color(Color.black.opacity(colorScheme == .dark ? 0.50 : 0.22)))

                for index in 0..<18 {
                    let x = CGFloat(index) / 17 * canvas.width
                    var hatch = Path()
                    hatch.move(to: CGPoint(x: x, y: ridgeY + 3))
                    hatch.addLine(to: CGPoint(x: x + 22, y: canvas.height))
                    context.stroke(hatch, with: .color(Color.white.opacity(colorScheme == .dark ? 0.055 : 0.20)), lineWidth: 0.8)
                }

                var route = Path()
                route.move(to: CGPoint(x: canvas.width * 0.18, y: canvas.height + 2))
                route.addQuadCurve(
                    to: CGPoint(x: canvas.width * 0.382, y: ridgeY - 2),
                    control: CGPoint(x: canvas.width * 0.34, y: canvas.height * 0.77)
                )
                context.stroke(
                    route,
                    with: .color(Color(hex: colorScheme == .dark ? "#C0C6CD" : "#626A73").opacity(0.78)),
                    style: StrokeStyle(lineWidth: 1.7, lineCap: .round, dash: [6, 5], dashPhase: -CGFloat(time * 8))
                )
            }

            Circle()
                .fill(Color(hex: colorScheme == .dark ? "#E6AD72" : "#C87938"))
                .frame(width: 8 + pulse * 4, height: 8 + pulse * 4)
                .shadow(color: Color(hex: "#E6AD72").opacity(0.35 + Double(pulse) * 0.35), radius: 4 + pulse * 3)
                .position(x: size.width * 0.382 + shift, y: size.height * 0.59)
        }
    }
}

private struct MintGreenhouseScene: View {
    let size: CGSize
    let time: TimeInterval

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let sway = CGFloat(sin(time * 0.72)) * 5.5
        let dropletTravel = CGFloat((time * 0.32).truncatingRemainder(dividingBy: 1.0))
        let rippleProgress = max(0, (dropletTravel - 0.82) / 0.18)
        let rippleOpacity = rippleProgress > 0 ? 1 - rippleProgress : 0
        let glassX = size.width * 0.43

        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(hex: "#071D1A"), Color(hex: "#123A34"), Color(hex: "#2F7467")]
                    : [Color(hex: "#ECFFF9"), Color(hex: "#B8EBDD"), Color(hex: "#68BDAA")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // The arched conservatory window gives the scene a recognisable silhouette.
            Path { path in
                path.move(to: CGPoint(x: size.width * 0.08, y: size.height + 2))
                path.addLine(to: CGPoint(x: size.width * 0.08, y: size.height * 0.58))
                path.addQuadCurve(
                    to: CGPoint(x: size.width * 0.92, y: size.height * 0.58),
                    control: CGPoint(x: size.width * 0.50, y: -size.height * 0.30)
                )
                path.addLine(to: CGPoint(x: size.width * 0.92, y: size.height + 2))
            }
            .stroke(Color.white.opacity(colorScheme == .dark ? 0.18 : 0.48), lineWidth: 1.2)

            Path { path in
                path.move(to: CGPoint(x: size.width * 0.50, y: size.height * 0.08))
                path.addLine(to: CGPoint(x: size.width * 0.50, y: size.height))
                path.move(to: CGPoint(x: size.width * 0.16, y: size.height * 0.44))
                path.addLine(to: CGPoint(x: size.width * 0.84, y: size.height * 0.44))
            }
            .stroke(Color.white.opacity(colorScheme == .dark ? 0.08 : 0.26), lineWidth: 0.8)

            // A translucent drinking glass anchors the composition.
            UnevenRoundedRectangle(
                cornerRadii: .init(topLeading: 3, bottomLeading: 10, bottomTrailing: 10, topTrailing: 3),
                style: .continuous
            )
            .fill(Color.white.opacity(colorScheme == .dark ? 0.10 : 0.28))
            .overlay {
                UnevenRoundedRectangle(
                    cornerRadii: .init(topLeading: 3, bottomLeading: 10, bottomTrailing: 10, topTrailing: 3),
                    style: .continuous
                )
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.38 : 0.72), lineWidth: 1)
            }
            .frame(width: 52, height: 47)
            .position(x: glassX, y: size.height * 0.76)

            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(hex: colorScheme == .dark ? "#4DB69C" : "#77CEB8").opacity(0.30))
                .frame(width: 45, height: 21)
                .position(x: glassX, y: size.height * 0.83)

            Path { path in
                path.move(to: CGPoint(x: glassX, y: size.height * 0.72))
                path.addQuadCurve(
                    to: CGPoint(x: glassX + sway, y: size.height * 0.22),
                    control: CGPoint(x: glassX - 9, y: size.height * 0.48)
                )
                path.move(to: CGPoint(x: glassX - 5, y: size.height * 0.63))
                path.addQuadCurve(
                    to: CGPoint(x: glassX - 31 + sway, y: size.height * 0.40),
                    control: CGPoint(x: glassX - 18, y: size.height * 0.52)
                )
                path.move(to: CGPoint(x: glassX - 2, y: size.height * 0.52))
                path.addQuadCurve(
                    to: CGPoint(x: glassX + 32 + sway, y: size.height * 0.34),
                    control: CGPoint(x: glassX + 17, y: size.height * 0.45)
                )
            }
            .stroke(Color(hex: colorScheme == .dark ? "#87D8C1" : "#237E69"), style: StrokeStyle(lineWidth: 2, lineCap: .round))

            mintLeaf(width: 35, height: 17, rotation: -25, colorScheme: colorScheme)
                .position(x: glassX - 29 + sway, y: size.height * 0.39)
            mintLeaf(width: 39, height: 18, rotation: 22, colorScheme: colorScheme)
                .position(x: glassX + 31 + sway, y: size.height * 0.33)
            mintLeaf(width: 31, height: 15, rotation: -8, colorScheme: colorScheme)
                .position(x: glassX + sway, y: size.height * 0.23)

            Circle()
                .fill(Color.white.opacity(colorScheme == .dark ? 0.82 : 0.94))
                .frame(width: 7, height: 9)
                .overlay(Circle().stroke(Color(hex: "#A7F3DE").opacity(0.70), lineWidth: 0.8))
                .position(
                    x: glassX + 42,
                    y: size.height * 0.24 + dropletTravel * size.height * 0.58
                )

            Ellipse()
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.28 : 0.52), lineWidth: 1)
                .frame(width: 24 + rippleProgress * 22, height: 5 + rippleProgress * 5)
                .position(x: glassX + 3, y: size.height * 0.82)
                .opacity(Double(rippleOpacity))
        }
    }

    private func mintLeaf(width: CGFloat, height: CGFloat, rotation: Double, colorScheme: ColorScheme) -> some View {
        Capsule()
            .fill(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color(hex: "#A1E8D2"), Color(hex: "#38957E")]
                        : [Color(hex: "#C9F7E9"), Color(hex: "#2D9B7F")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 0.7))
            .frame(width: width, height: height)
            .rotationEffect(.degrees(rotation))
    }
}

private struct MidnightAuroraScene: View {
    let size: CGSize
    let time: TimeInterval

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let drift = CGFloat(sin(time * 0.28)) * 14
        let horizonY = size.height * 0.68

        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(hex: "#030812"), Color(hex: "#0B1A35"), Color(hex: "#16345B")]
                    : [Color(hex: "#DCE8FF"), Color(hex: "#9DB9E8"), Color(hex: "#557BB5")],
                startPoint: .top,
                endPoint: .bottom
            )

            Canvas { context, canvas in
                for index in 0..<11 {
                    let x = CGFloat((index * 37) % 101) / 100 * canvas.width
                    let y = CGFloat((index * 19) % 47) / 47 * canvas.height * 0.52
                    let radius: CGFloat = index % 3 == 0 ? 1.4 : 0.8
                    let twinkle = 0.34 + (sin(time * 1.3 + Double(index) * 0.8) + 1) * 0.20
                    context.fill(
                        Path(ellipseIn: CGRect(x: x, y: y, width: radius, height: radius)),
                        with: .color(Color.white.opacity(colorScheme == .dark ? twinkle : twinkle * 0.72))
                    )
                }

                for band in 0..<3 {
                    let y = canvas.height * (0.24 + CGFloat(band) * 0.10)
                    let wave = CGFloat(sin(time * 0.64 + Double(band) * 0.9)) * 10
                    var path = Path()
                    path.move(to: CGPoint(x: -20 + drift * CGFloat(band + 1) * 0.35, y: y))
                    path.addCurve(
                        to: CGPoint(x: canvas.width + 20 + drift, y: y + 5 - wave * 0.25),
                        control1: CGPoint(x: canvas.width * 0.28, y: y - 14 - CGFloat(band) * 2 + wave),
                        control2: CGPoint(x: canvas.width * 0.70, y: y + 18 - wave)
                    )
                    let tint = band == 1 ? Color(hex: "#7AA8DE") : Color(hex: "#74BFAE")
                    let glow = (sin(time * 0.74 + Double(band)) + 1) * 0.05
                    context.stroke(
                        path,
                        with: .color(tint.opacity((colorScheme == .dark ? 0.28 : 0.21) + glow)),
                        style: StrokeStyle(lineWidth: 9 - CGFloat(band) * 1.6, lineCap: .round)
                    )
                }
            }
            .blur(radius: 0.8)

            Circle()
                .fill(Color(hex: colorScheme == .dark ? "#E6EEFF" : "#FFF9E7").opacity(0.84))
                .frame(width: 24, height: 24)
                .position(x: size.width * 0.72, y: size.height * 0.25)

            Path { path in
                path.move(to: CGPoint(x: -10, y: size.height + 4))
                path.addLine(to: CGPoint(x: -10, y: horizonY + 4))
                path.addLine(to: CGPoint(x: size.width * 0.24, y: horizonY - 14))
                path.addLine(to: CGPoint(x: size.width * 0.43, y: horizonY + 2))
                path.addLine(to: CGPoint(x: size.width * 0.68, y: horizonY - 18))
                path.addLine(to: CGPoint(x: size.width + 10, y: horizonY + 6))
                path.addLine(to: CGPoint(x: size.width + 10, y: size.height + 4))
                path.closeSubpath()
            }
            .fill(Color(hex: colorScheme == .dark ? "#050B14" : "#36527C").opacity(colorScheme == .dark ? 0.90 : 0.62))

            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(colorScheme == .dark ? 0.08 : 0.18), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: size.height * 0.28)
                .position(x: size.width / 2, y: size.height * 0.88)
        }
    }
}

// Existing Sunset composition, moved out of TodayView without changing its visual language.
private struct SunsetStatusIllustration: View {
    let renderingMode: ThemeStatusArtworkRenderingMode

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var drift = false

    private var shouldAnimate: Bool {
        renderingMode == .animated && !reduceMotion
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let sunX = size.width * 0.382
            let sunY = size.height * 0.31 + (drift ? 3.2 : -3.2)
            let horizonY = size.height * 0.58

            ZStack {
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color(hex: "#3E201E"), Color(hex: "#562922"), Color(hex: "#6A2F27")]
                        : [Color(hex: "#F8D0BA"), Color(hex: "#F19F79"), Color(hex: "#E0715D")],
                    startPoint: .top,
                    endPoint: .bottom
                )

                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: colorScheme == .dark ? "#1D2937" : "#8FB2CA"),
                                Color(hex: colorScheme == .dark ? "#111C2A" : "#5E88A6")
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: size.height * 0.42)
                    .offset(y: horizonY)

                Rectangle()
                    .fill(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.24))
                    .frame(height: 1.0)
                    .position(x: size.width * 0.5, y: horizonY)

                UnevenRoundedRectangle(cornerRadii: .init(topLeading: 20, bottomLeading: 2, bottomTrailing: 0, topTrailing: 0))
                    .fill(Color.black.opacity(colorScheme == .dark ? 0.34 : 0.16))
                    .frame(width: size.width * 0.34, height: size.height * 0.22)
                    .position(x: size.width * 0.84, y: horizonY - 2)
                    .overlay(alignment: .topLeading) {
                        Rectangle()
                            .fill(Color.white.opacity(colorScheme == .dark ? 0.06 : 0.12))
                            .frame(width: size.width * 0.20, height: 1)
                            .offset(x: -10, y: 0)
                    }

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: colorScheme == .dark ? "#F46A5F" : "#EE5A4E"),
                                Color(hex: colorScheme == .dark ? "#D8473F" : "#C63B35")
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                    .overlay(
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.26), Color.clear],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                            .scaleEffect(0.68)
                            .offset(y: -8)
                    )
                    .frame(width: 52, height: 52)
                    .position(x: sunX, y: sunY)

                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: "#F36A5D").opacity(colorScheme == .dark ? 0.46 : 0.54),
                                Color(hex: "#D64A42").opacity(colorScheme == .dark ? 0.34 : 0.42),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 64, height: size.height * 0.52)
                    .scaleEffect(x: 1.05, y: 1.0, anchor: .top)
                    .position(x: sunX + 12, y: size.height * 0.77)

                stylizedRipples(size: size, horizonY: horizonY, sunX: sunX)
            }
            .onAppear {
                guard shouldAnimate else { return }
                withAnimation(.easeInOut(duration: 4.8).repeatForever(autoreverses: true)) {
                    drift = true
                }
            }
        }
    }

    @ViewBuilder
    private func stylizedRipples(size: CGSize, horizonY: CGFloat, sunX: CGFloat) -> some View {
        if shouldAnimate {
            TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { timeline in
                rippleCanvas(time: timeline.date.timeIntervalSinceReferenceDate, horizonY: horizonY, sunX: sunX)
            }
        } else {
            rippleCanvas(time: 0, horizonY: horizonY, sunX: sunX)
        }
    }

    private func rippleCanvas(time: TimeInterval, horizonY: CGFloat, sunX: CGFloat) -> some View {
        Canvas { context, canvasSize in
                let t = time
                let bandCount = 8
                let verticalStep = max((canvasSize.height - horizonY) / CGFloat(bandCount + 1), 6.0)

                for index in 0..<bandCount {
                    let progress = CGFloat(index) / CGFloat(max(bandCount - 1, 1))
                    let y = horizonY + CGFloat(index + 1) * verticalStep + CGFloat(index % 2 == 0 ? -1.5 : 0.8)
                    let width = canvasSize.width * (0.14 + progress * 0.44)
                    let wobble = CGFloat(sin(t * 0.68 + Double(index) * 0.95)) * 4.8
                    let centerX = sunX + 10 + wobble + CGFloat(index) * 0.7
                    let height = max(0.9, 1.8 - progress * 0.9)
                    let alpha = max(0.07, 0.34 - Double(progress) * 0.20)
                    let rect = CGRect(x: centerX - width / 2, y: y, width: width, height: height)
                    let path = Path(roundedRect: rect, cornerRadius: height)
                    context.fill(path, with: .color(Color(hex: "#FFD2AE").opacity(alpha)))
                    context.stroke(path, with: .color(Color.white.opacity(alpha * 0.42)), lineWidth: 0.45)
                }
        }
        .blendMode(.screen)
    }
}

/// 午睡橘猫: a flat sunny room. A window with the sun (night: a crescent moon
/// and stars), a beam of light falling across the floor onto a cushion, and a
/// curled ginger cat asleep on it with a few floating "z". The cat breathes and
/// the z drift up. Drawn in a 318 × 104 design space, scaled to fill the frame.
private struct CatStatusIllustration: View {
    let renderingMode: ThemeStatusArtworkRenderingMode

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var shouldAnimate: Bool {
        renderingMode == .animated && !reduceMotion
    }

    @ViewBuilder
    var body: some View {
        if shouldAnimate {
            TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { timeline in
                scene(time: timeline.date.timeIntervalSinceReferenceDate)
            }
        } else {
            scene(time: 0)
        }
    }

    private struct Colors {
        let wallTop, wallBottom, floor, skyTop, skyBottom, windowFrame, sill, beam: Color
        let cushion, cushionShade, cushionStitch: Color
        let furTop, furBottom, cream, stripe, innerEar, blush, nose, face, snore: Color
        let pot, leaf, yarn: Color

        init(dark: Bool) {
            wallTop = Color(hex: dark ? "#2A211B" : "#FBE9D7")
            wallBottom = Color(hex: dark ? "#221B16" : "#F6DCC4")
            floor = Color(hex: dark ? "#1C1612" : "#EED0B4")
            skyTop = Color(hex: dark ? "#1A253D" : "#C9E3EE")
            skyBottom = Color(hex: dark ? "#2B3A56" : "#EDF6F4")
            windowFrame = Color(hex: dark ? "#685042" : "#FFFDF9")
            sill = Color(hex: dark ? "#543F33" : "#F3E4D5")
            beam = Color(hex: dark ? "#F7E7C6" : "#FFF7E8")
            cushion = Color(hex: dark ? "#7A534B" : "#EBB7A4")
            cushionShade = Color(hex: dark ? "#51352E" : "#D99882")
            cushionStitch = Color(hex: dark ? "#A87C72" : "#FFF4EC")
            furTop = Color(hex: dark ? "#E8965A" : "#F7B072")
            furBottom = Color(hex: dark ? "#C9703B" : "#E68446")
            cream = Color(hex: dark ? "#EEDAC4" : "#FFF5E8")
            stripe = Color(hex: dark ? "#9C4E22" : "#C4622B")
            innerEar = Color(hex: dark ? "#C87D78" : "#F6ACA6")
            blush = Color(hex: dark ? "#E87F7A" : "#F48A84")
            nose = Color(hex: dark ? "#D9756E" : "#E37B74")
            face = Color(hex: "#3E2216")
            snore = Color(hex: dark ? "#D1BFB0" : "#A68E7B")
            pot = Color(hex: dark ? "#8A543E" : "#D28666")
            leaf = Color(hex: dark ? "#699C79" : "#78B288")
            yarn = Color(hex: dark ? "#C99A7E" : "#F2C6A6")
        }
    }

    private func scene(time: TimeInterval) -> some View {
        let dark = colorScheme == .dark
        let colors = Colors(dark: dark)
        let breath = 1 + 0.032 * CGFloat(sin(time * 1.25))
        let tailSway = CGFloat(sin(time * 1.5)) * 2.4
        return Canvas { context, size in
            // Aspect fill: the room always covers the frame, centred.
            let scale = max(size.width / 318, size.height / 104)
            context.translateBy(x: (size.width - 318 * scale) / 2, y: (size.height - 104 * scale) / 2)
            context.scaleBy(x: scale, y: scale)

            // 1. Wall, baseboard & floor
            let wall = Path(CGRect(x: -40, y: -20, width: 398, height: 104))
            context.fill(wall, with: .linearGradient(
                Gradient(colors: [colors.wallTop, colors.wallBottom]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: 84)
            ))
            context.fill(Path(CGRect(x: -40, y: 84, width: 398, height: 40)), with: .color(colors.floor))
            context.fill(Path(CGRect(x: -40, y: 83, width: 398, height: 1.5)), with: .color(colors.cushionShade.opacity(0.28)))

            // 2. Window & sill
            let window = CGRect(x: 196, y: 9, width: 96, height: 55)
            let frame = Path(roundedRect: window.insetBy(dx: -4, dy: -4), cornerRadius: 10)
            context.fill(frame, with: .color(colors.windowFrame))
            let pane = Path(roundedRect: window, cornerRadius: 7)
            context.fill(pane, with: .linearGradient(
                Gradient(colors: [colors.skyTop, colors.skyBottom]),
                startPoint: CGPoint(x: 0, y: window.minY), endPoint: CGPoint(x: 0, y: window.maxY)
            ))
            var sky = context
            sky.clip(to: pane)
            if dark {
                sky.drawLayer { layer in
                    layer.fill(Path(ellipseIn: CGRect(x: 254, y: 17, width: 18, height: 18)), with: .color(Color(hex: "#F7E7C6")))
                    layer.blendMode = .destinationOut
                    layer.fill(Path(ellipseIn: CGRect(x: 260, y: 13, width: 17, height: 17)), with: .color(.black))
                }
                for (x, y, r) in [(210.0, 21.0, 1.1), (226.0, 45.0, 0.8), (244.0, 15.0, 0.9), (280.0, 48.0, 1.0), (235.0, 29.0, 0.7)] {
                    let twinkle = 0.6 + 0.4 * sin(time * 1.3 + x)
                    sky.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(Color(hex: "#F7E7C6").opacity(twinkle))
                    )
                }
            } else {
                // Warm sun with soft halo
                let sunC = CGPoint(x: 264, y: 27)
                sky.fill(
                    Path(ellipseIn: CGRect(x: sunC.x - 18, y: sunC.y - 18, width: 36, height: 36)),
                    with: .radialGradient(Gradient(colors: [Color(hex: "#FFE3A3").opacity(0.65), .clear]), center: sunC, startRadius: 4, endRadius: 18)
                )
                sky.fill(Path(ellipseIn: CGRect(x: sunC.x - 10, y: sunC.y - 10, width: 20, height: 20)), with: .color(Color(hex: "#FFE39A")))
                // Plump storybook cloud
                let cloud = Color.white.opacity(0.90)
                sky.fill(Path(roundedRect: CGRect(x: 206, y: 42, width: 30, height: 8), cornerRadius: 4), with: .color(cloud))
                sky.fill(Path(ellipseIn: CGRect(x: 211, y: 37, width: 12, height: 10)), with: .color(cloud))
                sky.fill(Path(ellipseIn: CGRect(x: 221, y: 39, width: 10, height: 9)), with: .color(cloud))
            }
            // Mullions & cozy sill
            var mullions = Path()
            mullions.move(to: CGPoint(x: window.midX, y: window.minY))
            mullions.addLine(to: CGPoint(x: window.midX, y: window.maxY))
            mullions.move(to: CGPoint(x: window.minX, y: window.midY))
            mullions.addLine(to: CGPoint(x: window.maxX, y: window.midY))
            context.stroke(mullions, with: .color(colors.windowFrame), lineWidth: 3)
            context.fill(Path(roundedRect: CGRect(x: 188, y: 66, width: 112, height: 4.5), cornerRadius: 2.2), with: .color(colors.sill))

            // 3. Sunbeam & floating golden dust motes
            var beam = Path()
            beam.move(to: CGPoint(x: 196, y: 70))
            beam.addLine(to: CGPoint(x: 292, y: 70))
            beam.addLine(to: CGPoint(x: 230, y: 104))
            beam.addLine(to: CGPoint(x: 98, y: 104))
            beam.closeSubpath()
            context.fill(beam, with: .linearGradient(
                Gradient(colors: [colors.beam.opacity(dark ? 0.11 : 0.72), colors.beam.opacity(0)]),
                startPoint: CGPoint(x: 244, y: 70), endPoint: CGPoint(x: 164, y: 104)
            ))
            for (mx, my, phaseOff) in [(214.0, 76.0, 0.0), (242.0, 82.0, 1.4), (192.0, 84.0, 2.7), (260.0, 75.0, 0.8)] {
                let dy = CGFloat(sin(time * 0.9 + phaseOff)) * 2.2
                let alpha = (dark ? 0.25 : 0.65) * (0.55 + 0.45 * sin(time * 1.1 + phaseOff))
                context.fill(
                    Path(ellipseIn: CGRect(x: mx - 1.2, y: my + dy - 1.2, width: 2.4, height: 2.4)),
                    with: .color(colors.beam.opacity(alpha))
                )
            }

            // 4. Minimal cozy accent: one small warm yarn ball on the left floor
            context.fill(Path(ellipseIn: CGRect(x: 48, y: 84, width: 16, height: 5)), with: .color(Color.black.opacity(dark ? 0.16 : 0.05)))
            context.fill(Path(ellipseIn: CGRect(x: 49, y: 74, width: 13, height: 13)), with: .color(colors.yarn))
            var yarnLines = Path()
            yarnLines.move(to: CGPoint(x: 51, y: 77.5)); yarnLines.addQuadCurve(to: CGPoint(x: 59.5, y: 83.5), control: CGPoint(x: 56.5, y: 77.5))
            yarnLines.move(to: CGPoint(x: 58.5, y: 86)); yarnLines.addCurve(to: CGPoint(x: 74, y: 87.5), control1: CGPoint(x: 64, y: 89.5), control2: CGPoint(x: 69, y: 85))
            context.stroke(yarnLines, with: .color(colors.cushionShade.opacity(0.55)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

            // 5. Plush rounded cushion
            context.fill(Path(ellipseIn: CGRect(x: 93, y: 83, width: 126, height: 18)), with: .color(Color.black.opacity(dark ? 0.24 : 0.07)))
            context.fill(Path(ellipseIn: CGRect(x: 95, y: 76, width: 122, height: 22)), with: .color(colors.cushionShade))
            context.fill(Path(ellipseIn: CGRect(x: 99, y: 73, width: 114, height: 18)), with: .color(colors.cushion))

            // 6. Chubby minimalist ginger cat (breathing gently from the cushion up)
            var cat = context
            cat.translateBy(x: 0, y: 82)
            cat.scaleBy(x: 1, y: breath)
            cat.translateBy(x: 0, y: -82)

            // Soft sunlit chubby loaf body
            let bodyRect = CGRect(x: 120, y: 52, width: 80, height: 32)
            cat.fill(
                Path(ellipseIn: bodyRect),
                with: .linearGradient(
                    Gradient(colors: [colors.furTop, colors.furBottom]),
                    startPoint: CGPoint(x: 150, y: 51),
                    endPoint: CGPoint(x: 150, y: 84)
                )
            )

            // Three clean soft curved tabby stripes on the back
            var stripes = Path()
            for x in [154.0, 166.0, 178.0] {
                stripes.move(to: CGPoint(x: x - 2.5, y: 54.5))
                stripes.addQuadCurve(to: CGPoint(x: x + 1, y: 63), control: CGPoint(x: x + 2.2, y: 57))
            }
            cat.stroke(stripes, with: .color(colors.stripe.opacity(0.75)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))

            // Smooth fluffy tail curving gently around the front with a soft cream tip
            var tail = Path()
            tail.move(to: CGPoint(x: 193, y: 71))
            tail.addCurve(
                to: CGPoint(x: 150, y: 84 + tailSway * 0.2),
                control1: CGPoint(x: 205, y: 83),
                control2: CGPoint(x: 177, y: 88)
            )
            tail.addCurve(
                to: CGPoint(x: 141, y: 83 + tailSway * 0.45),
                control1: CGPoint(x: 146, y: 84 + tailSway * 0.3),
                control2: CGPoint(x: 143, y: 83.5 + tailSway * 0.4)
            )
            cat.stroke(tail, with: .color(colors.furBottom), style: StrokeStyle(lineWidth: 7.2, lineCap: .round))
            var tailTip = Path()
            tailTip.move(to: CGPoint(x: 145.5, y: 83.6 + tailSway * 0.35))
            tailTip.addLine(to: CGPoint(x: 141, y: 83 + tailSway * 0.45))
            cat.stroke(tailTip, with: .color(colors.cream), style: StrokeStyle(lineWidth: 7.2, lineCap: .round))

            // Rounded cute ears with tiny soft pink inner ears
            var outerEars = Path()
            outerEars.move(to: CGPoint(x: 112, y: 61))
            outerEars.addQuadCurve(to: CGPoint(x: 114.5, y: 45.5), control: CGPoint(x: 110.5, y: 51))
            outerEars.addQuadCurve(to: CGPoint(x: 124.5, y: 54), control: CGPoint(x: 120.5, y: 46.5))
            outerEars.closeSubpath()
            outerEars.move(to: CGPoint(x: 130.5, y: 54))
            outerEars.addQuadCurve(to: CGPoint(x: 140.5, y: 45.5), control: CGPoint(x: 134.5, y: 46.5))
            outerEars.addQuadCurve(to: CGPoint(x: 143, y: 61), control: CGPoint(x: 144.5, y: 51))
            outerEars.closeSubpath()
            cat.fill(outerEars, with: .color(colors.furTop))

            var innerEars = Path()
            innerEars.move(to: CGPoint(x: 114.5, y: 57))
            innerEars.addLine(to: CGPoint(x: 116, y: 49.5))
            innerEars.addLine(to: CGPoint(x: 121.5, y: 54.5))
            innerEars.closeSubpath()
            innerEars.move(to: CGPoint(x: 133.5, y: 54.5))
            innerEars.addLine(to: CGPoint(x: 139, y: 49.5))
            innerEars.addLine(to: CGPoint(x: 140.5, y: 57))
            innerEars.closeSubpath()
            cat.fill(innerEars, with: .color(colors.innerEar.opacity(0.65)))

            // Chubby round head — clean, warm, zero facial clutter
            let headRect = CGRect(x: 109, y: 52, width: 37, height: 29)
            cat.fill(
                Path(ellipseIn: headRect),
                with: .linearGradient(
                    Gradient(colors: [colors.furTop, colors.furBottom]),
                    startPoint: CGPoint(x: 127, y: 51),
                    endPoint: CGPoint(x: 127, y: 81)
                )
            )

            // Soft rosy cheeks
            cat.fill(Path(ellipseIn: CGRect(x: 113, y: 67.5, width: 6, height: 3.6)), with: .color(colors.blush.opacity(0.42)))
            cat.fill(Path(ellipseIn: CGRect(x: 136, y: 67.5, width: 6, height: 3.6)), with: .color(colors.blush.opacity(0.42)))

            // Cute minimal sleeping eyes (u u) & tiny round nose
            var eyes = Path()
            eyes.move(to: CGPoint(x: 116, y: 65.5))
            eyes.addQuadCurve(to: CGPoint(x: 123, y: 65.5), control: CGPoint(x: 119.5, y: 68.8))
            eyes.move(to: CGPoint(x: 132, y: 65.5))
            eyes.addQuadCurve(to: CGPoint(x: 139, y: 65.5), control: CGPoint(x: 135.5, y: 68.8))
            cat.stroke(eyes, with: .color(colors.face), style: StrokeStyle(lineWidth: 1.55, lineCap: .round))
            cat.fill(Path(ellipseIn: CGRect(x: 125.8, y: 69.2, width: 3.4, height: 2.4)), with: .color(colors.face))

            // 7. Floating z z z, drifting up and fading out in turn
            for index in 0..<3 {
                let phase = (time * 0.35 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                let rise = CGFloat(phase) * 10
                let alpha = time == 0 ? 0.85 - Double(index) * 0.2 : sin(phase * .pi)
                let x = 101 - CGFloat(index) * 8.5
                let y = 41 - CGFloat(index) * 8.5 - rise
                context.draw(
                    Text(verbatim: "z")
                        .font(.system(size: 11 - CGFloat(index) * 1.5, weight: .heavy, design: .rounded))
                        .foregroundColor(colors.snore.opacity(alpha)),
                    at: CGPoint(x: x, y: y)
                )
            }
        }
    }
}

// A no-green Middle-earth impression built around weathered gold, volcanic rock and embers.
private struct LotrStatusIllustration: View {
    let renderingMode: ThemeStatusArtworkRenderingMode

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var shouldAnimate: Bool {
        renderingMode == .animated && !reduceMotion
    }

    @ViewBuilder
    var body: some View {
        if shouldAnimate {
            TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { timeline in
                GeometryReader { proxy in
                    scene(size: proxy.size, time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        } else {
            GeometryReader { proxy in
                scene(size: proxy.size, time: 0)
            }
        }
    }

    private func scene(size: CGSize, time: TimeInterval) -> some View {
        let glint = CGFloat((sin(time * 0.65) + 1) * 0.5)
        let ringX = size.width * 0.32
        let ringY = size.height * 0.48

        return ZStack {
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color(hex: "#090909"), Color(hex: "#231512"), Color(hex: "#4B1E15")]
                            : [Color(hex: "#EBDDBF"), Color(hex: "#C9A47A"), Color(hex: "#7A4A30")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    Circle()
                        .fill(Color(hex: "#D94A2E").opacity(colorScheme == .dark ? 0.24 : 0.18))
                        .frame(width: 78, height: 78)
                        .blur(radius: 12)
                        .position(x: size.width * 0.76, y: size.height * 0.48)

                    // A distant volcanic ridge replaces the previous anonymous mountain line.
                    Path { path in
                        path.move(to: CGPoint(x: size.width * 0.43, y: size.height + 4))
                        path.addLine(to: CGPoint(x: size.width * 0.59, y: size.height * 0.64))
                        path.addLine(to: CGPoint(x: size.width * 0.68, y: size.height * 0.46))
                        path.addLine(to: CGPoint(x: size.width * 0.73, y: size.height * 0.35))
                        path.addLine(to: CGPoint(x: size.width * 0.79, y: size.height * 0.47))
                        path.addLine(to: CGPoint(x: size.width * 0.92, y: size.height * 0.69))
                        path.addLine(to: CGPoint(x: size.width + 8, y: size.height + 4))
                        path.closeSubpath()
                    }
                    .fill(Color(hex: colorScheme == .dark ? "#08090A" : "#3F332B").opacity(0.94))

                    Path { path in
                        path.move(to: CGPoint(x: size.width * 0.75, y: size.height * 0.42))
                        path.addCurve(
                            to: CGPoint(x: size.width * 0.82, y: size.height),
                            control1: CGPoint(x: size.width * 0.73, y: size.height * 0.60),
                            control2: CGPoint(x: size.width * 0.86, y: size.height * 0.74)
                        )
                    }
                    .stroke(
                        LinearGradient(colors: [Color(hex: "#FFD27A"), Color(hex: "#FF8A3D"), Color(hex: "#B52B1D")], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                    )
                    .shadow(color: Color(hex: "#FF8A3D").opacity(0.7), radius: 4)

                    // Molten crater glow on the summit.
                    Ellipse()
                        .fill(Color(hex: "#FFB14E").opacity(colorScheme == .dark ? 0.55 : 0.45))
                        .frame(width: 16, height: 6)
                        .blur(radius: 3)
                        .position(x: size.width * 0.73, y: size.height * 0.37)

                    // Warm halo behind the ring.
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: "#F0C46A").opacity(colorScheme == .dark ? 0.34 : 0.24), .clear],
                                center: .center,
                                startRadius: 2,
                                endRadius: 52
                            )
                        )
                        .frame(width: 104, height: 104)
                        .opacity(0.75 + Double(glint) * 0.25)
                        .position(x: ringX, y: ringY)

                    WeatheredRingView(glint: glint, colorScheme: colorScheme)
                        .position(x: ringX, y: ringY)

                    // Near hills in front of the ring's lower edge.
                    Path { path in
                        path.move(to: CGPoint(x: -4, y: size.height + 4))
                        path.addLine(to: CGPoint(x: -4, y: size.height * 0.86))
                        path.addQuadCurve(
                            to: CGPoint(x: size.width * 0.3, y: size.height * 0.88),
                            control: CGPoint(x: size.width * 0.14, y: size.height * 0.76)
                        )
                        path.addQuadCurve(
                            to: CGPoint(x: size.width * 0.62, y: size.height * 0.9),
                            control: CGPoint(x: size.width * 0.46, y: size.height * 0.98)
                        )
                        path.addLine(to: CGPoint(x: size.width * 0.62, y: size.height + 4))
                        path.closeSubpath()
                    }
                    .fill(Color(hex: colorScheme == .dark ? "#050506" : "#30271F").opacity(0.9))

                    Canvas { context, canvas in
                        for index in 0..<14 {
                            let phase = time * 0.42 + Double(index) * 0.73
                            let x = canvas.width * (0.5 + CGFloat((index * 11) % 43) / 100)
                            let rise = CGFloat((phase.truncatingRemainder(dividingBy: 1.0))) * canvas.height * 0.58
                            let y = canvas.height * 0.96 - rise
                            let side: CGFloat = index.isMultiple(of: 3) ? 2.4 : 1.8
                            let ember = Path(ellipseIn: CGRect(x: x, y: y, width: side, height: side))
                            context.fill(ember, with: .color(Color(hex: index.isMultiple(of: 2) ? "#FFB14E" : "#D84C2F").opacity(0.58)))
                        }
                    }
                }
    }
}

private struct WeatheredRingView: View {
    let glint: CGFloat
    let colorScheme: ColorScheme

    var body: some View {
        ZStack {
            Ellipse()
                .stroke(Color(hex: "#4D2B10").opacity(0.92), lineWidth: 12)
                .offset(y: 2.5)

            Ellipse()
                .stroke(
                    AngularGradient(
                        colors: [
                            Color(hex: "#6F4217"),
                            Color(hex: "#C88A35"),
                            Color(hex: "#FFE6A0"),
                            Color(hex: "#9A5F20"),
                            Color(hex: "#E6B85A"),
                            Color(hex: "#5F3512")
                        ],
                        center: .center
                    ),
                    lineWidth: 8
                )

            Ellipse()
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.28 : 0.18), lineWidth: 1)
                .padding(3)

            // Faint fire-letter inscription along the band.
            Ellipse()
                .stroke(
                    Color(hex: "#FF9A3D").opacity(0.35 + Double(glint) * 0.35),
                    style: StrokeStyle(lineWidth: 1.1, lineCap: .round, dash: [2.2, 2.6])
                )
                .padding(1)
                .shadow(color: Color(hex: "#FF8A3D").opacity(0.8), radius: 2)

            Group {
                Capsule().frame(width: 7, height: 1.2).rotationEffect(.degrees(16)).position(x: 18, y: 13)
                Capsule().frame(width: 6, height: 1.2).rotationEffect(.degrees(-10)).position(x: 29, y: 9)
                Capsule().frame(width: 8, height: 1.2).rotationEffect(.degrees(8)).position(x: 42, y: 10)
                Capsule().frame(width: 6, height: 1.2).rotationEffect(.degrees(-18)).position(x: 50, y: 16)
            }
            .foregroundStyle(Color(hex: "#5B3312").opacity(0.68))

            Capsule()
                .fill(Color.white.opacity(colorScheme == .dark ? 0.82 : 0.64))
                .frame(width: 13, height: 2.6)
                .rotationEffect(.degrees(-12 + Double(glint) * 20))
                .position(
                    x: 15 + glint * 34,
                    y: 14 - CGFloat(sin(Double(glint) * .pi)) * 5
                )
        }
        .frame(width: 66, height: 44)
        .rotationEffect(.degrees(-10))
        .shadow(color: Color.black.opacity(0.32), radius: 2, x: 0, y: 3)
        .shadow(color: Color(hex: "#E6A348").opacity(colorScheme == .dark ? 0.38 : 0.20), radius: 6)
    }
}

// MARK: - 星轨 (Astrolabe) Observatory Status Illustration

private struct AstrolabeStatusIllustration: View {
    let renderingMode: ThemeStatusArtworkRenderingMode

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shouldAnimate: Bool {
        renderingMode == .animated && !reduceMotion
    }

    var body: some View {
        if shouldAnimate {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
                scene(time: timeline.date.timeIntervalSinceReferenceDate)
            }
        } else {
            scene(time: 4.2)
        }
    }

    private func scene(time: TimeInterval) -> some View {
        Canvas { context, canvas in
            let grid = ArtworkGrid(size: canvas)
            drawSkyAndRulers(context: &context, canvas: canvas, grid: grid)
            drawArmillarySphere(context: &context, grid: grid, time: time)
            drawConstellationAndLunarPhases(context: &context, grid: grid, time: time)
        }
    }

    private func drawSkyAndRulers(context: inout GraphicsContext, canvas: CGSize, grid: ArtworkGrid) {
        let s = grid.s
        let skyGradient = Gradient(colors: [
            Color(hex: "#162B52"),
            Color(hex: "#0D1B36"),
            Color(hex: "#081022")
        ])
        context.fill(
            Path(grid.bounds),
            with: .linearGradient(
                skyGradient,
                startPoint: .zero,
                endPoint: CGPoint(x: canvas.width, y: canvas.height)
            )
        )

        let brass = Color(hex: "#E5B968")
        let faintLine = Color(hex: "#5877A8").opacity(0.32)

        for step in 0...30 {
            let x = CGFloat(10 + step * 8)
            let px = x * grid.sx
            let major = step % 4 == 0
            let tickH: CGFloat = (major ? 4.2 : 2.2) * s
            var topTick = Path()
            topTick.move(to: CGPoint(x: px, y: 0))
            topTick.addLine(to: CGPoint(x: px, y: tickH))
            context.stroke(topTick, with: .color(brass.opacity(major ? 0.50 : 0.24)), lineWidth: 0.75)

            var bottomTick = Path()
            bottomTick.move(to: CGPoint(x: px, y: canvas.height))
            bottomTick.addLine(to: CGPoint(x: px, y: canvas.height - tickH))
            context.stroke(bottomTick, with: .color(brass.opacity(major ? 0.50 : 0.24)), lineWidth: 0.75)
        }

        var eclipticArc = Path()
        eclipticArc.move(to: grid.point(0, 70))
        eclipticArc.addQuadCurve(to: grid.point(260, 22), control: grid.point(135, 34))
        context.stroke(
            eclipticArc,
            with: .color(faintLine),
            style: StrokeStyle(lineWidth: 0.9 * s, dash: [3.5 * s, 4.5 * s])
        )
    }

    private func drawArmillarySphere(context: inout GraphicsContext, grid: ArtworkGrid, time: TimeInterval) {
        let s = grid.s
        let brass = Color(hex: "#E5B968")
        let brassBright = Color(hex: "#F6DA9C")
        let starSilver = Color(hex: "#DCE7FA")

        let hub = grid.point(66, 44)
        let outerR: CGFloat = 29 * s
        let midR: CGFloat = 20 * s
        let innerR: CGFloat = 11 * s
        let orbitAngle = CGFloat(time * 0.38)

        let glowRect = CGRect(x: hub.x - outerR * 1.25, y: hub.y - outerR * 1.25, width: outerR * 2.5, height: outerR * 2.5)
        context.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(
                Gradient(colors: [brass.opacity(0.22), .clear]),
                center: hub,
                startRadius: 2,
                endRadius: outerR * 1.25
            )
        )

        context.stroke(
            Path(ellipseIn: CGRect(x: hub.x - outerR, y: hub.y - outerR, width: outerR * 2, height: outerR * 2)),
            with: .color(brass.opacity(0.88)),
            lineWidth: 1.4 * s
        )
        context.stroke(
            Path(ellipseIn: CGRect(x: hub.x - midR, y: hub.y - midR, width: midR * 2, height: midR * 2)),
            with: .color(brass.opacity(0.45)),
            lineWidth: 0.85 * s
        )

        for i in 0..<24 {
            let a = CGFloat(i) * (.pi / 12) + orbitAngle * 0.25
            let r1: CGFloat = i.isMultiple(of: 6) ? (outerR - 4.2 * s) : (outerR - 2.4 * s)
            var tick = Path()
            tick.move(to: CGPoint(x: hub.x + cos(a) * r1, y: hub.y + sin(a) * r1))
            tick.addLine(to: CGPoint(x: hub.x + cos(a) * outerR, y: hub.y + sin(a) * outerR))
            context.stroke(tick, with: .color(brass.opacity(i.isMultiple(of: 6) ? 0.9 : 0.45)), lineWidth: 0.8 * s)
        }

        let tilt = CGFloat(-0.38 + sin(time * 0.45) * 0.06)
        let bandRect = CGRect(x: -outerR * 0.94, y: -outerR * 0.38, width: outerR * 1.88, height: outerR * 0.76)
        let tiltedBand = Path(ellipseIn: bandRect)
            .applying(CGAffineTransform(rotationAngle: tilt).concatenating(CGAffineTransform(translationX: hub.x, y: hub.y)))
        context.stroke(tiltedBand, with: .color(brassBright.opacity(0.82)), lineWidth: 1.25 * s)

        context.stroke(
            Path(ellipseIn: CGRect(x: hub.x - innerR, y: hub.y - innerR, width: innerR * 2, height: innerR * 2)),
            with: .color(starSilver.opacity(0.55)),
            lineWidth: 0.9 * s
        )

        let axisAngle: CGFloat = tilt + .pi / 2
        let axisSpan: CGFloat = outerR + 3 * s
        var axis = Path()
        axis.move(to: CGPoint(x: hub.x - cos(axisAngle) * axisSpan, y: hub.y - sin(axisAngle) * axisSpan))
        axis.addLine(to: CGPoint(x: hub.x + cos(axisAngle) * axisSpan, y: hub.y + sin(axisAngle) * axisSpan))
        context.stroke(axis, with: .color(brass.opacity(0.55)), lineWidth: 0.85 * s)

        let sunR: CGFloat = 4.2 * s
        context.fill(Path(ellipseIn: CGRect(x: hub.x - sunR, y: hub.y - sunR, width: sunR * 2, height: sunR * 2)), with: .color(brassBright))

        let planetPt = CGPoint(x: hub.x + cos(orbitAngle) * midR, y: hub.y + sin(orbitAngle) * midR)
        let planetR: CGFloat = 2.6 * s
        context.fill(Path(ellipseIn: CGRect(x: planetPt.x - planetR, y: planetPt.y - planetR, width: planetR * 2, height: planetR * 2)), with: .color(brassBright))

        let moonAngle: CGFloat = -orbitAngle * 1.6 + 1.1
        let moonPt = CGPoint(x: hub.x + cos(moonAngle) * innerR, y: hub.y + sin(moonAngle) * innerR)
        let moonR: CGFloat = 1.9 * s
        context.fill(Path(ellipseIn: CGRect(x: moonPt.x - moonR, y: moonPt.y - moonR, width: moonR * 2, height: moonR * 2)), with: .color(starSilver))
    }

    private func drawConstellationAndLunarPhases(context: inout GraphicsContext, grid: ArtworkGrid, time: TimeInterval) {
        let s = grid.s
        let brass = Color(hex: "#E5B968")
        let brassBright = Color(hex: "#F6DA9C")
        let starSilver = Color(hex: "#DCE7FA")

        let constellationPts: [CGPoint] = [
            grid.point(132, 24),
            grid.point(162, 16),
            grid.point(194, 26),
            grid.point(228, 17)
        ]
        var constLine = Path()
        for (idx, pt) in constellationPts.enumerated() {
            if idx == 0 { constLine.move(to: pt) } else { constLine.addLine(to: pt) }
        }
        context.stroke(constLine, with: .color(starSilver.opacity(0.36)), lineWidth: 0.85 * s)

        for (idx, pt) in constellationPts.enumerated() {
            let pulse: CGFloat = 0.75 + 0.25 * CGFloat(sin(time * 1.8 + Double(idx) * 1.3))
            let baseSize: CGFloat = idx == 2 ? 3.8 : 2.6
            let sr: CGFloat = baseSize * s * pulse
            var star = Path()
            for k in 0..<8 {
                let a = CGFloat(k) * (.pi / 4) - .pi / 2
                let r: CGFloat = k.isMultiple(of: 2) ? sr : (sr * 0.34)
                let p = CGPoint(x: pt.x + cos(a) * r, y: pt.y + sin(a) * r)
                if k == 0 { star.move(to: p) } else { star.addLine(to: p) }
            }
            star.closeSubpath()
            context.fill(star, with: .color(idx == 2 ? brassBright : starSilver))
        }

        let moonXs: [CGFloat] = [136, 160, 184, 208, 232]
        let moonYs: [CGFloat] = [62, 57, 54, 57, 62]
        let phaseR: CGFloat = 5.4 * s
        for idx in 0..<5 {
            let center = grid.point(moonXs[idx], moonYs[idx])
            let disc = Path(ellipseIn: CGRect(x: center.x - phaseR, y: center.y - phaseR, width: phaseR * 2, height: phaseR * 2))
            context.stroke(disc, with: .color(brass.opacity(0.65)), lineWidth: 0.9 * s)

            switch idx {
            case 0:
                context.fill(disc, with: .color(Color(hex: "#0D1B36")))
            case 1:
                context.drawLayer { layer in
                    layer.fill(disc, with: .color(brassBright.opacity(0.90)))
                    var sub = layer
                    sub.blendMode = .destinationOut
                    sub.fill(
                        Path(ellipseIn: CGRect(x: center.x - phaseR * 1.35, y: center.y - phaseR, width: phaseR * 2, height: phaseR * 2)),
                        with: .color(.black)
                    )
                }
            case 2:
                var half = Path()
                half.addArc(center: center, radius: phaseR, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                half.closeSubpath()
                context.fill(half, with: .color(brassBright.opacity(0.92)))
            case 3:
                context.fill(disc, with: .color(brassBright.opacity(0.90)))
                var darkSlice = Path()
                darkSlice.addArc(center: center, radius: phaseR, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
                darkSlice.addQuadCurve(to: CGPoint(x: center.x, y: center.y + phaseR), control: CGPoint(x: center.x - phaseR * 0.35, y: center.y))
                context.fill(darkSlice, with: .color(Color(hex: "#0D1B36").opacity(0.75)))
            default:
                context.fill(disc, with: .color(brassBright))
            }
        }
    }
}

// MARK: - Celadon Status Illustration (Museum-Grade Song Yuhuchun Vase, Plum Twig, Shanshui & Kintsugi Gold)

private struct CeladonStatusIllustration: View {
    let renderingMode: ThemeStatusArtworkRenderingMode
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.weekyiiReduceMotion) private var reduceMotion

    var body: some View {
        let animate = renderingMode == .animated && !reduceMotion
        if animate {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                canvas(time: timeline.date.timeIntervalSinceReferenceDate)
            }
        } else {
            canvas(time: 0)
        }
    }

    private func canvas(time: TimeInterval) -> some View {
        let isDark = colorScheme == .dark
        let breathe = sin(time * 0.7) * 0.5 + 0.5
        let sway = CGFloat(sin(time * 0.55)) * 1.4
        let glintT = CGFloat((time * 0.20).truncatingRemainder(dividingBy: 1.0))

        return Canvas { context, size in
            let grid = ArtworkGrid(size: size)
            let s = grid.s
            let waterY = size.height * 0.68

            // 1. Saturated Song Ru-ware porcelain backdrop (rich teal-jade glow in Light, deep kiln obsidian-jade in Dark)
            let skyColors: [Color] = isDark
                ? [Color(hex: "#071518"), Color(hex: "#102C31"), Color(hex: "#1C454B")]
                : [Color(hex: "#8BC1B8"), Color(hex: "#BCE0D7"), Color(hex: "#E5F2EE")]
            context.fill(
                Path(grid.bounds),
                with: .linearGradient(
                    Gradient(colors: skyColors),
                    startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: waterY)
                )
            )

            // Subtle upper porcelain ice-crackle glaze filigree (蝉翼开片)
            let crackleColor = isDark ? Color(hex: "#4C878B").opacity(0.32) : Color(hex: "#3E716D").opacity(0.24)
            var skyCrackle = Path()
            let crackSegments: [(CGPoint, CGPoint)] = [
                (grid.point(212, 0), grid.point(224, 16)),
                (grid.point(224, 16), grid.point(205, 29)),
                (grid.point(224, 16), grid.point(244, 14)),
                (grid.point(244, 14), grid.point(260, 26)),
                (grid.point(12, 0), grid.point(24, 14)),
                (grid.point(24, 14), grid.point(4, 28))
            ]
            for (a, b) in crackSegments {
                skyCrackle.move(to: a)
                skyCrackle.addLine(to: b)
            }
            context.stroke(skyCrackle, with: .color(crackleColor), lineWidth: 0.7 * s)

            // 2. Moon / Sun Halo Orb in upper-right sky
            let moonCenter = grid.point(206, 25)
            let moonR: CGFloat = 11.5 * s
            let orbHalo = isDark ? Color(hex: "#DFB36B") : Color(hex: "#FFF9E4")
            context.fill(
                Path(ellipseIn: CGRect(
                    x: moonCenter.x - moonR * 2.5,
                    y: moonCenter.y - moonR * 2.5,
                    width: moonR * 5.0,
                    height: moonR * 5.0
                )),
                with: .radialGradient(
                    Gradient(colors: [orbHalo.opacity(isDark ? 0.30 + breathe * 0.10 : 0.85), .clear]),
                    center: moonCenter,
                    startRadius: moonR * 0.3,
                    endRadius: moonR * 2.5
                )
            )
            if isDark {
                context.fill(
                    Path(ellipseIn: CGRect(x: moonCenter.x - moonR, y: moonCenter.y - moonR, width: moonR * 2, height: moonR * 2)),
                    with: .color(Color(hex: "#F5D99E"))
                )
                let cutC = CGPoint(x: moonCenter.x - moonR * 0.42, y: moonCenter.y - moonR * 0.16)
                context.fill(
                    Path(ellipseIn: CGRect(x: cutC.x - moonR * 0.88, y: cutC.y - moonR * 0.88, width: moonR * 1.76, height: moonR * 1.76)),
                    with: .color(Color(hex: "#0D2429"))
                )
            } else {
                let orbRect = CGRect(x: moonCenter.x - moonR, y: moonCenter.y - moonR, width: moonR * 2, height: moonR * 2)
                context.fill(Path(ellipseIn: orbRect), with: .color(Color(hex: "#FFFDF6")))
                context.stroke(Path(ellipseIn: orbRect), with: .color(Color(hex: "#CFA04E").opacity(0.60)), lineWidth: 0.9 * s)
            }

            // 3. Layered Song ink-wash mountains across right & center-back
            drawMountainLayer(
                in: &context,
                grid: grid,
                baseY: waterY,
                peaks: [(0, 56), (92, 46), (138, 25), (168, 42), (196, 34), (226, 22), (246, 38), (260, 44)],
                topColor: isDark ? Color(hex: "#234F54") : Color(hex: "#5D928D"),
                bottomColor: isDark ? Color(hex: "#10282C").opacity(0.4) : Color(hex: "#C5E2DA").opacity(0.35)
            )
            drawMountainLayer(
                in: &context,
                grid: grid,
                baseY: waterY,
                peaks: [(0, 62), (108, 56), (154, 41), (186, 54), (218, 46), (244, 34), (260, 48)],
                topColor: isDark ? Color(hex: "#123035") : Color(hex: "#295C5F"),
                bottomColor: isDark ? Color(hex: "#081719") : Color(hex: "#588D88").opacity(0.75)
            )

            // 4. Mirror Water + Golden Horizon Reflection
            let waterRect = CGRect(x: 0, y: waterY, width: size.width, height: size.height - waterY)
            context.fill(
                Path(waterRect),
                with: .linearGradient(
                    Gradient(colors: isDark
                        ? [Color(hex: "#0F272B"), Color(hex: "#061114")]
                        : [Color(hex: "#86B8B0").opacity(0.78), Color(hex: "#CDE5DD")]),
                    startPoint: CGPoint(x: 0, y: waterY),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )

            let shimmer = isDark ? Color(hex: "#DFB36B") : Color(hex: "#FFFDF7")
            for idx in 0..<4 {
                let ry = waterY + (size.height - waterY) * (0.20 + CGFloat(idx) * 0.22)
                let halfW = (moonR * (1.45 - CGFloat(idx) * 0.24)) + CGFloat(sin(time * 0.6)) * 2.0 * s
                let bar = Path(roundedRect: CGRect(x: moonCenter.x - halfW, y: ry, width: halfW * 2, height: 1.5 * s), cornerRadius: 0.75 * s)
                context.fill(bar, with: .color(shimmer.opacity(isDark ? (0.55 - Double(idx) * 0.11) : (0.76 - Double(idx) * 0.15))))
            }

            // 5. Left Hero Still Life: Scholar's Rosewood Plinth (几案) + Sculpted Celadon Vase + Gnarled Plum Twig
            // Warm dark zitan wood plinth grounding the left-third composition
            let plinthRect = CGRect(
                x: 18 * grid.sx,
                y: 74 * grid.sy,
                width: 66 * grid.sx,
                height: 7 * grid.sy
            )
            context.fill(
                Path(roundedRect: plinthRect, cornerRadius: 2 * s),
                with: .linearGradient(
                    Gradient(colors: isDark
                        ? [Color(hex: "#38251C"), Color(hex: "#1E120D")]
                        : [Color(hex: "#4C3328"), Color(hex: "#2B1B14")]),
                    startPoint: CGPoint(x: plinthRect.minX, y: plinthRect.minY),
                    endPoint: CGPoint(x: plinthRect.minX, y: plinthRect.maxY)
                )
            )
            context.stroke(
                Path(roundedRect: plinthRect, cornerRadius: 2 * s),
                with: .color(Color(hex: "#DFB36B").opacity(isDark ? 0.50 : 0.42)),
                lineWidth: 0.75 * s
            )

            // Plum blossom twig curving gracefully out of the vase mouth (drawn behind lip highlight)
            var twig = Path()
            let mouthCenter = grid.point(51, 27)
            twig.move(to: CGPoint(x: mouthCenter.x - 1 * s, y: mouthCenter.y + 4 * s))
            twig.addQuadCurve(
                to: grid.point(76 + sway * 0.4, 17),
                control: grid.point(60, 15)
            )
            twig.addQuadCurve(
                to: grid.point(104 + sway, 22),
                control: grid.point(92, 13)
            )
            twig.move(to: grid.point(76 + sway * 0.4, 17))
            twig.addQuadCurve(
                to: grid.point(92 + sway * 0.7, 9),
                control: grid.point(82, 10)
            )
            context.stroke(
                twig,
                with: .color(isDark ? Color(hex: "#1A2524") : Color(hex: "#2C2824")),
                style: StrokeStyle(lineWidth: 2.0 * s, lineCap: .round, lineJoin: .round)
            )

            // Crisp cinnabar & pale porcelain plum blossoms (宋画点梅)
            let blossoms: [(CGPoint, CGFloat, Bool)] = [
                (grid.point(78 + sway * 0.4, 16), 3.6 * s, true),
                (grid.point(93 + sway * 0.7, 10), 4.0 * s, false),
                (grid.point(105 + sway, 22), 3.4 * s, true),
                (grid.point(65 + sway * 0.2, 19), 2.8 * s, false),
                (grid.point(88 + sway * 0.6, 20), 2.6 * s, true)
            ]
            for (center, radius, deepRed) in blossoms {
                let petalColor = deepRed
                    ? Color(hex: isDark ? "#DE6B5E" : "#C44538")
                    : Color(hex: isDark ? "#F0ABA2" : "#E67E73")
                for pIdx in 0..<5 {
                    let a = CGFloat(pIdx) * (.pi * 2 / 5) - .pi / 2
                    let px = center.x + cos(a) * radius * 0.58
                    let py = center.y + sin(a) * radius * 0.58
                    let pr = radius * 0.48
                    context.fill(
                        Path(ellipseIn: CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2)),
                        with: .color(petalColor)
                    )
                }
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - radius * 0.26, y: center.y - radius * 0.26, width: radius * 0.52, height: radius * 0.52)),
                    with: .color(Color(hex: "#F6D98F"))
                )
            }

            // Sculpted Song Yuhuchun Porcelain Vase Silhouette (玉壶春瓶)
            var vase = Path()
            let vBaseY = 74 * grid.sy
            let vTopY = 26 * grid.sy
            let vMidX = 51 * grid.sx
            vase.move(to: CGPoint(x: vMidX - 7.5 * grid.sx, y: vTopY))
            vase.addLine(to: CGPoint(x: vMidX + 7.5 * grid.sx, y: vTopY))
            vase.addCurve(
                to: CGPoint(x: vMidX + 16.5 * grid.sx, y: 54 * grid.sy),
                control1: CGPoint(x: vMidX + 4.5 * grid.sx, y: 36 * grid.sy),
                control2: CGPoint(x: vMidX + 17.5 * grid.sx, y: 42 * grid.sy)
            )
            vase.addCurve(
                to: CGPoint(x: vMidX + 9.5 * grid.sx, y: vBaseY),
                control1: CGPoint(x: vMidX + 15.5 * grid.sx, y: 65 * grid.sy),
                control2: CGPoint(x: vMidX + 11 * grid.sx, y: 71 * grid.sy)
            )
            vase.addLine(to: CGPoint(x: vMidX - 9.5 * grid.sx, y: vBaseY))
            vase.addCurve(
                to: CGPoint(x: vMidX - 16.5 * grid.sx, y: 54 * grid.sy),
                control1: CGPoint(x: vMidX - 11 * grid.sx, y: 71 * grid.sy),
                control2: CGPoint(x: vMidX - 15.5 * grid.sx, y: 65 * grid.sy)
            )
            vase.addCurve(
                to: CGPoint(x: vMidX - 7.5 * grid.sx, y: vTopY),
                control1: CGPoint(x: vMidX - 17.5 * grid.sx, y: 42 * grid.sy),
                control2: CGPoint(x: vMidX - 4.5 * grid.sx, y: 36 * grid.sy)
            )
            vase.closeSubpath()

            // Volumetric porcelain glaze shading across vase width
            context.fill(
                vase,
                with: .linearGradient(
                    Gradient(colors: isDark
                        ? [Color(hex: "#6BB8B1"), Color(hex: "#276468"), Color(hex: "#0F2C30")]
                        : [Color(hex: "#DCEEE8"), Color(hex: "#589A97"), Color(hex: "#19484C")]),
                    startPoint: CGPoint(x: vMidX - 15 * grid.sx, y: 42 * grid.sy),
                    endPoint: CGPoint(x: vMidX + 16 * grid.sx, y: 66 * grid.sy)
                )
            )

            // Clip inner glaze specular highlight, crackle, and golden Kintsugi vein inside the vase body
            var vaseInner = context
            vaseInner.clip(to: vase)

            // Vertical wet porcelain glaze reflection streak
            var sheenBand = Path()
            sheenBand.move(to: CGPoint(x: vMidX - 5 * grid.sx, y: vTopY + 3 * s))
            sheenBand.addCurve(
                to: CGPoint(x: vMidX - 6 * grid.sx, y: vBaseY - 4 * s),
                control1: CGPoint(x: vMidX - 11 * grid.sx, y: 48 * grid.sy),
                control2: CGPoint(x: vMidX - 10 * grid.sx, y: 64 * grid.sy)
            )
            vaseInner.stroke(
                sheenBand,
                with: .color(Color.white.opacity(isDark ? 0.28 : 0.55)),
                style: StrokeStyle(lineWidth: 2.4 * s, lineCap: .round)
            )

            // Subtle porcelain ice-crackle & glowing Kintsugi gold seam across the vase belly!
            let kPts: [CGPoint] = [
                CGPoint(x: vMidX + 11 * grid.sx, y: 44 * grid.sy),
                CGPoint(x: vMidX + 3 * grid.sx, y: 52 * grid.sy),
                CGPoint(x: vMidX - 3 * grid.sx, y: 56 * grid.sy),
                CGPoint(x: vMidX + 2 * grid.sx, y: 67 * grid.sy),
                CGPoint(x: vMidX - 5 * grid.sx, y: 74 * grid.sy)
            ]
            var kSeam = Path()
            kSeam.move(to: kPts[0])
            for pt in kPts.dropFirst() { kSeam.addLine(to: pt) }
            kSeam.move(to: kPts[1])
            kSeam.addLine(to: CGPoint(x: vMidX + 12 * grid.sx, y: 58 * grid.sy))

            let kGold = Color(hex: "#F2CE7E")
            vaseInner.stroke(
                kSeam,
                with: .color(kGold.opacity(0.32)),
                style: StrokeStyle(lineWidth: 2.8 * s, lineCap: .round, lineJoin: .round)
            )
            vaseInner.stroke(
                kSeam,
                with: .color(kGold.opacity(0.75 + breathe * 0.20)),
                style: StrokeStyle(lineWidth: 1.05 * s, lineCap: .round, lineJoin: .round)
            )

            // Travelling golden glint bead along the vase's Kintsugi seam
            let segIdx = min(Int(glintT * CGFloat(kPts.count - 1)), kPts.count - 2)
            let localT = glintT * CGFloat(kPts.count - 1) - CGFloat(segIdx)
            let gx = kPts[segIdx].x + (kPts[segIdx + 1].x - kPts[segIdx].x) * localT
            let gy = kPts[segIdx].y + (kPts[segIdx + 1].y - kPts[segIdx].y) * localT
            vaseInner.fill(
                Path(ellipseIn: CGRect(x: gx - 4 * s, y: gy - 4 * s, width: 8 * s, height: 8 * s)),
                with: .radialGradient(
                    Gradient(colors: [Color(hex: "#FFF9E2"), .clear]),
                    center: CGPoint(x: gx, y: gy),
                    startRadius: 0.4 * s,
                    endRadius: 4 * s
                )
            )

            // Porcelain rim outline
            context.stroke(
                vase,
                with: .color((isDark ? Color(hex: "#DFB36B") : Color(hex: "#18464A")).opacity(isDark ? 0.58 : 0.48)),
                lineWidth: 0.85 * s
            )

            // 6. Signature Cinnabar Potter's Seal (朱红窑印) in lower-right
            let sealSide = 14.5 * s
            let sealRect = CGRect(
                x: size.width - sealSide - 10 * s,
                y: size.height - sealSide - 8 * s,
                width: sealSide,
                height: sealSide
            )
            let sealColor = Color(hex: isDark ? "#D26255" : "#B83E30")
            context.fill(Path(roundedRect: sealRect, cornerRadius: 2.5 * s), with: .color(sealColor.opacity(0.92)))
            context.stroke(
                Path(roundedRect: sealRect.insetBy(dx: 2.0 * s, dy: 2.0 * s), cornerRadius: 1.2 * s),
                with: .color(Color(hex: "#FBF4E9").opacity(0.85)),
                lineWidth: 0.75 * s
            )
            let sealGlyph = Text("汝")
                .font(.system(size: 8.5 * s, weight: .bold, design: .serif))
                .foregroundColor(Color(hex: "#FBF4E9"))
            context.draw(sealGlyph, at: CGPoint(x: sealRect.midX, y: sealRect.midY))
        }
    }

    private func drawMountainLayer(
        in context: inout GraphicsContext,
        grid: ArtworkGrid,
        baseY: CGFloat,
        peaks: [(CGFloat, CGFloat)],
        topColor: Color,
        bottomColor: Color
    ) {
        guard let first = peaks.first else { return }
        var path = Path()
        path.move(to: CGPoint(x: first.0 * grid.sx, y: baseY))
        path.addLine(to: grid.point(first.0, first.1))
        for i in 1..<peaks.count {
            let prev = peaks[i - 1]
            let curr = peaks[i]
            let mid = grid.point((prev.0 + curr.0) * 0.5, (prev.1 + curr.1) * 0.5)
            path.addQuadCurve(to: mid, control: grid.point(prev.0, prev.1))
            if i == peaks.count - 1 {
                path.addLine(to: grid.point(curr.0, curr.1))
            }
        }
        path.addLine(to: CGPoint(x: 260 * grid.sx, y: baseY))
        path.closeSubpath()
        context.fill(
            path,
            with: .linearGradient(
                Gradient(colors: [topColor, bottomColor]),
                startPoint: CGPoint(x: 0, y: 20 * grid.sy),
                endPoint: CGPoint(x: 0, y: baseY)
            )
        )
    }
}

#if DEBUG
private struct ThemeStatusArtworkGallery: View {
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                ForEach(WeekTheme.allCases.filter(\.isSelectable)) { theme in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(theme.displayName)
                            .font(.headline)
                        ThemeStatusArtwork(theme: theme)
                            .frame(height: 88)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.white.opacity(0.20), lineWidth: 0.8)
                            )
                    }
                }
            }
            .padding()
        }
        .background(Color.backgroundPrimary)
    }
}

#Preview("Theme Artwork · Light") {
    ThemeStatusArtworkGallery()
        .preferredColorScheme(.light)
}

#Preview("Theme Artwork · Dark") {
    ThemeStatusArtworkGallery()
        .preferredColorScheme(.dark)
}
#endif
