import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Draws a `ThemeSurfaceSkin`: fill, border (or gradient tube), a hard offset
/// shadow or a soft glow, and the paper "second sheet" under the bottom edge.
/// Every decoration is drawn from the skin alone, so switching theme can never
/// leave a previous theme's border, shadow or sheet behind.
struct ThemedSurfaceModifier: ViewModifier {
    let skin: ThemeSurfaceSkin
    let fallbackFill: Color
    /// A wash of the caller's accent laid over the fill, so a page of cards reads
    /// as several materials rather than one flat sheet. Only skins that ask for
    /// it (`tintsWithAccent`) receive one.
    var tint: Color? = nil
    var tintOpacity: Double = 0.08

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: skin.cornerRadius)
    }

    /// Only blurred shadows go through `.shadow`; a zero-radius shadow is drawn
    /// as a solid offset shape so it stays crisp (brutalist).
    private var glow: ThemeShadowSkin? {
        guard let shadow = skin.shadow, shadow.radius > 0 else { return nil }
        return shadow
    }

    func body(content: Content) -> some View {
        content
            .background { fillLayer }
            .clipShape(shape)
            .overlay { border.allowsHitTesting(false) }
            .overlay { ornamentLayer.allowsHitTesting(false).accessibilityHidden(true) }
            .background { underlay.allowsHitTesting(false) }
            .shadow(
                color: glow?.color.color ?? .clear,
                radius: glow?.radius ?? 0,
                x: glow?.x ?? 0,
                y: glow?.y ?? 0
            )
    }

    @ViewBuilder
    private var border: some View {
        if skin.edges != .all {
            edgeRules
        } else if let stops = skin.borderGradient, !stops.isEmpty {
            shape.strokeBorder(
                LinearGradient(
                    colors: stops.map { Color(hex: $0) },
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: skin.borderWidth
            )
        } else if skin.borderWidth > 0 {
            shape.strokeBorder(skin.border.color, lineWidth: skin.borderWidth)
        }
    }

    /// Top / bottom rules for page-block and ledger-row surfaces.
    @ViewBuilder
    private var edgeRules: some View {
        if skin.borderWidth > 0 {
            VStack(spacing: 0) {
                if skin.edges == .horizontalRules {
                    Rectangle().fill(skin.border.color).frame(height: skin.borderWidth)
                }
                Spacer(minLength: 0)
                Rectangle().fill(skin.border.color).frame(height: skin.borderWidth)
            }
        }
    }

    @ViewBuilder
    private var fillLayer: some View {
        ZStack {
            if skin.translucentBottom {
                let fill = skin.fill?.color ?? fallbackFill
                LinearGradient(stops: [.init(color: fill, location: 0),
                                       .init(color: fill, location: 0.70),
                                       .init(color: fill.opacity(0.35), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            } else if case .leather(let top, let bottom) = skin.material {
                LinearGradient(colors: [top.color, bottom.color], startPoint: .top, endPoint: .bottom)
                LeatherGrain()
            } else if case .gradient(let top, let bottom) = skin.material {
                LinearGradient(colors: [top.color, bottom.color], startPoint: .topLeading, endPoint: .bottomTrailing)
                if let tint {
                    if skin.celadonFiligree != nil {
                        LinearGradient(
                            colors: [
                                tint.opacity(max(tintOpacity * 0.65, 0.09)),
                                tint.opacity(max(tintOpacity, 0.17))
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    } else {
                        tint.opacity(tintOpacity)
                    }
                }
            } else {
                skin.fill?.color ?? fallbackFill
                if let tint {
                    tint.opacity(tintOpacity)
                }
            }
            if let glow = skin.innerGlow {
                RadialGradient(
                    colors: [glow.color.opacity(0.30), glow.color.opacity(0)],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: 260
                )
            }
        }
    }

    /// Inner gilded hairline, inset from the surface edge, and/or the tooled
    /// double gilt rule of a bound cover.
    @ViewBuilder
    private var ornamentLayer: some View {
        ZStack {
            if let ornament = skin.ornament {
                let inset: CGFloat = 3.5
                RoundedRectangle(cornerRadius: max(0, skin.cornerRadius - inset))
                    .strokeBorder(ornament.color.opacity(0.22), lineWidth: 0.75)
                    .padding(inset)
            }
            if let tooling = skin.tooling {
                RoundedRectangle(cornerRadius: max(0, skin.cornerRadius - 5))
                    .strokeBorder(tooling.color.opacity(0.85), lineWidth: 0.8)
                    .padding(5)
                RoundedRectangle(cornerRadius: max(0, skin.cornerRadius - 8))
                    .strokeBorder(tooling.color.opacity(0.45), lineWidth: 0.5)
                    .padding(8)
            }
            if let kintsugi = skin.kintsugiCrackle {
                // Exclusive Focus Hero Song Imperial Indented-Corner (海棠委角) Kintsugi frame
                // + delicate lower-right gold repaired seam.
                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    guard w > 80, h > 60 else { return }
                    let gold = kintsugi.color
                    let pad: CGFloat = 6.5
                    let notch: CGFloat = 7.5

                    // Stepped Song indented-corner inner border (委角金框)
                    var frame = Path()
                    frame.move(to: CGPoint(x: pad + notch, y: pad))
                    frame.addLine(to: CGPoint(x: w - pad - notch, y: pad))
                    frame.addLine(to: CGPoint(x: w - pad - notch, y: pad + notch))
                    frame.addLine(to: CGPoint(x: w - pad, y: pad + notch))
                    frame.addLine(to: CGPoint(x: w - pad, y: h - pad - notch))
                    frame.addLine(to: CGPoint(x: w - pad - notch, y: h - pad - notch))
                    frame.addLine(to: CGPoint(x: w - pad - notch, y: h - pad))
                    frame.addLine(to: CGPoint(x: pad + notch, y: h - pad))
                    frame.addLine(to: CGPoint(x: pad + notch, y: h - pad - notch))
                    frame.addLine(to: CGPoint(x: pad, y: h - pad - notch))
                    frame.addLine(to: CGPoint(x: pad, y: pad + notch))
                    frame.addLine(to: CGPoint(x: pad + notch, y: pad + notch))
                    frame.closeSubpath()
                    context.stroke(frame, with: .color(gold.opacity(0.50)), lineWidth: 0.85)

                    // Organic Kintsugi gold seam along the lower-right rim
                    var mainVein = Path()
                    mainVein.move(to: CGPoint(x: w, y: h * 0.44))
                    mainVein.addLine(to: CGPoint(x: w - 18, y: h * 0.54))
                    mainVein.addLine(to: CGPoint(x: w - 34, y: h * 0.50))
                    mainVein.addLine(to: CGPoint(x: w - 52, y: h * 0.66))

                    var fineBranch = Path()
                    fineBranch.move(to: CGPoint(x: w - 18, y: h * 0.54))
                    fineBranch.addLine(to: CGPoint(x: w - 8, y: h * 0.68))

                    context.stroke(
                        mainVein,
                        with: .color(gold.opacity(0.24)),
                        style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)
                    )
                    context.stroke(
                        mainVein,
                        with: .color(gold.opacity(0.62)),
                        style: StrokeStyle(lineWidth: 0.95, lineCap: .round, lineJoin: .round)
                    )
                    context.stroke(
                        fineBranch,
                        with: .color(gold.opacity(0.38)),
                        style: StrokeStyle(lineWidth: 0.75, lineCap: .round, lineJoin: .round)
                    )
                }
                .allowsHitTesting(false)
            }
            if let filigree = skin.celadonFiligree {
                // Song Dynasty porcelain signature on every Celadon card:
                // crisp notched `海棠委角` inner frame + dual-corner ice-crackle veins + warm glaze corner ticks.
                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    guard w > 72, h > 44 else { return }
                    let ink = filigree.color
                    let pad: CGFloat = 5
                    let notch: CGFloat = 6.5

                    var frame = Path()
                    frame.move(to: CGPoint(x: pad + notch, y: pad))
                    frame.addLine(to: CGPoint(x: w - pad - notch, y: pad))
                    frame.addLine(to: CGPoint(x: w - pad - notch, y: pad + notch))
                    frame.addLine(to: CGPoint(x: w - pad, y: pad + notch))
                    frame.addLine(to: CGPoint(x: w - pad, y: h - pad - notch))
                    frame.addLine(to: CGPoint(x: w - pad - notch, y: h - pad - notch))
                    frame.addLine(to: CGPoint(x: w - pad - notch, y: h - pad))
                    frame.addLine(to: CGPoint(x: pad + notch, y: h - pad))
                    frame.addLine(to: CGPoint(x: pad + notch, y: h - pad - notch))
                    frame.addLine(to: CGPoint(x: pad, y: h - pad - notch))
                    frame.addLine(to: CGPoint(x: pad, y: pad + notch))
                    frame.addLine(to: CGPoint(x: pad + notch, y: pad + notch))
                    frame.closeSubpath()
                    context.stroke(frame, with: .color(ink.opacity(0.46)), lineWidth: 0.75)

                    // Subtle diagonal glaze rim sheen along top edge
                    var rim = Path()
                    rim.move(to: CGPoint(x: pad + notch + 6, y: pad + 2))
                    rim.addLine(to: CGPoint(x: min(w - pad - notch - 6, w * 0.52), y: pad + 2))
                    context.stroke(
                        rim,
                        with: .color(Color.white.opacity(0.32)),
                        style: StrokeStyle(lineWidth: 1.0, lineCap: .round)
                    )

                    // Branching Song ice-crackle facets in bottom-trailing margin
                    var crackle = Path()
                    crackle.move(to: CGPoint(x: w - 6, y: h - 44))
                    crackle.addLine(to: CGPoint(x: w - 24, y: h - 29))
                    crackle.addLine(to: CGPoint(x: w - 16, y: h - 6))
                    crackle.move(to: CGPoint(x: w - 24, y: h - 29))
                    crackle.addLine(to: CGPoint(x: w - 46, y: h - 19))
                    crackle.move(to: CGPoint(x: w - 34, y: h - 24))
                    crackle.addLine(to: CGPoint(x: w - 38, y: h - 6))

                    // Delicate counter-crackle in top-leading margin
                    crackle.move(to: CGPoint(x: 6, y: 32))
                    crackle.addLine(to: CGPoint(x: 19, y: 18))
                    crackle.addLine(to: CGPoint(x: 14, y: 6))
                    crackle.move(to: CGPoint(x: 19, y: 18))
                    crackle.addLine(to: CGPoint(x: 34, y: 13))

                    context.stroke(
                        crackle,
                        with: .color(ink.opacity(0.36)),
                        style: StrokeStyle(lineWidth: 0.75, lineCap: .round, lineJoin: .round)
                    )
                }
                .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var underlay: some View {
        ZStack {
            if let stack = skin.stackLine {
                // A 1 pt sheet edge, separated from the card by a strip of page colour.
                shape.fill(stack.color).offset(y: 2.5)
                shape.fill(Color.backgroundPrimary).offset(y: 1.5)
            }
            if let shadow = skin.shadow, shadow.radius == 0 {
                shape.fill(shadow.color.color).offset(x: shadow.x, y: shadow.y)
            }
        }
    }
}

/// Fine pore grain for a leather surface: deterministic dark and light specks,
/// so the texture is identical on every redraw.
struct LeatherGrain: View {
    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x9E3779B97F4A7C15
            func next() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 10_000) / 10_000
            }
            let count = Int(size.width * size.height / 14)
            for index in 0..<count {
                let x = next() * size.width
                let y = next() * size.height
                let side = 0.6 + next() * 0.9
                let light = index % 7 == 0
                let alpha = light ? 0.05 + next() * 0.05 : 0.10 + next() * 0.16
                context.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: side, height: side)),
                    with: .color(light ? Color(red: 1, green: 0.85, blue: 0.7).opacity(alpha) : Color.black.opacity(alpha))
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Four L-shaped brackets hugging the corners of a rect, with rounded elbows.
/// Kept as a reusable shape even though no surface draws it today: 魔戒's corner
/// brackets were removed, and this is the piece to re-attach if they come back.
struct CornerBracketsShape: Shape {
    var inset: CGFloat
    var arm: CGFloat
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = rect.insetBy(dx: inset, dy: inset)
        guard r.width > arm * 2, r.height > arm * 2 else { return path }
        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: r.minX, y: r.minY), 1, 1),
            (CGPoint(x: r.maxX, y: r.minY), -1, 1),
            (CGPoint(x: r.minX, y: r.maxY), 1, -1),
            (CGPoint(x: r.maxX, y: r.maxY), -1, -1)
        ]
        for (corner, dx, dy) in corners {
            path.move(to: CGPoint(x: corner.x, y: corner.y + dy * arm))
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + dy * radius))
            path.addQuadCurve(
                to: CGPoint(x: corner.x + dx * radius, y: corner.y),
                control: corner
            )
            path.addLine(to: CGPoint(x: corner.x + dx * arm, y: corner.y))
        }
        return path
    }
}

private struct WeekyiiCardModifier: ViewModifier {
    @Environment(\.themeSkin) private var skin

    @ViewBuilder
    func body(content: Content) -> some View {
        if let card = skin.card {
            content
                .padding(12)
                .themedSurface(card)
        } else {
            classicBody(content: content)
        }
    }

    /// The original `weekyiiCard()` drawing, unchanged for classic themes.
    private func classicBody(content: Content) -> some View {
        let theme = WeekTheme.activeTheme
        let isPremiumTheme = theme.isPremiumTheme
        let style = theme.visualStyle
        let shadow = style.resolvedShadow

        return content
            .padding(12)
            .background {
                ZStack {
                    Color.backgroundSecondary

                    if isPremiumTheme {
                        LinearGradient(
                            colors: [
                                Color.weekyiiPrimary.opacity(0.12),
                                Color.clear,
                                Color.accentOrange.opacity(0.06)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .blendMode(.screen)

                        RadialGradient(
                            colors: [
                                Color.weekyiiPrimary.opacity(0.10),
                                Color.clear
                            ],
                            center: .topLeading,
                            startRadius: 2,
                            endRadius: 180
                        )
                        .blendMode(.screen)
                    }
                }
            }
            .clipShape(.rect(cornerRadius: style.cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: style.cornerRadius)
                    .stroke(
                        // The premium accent border is a deliberate exception that
                        // predates `visualStyle`; keep it so classic themes are unchanged.
                        isPremiumTheme ? Color.weekyiiPrimary.opacity(0.28) : style.resolvedBorderColor,
                        lineWidth: style.borderWidth
                    )
            )
            .shadow(color: shadow.color, radius: shadow.radius, x: shadow.x, y: shadow.y)
    }
}

/// The large month panel shared by 过去 and 未来. Classic themes keep the 24 pt
/// radius, 0.75 pt hairline and soft 14 pt shadow; personalised skins draw it as
/// their card.
private struct WeekPageSurfaceModifier: ViewModifier {
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme
    var tint: Color? = nil

    @ViewBuilder
    func body(content: Content) -> some View {
        if let card = skin.card {
            content.themedSurface(
                card,
                tint: skin.glyphs == .lotr ? nil : tint?.weekPaperDye,
                tintOpacity: colorScheme == .dark ? 0.18 : 0.22
            )
        } else {
            content
                .background(Color.backgroundSecondary)
                .clipShape(.rect(cornerRadius: WeekRadius.xlarge))
                .overlay {
                    RoundedRectangle(cornerRadius: WeekRadius.xlarge, style: .continuous)
                        .stroke(Color.backgroundTertiary.opacity(0.55), lineWidth: 0.75)
                        .allowsHitTesting(false)
                }
                .shadow(color: WeekShadow.light.color, radius: 14, x: 0, y: 5)
        }
    }
}

/// A decorative soft shadow that follows `ThemeSkin.softShadows`. The shadow is
/// always applied (with a clear colour when off) so the view keeps its identity
/// across a theme switch.
private struct WeekSoftShadowModifier: ViewModifier {
    let color: Color
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat
    @Environment(\.themeSkin) private var skin

    func body(content: Content) -> some View {
        content.shadow(
            color: skin.softShadows ? color : .clear,
            radius: skin.softShadows ? radius : 0,
            x: skin.softShadows ? x : 0,
            y: skin.softShadows ? y : 0
        )
    }
}

/// Full-screen texture for skins that have one (paper fibres, CRT scanlines,
/// a drafting grid): drawn above the content so every page and the tab bar get
/// it without any page knowing. Draws nothing for `.none`.
struct ThemeBackdropOverlay: View {
    let backdrop: ThemeBackdrop
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        switch backdrop {
        case .none:
            EmptyView()
        case .paperGrain(let ink):
            lines(ink)
        case .scanlines(let ink):
            lines(ink)
        case .draftingGrid(let ink):
            draftingGrid(ink)
        case .vellum(let fibre, let vignette, let topLight):
            vellum(fibre: fibre, vignette: vignette, topLight: topLight)
        case .starChart(let line, let star):
            starChart(line: line, star: star)
        }
    }

    /// Celestial planisphere backdrop: subtle concentric ecliptic latitude arcs
    /// from the upper-right horizon, fine degree ticks, and deterministic stars.
    private func starChart(line: ThemeHexPair, star: ThemeHexPair) -> some View {
        let lineColor = line.color
        let starColor = star.color
        return Canvas { context, canvas in
            let origin = CGPoint(x: canvas.width * 0.92, y: canvas.height * 0.06)
            let maxSpan = hypot(canvas.width, canvas.height)
            for factor in [0.34, 0.54, 0.76] {
                let r = maxSpan * CGFloat(factor)
                let rect = CGRect(x: origin.x - r, y: origin.y - r, width: r * 2, height: r * 2)
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(lineColor),
                    style: StrokeStyle(lineWidth: 0.7, dash: factor == 0.54 ? [4, 6] : [])
                )
            }

            let midR = maxSpan * 0.54
            for step in stride(from: 95.0, through: 175.0, by: 5.0) {
                let rad = CGFloat(step * .pi / 180)
                let len: CGFloat = step.truncatingRemainder(dividingBy: 15) == 0 ? 7 : 3.5
                var tick = Path()
                tick.move(to: CGPoint(x: origin.x + cos(rad) * (midR - len / 2), y: origin.y + sin(rad) * (midR - len / 2)))
                tick.addLine(to: CGPoint(x: origin.x + cos(rad) * (midR + len / 2), y: origin.y + sin(rad) * (midR + len / 2)))
                context.stroke(tick, with: .color(lineColor), lineWidth: 0.65)
            }

            var seed: UInt64 = 0x517CC1B727220A95
            func next() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 10_000) / 10_000
            }
            for index in 0..<22 {
                let x = next() * canvas.width
                let y = next() * canvas.height
                let radius: CGFloat = index % 6 == 0 ? 1.6 : 0.95
                if index % 6 == 0 {
                    var cross = Path()
                    cross.move(to: CGPoint(x: x - 3.2, y: y))
                    cross.addLine(to: CGPoint(x: x + 3.2, y: y))
                    cross.move(to: CGPoint(x: x, y: y - 3.2))
                    cross.addLine(to: CGPoint(x: x, y: y + 3.2))
                    context.stroke(cross, with: .color(starColor), lineWidth: 0.7)
                } else {
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(starColor)
                    )
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Short scattered fibres, a darkened edge and a warm light from the top.
    /// The fibres come from a fixed seed, so the sheet never shimmers.
    private func vellum(fibre: ThemeHexPair, vignette: ThemeHexPair, topLight: ThemeHexPair) -> some View {
        let fibreColor = fibre.color
        return GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Canvas { context, canvas in
                    var seed: UInt64 = 0x2545F4914F6CDD1D
                    func next() -> CGFloat {
                        seed = seed &* 6364136223846793005 &+ 1442695040888963407
                        return CGFloat((seed >> 33) % 10_000) / 10_000
                    }
                    let count = Int(canvas.width * canvas.height / 240)
                    for _ in 0..<count {
                        let x = next() * canvas.width
                        let y = next() * canvas.height
                        let length = 3 + next() * 7
                        let angle = (next() - 0.5) * 0.45
                        var path = Path()
                        path.move(to: CGPoint(x: x, y: y))
                        path.addLine(to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length))
                        context.stroke(path, with: .color(fibreColor.opacity(0.35 + next() * 0.65)), lineWidth: 0.5)
                    }
                }
                RadialGradient(
                    colors: [topLight.color, topLight.color.opacity(0)],
                    center: .top,
                    startRadius: 0,
                    endRadius: max(1, size.height * 0.55)
                )
                RadialGradient(
                    colors: [vignette.color.opacity(0), vignette.color],
                    center: .center,
                    startRadius: min(size.width, size.height) * 0.5,
                    endRadius: max(size.width, size.height) * 0.75
                )
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func lines(_ ink: ThemeHexPair) -> some View {
        let color = ink.color
        return Canvas { context, size in
            var y: CGFloat = 0
            while y < size.height {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(color))
                y += 3
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A 10 pt minor square with a heavier 50 pt major every fifth line, so the
    /// page reads as graph paper rather than a ruled list.
    private func draftingGrid(_ ink: ThemeHexPair) -> some View {
        let color = ink.color
        return Canvas { context, size in
            for x in stride(from: CGFloat.zero, through: size.width, by: 10) {
                let major = Int((x / 10).rounded()) % 5 == 0
                context.fill(
                    Path(CGRect(x: x, y: 0, width: 1, height: size.height)),
                    with: .color(color.opacity(major ? 1 : 0.45))
                )
            }
            for y in stride(from: CGFloat.zero, through: size.height, by: 10) {
                let major = Int((y / 10).rounded()) % 5 == 0
                context.fill(
                    Path(CGRect(x: 0, y: y, width: size.width, height: 1)),
                    with: .color(color.opacity(major ? 1 : 0.45))
                )
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct StateTransitionRefreshModifier: ViewModifier {
    @ObservedObject var appState: AppState
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: appState.stateTransitionRevision) { _, _ in
                action()
            }
            // A sync writes business data through the same model context without
            // moving `stateTransitionRevision`. Before, the page was rescued by
            // the TabView being rebuilt on `dataRevision`; now that the tab's
            // identity is stable, this is what keeps it from showing the
            // pre-sync snapshot until the user leaves and comes back.
            .onChange(of: appState.dataRevision) { _, _ in
                action()
            }
    }
}

extension View {
    /// Frames the view as a theme surface (card, task row, feature panel).
    /// `fallbackFill` is used when the skin keeps the palette's own surface colour.
    /// `tint` washes the caller's accent over the fill; skins opt in through
    /// `ThemeSurfaceSkin.tintsWithAccent`.
    func themedSurface(
        _ skin: ThemeSurfaceSkin,
        fallbackFill: Color = .backgroundSecondary,
        tint: Color? = nil,
        tintOpacity: Double = 0.08
    ) -> some View {
        modifier(ThemedSurfaceModifier(skin: skin, fallbackFill: fallbackFill, tint: tint, tintOpacity: tintOpacity))
    }

    func weekyiiCard() -> some View {
        modifier(WeekyiiCardModifier())
    }

    func weekPageSurface(tint: Color? = nil) -> some View {
        modifier(WeekPageSurfaceModifier(tint: tint))
    }

    /// Drop-in for `.shadow(color:radius:x:y:)` on decorative shadows. Classic
    /// themes render exactly the same shadow; flat personalised skins drop it.
    func weekSoftShadow(color: Color, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View {
        modifier(WeekSoftShadowModifier(color: color, radius: radius, x: x, y: y))
    }

    func refreshOnStateTransitions(using appState: AppState, perform action: @escaping () -> Void) -> some View {
        modifier(StateTransitionRefreshModifier(appState: appState, action: action))
    }
}

extension View {
    /// Grouped `Form` / `List` screens (Settings). Personalised skins drop the
    /// system grey and let the theme's page show through; classic themes are
    /// left exactly as they were.
    func themedGroupedList() -> some View {
        modifier(ThemedGroupedListModifier())
    }

    /// Page-level scene background. Keeps `Color.backgroundPrimary` for all other
    /// themes while rendering multi-realm observatory canvases under `astrolabe`.
    func weekSceneBackground(
        _ variant: AstrolabeSceneVariant = .meridianDome,
        animationsActive: Bool = false
    ) -> some View {
        modifier(WeekSceneBackgroundModifier(variant: variant, animationsActive: animationsActive))
    }

    /// Row fill for grouped lists. Apply to the rows' container (a `Group` of
    /// sections); `nil` on classic themes keeps the system cell background.
    func themedListRows() -> some View {
        modifier(ThemedListRowsModifier())
    }
}

struct ThemeSceneBackdropCanvas: View {
    let backdrop: ThemeSceneBackdrop?
    let variant: AstrolabeSceneVariant
    var animationsActive: Bool = false

    var body: some View {
        switch backdrop {
        case .astrolabe:
            AstrolabeSceneBackground(variant: variant, animationsActive: animationsActive)
        case .quenya:
            QuenyaSceneBackground(variant: variant, animationsActive: animationsActive)
        case .cat:
            CatSceneBackground(variant: variant, animationsActive: animationsActive)
        case .brutal:
            BrutalSceneBackground(variant: variant, animationsActive: animationsActive)
        case .neon:
            NeonSceneBackground(variant: variant, animationsActive: animationsActive)
        case .paper:
            PaperSceneBackground(variant: variant, animationsActive: animationsActive)
        case .terminal:
            TerminalSceneBackground(variant: variant, animationsActive: animationsActive)
        case .celadon:
            CeladonSceneBackground(variant: variant, animationsActive: animationsActive)
        case nil:
            EmptyView()
        }
    }
}

private struct WeekSceneBackgroundModifier: ViewModifier {
    let variant: AstrolabeSceneVariant
    let animationsActive: Bool
    @Environment(\.themeSkin) private var skin
    @Environment(\.themePaletteIdentity) private var paletteIdentity

    func body(content: Content) -> some View {
        let _ = paletteIdentity
        content.background {
            ZStack {
                Color.backgroundPrimary
                ThemeSceneBackdropCanvas(
                    backdrop: skin.sceneBackdrop,
                    variant: variant,
                    animationsActive: animationsActive
                )
            }
            .ignoresSafeArea()
        }
    }
}

private struct ThemedGroupedListModifier: ViewModifier {
    @Environment(\.themeSkin) private var skin
    @Environment(\.themePaletteIdentity) private var paletteIdentity

    func body(content: Content) -> some View {
        // `Color.backgroundPrimary` is a static computed property backed by shared
        // defaults, not view state. Reading the identity registers this body as a
        // dependency of theme changes — including classic ↔ classic switches,
        // where `themeSkin` is the very same `.classic` value and never changes.
        let _ = paletteIdentity
        let skinned = skin.card != nil
        content
            .scrollContentBackground(skinned ? .hidden : .automatic)
            .background {
                if skinned {
                    ZStack {
                        Color.backgroundPrimary
                        ThemeSceneBackdropCanvas(
                            backdrop: skin.sceneBackdrop,
                            variant: .horologyVault
                        )
                    }
                    .ignoresSafeArea()
                } else {
                    Color.clear.ignoresSafeArea()
                }
            }
    }
}

private struct ThemedListRowsModifier: ViewModifier {
    @Environment(\.themeSkin) private var skin
    @Environment(\.themePaletteIdentity) private var paletteIdentity

    func body(content: Content) -> some View {
        let _ = paletteIdentity
        let skinned = skin.card != nil
        // Always hand the row a concrete fill. Passing `nil` for classic themes
        // leaves the reused UIKit cell's previous tinted backgroundView in place
        // when switching back from a personalised skin, which is what produced the
        // stale white/yellow rows. `secondarySystemGroupedBackground` is exactly
        // the system cell fill `nil` resolves to, so classic themes are unchanged.
        let rowFill: Color = skinned
            ? Color.backgroundSecondary
            : Color(uiColor: .secondarySystemGroupedBackground)
        content.listRowBackground(rowFill)
    }
}

// MARK: - Song Dynasty Celadon Kiln Surfaces

/// Distinct Song Dynasty porcelain glazes used on hero banners, summary plaques,
/// and archive/outlook surfaces in `.celadon` so cards carry rich glaze variety
/// rather than pale white panels.
enum CeladonKilnGlaze {
    /// Deep official kiln teal (`官窑青`) with warm gold trim — use ivory/gold ink.
    case imperialTeal
    /// Ge-ware golden rice crackle (`哥窑金丝铁线`) — warm parchment porcelain.
    case geWareRice
    /// Ru sky-blue celadon (`汝窑天青`) — saturated misty cyan-jade.
    case ruSky
    /// Longquan plum-green jade (`龙泉梅子青`) — calm verdant glaze.
    case longquanJade
    /// Jun-ware vermilion blush (`钧窑红霞`) — warm rose-terracotta porcelain.
    case junRose

    var usesLightInk: Bool {
        self == .imperialTeal
    }

    func gradientColors(for colorScheme: ColorScheme) -> [Color] {
        switch self {
        case .imperialTeal:
            return colorScheme == .dark
                ? [Color(hex: "#194347"), Color(hex: "#0D2427")]
                : [Color(hex: "#18464A"), Color(hex: "#0F2F33")]
        case .geWareRice:
            return colorScheme == .dark
                ? [Color(hex: "#2B2418"), Color(hex: "#1B160E")]
                : [Color(hex: "#EFE4C8"), Color(hex: "#DFCEAA")]
        case .ruSky:
            return colorScheme == .dark
                ? [Color(hex: "#193A3F"), Color(hex: "#0F2427")]
                : [Color(hex: "#D3EBE4"), Color(hex: "#B2D7CE")]
        case .longquanJade:
            return colorScheme == .dark
                ? [Color(hex: "#16392D"), Color(hex: "#0E241C")]
                : [Color(hex: "#CDE9DA"), Color(hex: "#A8D5BE")]
        case .junRose:
            return colorScheme == .dark
                ? [Color(hex: "#3E201D"), Color(hex: "#261210")]
                : [Color(hex: "#F3D9D2"), Color(hex: "#E5BEB4")]
        }
    }

    func rimColor(for colorScheme: ColorScheme) -> Color {
        switch self {
        case .imperialTeal:
            return Color(hex: colorScheme == .dark ? "#DFB36B" : "#C99A49")
        case .geWareRice:
            return Color(hex: colorScheme == .dark ? "#C4974D" : "#9E722A")
        case .ruSky:
            return Color(hex: colorScheme == .dark ? "#64ABA5" : "#3E807B")
        case .longquanJade:
            return Color(hex: colorScheme == .dark ? "#5CB896" : "#2D7A5E")
        case .junRose:
            return Color(hex: colorScheme == .dark ? "#D6776A" : "#B44B3E")
        }
    }

    func filigreeColor(for colorScheme: ColorScheme) -> Color {
        switch self {
        case .imperialTeal:
            return Color(hex: "#DFB36B")
        case .geWareRice:
            return Color(hex: colorScheme == .dark ? "#B68C48" : "#6F552E")
        case .ruSky:
            return Color(hex: colorScheme == .dark ? "#6BB4AE" : "#2B6A66")
        case .longquanJade:
            return Color(hex: colorScheme == .dark ? "#62BA99" : "#21664D")
        case .junRose:
            return Color(hex: colorScheme == .dark ? "#DC7D70" : "#9A3C31")
        }
    }
}

/// Reusable Song porcelain notched inner frame (`海棠委角`) + branching ice-crackle veins.
struct CeladonFiligreeOverlay: View {
    let color: Color
    var lineOpacity: Double = 0.42
    var notch: CGFloat = 6.5

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 64, h > 40 else { return }
            let pad: CGFloat = 5
            let c = min(notch, min(w, h) * 0.12)

            var frame = Path()
            frame.move(to: CGPoint(x: pad + c, y: pad))
            frame.addLine(to: CGPoint(x: w - pad - c, y: pad))
            frame.addLine(to: CGPoint(x: w - pad - c, y: pad + c))
            frame.addLine(to: CGPoint(x: w - pad, y: pad + c))
            frame.addLine(to: CGPoint(x: w - pad, y: h - pad - c))
            frame.addLine(to: CGPoint(x: w - pad - c, y: h - pad - c))
            frame.addLine(to: CGPoint(x: w - pad - c, y: h - pad))
            frame.addLine(to: CGPoint(x: pad + c, y: h - pad))
            frame.addLine(to: CGPoint(x: pad + c, y: h - pad - c))
            frame.addLine(to: CGPoint(x: pad, y: h - pad - c))
            frame.addLine(to: CGPoint(x: pad, y: pad + c))
            frame.addLine(to: CGPoint(x: pad + c, y: pad + c))
            frame.closeSubpath()
            context.stroke(frame, with: .color(color.opacity(lineOpacity)), lineWidth: 0.75)

            var crackle = Path()
            crackle.move(to: CGPoint(x: w - 6, y: h - 40))
            crackle.addLine(to: CGPoint(x: w - 23, y: h - 26))
            crackle.addLine(to: CGPoint(x: w - 15, y: h - 6))
            crackle.move(to: CGPoint(x: w - 23, y: h - 26))
            crackle.addLine(to: CGPoint(x: w - 42, y: h - 17))
            crackle.move(to: CGPoint(x: 6, y: 28))
            crackle.addLine(to: CGPoint(x: 18, y: 16))
            crackle.addLine(to: CGPoint(x: 13, y: 6))
            context.stroke(
                crackle,
                with: .color(color.opacity(lineOpacity * 0.88)),
                style: StrokeStyle(lineWidth: 0.75, lineCap: .round, lineJoin: .round)
            )
        }
        .allowsHitTesting(false)
    }
}

private struct CeladonKilnPlaqueModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let glaze: CeladonKilnGlaze
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let colors = glaze.gradientColors(for: colorScheme)
        let rim = glaze.rimColor(for: colorScheme)
        let filigree = glaze.filigreeColor(for: colorScheme)

        content
            .background {
                ZStack {
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    RadialGradient(
                        colors: [
                            rim.opacity(glaze.usesLightInk ? 0.18 : 0.22),
                            Color.clear
                        ],
                        center: .topTrailing,
                        startRadius: 4,
                        endRadius: 210
                    )
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(rim.opacity(glaze.usesLightInk ? 0.65 : 0.55), lineWidth: 1.05)
                    .allowsHitTesting(false)
            }
            .overlay {
                CeladonFiligreeOverlay(color: filigree, lineOpacity: glaze.usesLightInk ? 0.45 : 0.44)
                    .allowsHitTesting(false)
            }
            .shadow(
                color: Color(hex: colorScheme == .dark ? "#52000000" : "#2212383A"),
                radius: 14,
                x: 0,
                y: 5
            )
    }
}

extension View {
    /// Applies a saturated Song Dynasty ceramic plaque surface for hero and section cards in `.celadon`.
    func celadonKilnPlaque(_ glaze: CeladonKilnGlaze, cornerRadius: CGFloat = 16) -> some View {
        modifier(CeladonKilnPlaqueModifier(glaze: glaze, cornerRadius: cornerRadius))
    }
}
