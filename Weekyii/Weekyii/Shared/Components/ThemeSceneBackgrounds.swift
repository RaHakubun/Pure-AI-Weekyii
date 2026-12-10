import SwiftUI

// MARK: - 1. Brutal Scene Background (Neo-Brutalist Swiss Poster / Risograph Zine)

/// Five-scene poster-grade background system for the Brutal (`粗野`) VIP theme.
/// Built from hard-edged geometric blocks, crisp offset drop shadows, halftone dot
/// matrices, hazard diagonal stripes, and starburst stickers — zero soft glows.
struct BrutalSceneBackground: View {
    let variant: AstrolabeSceneVariant
    var animationsActive: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let ink = isDark ? Color(hex: "#F2F2F2") : Color(hex: "#111111")
        let shadowInk = isDark ? Color(hex: "#2B50FF") : Color(hex: "#111111")
        let yellow = Color(hex: "#FFD43B")
        let cobalt = isDark ? Color(hex: "#7B96FF") : Color(hex: "#2B50FF")
        let vermilion = isDark ? Color(hex: "#FF7A5C") : Color(hex: "#FF5C39")
        let posterGreen = isDark ? Color(hex: "#3FC98D") : Color(hex: "#00A86B")
        let baseWash = isDark ? Color(hex: "#181818") : Color(hex: "#F6F1E2")

        ZStack {
            // Subtle architectural poster paper split tint
            LinearGradient(
                colors: [
                    Color.backgroundPrimary,
                    baseWash.opacity(isDark ? 0.55 : 0.45),
                    Color.backgroundPrimary
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas(opaque: false, rendersAsynchronously: true) { context, size in
                let w = size.width
                let h = size.height
                switch variant {
                case .meridianDome:
                    drawTodayScene(
                        in: &context, w: w, h: h, isDark: isDark,
                        ink: ink, shadow: shadowInk, yellow: yellow,
                        cobalt: cobalt, vermilion: vermilion, green: posterGreen
                    )
                case .armillaryArchive:
                    drawPastScene(
                        in: &context, w: w, h: h, isDark: isDark,
                        ink: ink, shadow: shadowInk, yellow: yellow,
                        cobalt: cobalt, vermilion: vermilion, green: posterGreen
                    )
                case .navigationChart:
                    drawPendingScene(
                        in: &context, w: w, h: h, isDark: isDark,
                        ink: ink, shadow: shadowInk, yellow: yellow,
                        cobalt: cobalt, vermilion: vermilion, green: posterGreen
                    )
                case .nebulaConstellations:
                    drawExtensionsScene(
                        in: &context, w: w, h: h, isDark: isDark,
                        ink: ink, shadow: shadowInk, yellow: yellow,
                        cobalt: cobalt, vermilion: vermilion, green: posterGreen
                    )
                case .horologyVault:
                    drawSettingsScene(
                        in: &context, w: w, h: h, isDark: isDark,
                        ink: ink, shadow: shadowInk, yellow: yellow,
                        cobalt: cobalt, vermilion: vermilion, green: posterGreen
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Brutal Scene Compositions

    private func drawTodayScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        ink: Color, shadow: Color, yellow: Color, cobalt: Color, vermilion: Color, green: Color
    ) {
        let posterAlpha: Double = isDark ? 0.42 : 0.72

        // Upper-right: 12-point starburst sticker with hard offset shadow
        drawStarburst(
            in: &context,
            center: CGPoint(x: w * 0.90, y: h * 0.115),
            outerR: w * 0.135,
            innerR: w * 0.088,
            points: 12,
            fill: yellow.opacity(isDark ? 0.55 : 0.88),
            stroke: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.50 : 0.65)
        )

        // Upper-left: angled hazard stripe tab + cobalt halftone matrix
        drawHalftoneGrid(
            in: &context,
            origin: CGPoint(x: w * 0.03, y: h * 0.085),
            cols: 6, rows: 4, spacing: 9, dotRadius: 2.1,
            color: cobalt.opacity(isDark ? 0.45 : 0.42)
        )
        drawHazardBlock(
            in: &context,
            rect: CGRect(x: -10, y: h * 0.132, width: w * 0.24, height: 18),
            fill: yellow.opacity(isDark ? 0.48 : 0.85),
            stripe: ink.opacity(isDark ? 0.55 : 0.75),
            border: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.42 : 0.55)
        )

        // Mid-edge registration marks (subtle Swiss print guides)
        drawRegistrationCross(in: &context, center: CGPoint(x: w * 0.05, y: h * 0.48), size: 9, color: ink.opacity(isDark ? 0.22 : 0.28))
        drawRegistrationCross(in: &context, center: CGPoint(x: w * 0.95, y: h * 0.54), size: 9, color: ink.opacity(isDark ? 0.22 : 0.28))

        // Bottom-left: stepped cobalt architectural block
        drawHardBlock(
            in: &context,
            rect: CGRect(x: -8, y: h * 0.865, width: w * 0.34, height: h * 0.15),
            fill: cobalt.opacity(isDark ? 0.30 : 0.22),
            border: ink.opacity(isDark ? 0.35 : 0.45),
            shadow: shadow.opacity(isDark ? 0.35 : 0.30),
            offset: CGPoint(x: 4, y: -4)
        )

        // Bottom-right: vermilion corner block + poster ruler ticks
        drawHardBlock(
            in: &context,
            rect: CGRect(x: w * 0.74, y: h * 0.895, width: w * 0.30, height: h * 0.12),
            fill: vermilion.opacity(isDark ? 0.34 : 0.30),
            border: ink.opacity(isDark ? 0.35 : 0.48),
            shadow: shadow.opacity(isDark ? 0.35 : 0.32),
            offset: CGPoint(x: -4, y: -4)
        )
        drawRulerStrip(
            in: &context,
            startX: w * 0.36, endX: w * 0.72, y: h * 0.955,
            color: ink.opacity(isDark ? 0.26 : 0.35)
        )
    }

    private func drawPastScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        ink: Color, shadow: Color, yellow: Color, cobalt: Color, vermilion: Color, green: Color
    ) {
        let posterAlpha: Double = isDark ? 0.42 : 0.68

        // Upper-right: angled archival stamp box with halftone fill
        var stampCtx = context
        stampCtx.translateBy(x: w * 0.84, y: h * 0.11)
        stampCtx.rotate(by: .degrees(8))
        let box = CGRect(x: -w * 0.15, y: -24, width: w * 0.30, height: 48)
        drawHardBlock(
            in: &stampCtx,
            rect: box,
            fill: vermilion.opacity(isDark ? 0.35 : 0.32),
            border: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.45 : 0.55),
            offset: CGPoint(x: 4, y: 4)
        )
        // Bold slash inside stamp
        var slash = Path()
        slash.move(to: CGPoint(x: box.minX + 10, y: box.maxY - 10))
        slash.addLine(to: CGPoint(x: box.maxX - 10, y: box.minY + 10))
        stampCtx.stroke(slash, with: .color(ink.opacity(posterAlpha * 0.75)), lineWidth: 2.2)

        // Upper-left: stacked index tabs (yellow + cobalt)
        drawHardBlock(
            in: &context,
            rect: CGRect(x: -8, y: h * 0.085, width: w * 0.25, height: 22),
            fill: yellow.opacity(isDark ? 0.48 : 0.80),
            border: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.40 : 0.52),
            offset: CGPoint(x: 3, y: 3)
        )
        drawHardBlock(
            in: &context,
            rect: CGRect(x: -8, y: h * 0.118, width: w * 0.18, height: 18),
            fill: cobalt.opacity(isDark ? 0.42 : 0.50),
            border: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.40 : 0.52),
            offset: CGPoint(x: 3, y: 3)
        )

        // Bottom: industrial ruler + hazard corner
        drawHalftoneGrid(
            in: &context,
            origin: CGPoint(x: w * 0.68, y: h * 0.87),
            cols: 9, rows: 4, spacing: 9, dotRadius: 2.2,
            color: ink.opacity(isDark ? 0.25 : 0.22)
        )
        drawHazardBlock(
            in: &context,
            rect: CGRect(x: -10, y: h * 0.90, width: w * 0.44, height: 24),
            fill: yellow.opacity(isDark ? 0.42 : 0.72),
            stripe: ink.opacity(isDark ? 0.50 : 0.68),
            border: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.40 : 0.48)
        )
    }

    private func drawPendingScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        ink: Color, shadow: Color, yellow: Color, cobalt: Color, vermilion: Color, green: Color
    ) {
        let posterAlpha: Double = isDark ? 0.42 : 0.68

        // Upper-left: bold Bauhaus forward arrow block
        drawBoldArrow(
            in: &context,
            origin: CGPoint(x: w * 0.04, y: h * 0.105),
            length: w * 0.22,
            thickness: 16,
            fill: yellow.opacity(isDark ? 0.50 : 0.86),
            border: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.45 : 0.55)
        )

        // Upper-right: cobalt halftone block + vermilion registration crosshair
        drawHalftoneGrid(
            in: &context,
            origin: CGPoint(x: w * 0.73, y: h * 0.075),
            cols: 7, rows: 5, spacing: 9, dotRadius: 2.3,
            color: cobalt.opacity(isDark ? 0.50 : 0.46)
        )
        drawRegistrationCross(
            in: &context,
            center: CGPoint(x: w * 0.89, y: h * 0.145),
            size: 13,
            color: vermilion.opacity(isDark ? 0.75 : 0.85)
        )

        // Bottom: green stepped strip + bold corner blocks
        drawHardBlock(
            in: &context,
            rect: CGRect(x: -8, y: h * 0.89, width: w * 0.36, height: h * 0.12),
            fill: green.opacity(isDark ? 0.32 : 0.28),
            border: ink.opacity(isDark ? 0.38 : 0.48),
            shadow: shadow.opacity(isDark ? 0.35 : 0.35),
            offset: CGPoint(x: 4, y: -4)
        )
        drawHardBlock(
            in: &context,
            rect: CGRect(x: w * 0.78, y: h * 0.875, width: w * 0.26, height: h * 0.14),
            fill: yellow.opacity(isDark ? 0.36 : 0.58),
            border: ink.opacity(isDark ? 0.38 : 0.48),
            shadow: shadow.opacity(isDark ? 0.35 : 0.35),
            offset: CGPoint(x: -4, y: -4)
        )
    }

    private func drawExtensionsScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        ink: Color, shadow: Color, yellow: Color, cobalt: Color, vermilion: Color, green: Color
    ) {
        let posterAlpha: Double = isDark ? 0.42 : 0.68

        // Upper-right: modular Bauhaus collage (yellow block + vermilion triangle + cobalt dots)
        drawHardBlock(
            in: &context,
            rect: CGRect(x: w * 0.74, y: h * 0.068, width: w * 0.22, height: 34),
            fill: yellow.opacity(isDark ? 0.48 : 0.85),
            border: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.42 : 0.55),
            offset: CGPoint(x: 4, y: 4)
        )
        var tri = Path()
        tri.move(to: CGPoint(x: w * 0.90, y: h * 0.115))
        tri.addLine(to: CGPoint(x: w * 0.99, y: h * 0.175))
        tri.addLine(to: CGPoint(x: w * 0.82, y: h * 0.175))
        tri.closeSubpath()
        context.fill(tri.offsetBy(dx: 3.5, dy: 3.5), with: .color(shadow.opacity(isDark ? 0.42 : 0.50)))
        context.fill(tri, with: .color(vermilion.opacity(isDark ? 0.55 : 0.82)))
        context.stroke(tri, with: .color(ink.opacity(posterAlpha)), lineWidth: 2.0)

        // Upper-left: cobalt halftone matrix + crisp corner bracket
        drawHalftoneGrid(
            in: &context,
            origin: CGPoint(x: w * 0.03, y: h * 0.08),
            cols: 6, rows: 5, spacing: 9, dotRadius: 2.2,
            color: cobalt.opacity(isDark ? 0.48 : 0.42)
        )

        // Bottom: diagonal hazard bar + starburst peek
        drawStarburst(
            in: &context,
            center: CGPoint(x: w * 0.10, y: h * 0.935),
            outerR: w * 0.12,
            innerR: w * 0.078,
            points: 10,
            fill: green.opacity(isDark ? 0.42 : 0.55),
            stroke: ink.opacity(isDark ? 0.40 : 0.50),
            shadow: shadow.opacity(isDark ? 0.35 : 0.38)
        )
        drawHazardBlock(
            in: &context,
            rect: CGRect(x: w * 0.62, y: h * 0.905, width: w * 0.42, height: 22),
            fill: yellow.opacity(isDark ? 0.42 : 0.72),
            stripe: ink.opacity(isDark ? 0.50 : 0.68),
            border: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.40 : 0.45)
        )
    }

    private func drawSettingsScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        ink: Color, shadow: Color, yellow: Color, cobalt: Color, vermilion: Color, green: Color
    ) {
        let posterAlpha: Double = isDark ? 0.42 : 0.68

        // Upper-right: bold Brutalist diamond badge with yellow fill & hard shadow
        var diamond = Path()
        let cx = w * 0.88
        let cy = h * 0.115
        let rx = w * 0.115
        let ry = w * 0.115
        diamond.move(to: CGPoint(x: cx, y: cy - ry))
        diamond.addLine(to: CGPoint(x: cx + rx, y: cy))
        diamond.addLine(to: CGPoint(x: cx, y: cy + ry))
        diamond.addLine(to: CGPoint(x: cx - rx, y: cy))
        diamond.closeSubpath()
        context.fill(diamond.offsetBy(dx: 4, dy: 4), with: .color(shadow.opacity(isDark ? 0.48 : 0.60)))
        context.fill(diamond, with: .color(yellow.opacity(isDark ? 0.52 : 0.86)))
        context.stroke(diamond, with: .color(ink.opacity(posterAlpha)), lineWidth: 2.2)

        // Upper-left: cobalt halftone matrix
        drawHalftoneGrid(
            in: &context,
            origin: CGPoint(x: w * 0.04, y: h * 0.075),
            cols: 7, rows: 4, spacing: 9, dotRadius: 2.2,
            color: cobalt.opacity(isDark ? 0.48 : 0.42)
        )

        // Bottom-left: angled vermilion hazard bar
        drawHazardBlock(
            in: &context,
            rect: CGRect(x: -10, y: h * 0.885, width: w * 0.40, height: 24),
            fill: vermilion.opacity(isDark ? 0.48 : 0.72),
            stripe: ink.opacity(isDark ? 0.55 : 0.72),
            border: ink.opacity(posterAlpha),
            shadow: shadow.opacity(isDark ? 0.40 : 0.50)
        )
        // Bottom-right: stepped cobalt block
        drawHardBlock(
            in: &context,
            rect: CGRect(x: w * 0.72, y: h * 0.88, width: w * 0.32, height: h * 0.13),
            fill: cobalt.opacity(isDark ? 0.35 : 0.28),
            border: ink.opacity(isDark ? 0.38 : 0.50),
            shadow: shadow.opacity(isDark ? 0.38 : 0.35),
            offset: CGPoint(x: -4, y: -4)
        )
    }

    // MARK: Brutal Primitives

    private func drawHardBlock(
        in context: inout GraphicsContext,
        rect: CGRect,
        fill: Color,
        border: Color,
        shadow: Color,
        offset: CGPoint
    ) {
        let shadowRect = rect.offsetBy(dx: offset.x, dy: offset.y)
        context.fill(Path(shadowRect), with: .color(shadow))
        context.fill(Path(rect), with: .color(fill))
        context.stroke(Path(rect), with: .color(border), lineWidth: 2.2)
    }

    private func drawHazardBlock(
        in context: inout GraphicsContext,
        rect: CGRect,
        fill: Color,
        stripe: Color,
        border: Color,
        shadow: Color
    ) {
        context.fill(Path(rect.offsetBy(dx: 3.5, dy: 3.5)), with: .color(shadow))
        context.fill(Path(rect), with: .color(fill))
        var clipped = context
        clipped.clip(to: Path(rect))
        let step: CGFloat = 14
        var x = rect.minX - rect.height
        while x < rect.maxX + rect.height {
            var band = Path()
            band.move(to: CGPoint(x: x, y: rect.maxY))
            band.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            band.addLine(to: CGPoint(x: x + rect.height + 6, y: rect.minY))
            band.addLine(to: CGPoint(x: x + 6, y: rect.maxY))
            band.closeSubpath()
            clipped.fill(band, with: .color(stripe))
            x += step
        }
        context.stroke(Path(rect), with: .color(border), lineWidth: 2.0)
    }

    private func drawStarburst(
        in context: inout GraphicsContext,
        center: CGPoint,
        outerR: CGFloat,
        innerR: CGFloat,
        points: Int,
        fill: Color,
        stroke: Color,
        shadow: Color
    ) {
        var star = Path()
        let total = points * 2
        for i in 0..<total {
            let angle = (CGFloat(i) / CGFloat(total)) * .pi * 2 - .pi / 2
            let r = (i % 2 == 0) ? outerR : innerR
            let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
        }
        star.closeSubpath()
        context.fill(star.offsetBy(dx: 4, dy: 4), with: .color(shadow))
        context.fill(star, with: .color(fill))
        context.stroke(star, with: .color(stroke), lineWidth: 2.0)
    }

    private func drawHalftoneGrid(
        in context: inout GraphicsContext,
        origin: CGPoint,
        cols: Int,
        rows: Int,
        spacing: CGFloat,
        dotRadius: CGFloat,
        color: Color
    ) {
        for r in 0..<rows {
            for c in 0..<cols {
                let x = origin.x + CGFloat(c) * spacing
                let y = origin.y + CGFloat(r) * spacing
                let rect = CGRect(x: x - dotRadius, y: y - dotRadius, width: dotRadius * 2, height: dotRadius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(color))
            }
        }
    }

    private func drawBoldArrow(
        in context: inout GraphicsContext,
        origin: CGPoint,
        length: CGFloat,
        thickness: CGFloat,
        fill: Color,
        border: Color,
        shadow: Color
    ) {
        let headW = thickness * 1.15
        let shaftEnd = origin.x + length - headW
        let halfT = thickness * 0.5
        var arrow = Path()
        arrow.move(to: CGPoint(x: origin.x, y: origin.y - halfT))
        arrow.addLine(to: CGPoint(x: shaftEnd, y: origin.y - halfT))
        arrow.addLine(to: CGPoint(x: shaftEnd, y: origin.y - thickness * 1.05))
        arrow.addLine(to: CGPoint(x: origin.x + length, y: origin.y))
        arrow.addLine(to: CGPoint(x: shaftEnd, y: origin.y + thickness * 1.05))
        arrow.addLine(to: CGPoint(x: shaftEnd, y: origin.y + halfT))
        arrow.addLine(to: CGPoint(x: origin.x, y: origin.y + halfT))
        arrow.closeSubpath()
        context.fill(arrow.offsetBy(dx: 3.5, dy: 3.5), with: .color(shadow))
        context.fill(arrow, with: .color(fill))
        context.stroke(arrow, with: .color(border), lineWidth: 2.0)
    }

    private func drawRegistrationCross(
        in context: inout GraphicsContext,
        center: CGPoint,
        size: CGFloat,
        color: Color
    ) {
        var path = Path()
        path.move(to: CGPoint(x: center.x - size, y: center.y))
        path.addLine(to: CGPoint(x: center.x + size, y: center.y))
        path.move(to: CGPoint(x: center.x, y: center.y - size))
        path.addLine(to: CGPoint(x: center.x, y: center.y + size))
        context.stroke(path, with: .color(color), lineWidth: 2.0)
        let r = size * 0.45
        context.stroke(
            Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
            with: .color(color),
            lineWidth: 1.6
        )
    }

    private func drawRulerStrip(
        in context: inout GraphicsContext,
        startX: CGFloat,
        endX: CGFloat,
        y: CGFloat,
        color: Color
    ) {
        var path = Path()
        path.move(to: CGPoint(x: startX, y: y))
        path.addLine(to: CGPoint(x: endX, y: y))
        var x = startX
        var idx = 0
        while x <= endX {
            let tickH: CGFloat = (idx % 4 == 0) ? 10 : 5
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x, y: y - tickH))
            x += 8
            idx += 1
        }
        context.stroke(path, with: .color(color), lineWidth: 1.5)
    }
}

// MARK: - 2. Neon Scene Background (Synthwave / Cyberpunk Horizon & Prism Glow)

/// Five-scene Synthwave / Cyberpunk background system for the Neon (`霓虹`) VIP theme.
/// Features sliced Outrun suns, perspective laser horizon grids, low-poly cyber skylines,
/// glowing hex-hive clusters, and dual-tone cyan/magenta ambient glows.
struct NeonSceneBackground: View {
    let variant: AstrolabeSceneVariant
    var animationsActive: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let cyan = isDark ? Color(hex: "#00F0FF") : Color(hex: "#008EA6")
        let magenta = isDark ? Color(hex: "#FF4DA6") : Color(hex: "#E5007D")
        let violet = isDark ? Color(hex: "#B08CFF") : Color(hex: "#6B3FD4")
        let emerald = isDark ? Color(hex: "#00E5A0") : Color(hex: "#008256")

        ZStack {
            // Base atmospheric neon gradient
            LinearGradient(
                colors: isDark
                    ? [Color(hex: "#070B16"), Color(hex: "#0D1226"), Color(hex: "#160D24")]
                    : [Color(hex: "#ECF8FB"), Color(hex: "#F5F2FB"), Color(hex: "#FCEEF6")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Ambient dual-tone corner glows
            RadialGradient(
                colors: [cyan.opacity(isDark ? 0.24 : 0.14), .clear],
                center: UnitPoint(x: 0.88, y: 0.08),
                startRadius: 10,
                endRadius: 290
            )
            RadialGradient(
                colors: [magenta.opacity(isDark ? 0.20 : 0.11), .clear],
                center: UnitPoint(x: 0.12, y: 0.92),
                startRadius: 10,
                endRadius: 280
            )

            Canvas(opaque: false, rendersAsynchronously: true) { context, size in
                let w = size.width
                let h = size.height
                switch variant {
                case .meridianDome:
                    drawTodayScene(in: &context, w: w, h: h, isDark: isDark, cyan: cyan, magenta: magenta, violet: violet)
                case .armillaryArchive:
                    drawPastScene(in: &context, w: w, h: h, isDark: isDark, cyan: cyan, magenta: magenta, violet: violet)
                case .navigationChart:
                    drawPendingScene(in: &context, w: w, h: h, isDark: isDark, cyan: cyan, magenta: magenta, violet: violet)
                case .nebulaConstellations:
                    drawExtensionsScene(in: &context, w: w, h: h, isDark: isDark, cyan: cyan, magenta: magenta, violet: violet, emerald: emerald)
                case .horologyVault:
                    drawSettingsScene(in: &context, w: w, h: h, isDark: isDark, cyan: cyan, magenta: magenta, violet: violet)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Neon Scene Compositions

    private func drawTodayScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        cyan: Color, magenta: Color, violet: Color
    ) {
        // Upper-right: Iconic Sliced Synthwave Outrun Sun
        drawSlicedSun(
            in: &context,
            center: CGPoint(x: w * 0.87, y: h * 0.115),
            radius: w * 0.145,
            topColor: magenta.opacity(isDark ? 0.72 : 0.42),
            bottomColor: cyan.opacity(isDark ? 0.65 : 0.36)
        )

        // Upper-left: glowing PCB laser trace + pulse nodes
        drawCircuitTrace(
            in: &context,
            points: [
                CGPoint(x: -6, y: h * 0.088),
                CGPoint(x: w * 0.11, y: h * 0.088),
                CGPoint(x: w * 0.16, y: h * 0.122),
                CGPoint(x: w * 0.25, y: h * 0.122)
            ],
            color: cyan,
            isDark: isDark
        )
        drawCircuitTrace(
            in: &context,
            points: [
                CGPoint(x: -6, y: h * 0.115),
                CGPoint(x: w * 0.08, y: h * 0.115),
                CGPoint(x: w * 0.13, y: h * 0.148),
                CGPoint(x: w * 0.20, y: h * 0.148)
            ],
            color: magenta,
            isDark: isDark
        )

        // Bottom: Perspective Synthwave Laser Grid
        drawPerspectiveGrid(
            in: &context,
            w: w,
            horizonY: h * 0.845,
            bottomY: h,
            lineColor: cyan.opacity(isDark ? 0.34 : 0.24),
            horizonGlow: magenta.opacity(isDark ? 0.55 : 0.32)
        )
    }

    private func drawPastScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        cyan: Color, magenta: Color, violet: Color
    ) {
        // Upper-left: Synthwave audio waveform bars
        let barCount = 9
        let baseX = w * 0.05
        let baseY = h * 0.118
        let heights: [CGFloat] = [10, 22, 16, 30, 18, 26, 14, 20, 10]
        for i in 0..<barCount {
            let x = baseX + CGFloat(i) * 9
            let bh = heights[i]
            let barRect = CGRect(x: x, y: baseY - bh * 0.5, width: 4.5, height: bh)
            let c = (i % 2 == 0) ? magenta : cyan
            context.fill(
                Path(roundedRect: barRect, cornerRadius: 2),
                with: .color(c.opacity(isDark ? 0.60 : 0.36))
            )
        }

        // Upper-right: Holographic stacked prism diamonds
        drawNeonPrism(in: &context, center: CGPoint(x: w * 0.87, y: h * 0.11), rx: w * 0.095, ry: w * 0.065, color: cyan, isDark: isDark)
        drawNeonPrism(in: &context, center: CGPoint(x: w * 0.87, y: h * 0.135), rx: w * 0.070, ry: w * 0.048, color: magenta, isDark: isDark)

        // Bottom: Cyberpunk city skyline silhouette with neon window dots
        drawCyberSkyline(
            in: &context,
            w: w,
            baseY: h,
            maxHeight: h * 0.15,
            silhouetteColor: isDark ? Color(hex: "#060914").opacity(0.88) : violet.opacity(0.14),
            edgeColor: magenta.opacity(isDark ? 0.45 : 0.26),
            windowColor: cyan.opacity(isDark ? 0.72 : 0.40)
        )
    }

    private func drawPendingScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        cyan: Color, magenta: Color, violet: Color
    ) {
        // Upper-left: Glowing Hex Hive cluster
        drawHexCluster(
            in: &context,
            origin: CGPoint(x: w * 0.11, y: h * 0.105),
            radius: 17,
            colorA: cyan,
            colorB: violet,
            isDark: isDark
        )

        // Upper-right: Diagonal warp laser beams + glowing diamond star
        var beam1 = Path()
        beam1.move(to: CGPoint(x: w * 0.72, y: 0))
        beam1.addLine(to: CGPoint(x: w * 1.02, y: h * 0.18))
        context.stroke(beam1, with: .color(cyan.opacity(isDark ? 0.28 : 0.18)), lineWidth: 6)
        context.stroke(beam1, with: .color(cyan.opacity(isDark ? 0.65 : 0.38)), lineWidth: 1.5)

        var beam2 = Path()
        beam2.move(to: CGPoint(x: w * 0.80, y: 0))
        beam2.addLine(to: CGPoint(x: w * 1.04, y: h * 0.14))
        context.stroke(beam2, with: .color(magenta.opacity(isDark ? 0.24 : 0.15)), lineWidth: 5)
        context.stroke(beam2, with: .color(magenta.opacity(isDark ? 0.58 : 0.34)), lineWidth: 1.3)

        // Bottom: Perspective laser horizon
        drawPerspectiveGrid(
            in: &context,
            w: w,
            horizonY: h * 0.855,
            bottomY: h,
            lineColor: violet.opacity(isDark ? 0.38 : 0.25),
            horizonGlow: cyan.opacity(isDark ? 0.55 : 0.32)
        )
    }

    private func drawExtensionsScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        cyan: Color, magenta: Color, violet: Color, emerald: Color
    ) {
        // Upper-right: Dual-tone glowing Hex Hive
        drawHexCluster(
            in: &context,
            origin: CGPoint(x: w * 0.86, y: h * 0.105),
            radius: 19,
            colorA: cyan,
            colorB: magenta,
            isDark: isDark
        )

        // Upper-left: Neon circuit traces
        drawCircuitTrace(
            in: &context,
            points: [
                CGPoint(x: -6, y: h * 0.095),
                CGPoint(x: w * 0.12, y: h * 0.095),
                CGPoint(x: w * 0.18, y: h * 0.132),
                CGPoint(x: w * 0.26, y: h * 0.132)
            ],
            color: emerald,
            isDark: isDark
        )

        // Bottom: Neon synthwave contour waves
        for i in 0..<3 {
            let yBase = h * (0.89 + CGFloat(i) * 0.032)
            var wave = Path()
            wave.move(to: CGPoint(x: 0, y: yBase))
            wave.addCurve(
                to: CGPoint(x: w * 0.5, y: yBase - 14),
                control1: CGPoint(x: w * 0.18, y: yBase - 24),
                control2: CGPoint(x: w * 0.34, y: yBase + 6)
            )
            wave.addCurve(
                to: CGPoint(x: w, y: yBase - 6),
                control1: CGPoint(x: w * 0.68, y: yBase - 28),
                control2: CGPoint(x: w * 0.84, y: yBase + 10)
            )
            let c = i == 0 ? cyan : (i == 1 ? magenta : violet)
            context.stroke(wave, with: .color(c.opacity(isDark ? 0.22 : 0.14)), lineWidth: 5)
            context.stroke(wave, with: .color(c.opacity(isDark ? 0.55 : 0.30)), lineWidth: 1.4)
        }
    }

    private func drawSettingsScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        cyan: Color, magenta: Color, violet: Color
    ) {
        // Upper-right: Glowing dual-prism neon crest
        drawNeonPrism(in: &context, center: CGPoint(x: w * 0.87, y: h * 0.11), rx: w * 0.11, ry: w * 0.085, color: magenta, isDark: isDark)
        drawNeonPrism(in: &context, center: CGPoint(x: w * 0.87, y: h * 0.11), rx: w * 0.068, ry: w * 0.052, color: cyan, isDark: isDark)

        // Upper-left: Slanted holographic prism ribbon
        var ribbon = Path()
        ribbon.move(to: CGPoint(x: -10, y: h * 0.09))
        ribbon.addLine(to: CGPoint(x: w * 0.28, y: h * 0.03))
        ribbon.addLine(to: CGPoint(x: w * 0.32, y: h * 0.06))
        ribbon.addLine(to: CGPoint(x: -10, y: h * 0.12))
        ribbon.closeSubpath()
        context.fill(
            ribbon,
            with: .linearGradient(
                Gradient(colors: [cyan.opacity(isDark ? 0.35 : 0.22), magenta.opacity(isDark ? 0.28 : 0.16)]),
                startPoint: CGPoint(x: 0, y: h * 0.10),
                endPoint: CGPoint(x: w * 0.30, y: h * 0.04)
            )
        )

        // Bottom: Perspective grid + subtle cyber skyline
        drawPerspectiveGrid(
            in: &context,
            w: w,
            horizonY: h * 0.855,
            bottomY: h,
            lineColor: cyan.opacity(isDark ? 0.32 : 0.22),
            horizonGlow: magenta.opacity(isDark ? 0.48 : 0.28)
        )
    }

    // MARK: Neon Primitives

    private func drawSlicedSun(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        topColor: Color,
        bottomColor: Color
    ) {
        var sunCtx = context
        let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        sunCtx.clip(to: circle)

        // Draw horizontal bands with progressively wider gaps toward the bottom
        let slices: [(yFrac: CGFloat, hFrac: CGFloat)] = [
            (-1.0, 0.92),
            (0.02, 0.22),
            (0.32, 0.16),
            (0.56, 0.12),
            (0.76, 0.09),
            (0.92, 0.06)
        ]
        for s in slices {
            let y = center.y + s.yFrac * radius
            let sh = s.hFrac * radius
            let rect = CGRect(x: center.x - radius, y: y, width: radius * 2, height: sh)
            sunCtx.fill(
                Path(rect),
                with: .linearGradient(
                    Gradient(colors: [topColor, bottomColor]),
                    startPoint: CGPoint(x: center.x, y: center.y - radius),
                    endPoint: CGPoint(x: center.x, y: center.y + radius)
                )
            )
        }
    }

    private func drawCircuitTrace(
        in context: inout GraphicsContext,
        points: [CGPoint],
        color: Color,
        isDark: Bool
    ) {
        guard let first = points.first, let last = points.last else { return }
        var path = Path()
        path.move(to: first)
        for pt in points.dropFirst() { path.addLine(to: pt) }
        context.stroke(path, with: .color(color.opacity(isDark ? 0.25 : 0.15)), lineWidth: 5)
        context.stroke(path, with: .color(color.opacity(isDark ? 0.68 : 0.42)), lineWidth: 1.5)
        // Terminal glowing node
        let glowR: CGFloat = 6.5
        context.fill(
            Path(ellipseIn: CGRect(x: last.x - glowR, y: last.y - glowR, width: glowR * 2, height: glowR * 2)),
            with: .color(color.opacity(isDark ? 0.30 : 0.18))
        )
        let coreR: CGFloat = 2.8
        context.fill(
            Path(ellipseIn: CGRect(x: last.x - coreR, y: last.y - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(color.opacity(isDark ? 0.90 : 0.65))
        )
    }

    private func drawPerspectiveGrid(
        in context: inout GraphicsContext,
        w: CGFloat,
        horizonY: CGFloat,
        bottomY: CGFloat,
        lineColor: Color,
        horizonGlow: Color
    ) {
        let vanish = CGPoint(x: w * 0.5, y: horizonY - 26)
        let spanH = bottomY - horizonY

        // Horizon glow line
        var horizon = Path()
        horizon.move(to: CGPoint(x: 0, y: horizonY))
        horizon.addLine(to: CGPoint(x: w, y: horizonY))
        context.stroke(horizon, with: .color(horizonGlow.opacity(0.45)), lineWidth: 6)
        context.stroke(horizon, with: .color(horizonGlow), lineWidth: 1.5)

        // Horizontal perspective lines (exponentially spaced)
        for i in 1...6 {
            let t = pow(CGFloat(i) / 6.0, 1.85)
            let y = horizonY + t * spanH
            var hLine = Path()
            hLine.move(to: CGPoint(x: 0, y: y))
            hLine.addLine(to: CGPoint(x: w, y: y))
            context.stroke(hLine, with: .color(lineColor), lineWidth: 1.0)
        }

        // Converging vertical rails clipped below horizon
        var clipped = context
        clipped.clip(to: Path(CGRect(x: 0, y: horizonY, width: w, height: spanH)))
        for i in -5...5 {
            let bottomX = w * 0.5 + CGFloat(i) * (w * 0.17)
            var ray = Path()
            ray.move(to: vanish)
            ray.addLine(to: CGPoint(x: bottomX, y: bottomY))
            clipped.stroke(ray, with: .color(lineColor), lineWidth: 1.0)
        }
    }

    private func drawCyberSkyline(
        in context: inout GraphicsContext,
        w: CGFloat,
        baseY: CGFloat,
        maxHeight: CGFloat,
        silhouetteColor: Color,
        edgeColor: Color,
        windowColor: Color
    ) {
        let buildings: [(xFrac: CGFloat, wFrac: CGFloat, hFrac: CGFloat)] = [
            (0.00, 0.11, 0.62),
            (0.10, 0.09, 0.88),
            (0.18, 0.12, 0.50),
            (0.29, 0.08, 0.72),
            (0.62, 0.09, 0.68),
            (0.70, 0.12, 0.96),
            (0.81, 0.10, 0.58),
            (0.90, 0.12, 0.80)
        ]
        for b in buildings {
            let bx = w * b.xFrac
            let bw = w * b.wFrac
            let bh = maxHeight * b.hFrac
            let rect = CGRect(x: bx, y: baseY - bh, width: bw, height: bh)
            context.fill(Path(rect), with: .color(silhouetteColor))
            // Top glowing roof edge
            var roof = Path()
            roof.move(to: CGPoint(x: rect.minX, y: rect.minY))
            roof.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            context.stroke(roof, with: .color(edgeColor), lineWidth: 1.4)
            // Tiny glowing windows
            let cols = max(2, Int(bw / 11))
            for r in 0..<3 {
                for c in 0..<cols {
                    if (r + c) % 2 == 0 {
                        let wx = rect.minX + 5 + CGFloat(c) * 9
                        let wy = rect.minY + 8 + CGFloat(r) * 12
                        if wx + 4 < rect.maxX && wy + 4 < baseY {
                            context.fill(Path(CGRect(x: wx, y: wy, width: 4, height: 3)), with: .color(windowColor))
                        }
                    }
                }
            }
        }
    }

    private func drawHexCluster(
        in context: inout GraphicsContext,
        origin: CGPoint,
        radius: CGFloat,
        colorA: Color,
        colorB: Color,
        isDark: Bool
    ) {
        let dx = radius * 1.58
        let dy = radius * 0.92
        let offsets: [(CGPoint, Bool)] = [
            (CGPoint(x: 0, y: 0), true),
            (CGPoint(x: -dx, y: -dy), false),
            (CGPoint(x: dx, y: -dy), false),
            (CGPoint(x: 0, y: dy * 2), false),
            (CGPoint(x: -dx, y: dy), true)
        ]
        for (off, accent) in offsets {
            let c = CGPoint(x: origin.x + off.x, y: origin.y + off.y)
            var hex = Path()
            for i in 0..<6 {
                let angle = CGFloat(i) * (.pi / 3)
                let pt = CGPoint(x: c.x + cos(angle) * radius, y: c.y + sin(angle) * radius)
                if i == 0 { hex.move(to: pt) } else { hex.addLine(to: pt) }
            }
            hex.closeSubpath()
            let tone = accent ? colorB : colorA
            context.fill(hex, with: .color(tone.opacity(isDark ? 0.14 : 0.10)))
            context.stroke(hex, with: .color(tone.opacity(isDark ? 0.58 : 0.34)), lineWidth: 1.3)
        }
    }

    private func drawNeonPrism(
        in context: inout GraphicsContext,
        center: CGPoint,
        rx: CGFloat,
        ry: CGFloat,
        color: Color,
        isDark: Bool
    ) {
        var p = Path()
        p.move(to: CGPoint(x: center.x, y: center.y - ry))
        p.addLine(to: CGPoint(x: center.x + rx, y: center.y))
        p.addLine(to: CGPoint(x: center.x, y: center.y + ry))
        p.addLine(to: CGPoint(x: center.x - rx, y: center.y))
        p.closeSubpath()
        context.fill(p, with: .color(color.opacity(isDark ? 0.12 : 0.08)))
        context.stroke(p, with: .color(color.opacity(isDark ? 0.25 : 0.16)), lineWidth: 5)
        context.stroke(p, with: .color(color.opacity(isDark ? 0.72 : 0.42)), lineWidth: 1.5)
    }
}

// MARK: - 3. Paper Scene Background (Letterpress Editorial Notebook & Japanese Stationery)

/// Five-scene tactile stationery background for the Paper (`纸感`) VIP theme.
/// Uses vermilion bookmark ribbons, perforated postage stamps, postal cancellation marks,
/// watercolor washes, folded dog-eared corners, washi tape, and torn handmade paper silhouettes.
struct PaperSceneBackground: View {
    let variant: AstrolabeSceneVariant
    var animationsActive: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let vermilion = isDark ? Color(hex: "#E0705F") : Color(hex: "#B23A2E")
        let ochre = isDark ? Color(hex: "#D9AE72") : Color(hex: "#C08A3E")
        let pine = isDark ? Color(hex: "#8FBF9F") : Color(hex: "#4A6C58")
        let rule = isDark ? Color(hex: "#4A453D") : Color(hex: "#D6C9B4")
        let paperEdge = isDark ? Color(hex: "#28241E") : Color(hex: "#EFE5D2")

        ZStack {
            // Warm cotton-paper base gradient
            LinearGradient(
                colors: isDark
                    ? [Color(hex: "#1E1B18"), Color(hex: "#191714"), Color(hex: "#151311")]
                    : [Color(hex: "#FDF9F0"), Color(hex: "#FAF3E6"), Color(hex: "#F4EAD8")],
                startPoint: .top,
                endPoint: .bottom
            )

            // Soft watercolor corner wash
            RadialGradient(
                colors: [ochre.opacity(isDark ? 0.10 : 0.14), .clear],
                center: UnitPoint(x: 0.86, y: 0.10),
                startRadius: 12,
                endRadius: 240
            )
            RadialGradient(
                colors: [pine.opacity(isDark ? 0.08 : 0.10), .clear],
                center: UnitPoint(x: 0.14, y: 0.88),
                startRadius: 12,
                endRadius: 250
            )

            Canvas(opaque: false, rendersAsynchronously: true) { context, size in
                let w = size.width
                let h = size.height
                switch variant {
                case .meridianDome:
                    drawTodayScene(in: &context, w: w, h: h, isDark: isDark, vermilion: vermilion, ochre: ochre, pine: pine, rule: rule, paperEdge: paperEdge)
                case .armillaryArchive:
                    drawPastScene(in: &context, w: w, h: h, isDark: isDark, vermilion: vermilion, ochre: ochre, pine: pine, rule: rule, paperEdge: paperEdge)
                case .navigationChart:
                    drawPendingScene(in: &context, w: w, h: h, isDark: isDark, vermilion: vermilion, ochre: ochre, pine: pine, rule: rule, paperEdge: paperEdge)
                case .nebulaConstellations:
                    drawExtensionsScene(in: &context, w: w, h: h, isDark: isDark, vermilion: vermilion, ochre: ochre, pine: pine, rule: rule, paperEdge: paperEdge)
                case .horologyVault:
                    drawSettingsScene(in: &context, w: w, h: h, isDark: isDark, vermilion: vermilion, ochre: ochre, pine: pine, rule: rule, paperEdge: paperEdge)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Paper Scene Compositions

    private func drawTodayScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        vermilion: Color, ochre: Color, pine: Color, rule: Color, paperEdge: Color
    ) {
        // Subtle editorial notebook ruled lines + classic red left margin rule
        drawNotebookRules(in: &context, w: w, h: h, rule: rule.opacity(isDark ? 0.22 : 0.34), marginRed: vermilion.opacity(isDark ? 0.24 : 0.22))

        // Upper-right: Swallowtail vermilion bookmark ribbon hanging from top edge
        drawBookmarkRibbon(
            in: &context,
            x: w * 0.85,
            width: 28,
            length: h * 0.145,
            fill: vermilion.opacity(isDark ? 0.50 : 0.65),
            stitch: Color.white.opacity(isDark ? 0.22 : 0.45)
        )

        // Upper-left: Vintage perforated postage stamp outline + soft red hanko seal
        drawPostageStamp(
            in: &context,
            rect: CGRect(x: w * 0.045, y: h * 0.072, width: 46, height: 56),
            fill: paperEdge.opacity(isDark ? 0.72 : 0.85),
            stroke: rule.opacity(isDark ? 0.55 : 0.85),
            accent: pine.opacity(isDark ? 0.40 : 0.35)
        )
        drawHankoSeal(
            in: &context,
            center: CGPoint(x: w * 0.19, y: h * 0.125),
            radius: 13,
            color: vermilion.opacity(isDark ? 0.42 : 0.40)
        )

        // Bottom-right: Folded dog-eared notebook page corner
        drawFoldedCorner(
            in: &context,
            w: w, h: h,
            foldSize: w * 0.20,
            underFill: rule.opacity(isDark ? 0.32 : 0.45),
            flapFill: paperEdge.opacity(isDark ? 0.90 : 0.98),
            crease: rule.opacity(isDark ? 0.60 : 0.85)
        )
    }

    private func drawPastScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        vermilion: Color, ochre: Color, pine: Color, rule: Color, paperEdge: Color
    ) {
        // Upper-right: Vintage Postal Cancellation Mark (circle postmark + 3 wavy lines)
        drawPostmark(
            in: &context,
            center: CGPoint(x: w * 0.78, y: h * 0.108),
            radius: 24,
            color: vermilion.opacity(isDark ? 0.44 : 0.38)
        )

        // Upper-left: Botanical ink sprig + soft ochre wash
        drawLeafSprig(
            in: &context,
            origin: CGPoint(x: w * 0.06, y: h * 0.135),
            scale: 1.0,
            color: pine.opacity(isDark ? 0.48 : 0.42)
        )

        // Bottom: Torn handmade washi paper deckle edge + binding punch holes
        drawTornWashiEdge(
            in: &context,
            w: w,
            baseY: h * 0.905,
            bottomY: h,
            fill: paperEdge.opacity(isDark ? 0.80 : 0.92),
            edgeLine: rule.opacity(isDark ? 0.45 : 0.65)
        )
    }

    private func drawPendingScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        vermilion: Color, ochre: Color, pine: Color, rule: Color, paperEdge: Color
    ) {
        // Upper-left: Blank vintage postage stamp awaiting a future date
        var tilted = context
        tilted.translateBy(x: w * 0.12, y: h * 0.105)
        tilted.rotate(by: .degrees(-6))
        drawPostageStamp(
            in: &tilted,
            rect: CGRect(x: -24, y: -28, width: 48, height: 56),
            fill: paperEdge.opacity(isDark ? 0.78 : 0.90),
            stroke: rule.opacity(isDark ? 0.58 : 0.88),
            accent: ochre.opacity(isDark ? 0.45 : 0.40)
        )

        // Upper-right: Wax seal with delicate sprig
        drawWaxSeal(
            in: &context,
            center: CGPoint(x: w * 0.87, y: h * 0.112),
            radius: 22,
            fill: vermilion.opacity(isDark ? 0.55 : 0.58),
            rim: ochre.opacity(isDark ? 0.55 : 0.50)
        )

        // Bottom: Layered torn washi paper horizon
        drawTornWashiEdge(
            in: &context,
            w: w,
            baseY: h * 0.885,
            bottomY: h,
            fill: ochre.opacity(isDark ? 0.14 : 0.16),
            edgeLine: ochre.opacity(isDark ? 0.25 : 0.30)
        )
        drawTornWashiEdge(
            in: &context,
            w: w,
            baseY: h * 0.925,
            bottomY: h,
            fill: paperEdge.opacity(isDark ? 0.85 : 0.94),
            edgeLine: rule.opacity(isDark ? 0.45 : 0.65)
        )
    }

    private func drawExtensionsScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        vermilion: Color, ochre: Color, pine: Color, rule: Color, paperEdge: Color
    ) {
        // Upper-right: Translucent angled Washi masking tape strip
        var tapeCtx = context
        tapeCtx.translateBy(x: w * 0.86, y: h * 0.098)
        tapeCtx.rotate(by: .degrees(24))
        let tapeRect = CGRect(x: -44, y: -12, width: 88, height: 24)
        tapeCtx.fill(Path(tapeRect), with: .color(pine.opacity(isDark ? 0.30 : 0.28)))
        // Delicate diagonal stripe pattern on washi tape
        var stripe = Path()
        for x in stride(from: tapeRect.minX + 6, through: tapeRect.maxX - 6, by: 10) {
            stripe.move(to: CGPoint(x: x, y: tapeRect.minY))
            stripe.addLine(to: CGPoint(x: x - 6, y: tapeRect.maxY))
        }
        tapeCtx.stroke(stripe, with: .color(Color.white.opacity(isDark ? 0.12 : 0.35)), lineWidth: 1.4)

        // Upper-left: Short swallowtail bookmark ribbon
        drawBookmarkRibbon(
            in: &context,
            x: w * 0.10,
            width: 24,
            length: h * 0.125,
            fill: ochre.opacity(isDark ? 0.48 : 0.56),
            stitch: Color.white.opacity(isDark ? 0.22 : 0.45)
        )

        // Bottom: Torn washi paper silhouette
        drawTornWashiEdge(
            in: &context,
            w: w,
            baseY: h * 0.905,
            bottomY: h,
            fill: paperEdge.opacity(isDark ? 0.82 : 0.92),
            edgeLine: rule.opacity(isDark ? 0.45 : 0.65)
        )
    }

    private func drawSettingsScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        vermilion: Color, ochre: Color, pine: Color, rule: Color, paperEdge: Color
    ) {
        drawNotebookRules(in: &context, w: w, h: h, rule: rule.opacity(isDark ? 0.18 : 0.28), marginRed: vermilion.opacity(isDark ? 0.22 : 0.20))

        // Upper-right: Vermilion wax seal with trailing silk ribbons
        drawBookmarkRibbon(
            in: &context,
            x: w * 0.86,
            width: 20,
            length: h * 0.165,
            fill: ochre.opacity(isDark ? 0.40 : 0.44),
            stitch: Color.white.opacity(0.25)
        )
        drawWaxSeal(
            in: &context,
            center: CGPoint(x: w * 0.86, y: h * 0.105),
            radius: 23,
            fill: vermilion.opacity(isDark ? 0.58 : 0.65),
            rim: ochre.opacity(isDark ? 0.55 : 0.52)
        )

        // Upper-left: Botanical ink sprig
        drawLeafSprig(
            in: &context,
            origin: CGPoint(x: w * 0.06, y: h * 0.125),
            scale: 0.9,
            color: pine.opacity(isDark ? 0.44 : 0.38)
        )

        // Bottom-right: Folded book page corner
        drawFoldedCorner(
            in: &context,
            w: w, h: h,
            foldSize: w * 0.19,
            underFill: rule.opacity(isDark ? 0.32 : 0.45),
            flapFill: paperEdge.opacity(isDark ? 0.90 : 0.98),
            crease: rule.opacity(isDark ? 0.60 : 0.85)
        )
    }

    // MARK: Paper Primitives

    private func drawNotebookRules(
        in context: inout GraphicsContext,
        w: CGFloat,
        h: CGFloat,
        rule: Color,
        marginRed: Color
    ) {
        var hRules = Path()
        var y: CGFloat = 128
        while y < h - 40 {
            hRules.move(to: CGPoint(x: 0, y: y))
            hRules.addLine(to: CGPoint(x: w, y: y))
            y += 32
        }
        context.stroke(hRules, with: .color(rule), lineWidth: 0.6)

        // Classic double red editorial margin line on the left
        var mLine = Path()
        mLine.move(to: CGPoint(x: 18, y: 0))
        mLine.addLine(to: CGPoint(x: 18, y: h))
        mLine.move(to: CGPoint(x: 21, y: 0))
        mLine.addLine(to: CGPoint(x: 21, y: h))
        context.stroke(mLine, with: .color(marginRed), lineWidth: 0.7)
    }

    private func drawBookmarkRibbon(
        in context: inout GraphicsContext,
        x: CGFloat,
        width: CGFloat,
        length: CGFloat,
        fill: Color,
        stitch: Color
    ) {
        let halfW = width * 0.5
        let notch = width * 0.42
        var ribbon = Path()
        ribbon.move(to: CGPoint(x: x - halfW, y: 0))
        ribbon.addLine(to: CGPoint(x: x + halfW, y: 0))
        ribbon.addLine(to: CGPoint(x: x + halfW, y: length))
        ribbon.addLine(to: CGPoint(x: x, y: length - notch))
        ribbon.addLine(to: CGPoint(x: x - halfW, y: length))
        ribbon.closeSubpath()
        context.fill(ribbon, with: .color(fill))

        // Subtle stitched edge lines
        var st = Path()
        st.move(to: CGPoint(x: x - halfW + 3.5, y: 0))
        st.addLine(to: CGPoint(x: x - halfW + 3.5, y: length - 5))
        st.move(to: CGPoint(x: x + halfW - 3.5, y: 0))
        st.addLine(to: CGPoint(x: x + halfW - 3.5, y: length - 5))
        context.stroke(st, with: .color(stitch), style: StrokeStyle(lineWidth: 0.9, dash: [3, 3]))
    }

    private func drawPostageStamp(
        in context: inout GraphicsContext,
        rect: CGRect,
        fill: Color,
        stroke: Color,
        accent: Color
    ) {
        context.fill(Path(rect), with: .color(fill))
        context.stroke(Path(rect), with: .color(stroke), style: StrokeStyle(lineWidth: 1.2, dash: [3, 2.5]))
        let inner = rect.insetBy(dx: 5, dy: 5)
        context.fill(Path(inner), with: .color(accent.opacity(0.32)))
        context.stroke(Path(inner), with: .color(stroke.opacity(0.75)), lineWidth: 0.8)
    }

    private func drawHankoSeal(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        color: Color
    ) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.stroke(Path(ellipseIn: rect), with: .color(color), lineWidth: 1.8)
        let inner = rect.insetBy(dx: 4, dy: 4)
        context.stroke(Path(roundedRect: inner, cornerRadius: 2), with: .color(color.opacity(0.8)), lineWidth: 1.0)
    }

    private func drawPostmark(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        color: Color
    ) {
        let outer = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let inner = outer.insetBy(dx: 5, dy: 5)
        context.stroke(Path(ellipseIn: outer), with: .color(color), lineWidth: 1.3)
        context.stroke(Path(ellipseIn: inner), with: .color(color.opacity(0.75)), lineWidth: 0.9)
        // Three wavy cancellation lines extending to the right
        for row in -1...1 {
            let y = center.y + CGFloat(row) * 7.5
            var wave = Path()
            let startX = center.x + radius + 5
            wave.move(to: CGPoint(x: startX, y: y))
            for seg in 0..<3 {
                let x0 = startX + CGFloat(seg) * 20
                wave.addCurve(
                    to: CGPoint(x: x0 + 20, y: y),
                    control1: CGPoint(x: x0 + 6, y: y - 4),
                    control2: CGPoint(x: x0 + 14, y: y + 4)
                )
            }
            context.stroke(wave, with: .color(color.opacity(0.85)), lineWidth: 1.1)
        }
    }

    private func drawWaxSeal(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        fill: Color,
        rim: Color
    ) {
        // Organic slightly irregular wax blob
        var wax = Path()
        let lobes = 12
        for i in 0..<lobes {
            let a = (CGFloat(i) / CGFloat(lobes)) * .pi * 2
            let bump: CGFloat = (i % 3 == 0) ? 1.07 : (i % 2 == 0 ? 0.96 : 1.02)
            let pt = CGPoint(x: center.x + cos(a) * radius * bump, y: center.y + sin(a) * radius * bump)
            if i == 0 { wax.move(to: pt) } else { wax.addLine(to: pt) }
        }
        wax.closeSubpath()
        context.fill(wax, with: .color(fill))
        let innerR = radius * 0.72
        context.stroke(
            Path(ellipseIn: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2)),
            with: .color(rim),
            lineWidth: 1.3
        )
    }

    private func drawLeafSprig(
        in context: inout GraphicsContext,
        origin: CGPoint,
        scale: CGFloat,
        color: Color
    ) {
        var stem = Path()
        stem.move(to: origin)
        stem.addQuadCurve(
            to: CGPoint(x: origin.x + 42 * scale, y: origin.y - 36 * scale),
            control: CGPoint(x: origin.x + 14 * scale, y: origin.y - 26 * scale)
        )
        context.stroke(stem, with: .color(color), lineWidth: 1.3)

        let leaves: [(dx: CGFloat, dy: CGFloat, angle: Double)] = [
            (12, -14, -40), (22, -22, 20), (30, -29, -35), (38, -34, 15)
        ]
        for l in leaves {
            var leafCtx = context
            leafCtx.translateBy(x: origin.x + l.dx * scale, y: origin.y + l.dy * scale)
            leafCtx.rotate(by: .degrees(l.angle))
            var leaf = Path()
            leaf.move(to: .zero)
            leaf.addQuadCurve(to: CGPoint(x: 13 * scale, y: 0), control: CGPoint(x: 6 * scale, y: -5 * scale))
            leaf.addQuadCurve(to: .zero, control: CGPoint(x: 6 * scale, y: 5 * scale))
            leafCtx.fill(leaf, with: .color(color.opacity(0.65)))
        }
    }

    private func drawFoldedCorner(
        in context: inout GraphicsContext,
        w: CGFloat,
        h: CGFloat,
        foldSize: CGFloat,
        underFill: Color,
        flapFill: Color,
        crease: Color
    ) {
        // Shadowed underside triangle
        var under = Path()
        under.move(to: CGPoint(x: w - foldSize, y: h))
        under.addLine(to: CGPoint(x: w, y: h - foldSize))
        under.addLine(to: CGPoint(x: w, y: h))
        under.closeSubpath()
        context.fill(under, with: .color(underFill))

        // Folded paper flap
        var flap = Path()
        flap.move(to: CGPoint(x: w - foldSize, y: h))
        flap.addLine(to: CGPoint(x: w - foldSize * 0.88, y: h - foldSize * 0.88))
        flap.addLine(to: CGPoint(x: w, y: h - foldSize))
        flap.closeSubpath()
        context.fill(flap, with: .color(flapFill))
        context.stroke(flap, with: .color(crease), lineWidth: 1.0)
    }

    private func drawTornWashiEdge(
        in context: inout GraphicsContext,
        w: CGFloat,
        baseY: CGFloat,
        bottomY: CGFloat,
        fill: Color,
        edgeLine: Color
    ) {
        var path = Path()
        let steps = 18
        let dx = w / CGFloat(steps)
        path.move(to: CGPoint(x: 0, y: baseY))
        for i in 1...steps {
            let x = CGFloat(i) * dx
            let jitter: CGFloat = sin(CGFloat(i) * 1.7) * 5.5 + cos(CGFloat(i) * 3.1) * 3.0
            path.addLine(to: CGPoint(x: x, y: baseY + jitter))
        }
        var edge = path
        path.addLine(to: CGPoint(x: w, y: bottomY))
        path.addLine(to: CGPoint(x: 0, y: bottomY))
        path.closeSubpath()
        context.fill(path, with: .color(fill))
        context.stroke(edge, with: .color(edgeLine), lineWidth: 0.9)
    }
}

// MARK: - 4. Terminal Scene Background (Retro CRT Phosphor Console & 8-Bit Mainframe)

/// Five-scene retro mainframe background for the Terminal (`终端`) VIP theme.
/// Built around vertical Matrix digital-rain cascades, 8-bit pixel hardware emblems
/// (floppy disk, magnetic tape reel, diamond CPU die, pixel rocket, security shield),
/// and branching vertical circuit stems — with zero horizontal stripes or scanline bands.
struct TerminalSceneBackground: View {
    let variant: AstrolabeSceneVariant
    var animationsActive: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let phosphor = isDark ? Color(hex: "#33FF66") : Color(hex: "#1B7F3B")
        let amber = isDark ? Color(hex: "#FFB000") : Color(hex: "#8F5600")

        ZStack {
            Color.backgroundPrimary

            // Soft corner phosphor glow (both light & dark, zero horizontal banding)
            RadialGradient(
                colors: [phosphor.opacity(isDark ? 0.12 : 0.07), .clear],
                center: UnitPoint(x: 0.88, y: 0.10),
                startRadius: 10,
                endRadius: 280
            )
            RadialGradient(
                colors: [amber.opacity(isDark ? 0.08 : 0.05), .clear],
                center: UnitPoint(x: 0.12, y: 0.90),
                startRadius: 10,
                endRadius: 260
            )

            Canvas(opaque: false, rendersAsynchronously: true) { context, size in
                let w = size.width
                let h = size.height

                // Subtle CRT viewport corner brackets
                drawTerminalCorners(in: &context, w: w, h: h, color: phosphor.opacity(isDark ? 0.28 : 0.22))

                switch variant {
                case .meridianDome:
                    drawTodayScene(in: &context, w: w, h: h, isDark: isDark, phosphor: phosphor, amber: amber)
                case .armillaryArchive:
                    drawPastScene(in: &context, w: w, h: h, isDark: isDark, phosphor: phosphor, amber: amber)
                case .navigationChart:
                    drawPendingScene(in: &context, w: w, h: h, isDark: isDark, phosphor: phosphor, amber: amber)
                case .nebulaConstellations:
                    drawExtensionsScene(in: &context, w: w, h: h, isDark: isDark, phosphor: phosphor, amber: amber)
                case .horologyVault:
                    drawSettingsScene(in: &context, w: w, h: h, isDark: isDark, phosphor: phosphor, amber: amber)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Terminal Scene Compositions

    private func drawTodayScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        phosphor: Color, amber: Color
    ) {
        // Upper-left: Bold pixel prompt `>_` + vertical pixel status dots
        drawPromptGlyph(in: &context, origin: CGPoint(x: w * 0.065, y: h * 0.090), color: phosphor.opacity(isDark ? 0.62 : 0.42))
        for i in 0..<3 {
            let c = (i == 0) ? amber : phosphor
            context.fill(
                Path(CGRect(x: w * 0.065, y: h * 0.125 + CGFloat(i) * 9, width: 4.5, height: 4.5)),
                with: .color(c.opacity(isDark ? 0.55 : 0.36))
            )
        }

        // Upper-right: 8-bit Floppy Disk / Mainframe Cartridge emblem
        drawPixelFloppy(
            in: &context,
            center: CGPoint(x: w * 0.875, y: h * 0.105),
            size: 38,
            phosphor: phosphor.opacity(isDark ? 0.56 : 0.38),
            amber: amber.opacity(isDark ? 0.68 : 0.48)
        )

        // Bottom-left & Bottom-right: Vertical Matrix digital rain droplets
        drawMatrixRain(
            in: &context,
            columns: [
                (x: w * 0.06, topY: h * 0.83, count: 6,amberTip: true),
                (x: w * 0.10, topY: h * 0.86, count: 5, amberTip: false),
                (x: w * 0.90, topY: h * 0.85, count: 5, amberTip: false),
                (x: w * 0.94, topY: h * 0.82, count: 7, amberTip: true)
            ],
            phosphor: phosphor.opacity(isDark ? 0.45 : 0.30),
            amber: amber.opacity(isDark ? 0.62 : 0.44)
        )
    }

    private func drawPastScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        phosphor: Color, amber: Color
    ) {
        // Upper-right: Cascading vertical Matrix digital rain columns (clear of top-left nav button)
        drawMatrixRain(
            in: &context,
            columns: [
                (x: w * 0.77, topY: h * 0.065, count: 5, amberTip: false),
                (x: w * 0.82, topY: h * 0.055, count: 8, amberTip: true),
                (x: w * 0.87, topY: h * 0.070, count: 6, amberTip: false),
                (x: w * 0.92, topY: h * 0.060, count: 9, amberTip: true)
            ],
            phosphor: phosphor.opacity(isDark ? 0.52 : 0.34),
            amber: amber.opacity(isDark ? 0.68 : 0.48)
        )

        // Upper-left (below nav bar button zone): Retro magnetic tape reel emblem
        drawTapeReel(
            in: &context,
            center: CGPoint(x: w * 0.09, y: h * 0.155),
            radius: 17,
            phosphor: phosphor.opacity(isDark ? 0.46 : 0.32),
            amber: amber.opacity(isDark ? 0.58 : 0.40)
        )

        // Bottom corners: 8-bit Pixel Hourglass + vertical rain droplets
        drawPixelHourglass(
            in: &context,
            center: CGPoint(x: w * 0.10, y: h * 0.90),
            size: 28,
            phosphor: phosphor.opacity(isDark ? 0.42 : 0.28),
            amber: amber.opacity(isDark ? 0.55 : 0.38)
        )
        drawMatrixRain(
            in: &context,
            columns: [
                (x: w * 0.89, topY: h * 0.84, count: 6, amberTip: false),
                (x: w * 0.94, topY: h * 0.82, count: 7, amberTip: true)
            ],
            phosphor: phosphor.opacity(isDark ? 0.42 : 0.28),
            amber: amber.opacity(isDark ? 0.58 : 0.40)
        )
    }

    private func drawPendingScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        phosphor: Color, amber: Color
    ) {
        // Safe zones clear of top-left `月历` pill and top-right `+` circle button:
        // Upper-left inner safe zone: 8-bit Pixel Cursor / Vector Glider
        drawPixelGlider(
            in: &context,
            center: CGPoint(x: w * 0.31, y: h * 0.082),
            cell: 5.5,
            phosphor: phosphor.opacity(isDark ? 0.54 : 0.36),
            amber: amber.opacity(isDark ? 0.68 : 0.46)
        )

        // Upper-right inner safe zone + right margin vertical droplets below `+` button
        drawPixelStar(
            in: &context,
            center: CGPoint(x: w * 0.71, y: h * 0.082),
            arm: 9,
            color: amber.opacity(isDark ? 0.65 : 0.45)
        )
        drawMatrixRain(
            in: &context,
            columns: [
                (x: w * 0.90, topY: h * 0.135, count: 5, amberTip: false),
                (x: w * 0.94, topY: h * 0.125, count: 7, amberTip: true)
            ],
            phosphor: phosphor.opacity(isDark ? 0.46 : 0.30),
            amber: amber.opacity(isDark ? 0.62 : 0.42)
        )

        // Bottom-left & Bottom-right: Vertical branching circuit tree stems (zero horizontal bars)
        drawVerticalCircuitTree(
            in: &context,
            rootX: w * 0.08,
            bottomY: h,
            height: h * 0.16,
            branchRight: true,
            phosphor: phosphor.opacity(isDark ? 0.42 : 0.28),
            amber: amber.opacity(isDark ? 0.62 : 0.44)
        )
        drawVerticalCircuitTree(
            in: &context,
            rootX: w * 0.92,
            bottomY: h,
            height: h * 0.15,
            branchRight: false,
            phosphor: phosphor.opacity(isDark ? 0.42 : 0.28),
            amber: amber.opacity(isDark ? 0.62 : 0.44)
        )
    }

    private func drawExtensionsScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        phosphor: Color, amber: Color
    ) {
        // Upper-right: 45-degree rotated Diamond Microprocessor Die
        drawDiamondChip(
            in: &context,
            center: CGPoint(x: w * 0.87, y: h * 0.105),
            radius: 22,
            phosphor: phosphor.opacity(isDark ? 0.56 : 0.38),
            amber: amber.opacity(isDark ? 0.68 : 0.48)
        )

        // Upper-left: Vertical binary droplet columns
        drawMatrixRain(
            in: &context,
            columns: [
                (x: w * 0.06, topY: h * 0.072, count: 6, amberTip: true),
                (x: w * 0.10, topY: h * 0.082, count: 4, amberTip: false),
                (x: w * 0.14, topY: h * 0.068, count: 5, amberTip: false)
            ],
            phosphor: phosphor.opacity(isDark ? 0.48 : 0.32),
            amber: amber.opacity(isDark ? 0.64 : 0.44)
        )

        // Bottom corners: Vertical circuit tree stems
        drawVerticalCircuitTree(
            in: &context,
            rootX: w * 0.07,
            bottomY: h,
            height: h * 0.14,
            branchRight: true,
            phosphor: phosphor.opacity(isDark ? 0.38 : 0.26),
            amber: amber.opacity(isDark ? 0.58 : 0.40)
        )
        drawVerticalCircuitTree(
            in: &context,
            rootX: w * 0.93,
            bottomY: h,
            height: h * 0.14,
            branchRight: false,
            phosphor: phosphor.opacity(isDark ? 0.38 : 0.26),
            amber: amber.opacity(isDark ? 0.58 : 0.40)
        )
    }

    private func drawSettingsScene(
        in context: inout GraphicsContext, w: CGFloat, h: CGFloat, isDark: Bool,
        phosphor: Color, amber: Color
    ) {
        // Upper-right: 8-bit Security Shield / Keyblock emblem
        let cx = w * 0.875
        let cy = h * 0.105
        var shield = Path()
        shield.move(to: CGPoint(x: cx - 18, y: cy - 18))
        shield.addLine(to: CGPoint(x: cx + 18, y: cy - 18))
        shield.addLine(to: CGPoint(x: cx + 18, y: cy + 4))
        shield.addLine(to: CGPoint(x: cx, y: cy + 22))
        shield.addLine(to: CGPoint(x: cx - 18, y: cy + 4))
        shield.closeSubpath()
        context.fill(shield, with: .color(phosphor.opacity(isDark ? 0.12 : 0.08)))
        context.stroke(shield, with: .color(phosphor.opacity(isDark ? 0.58 : 0.40)), lineWidth: 1.5)
        context.fill(Path(CGRect(x: cx - 4, y: cy - 6, width: 8, height: 8)), with: .color(amber.opacity(isDark ? 0.72 : 0.50)))
        context.fill(Path(CGRect(x: cx - 2, y: cy + 2, width: 4, height: 8)), with: .color(amber.opacity(isDark ? 0.72 : 0.50)))

        // Upper-left: Prompt `>_`
        drawPromptGlyph(in: &context, origin: CGPoint(x: w * 0.065, y: h * 0.088), color: phosphor.opacity(isDark ? 0.54 : 0.38))

        // Bottom corners: Vertical Matrix rain droplets (no horizontal oscilloscope)
        drawMatrixRain(
            in: &context,
            columns: [
                (x: w * 0.06, topY: h * 0.83, count: 6, amberTip: true),
                (x: w * 0.10, topY: h * 0.86, count: 4, amberTip: false),
                (x: w * 0.90, topY: h * 0.85, count: 5, amberTip: false),
                (x: w * 0.94, topY: h * 0.82, count: 7, amberTip: true)
            ],
            phosphor: phosphor.opacity(isDark ? 0.42 : 0.28),
            amber: amber.opacity(isDark ? 0.58 : 0.40)
        )
    }

    // MARK: Terminal Primitives

    private func drawTerminalCorners(in context: inout GraphicsContext, w: CGFloat, h: CGFloat, color: Color) {
        let pad: CGFloat = 10
        let arm: CGFloat = 16
        var p = Path()
        // Top-left
        p.move(to: CGPoint(x: pad, y: 52 + arm))
        p.addLine(to: CGPoint(x: pad, y: 52))
        p.addLine(to: CGPoint(x: pad + arm, y: 52))
        // Top-right
        p.move(to: CGPoint(x: w - pad - arm, y: 52))
        p.addLine(to: CGPoint(x: w - pad, y: 52))
        p.addLine(to: CGPoint(x: w - pad, y: 52 + arm))
        // Bottom-left
        p.move(to: CGPoint(x: pad, y: h - 24 - arm))
        p.addLine(to: CGPoint(x: pad, y: h - 24))
        p.addLine(to: CGPoint(x: pad + arm, y: h - 24))
        // Bottom-right
        p.move(to: CGPoint(x: w - pad - arm, y: h - 24))
        p.addLine(to: CGPoint(x: w - pad, y: h - 24))
        p.addLine(to: CGPoint(x: w - pad, y: h - 24 - arm))
        context.stroke(p, with: .color(color), lineWidth: 1.4)
    }

    private func drawPromptGlyph(in context: inout GraphicsContext, origin: CGPoint, color: Color) {
        var chev = Path()
        chev.move(to: CGPoint(x: origin.x, y: origin.y))
        chev.addLine(to: CGPoint(x: origin.x + 10, y: origin.y + 7.5))
        chev.addLine(to: CGPoint(x: origin.x, y: origin.y + 15))
        context.stroke(chev, with: .color(color), lineWidth: 2.3)
        // Blinking block cursor (vertical rectangle rather than wide horizontal bar)
        context.fill(Path(CGRect(x: origin.x + 15, y: origin.y + 2, width: 7, height: 13)), with: .color(color.opacity(0.75)))
    }

    private func drawMatrixRain(
        in context: inout GraphicsContext,
        columns: [(x: CGFloat, topY: CGFloat, count: Int, amberTip: Bool)],
        phosphor: Color,
        amber: Color
    ) {
        for col in columns {
            for i in 0..<col.count {
                let progress = Double(i + 1) / Double(col.count)
                let y = col.topY + CGFloat(i) * 9.5
                let isTip = (i == col.count - 1)
                let c = (isTip && col.amberTip) ? amber : phosphor
                let rect = CGRect(x: col.x, y: y, width: 4.5, height: 5.5)
                context.fill(Path(rect), with: .color(c.opacity(0.22 + progress * 0.78)))
            }
        }
    }

    private func drawPixelFloppy(
        in context: inout GraphicsContext,
        center: CGPoint,
        size: CGFloat,
        phosphor: Color,
        amber: Color
    ) {
        let half = size * 0.5
        let cut: CGFloat = 7
        var body = Path()
        body.move(to: CGPoint(x: center.x - half, y: center.y - half))
        body.addLine(to: CGPoint(x: center.x + half - cut, y: center.y - half))
        body.addLine(to: CGPoint(x: center.x + half, y: center.y - half + cut))
        body.addLine(to: CGPoint(x: center.x + half, y: center.y + half))
        body.addLine(to: CGPoint(x: center.x - half, y: center.y + half))
        body.closeSubpath()
        context.fill(body, with: .color(phosphor.opacity(0.14)))
        context.stroke(body, with: .color(phosphor), lineWidth: 1.4)

        // Top metal shutter
        let shutter = CGRect(x: center.x - half * 0.45, y: center.y - half, width: size * 0.46, height: size * 0.34)
        context.stroke(Path(shutter), with: .color(phosphor), lineWidth: 1.1)

        // Amber write-protect notch
        let notch = CGRect(x: center.x - half + 5, y: center.y + half - 10, width: 6, height: 6)
        context.fill(Path(notch), with: .color(amber))
    }

    private func drawTapeReel(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        phosphor: Color,
        amber: Color
    ) {
        let outer = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: outer), with: .color(phosphor.opacity(0.12)))
        context.stroke(Path(ellipseIn: outer), with: .color(phosphor), lineWidth: 1.4)

        let hubR: CGFloat = 4.5
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - hubR, y: center.y - hubR, width: hubR * 2, height: hubR * 2)),
            with: .color(amber)
        )
        for i in 0..<3 {
            let a = CGFloat(i) * (.pi * 2 / 3) - .pi / 2
            var spoke = Path()
            spoke.move(to: CGPoint(x: center.x + cos(a) * (hubR + 1), y: center.y + sin(a) * (hubR + 1)))
            spoke.addLine(to: CGPoint(x: center.x + cos(a) * (radius - 2), y: center.y + sin(a) * (radius - 2)))
            context.stroke(spoke, with: .color(phosphor), lineWidth: 1.3)
        }
    }

    private func drawPixelHourglass(
        in context: inout GraphicsContext,
        center: CGPoint,
        size: CGFloat,
        phosphor: Color,
        amber: Color
    ) {
        let half = size * 0.5
        var glass = Path()
        glass.move(to: CGPoint(x: center.x - half, y: center.y - half))
        glass.addLine(to: CGPoint(x: center.x + half, y: center.y - half))
        glass.addLine(to: CGPoint(x: center.x + 3, y: center.y))
        glass.addLine(to: CGPoint(x: center.x + half, y: center.y + half))
        glass.addLine(to: CGPoint(x: center.x - half, y: center.y + half))
        glass.addLine(to: CGPoint(x: center.x - 3, y: center.y))
        glass.closeSubpath()
        context.fill(glass, with: .color(phosphor.opacity(0.12)))
        context.stroke(glass, with: .color(phosphor), lineWidth: 1.3)
        // Falling amber sand pixels
        context.fill(Path(CGRect(x: center.x - 2, y: center.y - 5, width: 4, height: 4)), with: .color(amber))
        context.fill(Path(CGRect(x: center.x - 4, y: center.y + half - 6, width: 8, height: 4)), with: .color(amber))
    }

    private func drawPixelGlider(
        in context: inout GraphicsContext,
        center: CGPoint,
        cell: CGFloat,
        phosphor: Color,
        amber: Color
    ) {
        // Classic Conway's Game of Life glider pattern (5 pixel cells)
        let gap: CGFloat = 2
        let step = cell + gap
        let cells: [(Int, Int, Bool)] = [
            (1, 0, true),
            (2, 1, false),
            (0, 2, false), (1, 2, false), (2, 2, false)
        ]
        for (gx, gy, isAmber) in cells {
            let x = center.x + CGFloat(gx - 1) * step - cell * 0.5
            let y = center.y + CGFloat(gy - 1) * step - cell * 0.5
            context.fill(
                Path(CGRect(x: x, y: y, width: cell, height: cell)),
                with: .color(isAmber ? amber : phosphor)
            )
        }
    }

    private func drawPixelStar(
        in context: inout GraphicsContext,
        center: CGPoint,
        arm: CGFloat,
        color: Color
    ) {
        context.fill(Path(CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5)), with: .color(color))
        let offsets: [CGPoint] = [
            CGPoint(x: 0, y: -arm), CGPoint(x: 0, y: arm),
            CGPoint(x: -arm, y: 0), CGPoint(x: arm, y: 0)
        ]
        for off in offsets {
            context.fill(
                Path(CGRect(x: center.x + off.x - 2, y: center.y + off.y - 2, width: 4, height: 4)),
                with: .color(color.opacity(0.75))
            )
        }
    }

    private func drawDiamondChip(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        phosphor: Color,
        amber: Color
    ) {
        var diamond = Path()
        diamond.move(to: CGPoint(x: center.x, y: center.y - radius))
        diamond.addLine(to: CGPoint(x: center.x + radius, y: center.y))
        diamond.addLine(to: CGPoint(x: center.x, y: center.y + radius))
        diamond.addLine(to: CGPoint(x: center.x - radius, y: center.y))
        diamond.closeSubpath()
        context.fill(diamond, with: .color(phosphor.opacity(0.14)))
        context.stroke(diamond, with: .color(phosphor), lineWidth: 1.5)

        // Inner amber core
        let coreR = radius * 0.38
        var core = Path()
        core.move(to: CGPoint(x: center.x, y: center.y - coreR))
        core.addLine(to: CGPoint(x: center.x + coreR, y: center.y))
        core.addLine(to: CGPoint(x: center.x, y: center.y + coreR))
        core.addLine(to: CGPoint(x: center.x - coreR, y: center.y))
        core.closeSubpath()
        context.fill(core, with: .color(amber))
    }

    private func drawVerticalCircuitTree(
        in context: inout GraphicsContext,
        rootX: CGFloat,
        bottomY: CGFloat,
        height: CGFloat,
        branchRight: Bool,
        phosphor: Color,
        amber: Color
    ) {
        let dir: CGFloat = branchRight ? 1 : -1
        let topY = bottomY - height
        let branch1Y = bottomY - height * 0.55
        let branch2Y = bottomY - height * 0.82

        var stem = Path()
        // Main vertical trunk
        stem.move(to: CGPoint(x: rootX, y: bottomY))
        stem.addLine(to: CGPoint(x: rootX, y: topY))
        // Diagonal 45-degree branch 1 + vertical tip
        stem.move(to: CGPoint(x: rootX, y: branch1Y))
        stem.addLine(to: CGPoint(x: rootX + dir * 18, y: branch1Y - 18))
        stem.addLine(to: CGPoint(x: rootX + dir * 18, y: branch1Y - 34))
        // Diagonal 45-degree branch 2
        stem.move(to: CGPoint(x: rootX, y: branch2Y))
        stem.addLine(to: CGPoint(x: rootX + dir * 12, y: branch2Y - 12))
        context.stroke(stem, with: .color(phosphor), lineWidth: 1.4)

        // Glowing square nodes at tips
        let tips: [(CGPoint, Bool)] = [
            (CGPoint(x: rootX, y: topY), true),
            (CGPoint(x: rootX + dir * 18, y: branch1Y - 34), false),
            (CGPoint(x: rootX + dir * 12, y: branch2Y - 12), false)
        ]
        for (pt, isAmber) in tips {
            context.fill(
                Path(CGRect(x: pt.x - 3, y: pt.y - 3, width: 6, height: 6)),
                with: .color(isAmber ? amber : phosphor)
            )
        }
    }
}

// MARK: - 8. Celadon Scene Background (Song Dynasty Ru-Ware Ice-Crackle & Kintsugi Gold)

/// Five-realm Song Dynasty Ru-ware porcelain backdrop for the Celadon (`青瓷`) VIP theme:
/// translucent celadon glaze wash, ultra-delicate geometric ice-crackle (冰裂纹 / 开片)
/// hairlines, and a single subtle Kintsugi gold seam catching light near the corners.
struct CeladonSceneBackground: View {
    let variant: AstrolabeSceneVariant
    var animationsActive: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let crackleColor = isDark ? Color(hex: "#4A8185") : Color(hex: "#6F9C95")
        let kintsugiGold = isDark ? Color(hex: "#E6BC72") : Color(hex: "#C59342")
        let glazeTop = isDark ? Color(hex: "#0A1719") : Color(hex: "#C8DFD7")
        let glazeMid = isDark ? Color(hex: "#102428") : Color(hex: "#DFECE7")
        let glazeBottom = isDark ? Color(hex: "#0B191C") : Color(hex: "#C5DDD5")

        ZStack {
            LinearGradient(
                colors: [glazeTop, glazeMid, glazeBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Porcelain glaze luster blooming from top-right
            RadialGradient(
                colors: [
                    (isDark ? Color(hex: "#275A5F") : Color.white).opacity(isDark ? 0.30 : 0.62),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 8,
                endRadius: 360
            )

            Canvas(opaque: false, rendersAsynchronously: true) { context, size in
                let w = size.width
                let h = size.height

                // Faint Song celadon lotus-petal medallion behind upper-left header
                let medalCenter = CGPoint(x: w * 0.14, y: h * 0.11)
                let medalR = w * 0.19
                context.stroke(
                    Path(ellipseIn: CGRect(x: medalCenter.x - medalR, y: medalCenter.y - medalR, width: medalR * 2, height: medalR * 2)),
                    with: .color(crackleColor.opacity(isDark ? 0.16 : 0.22)),
                    lineWidth: 0.9
                )
                context.stroke(
                    Path(ellipseIn: CGRect(x: medalCenter.x - medalR * 0.72, y: medalCenter.y - medalR * 0.72, width: medalR * 1.44, height: medalR * 1.44)),
                    with: .color(kintsugiGold.opacity(isDark ? 0.18 : 0.22)),
                    lineWidth: 0.7
                )

                // Visible porcelain ice-crackle (开片冰裂纹) + Kintsugi gold seams at upper-right & lower-left
                drawCrackleNetwork(
                    in: &context,
                    origin: CGPoint(x: w * 0.98, y: h * 0.03),
                    scale: min(w, h) * 0.44,
                    mirrorX: true,
                    crackleColor: crackleColor.opacity(isDark ? 0.36 : 0.42),
                    kintsugiColor: kintsugiGold.opacity(isDark ? 0.50 : 0.56)
                )

                drawCrackleNetwork(
                    in: &context,
                    origin: CGPoint(x: w * 0.02, y: h * 0.93),
                    scale: min(w, h) * 0.38,
                    mirrorX: false,
                    crackleColor: crackleColor.opacity(isDark ? 0.28 : 0.34),
                    kintsugiColor: kintsugiGold.opacity(isDark ? 0.36 : 0.40)
                )

                // Craggy misty Song mountain horizon at bottom of screen
                var mountain = Path()
                mountain.move(to: CGPoint(x: 0, y: h))
                mountain.addLine(to: CGPoint(x: 0, y: h * 0.91))
                mountain.addLine(to: CGPoint(x: w * 0.14, y: h * 0.865))
                mountain.addLine(to: CGPoint(x: w * 0.28, y: h * 0.90))
                mountain.addLine(to: CGPoint(x: w * 0.46, y: h * 0.875))
                mountain.addLine(to: CGPoint(x: w * 0.68, y: h * 0.915))
                mountain.addLine(to: CGPoint(x: w * 0.86, y: h * 0.86))
                mountain.addLine(to: CGPoint(x: w, y: h * 0.895))
                mountain.addLine(to: CGPoint(x: w, y: h))
                mountain.closeSubpath()

                context.fill(
                    mountain,
                    with: .color((isDark ? Color(hex: "#1C4247") : Color(hex: "#8BB3AA")).opacity(isDark ? 0.34 : 0.26))
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawCrackleNetwork(
        in context: inout GraphicsContext,
        origin: CGPoint,
        scale: CGFloat,
        mirrorX: Bool,
        crackleColor: Color,
        kintsugiColor: Color
    ) {
        let sx: CGFloat = mirrorX ? -scale : scale
        let sy: CGFloat = mirrorX ? scale : -scale

        func pt(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + nx * sx, y: origin.y + ny * sy)
        }

        // Primary porcelain crackle polygon facets
        let segments: [(CGPoint, CGPoint)] = [
            (pt(0.00, 0.05), pt(0.28, 0.22)),
            (pt(0.28, 0.22), pt(0.56, 0.16)),
            (pt(0.28, 0.22), pt(0.36, 0.52)),
            (pt(0.36, 0.52), pt(0.70, 0.46)),
            (pt(0.36, 0.52), pt(0.14, 0.78)),
            (pt(0.56, 0.16), pt(0.84, 0.30)),
            (pt(0.70, 0.46), pt(0.95, 0.62)),
            (pt(0.14, 0.78), pt(0.48, 0.88))
        ]
        var crackle = Path()
        for (a, b) in segments {
            crackle.move(to: a)
            crackle.addLine(to: b)
        }
        context.stroke(crackle, with: .color(crackleColor), lineWidth: 0.75)

        // Single delicate Kintsugi gold repaired seam along the main diagonal
        var seam = Path()
        seam.move(to: pt(0.00, 0.05))
        seam.addLine(to: pt(0.28, 0.22))
        seam.addLine(to: pt(0.36, 0.52))
        seam.addLine(to: pt(0.70, 0.46))
        context.stroke(
            seam,
            with: .color(kintsugiColor),
            style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round)
        )
    }
}
