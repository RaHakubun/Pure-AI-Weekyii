import SwiftUI
import UIKit

// MARK: - 魔戒 glyph set

/// Hand-drawn icons for the 魔戒 theme. Each glyph is a prop seen in the films,
/// authored on a 24 × 24 grid with round caps so it reads like an engraved line
/// at any size and takes the current foreground style (ink, status colour, gold).
/// No glyph glows; only the ring artwork on 当下 is lit.
enum LotrGlyph: String, CaseIterable {
    /// 当下 / focus: the One Ring, a band with visible thickness.
    case ring
    /// 过去: the Red Book of Westmarch.
    case redBook
    /// 未来 / 本周 / postpone: a rolled map of Middle-earth with a route.
    case map
    /// 扩展: the Phial of Galadriel.
    case phial
    /// 我的 / settings: the leaf-of-Lórien brooch.
    case brooch
    /// Regular tasks: Sting.
    case sting
    /// DDL tasks: Mount Doom.
    case mountDoom
    /// Leisure tasks: a hobbit's long-stemmed pipe.
    case pipe
    /// Frozen tasks: the snow-bound peak of Caradhras.
    case caradhras
    /// In progress: a lit beacon of Gondor.
    case beacon
    /// Completed / done: the White Tree of Gondor.
    case whiteTree
    /// Start time: the hourglass on Bilbo's desk.
    case hourglass
    /// Date line / drafting: Bilbo's quill.
    case quill
    /// Origin chips: a letter under a wax seal.
    case letter

    /// The SF Symbols a call site may pass that this set redraws.
    init?(systemName: String) {
        switch systemName {
        case "target": self = .ring
        case "sun.max", "sun.max.fill": self = .ring
        case "clock.arrow.circlepath": self = .redBook
        case "clock", "clock.fill": self = .hourglass
        case "calendar", "calendar.badge.clock", "calendar.badge.plus": self = .map
        case "calendar.badge.checkmark": self = .whiteTree
        case "square.grid.2x2", "circle.grid.2x2": self = .phial
        case "gearshape": self = .brooch
        case "snowflake": self = .caradhras
        case "checkmark.circle", "checkmark.circle.fill", "checkmark.seal.fill": self = .whiteTree
        case "leaf", "leaf.fill": self = .pipe
        case "flame", "flame.fill": self = .beacon
        case "folder", "folder.fill": self = .letter
        case "hourglass", "hourglass.circle", "hourglass.circle.fill": self = .hourglass
        case "repeat", "repeat.circle", "repeat.circle.fill": self = .pipe
        case "bandage", "bandage.fill": self = .brooch
        default: return nil
        }
    }

    /// The glyph for a built-in task type that still uses its shipped icon.
    init?(builtInType kind: TaskType, iconName: String) {
        guard iconName == kind.iconName else { return nil }
        switch kind {
        case .regular: self = .sting
        case .ddl: self = .mountDoom
        case .leisure: self = .pipe
        }
    }

    /// The glyph pressed into a day-status wax seal.
    init(status: DayStatus) {
        switch status {
        case .empty: self = .hourglass
        case .draft: self = .quill
        case .execute: self = .beacon
        case .completed: self = .whiteTree
        case .expired: self = .mountDoom
        }
    }

    /// Stroke width on the 24 pt grid.
    fileprivate var lineWidth: CGFloat { 1.6 }
}

// MARK: - Drawing

private struct LotrGlyphShape: Shape {
    enum Layer {
        case stroke
        case fill
    }

    let glyph: LotrGlyph
    let layer: Layer

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        guard side > 0 else { return Path() }
        let scale = side / 24
        let path = layer == .stroke ? strokePath : fillPath
        let transform = CGAffineTransform(
            translationX: rect.midX - 12 * scale,
            y: rect.midY - 12 * scale
        )
        .scaledBy(x: scale, y: scale)
        return path.applying(transform)
    }

    private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x, y: y)
    }

    private func line(_ path: inout Path, _ points: [CGPoint]) {
        guard let first = points.first else { return }
        path.move(to: first)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
    }

    private func dot(_ path: inout Path, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        path.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private var strokePath: Path {
        var path = Path()
        switch glyph {
        case .ring:
            path.addEllipse(in: CGRect(x: 2.8, y: 6.2, width: 18.4, height: 12.8))
            path.addEllipse(in: CGRect(x: 5.6, y: 7.7, width: 12.8, height: 7.4))
        case .redBook:
            // Cover, spine, raised bands, strap clasp, tooled lozenge, title lines.
            path.move(to: p(6.5, 3))
            path.addLine(to: p(17.5, 3))
            path.addQuadCurve(to: p(19, 4.5), control: p(19, 3))
            path.addLine(to: p(19, 19.5))
            path.addQuadCurve(to: p(17.5, 21), control: p(19, 21))
            path.addLine(to: p(6.5, 21))
            path.move(to: p(6.5, 3))
            path.addQuadCurve(to: p(4.5, 5), control: p(4.5, 3))
            path.addLine(to: p(4.5, 19))
            path.addQuadCurve(to: p(6.5, 21), control: p(4.5, 21))
            path.closeSubpath()
            line(&path, [p(4.6, 7.5), p(6.5, 7.5)])
            line(&path, [p(4.6, 16.5), p(6.5, 16.5)])
            line(&path, [p(19, 10.2), p(15.8, 10.2), p(15.8, 13.8), p(19, 13.8)])
            line(&path, [p(10, 8.2), p(12.2, 6.2), p(14.4, 8.2), p(12.2, 10.2)])
            path.closeSubpath()
            line(&path, [p(9.5, 13.5), p(14.7, 13.5)])
            line(&path, [p(9.5, 16), p(13.1, 16)])
        case .map:
            line(&path, [p(5, 5.5), p(19, 5.5)])
            line(&path, [p(5, 18.5), p(19, 18.5)])
            path.addRoundedRect(in: CGRect(x: 2.8, y: 4.2, width: 2.6, height: 15.6), cornerSize: CGSize(width: 1.3, height: 1.3))
            path.addRoundedRect(in: CGRect(x: 18.6, y: 4.2, width: 2.6, height: 15.6), cornerSize: CGSize(width: 1.3, height: 1.3))
            line(&path, [p(8, 11.5), p(9.8, 8.9), p(11.4, 11.2), p(12.8, 9.4), p(14.4, 11.5)])
            // Dashed route towards the destination mark.
            line(&path, [p(8.2, 15.8), p(9.2, 15.65)])
            line(&path, [p(10.4, 15.3), p(11.2, 14.9)])
            line(&path, [p(12.2, 14.5), p(13.1, 14.4)])
            line(&path, [p(14.6, 13.4), p(16.4, 15.2)])
            line(&path, [p(16.4, 13.4), p(14.6, 15.2)])
        case .phial:
            line(&path, [p(9.6, 3.2), p(14.4, 3.2)])
            line(&path, [p(10.6, 3.2), p(10.6, 6.8)])
            line(&path, [p(13.4, 3.2), p(13.4, 6.8)])
            path.move(to: p(10.6, 6.8))
            path.addCurve(to: p(5.8, 13.6), control1: p(7.3, 8), control2: p(5.8, 10.7))
            path.addCurve(to: p(12, 19.8), control1: p(5.8, 17.02), control2: p(8.58, 19.8))
            path.addCurve(to: p(18.2, 13.6), control1: p(15.42, 19.8), control2: p(18.2, 17.02))
            path.addCurve(to: p(13.4, 6.8), control1: p(18.2, 10.7), control2: p(16.7, 8))
        case .brooch:
            path.move(to: p(12, 5.2))
            path.addCurve(to: p(12, 21), control1: p(16.4, 7.8), control2: p(18.1, 12.3))
            path.addCurve(to: p(12, 5.2), control1: p(5.9, 12.3), control2: p(7.6, 7.8))
            path.closeSubpath()
            line(&path, [p(12, 7.5), p(12, 19.5)])
            line(&path, [p(10, 9.6), p(12, 11.2), p(14, 9.6)])
            line(&path, [p(9.6, 12.8), p(12, 14.6), p(14.4, 12.8)])
            path.move(to: p(12, 5.2))
            path.addCurve(to: p(14.8, 2.8), control1: p(12, 3.6), control2: p(13.2, 2.6))
        case .sting:
            line(&path, [p(12, 2.2), p(13.7, 6), p(13.3, 14.6), p(10.7, 14.6), p(10.3, 6)])
            path.closeSubpath()
            line(&path, [p(12, 5), p(12, 13.4)])
            path.move(to: p(7.4, 16.8))
            path.addCurve(to: p(12, 14.6), control1: p(8.6, 15.2), control2: p(10.2, 14.6))
            path.addCurve(to: p(16.6, 16.8), control1: p(13.8, 14.6), control2: p(15.4, 15.2))
            line(&path, [p(12, 15), p(12, 19.2)])
            path.addEllipse(in: CGRect(x: 10.7, y: 19.3, width: 2.6, height: 2.6))
        case .mountDoom:
            line(&path, [p(2.5, 20.5), p(9.4, 8.2), p(14.6, 8.2), p(21.5, 20.5)])
            path.closeSubpath()
            line(&path, [p(12, 8.2), p(11.2, 11.2), p(12.8, 13.6), p(11.6, 16.8), p(12.5, 19.4)])
            path.move(to: p(11, 5.6))
            path.addCurve(to: p(12.2, 4), control1: p(9.8, 4.6), control2: p(11.2, 3.4))
            path.addCurve(to: p(14.8, 4.8), control1: p(13, 2.6), control2: p(15.2, 3.2))
        case .pipe:
            path.move(to: p(2.6, 10.4))
            path.addCurve(to: p(14.2, 13.5), control1: p(7, 12.8), control2: p(10.6, 13.7))
            line(&path, [p(14, 13.6), p(14, 10.2), p(20.2, 10.2), p(20.2, 13.6)])
            path.addCurve(to: p(17.1, 16.7), control1: p(20.2, 15.31), control2: p(18.81, 16.7))
            path.addCurve(to: p(14, 13.6), control1: p(15.39, 16.7), control2: p(14, 15.31))
            path.move(to: p(17.1, 8))
            path.addCurve(to: p(16.9, 4.4), control1: p(15.7, 6.8), control2: p(17.9, 5.8))
            path.addCurve(to: p(16.7, 1.4), control1: p(16.1, 3.3), control2: p(17.5, 2.4))
        case .caradhras:
            line(&path, [p(2.5, 20.5), p(10, 8), p(13, 12.6), p(15, 9.8), p(21.5, 20.5)])
            path.closeSubpath()
            line(&path, [p(7.6, 12), p(9.2, 13.2), p(10.6, 11.8), p(12.2, 13.2), p(13.2, 12.1)])
        case .beacon:
            line(&path, [p(5, 16.8), p(19, 16.8), p(16.8, 20.5), p(7.2, 20.5)])
            path.closeSubpath()
            line(&path, [p(12, 20.5), p(12, 22.1)])
            line(&path, [p(8.5, 22.1), p(15.5, 22.1)])
        case .whiteTree:
            line(&path, [p(12, 21), p(12, 8.4)])
            path.move(to: p(12, 17.2))
            path.addCurve(to: p(5.6, 11), control1: p(9, 16.6), control2: p(6.6, 14.6))
            path.move(to: p(12, 17.2))
            path.addCurve(to: p(18.4, 11), control1: p(15, 16.6), control2: p(17.4, 14.6))
            path.move(to: p(12, 13.6))
            path.addCurve(to: p(8.3, 9.2), control1: p(10.2, 13), control2: p(8.8, 11.6))
            path.move(to: p(12, 13.6))
            path.addCurve(to: p(15.7, 9.2), control1: p(13.8, 13), control2: p(15.2, 11.6))
            line(&path, [p(6.6, 13.4), p(4.6, 13.8)])
            line(&path, [p(17.4, 13.4), p(19.4, 13.8)])
            line(&path, [p(9, 21), p(15, 21)])
        case .hourglass:
            line(&path, [p(5.5, 3), p(18.5, 3)])
            line(&path, [p(5.5, 21), p(18.5, 21)])
            path.move(to: p(9, 4.5))
            path.addLine(to: p(15, 4.5))
            path.addCurve(to: p(12, 12), control1: p(15, 8.5), control2: p(12, 10))
            path.addCurve(to: p(15, 19.5), control1: p(12, 14), control2: p(15, 15.5))
            path.addLine(to: p(9, 19.5))
            path.addCurve(to: p(12, 12), control1: p(9, 15.5), control2: p(12, 14))
            path.addCurve(to: p(9, 4.5), control1: p(12, 10), control2: p(9, 8.5))
            path.closeSubpath()
        case .quill:
            path.move(to: p(20.5, 3))
            path.addCurve(to: p(7.2, 16.6), control1: p(13, 4), control2: p(8.4, 9.2))
            path.addLine(to: p(8.8, 16))
            path.addCurve(to: p(20.5, 3), control1: p(15, 14.6), control2: p(19, 9.6))
            path.closeSubpath()
            line(&path, [p(7.2, 16.6), p(4.5, 20.8)])
            line(&path, [p(11, 12.6), p(14.2, 11.4)])
            line(&path, [p(12.8, 9.6), p(15.8, 8.6)])
            line(&path, [p(9.5, 21), p(19.5, 21)])
        case .letter:
            path.addRoundedRect(in: CGRect(x: 3, y: 6, width: 18, height: 12.5), cornerSize: CGSize(width: 1.2, height: 1.2))
            line(&path, [p(3.4, 6.6), p(12, 12.4)])
            line(&path, [p(20.6, 6.6), p(12, 12.4)])
        }
        return path
    }

    /// Filled with the even-odd rule, so an inner shape punches a hole.
    private var fillPath: Path {
        var path = Path()
        switch glyph {
        case .phial:
            line(&path, [p(12, 10.4), p(12.9, 12.7), p(15.2, 13.6), p(12.9, 14.5), p(12, 16.8), p(11.1, 14.5), p(8.8, 13.6), p(11.1, 12.7)])
            path.closeSubpath()
        case .caradhras:
            dot(&path, 16.5, 4.2, 0.9)
            dot(&path, 19.6, 6.6, 0.8)
            dot(&path, 5, 5.4, 0.8)
        case .beacon:
            path.move(to: p(12, 2.5))
            path.addCurve(to: p(16.6, 11.3), control1: p(12.8, 5.5), control2: p(16.6, 7.1))
            path.addCurve(to: p(12, 15.9), control1: p(16.6, 13.84), control2: p(14.54, 15.9))
            path.addCurve(to: p(7.4, 11.3), control1: p(9.46, 15.9), control2: p(7.4, 13.84))
            path.addCurve(to: p(9.6, 6.9), control1: p(7.4, 9.1), control2: p(8.8, 7.7))
            path.addCurve(to: p(11.2, 9.3), control1: p(9.6, 8.4), control2: p(10.4, 9.3))
            path.addCurve(to: p(12, 2.5), control1: p(11.2, 6.9), control2: p(10.6, 4.7))
            path.closeSubpath()
        case .whiteTree:
            dot(&path, 12, 4.6, 1.1)
            dot(&path, 7.6, 5.8, 0.9)
            dot(&path, 16.4, 5.8, 0.9)
        case .hourglass:
            line(&path, [p(10.2, 18.6), p(13.8, 18.6), p(12, 16.4)])
            path.closeSubpath()
        case .letter:
            // Wax seal with a pressed ring.
            dot(&path, 12, 13.6, 3)
            dot(&path, 12, 13.6, 1.2)
        default:
            break
        }
        return path
    }
}

/// One glyph sized by its frame, drawn in the current foreground style.
struct LotrGlyphView: View {
    let glyph: LotrGlyph

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let width = max(1, side / 24 * glyph.lineWidth)
            ZStack {
                LotrGlyphShape(glyph: glyph, layer: .stroke)
                    .stroke(style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                LotrGlyphShape(glyph: glyph, layer: .fill)
                    .fill(style: FillStyle(eoFill: true))
                if glyph == .ring, side >= 14 {
                    // Fire-letter inscription along the near side of the band.
                    Path { path in
                        let s = side / 24
                        let ox = proxy.size.width / 2 - 12 * s
                        let oy = proxy.size.height / 2 - 12 * s
                        path.move(to: CGPoint(x: ox + 6.2 * s, y: oy + 15.6 * s))
                        path.addQuadCurve(
                            to: CGPoint(x: ox + 17.8 * s, y: oy + 15.6 * s),
                            control: CGPoint(x: ox + 12 * s, y: oy + 18.2 * s)
                        )
                    }
                    .stroke(style: StrokeStyle(lineWidth: max(0.6, side / 24 * 0.9), lineCap: .round, dash: [side / 24 * 1.1, side / 24 * 1.2]))
                    .opacity(0.75)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: - Theme-aware symbol

/// Draws a 魔戒 glyph when the active skin uses that set and the symbol has a
/// redrawn counterpart; otherwise the plain SF Symbol, which keeps inheriting
/// the caller's font, so every other theme renders exactly as before.
struct ThemedSymbol: View {
    let systemName: String
    var glyph: LotrGlyph? = nil
    /// Glyph size in points. SF Symbols keep sizing from `.font`.
    var size: CGFloat = 16
    @Environment(\.themeSkin) private var skin

    var body: some View {
        if skin.drawsMiddleEarthGlyphs, let resolved = glyph ?? LotrGlyph(systemName: systemName) {
            LotrGlyphView(glyph: resolved)
                .frame(width: size, height: size)
        } else if skin.glyphs == .cat, let resolved = CatGlyph(systemName: systemName) {
            CatGlyphView(glyph: resolved)
                .frame(width: size, height: size)
        } else if skin.glyphs == .astrolabe, let resolved = AstrolabeGlyph(systemName: systemName) {
            AstrolabeGlyphView(glyph: resolved)
                .frame(width: size, height: size)
        } else if skin.glyphs == .celadon, let resolved = CeladonGlyph(systemName: systemName) {
            CeladonGlyphView(glyph: resolved)
                .frame(width: size, height: size)
        } else {
            Image(systemName: systemName)
        }
    }
}

// MARK: - Tab bar images

/// `tabItem` only takes an `Image`, so the glyphs are rendered once into
/// template images that the tab bar tints like SF Symbols.
@MainActor
enum LotrTabIcon {
    private static var cache: [LotrGlyph: UIImage] = [:]

    static func image(_ glyph: LotrGlyph, fallbackSystemName: String) -> Image {
        if let cached = cache[glyph] {
            return Image(uiImage: cached)
        }
        let renderer = ImageRenderer(
            content: LotrGlyphView(glyph: glyph)
                .foregroundStyle(Color.black)
                .frame(width: 25, height: 25)
        )
        renderer.scale = 3
        guard let rendered = renderer.uiImage else {
            return Image(systemName: fallbackSystemName)
        }
        let template = rendered.withRenderingMode(.alwaysTemplate)
        cache[glyph] = template
        return Image(uiImage: template)
    }
}

// MARK: - Ring inscription band

/// A line of Elvish-looking letter strokes — stems, bowls and the small marks
/// above them — in the manner of the fire-letters on the Ring. It is ornament
/// only: the strokes are generated, never real Tengwar, so nothing is spelled.
///
/// The same `seed` always draws the same band, so it never reshuffles while a
/// view re-renders. Stroke it with a thin line (0.8–1 pt) in gilt.
struct ElvishInscription: Shape {
    var seed: UInt64 = 7

    func path(in rect: CGRect) -> Path {
        var rng = SeededGenerator(seed: seed)
        var path = Path()
        let height = rect.height
        let mid = rect.minY + height * 0.62
        let bowlHeight = height * 0.42
        let bowlWidth = max(2.4, height * 0.32)
        var x = rect.minX + 2

        while x < rect.maxX - bowlWidth * 2.5 {
            let roll = rng.nextUnit()
            let stemUp = rng.nextUnit() < 0.3
            let stemDown = rng.nextUnit() < 0.35
            let top = mid - bowlHeight - (stemUp ? height * 0.28 : 0)
            let bottom = mid + (stemDown ? height * 0.3 : 0)
            path.move(to: CGPoint(x: x, y: top))
            path.addLine(to: CGPoint(x: x, y: bottom))

            let bowls = roll < 0.6 ? 1 : 2
            for index in 0..<bowls {
                let bx = x + CGFloat(index) * bowlWidth
                path.move(to: CGPoint(x: bx, y: mid - bowlHeight))
                path.addCurve(
                    to: CGPoint(x: bx, y: mid),
                    control1: CGPoint(x: bx + bowlWidth, y: mid - bowlHeight),
                    control2: CGPoint(x: bx + bowlWidth, y: mid)
                )
            }

            if rng.nextUnit() < 0.55 {
                let tx = x + bowlWidth * 0.5 + CGFloat(rng.nextUnit()) * bowlWidth * 0.6
                let ty = mid - bowlHeight - height * 0.22
                if rng.nextUnit() < 0.5 {
                    path.addEllipse(in: CGRect(x: tx - 0.45, y: ty - 0.45, width: 0.9, height: 0.9))
                } else {
                    path.move(to: CGPoint(x: tx - bowlWidth * 0.45, y: ty + 0.4))
                    path.addQuadCurve(
                        to: CGPoint(x: tx + bowlWidth * 0.45, y: ty + 0.4),
                        control: CGPoint(x: tx, y: ty - bowlWidth * 0.5)
                    )
                }
            }

            x += bowlWidth * (1.6 + CGFloat(bowls)) + (rng.nextUnit() < 0.18 ? bowlWidth * 1.3 : 0)
        }
        return path
    }

    /// SplitMix64: tiny, deterministic, good enough for ornament.
    private struct SeededGenerator {
        var state: UInt64

        init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

        mutating func nextUnit() -> Double {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z = z ^ (z >> 31)
            return Double(z >> 11) / Double(1 << 53)
        }
    }
}

/// The inscription band as a ready-made view: a gilt hairline script that
/// ignores hit testing and accessibility.
struct ElvishInscriptionBand: View {
    var seed: UInt64 = 7
    var color: Color
    var opacity: Double = 0.55
    var lineWidth: CGFloat = 0.8

    var body: some View {
        ElvishInscription(seed: seed)
            .stroke(color.opacity(opacity), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Quenya Four Realms Surfaces & Wax Seals

/// Middle-earth realm material skins reserved exclusively for `ThemeSkin.quenya`.
enum QuenyaRealm {
    /// 西境红皮书: deep burgundy leather cover with double gilt frame & corner filigree.
    case redBook
    /// 洛丝罗瑞恩幽林: Elven forest-green leather with antique bronze compass rose watermark.
    case lothlorien
    /// 刚铎玄铁古金: dark ironstone & antique gold with faint White Tree watermark.
    case gondor
    /// 暗铜档案条: warm dark bronze leather for collapsible archive bars.
    case bronzeArchive

    func gradientColors(isDark: Bool) -> [Color] {
        switch self {
        case .redBook:
            return isDark
                ? [Color(hex: "#521B16"), Color(hex: "#2D0D0A")]
                : [Color(hex: "#6B241D"), Color(hex: "#3E1410")]
        case .lothlorien:
            return isDark
                ? [Color(hex: "#1E3529"), Color(hex: "#112018")]
                : [Color(hex: "#284536"), Color(hex: "#172B21")]
        case .gondor:
            return isDark
                ? [Color(hex: "#26211B"), Color(hex: "#171410")]
                : [Color(hex: "#332D26"), Color(hex: "#201C17")]
        case .bronzeArchive:
            return isDark
                ? [Color(hex: "#33271C"), Color(hex: "#221A12")]
                : [Color(hex: "#453626"), Color(hex: "#2F2419")]
        }
    }

    var giltColor: Color { Color(hex: "#DBB66D") }
}

/// Delicate antique gold corner filigree shared by the Red Book cover and Quenya calendar.
struct QuenyaCornerFiligree: View {
    var color: Color = Color(hex: "#DBB66D").opacity(0.65)
    var inset: CGFloat = 7
    var armLength: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            if w > armLength * 3, h > armLength * 3 {
                Path { path in
                    let corners: [(CGPoint, CGFloat, CGFloat)] = [
                        (CGPoint(x: inset, y: inset), 1, 1),
                        (CGPoint(x: w - inset, y: inset), -1, 1),
                        (CGPoint(x: inset, y: h - inset), 1, -1),
                        (CGPoint(x: w - inset, y: h - inset), -1, -1)
                    ]
                    for (origin, dx, dy) in corners {
                        path.move(to: CGPoint(x: origin.x, y: origin.y + dy * armLength))
                        path.addLine(to: CGPoint(x: origin.x, y: origin.y + dy * 4))
                        path.addQuadCurve(
                            to: CGPoint(x: origin.x + dx * 4, y: origin.y),
                            control: origin
                        )
                        path.addLine(to: CGPoint(x: origin.x + dx * armLength, y: origin.y))

                        // Small scrolled leaf dot beside each corner.
                        let dotCenter = CGPoint(x: origin.x + dx * 6.5, y: origin.y + dy * 6.5)
                        path.addEllipse(in: CGRect(x: dotCenter.x - 1.2, y: dotCenter.y - 1.2, width: 2.4, height: 2.4))
                    }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 0.85, lineCap: .round, lineJoin: .round))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Eight-point vintage cartographic compass rose watermark for Lothlórien expedition cards.
struct QuenyaCompassRose: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        guard side > 0 else { return Path() }
        let cx = rect.midX
        let cy = rect.midY
        let r = side * 0.46
        var path = Path()
        path.addEllipse(in: CGRect(x: cx - r * 0.72, y: cy - r * 0.72, width: r * 1.44, height: r * 1.44))
        path.addEllipse(in: CGRect(x: cx - r * 0.14, y: cy - r * 0.14, width: r * 0.28, height: r * 0.28))
        for i in 0..<8 {
            let angle = CGFloat(i) * (.pi / 4)
            let isCardinal = i % 2 == 0
            let tipR = isCardinal ? r : r * 0.62
            let sideAngle1 = angle - .pi / 16
            let sideAngle2 = angle + .pi / 16
            let baseR = r * 0.2
            path.move(to: CGPoint(x: cx + cos(sideAngle1) * baseR, y: cy + sin(sideAngle1) * baseR))
            path.addLine(to: CGPoint(x: cx + cos(angle) * tipR, y: cy + sin(angle) * tipR))
            path.addLine(to: CGPoint(x: cx + cos(sideAngle2) * baseR, y: cy + sin(sideAngle2) * baseR))
        }
        return path
    }
}

/// Leather / stone bound surface modifier for Quenya's four Middle-earth realms.
struct QuenyaRealmSurfaceModifier: ViewModifier {
    let realm: QuenyaRealm
    var cornerRadius: CGFloat = 16
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let gilt = realm.giltColor

        content
            .background {
                ZStack {
                    LinearGradient(
                        colors: realm.gradientColors(isDark: isDark),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    LeatherGrain()
                    realmWatermark(isDark: isDark)
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(gilt.opacity(isDark ? 0.42 : 0.55), lineWidth: 1)
            }
            .overlay {
                RoundedRectangle(cornerRadius: max(0, cornerRadius - 4), style: .continuous)
                    .strokeBorder(gilt.opacity(isDark ? 0.24 : 0.34), lineWidth: 0.7)
                    .padding(4)
                    .allowsHitTesting(false)
            }
            .overlay {
                if realm == .redBook {
                    QuenyaCornerFiligree(color: gilt.opacity(0.55), inset: 8, armLength: 13)
                }
            }
    }

    @ViewBuilder
    private func realmWatermark(isDark: Bool) -> some View {
        switch realm {
        case .lothlorien:
            HStack {
                Spacer()
                QuenyaCompassRose()
                    .stroke(realm.giltColor.opacity(isDark ? 0.14 : 0.18), lineWidth: 0.9)
                    .frame(width: 78, height: 78)
                    .padding(.trailing, 10)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .gondor:
            HStack {
                Spacer()
                Image("QuenyaWhiteTree")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(realm.giltColor.opacity(isDark ? 0.15 : 0.18))
                    .frame(width: 54, height: 64)
                    .padding(.trailing, 14)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .redBook, .bronzeArchive:
            EmptyView()
        }
    }
}

extension View {
    func quenyaRealmSurface(_ realm: QuenyaRealm, cornerRadius: CGFloat = 16) -> some View {
        modifier(QuenyaRealmSurfaceModifier(realm: realm, cornerRadius: cornerRadius))
    }
}

/// Shared Middle-earth wax-seal color palette for status badges and dispatch tags.
enum QuenyaWaxSealBadgeColors {
    static func fill(for status: DayStatus, isDark: Bool) -> Color {
        switch status {
        case .completed:
            return Color(hex: isDark ? "#3E7555" : "#2E5940")
        case .execute:
            return Color(hex: isDark ? "#D96B38" : "#B5441C")
        case .draft:
            return Color(hex: isDark ? "#C49B4E" : "#9A7432")
        case .expired:
            return Color(hex: isDark ? "#B54A42" : "#8A2B24")
        case .empty:
            return Color(hex: isDark ? "#4A4640" : "#6B665E")
        }
    }

    static var ivoryInk: Color { Color(hex: "#FFF8EB") }
}

// MARK: - Full-Screen Middle-earth Illuminated Scene Backgrounds (Quenya)

struct QuenyaSceneBackground: View {
    let variant: AstrolabeSceneVariant
    var animationsActive: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shouldAnimate: Bool {
        animationsActive && !reduceMotion
    }

    var body: some View {
        ZStack {
            vellumWashLayer
            if shouldAnimate {
                TimelineView(.animation(minimumInterval: 1.0 / 10.0)) { timeline in
                    illuminatedCanvas(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                illuminatedCanvas(time: 2.8)
            }
            if variant == .armillaryArchive {
                whiteTreeWatermarkOverlay
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var whiteTreeWatermarkOverlay: some View {
        GeometryReader { proxy in
            let isDark = colorScheme == .dark
            Image("QuenyaWhiteTree")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color(hex: isDark ? "#DBB66D" : "#805C24").opacity(isDark ? 0.16 : 0.14))
                .frame(width: 92, height: 112)
                .position(x: proxy.size.width * 0.84, y: 102)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Multi-Realm Parchment & Hearth Washes

    @ViewBuilder
    private var vellumWashLayer: some View {
        let isDark = colorScheme == .dark
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [Color(hex: "#271C15"), Color(hex: "#1D1511"), Color(hex: "#17110E"), Color(hex: "#231812")]
                    : [Color(hex: "#DECBB0"), Color(hex: "#E8DAC3"), Color(hex: "#EFE6D4"), Color(hex: "#DFCEB2")],
                startPoint: .top,
                endPoint: .bottom
            )

            switch variant {
            case .meridianDome:
                // Rivendell golden sunlight & warm hearth ember
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#734B1A" : "#F3D393").opacity(isDark ? 0.36 : 0.56),
                        .clear
                    ],
                    center: .top,
                    startRadius: 10,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#5E2A14" : "#DC9D6E").opacity(isDark ? 0.28 : 0.26),
                        .clear
                    ],
                    center: .bottom,
                    startRadius: 12,
                    endRadius: 320
                )

            case .armillaryArchive:
                // Red Book of Westmarch crimson & candlelit parchment
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#5C201E" : "#D69E92").opacity(isDark ? 0.42 : 0.38),
                        .clear
                    ],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 360
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#593C17" : "#F0D39A").opacity(isDark ? 0.30 : 0.48),
                        .clear
                    ],
                    center: .bottomLeading,
                    startRadius: 16,
                    endRadius: 360
                )

            case .navigationChart:
                // Lothlórien emerald canopy & antique expedition map gold
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#1B422C" : "#A9CBAF").opacity(isDark ? 0.46 : 0.52),
                        .clear
                    ],
                    center: .topLeading,
                    startRadius: 12,
                    endRadius: 360
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#543C18" : "#EDD299").opacity(isDark ? 0.30 : 0.44),
                        .clear
                    ],
                    center: .bottomTrailing,
                    startRadius: 16,
                    endRadius: 360
                )

            case .nebulaConstellations:
                // Phial of Galadriel: Laurelin gold, Telperion silver-blue, Lórien sage
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#233852" : "#B8CBE0").opacity(isDark ? 0.40 : 0.42),
                        .clear
                    ],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#664718" : "#F2D699").opacity(isDark ? 0.32 : 0.48),
                        .clear
                    ],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 320
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#1C3B2A" : "#B4CEB8").opacity(isDark ? 0.30 : 0.34),
                        .clear
                    ],
                    center: .bottom,
                    startRadius: 16,
                    endRadius: 320
                )

            case .horologyVault:
                // Shire study & antique leather bookbinding gold
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#614119" : "#F1D294").opacity(isDark ? 0.36 : 0.52),
                        .clear
                    ],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#3D2618" : "#CBB291").opacity(isDark ? 0.36 : 0.40),
                        .clear
                    ],
                    center: .bottomLeading,
                    startRadius: 16,
                    endRadius: 350
                )
            }
        }
    }

    // MARK: Illuminated Manuscript & Middle-earth Cartography Canvas

    private func illuminatedCanvas(time: TimeInterval) -> some View {
        let isDark = colorScheme == .dark
        let gold = Color(hex: isDark ? "#DBB66D" : "#936A28")
        let sepia = Color(hex: isDark ? "#A88D6E" : "#6E5438")
        let forest = Color(hex: isDark ? "#6FA883" : "#2E5940")
        let crimson = Color(hex: isDark ? "#C4625A" : "#7A2824")

        return Canvas { context, size in
            guard size.width > 20, size.height > 20 else { return }
            drawManuscriptBorders(context: &context, size: size, gold: gold, sepia: sepia, isDark: isDark)

            switch variant {
            case .meridianDome:
                drawRivendellArch(context: &context, size: size, gold: gold, forest: forest, sepia: sepia, crimson: crimson, time: time)
            case .armillaryArchive:
                drawRedBookChronicle(context: &context, size: size, gold: gold, sepia: sepia, crimson: crimson)
            case .navigationChart:
                drawLothlorienMap(context: &context, size: size, gold: gold, forest: forest, sepia: sepia, crimson: crimson)
            case .nebulaConstellations:
                drawGaladrielStarlight(context: &context, size: size, gold: gold, forest: forest, sepia: sepia, time: time)
            case .horologyVault:
                drawShireBookbinding(context: &context, size: size, gold: gold, forest: forest, sepia: sepia)
            }
        }
    }

    private func drawManuscriptBorders(
        context: inout GraphicsContext,
        size: CGSize,
        gold: Color,
        sepia: Color,
        isDark: Bool
    ) {
        let w = size.width
        let h = size.height
        let railAlpha: Double = isDark ? 0.30 : 0.34
        let arcAlpha: Double = isDark ? 0.22 : 0.24

        // Continuous Elven gutter rails along both 16pt margins with rhythmic diamond notches
        // matching the precision edge density of Astrolabe while staying purely calligraphic.
        for (idx, x) in [CGFloat(7), w - 7].enumerated() {
            let dir: CGFloat = idx == 0 ? 1 : -1
            var mainRail = Path()
            mainRail.move(to: CGPoint(x: x, y: 48))
            mainRail.addLine(to: CGPoint(x: x, y: h - 84))
            context.stroke(mainRail, with: .color(gold.opacity(railAlpha)), lineWidth: 0.75)

            var innerRail = Path()
            innerRail.move(to: CGPoint(x: x + dir * 3, y: 64))
            innerRail.addLine(to: CGPoint(x: x + dir * 3, y: h - 100))
            context.stroke(
                innerRail,
                with: .color(sepia.opacity(railAlpha * 0.72)),
                style: StrokeStyle(lineWidth: 0.5, dash: [2, 5])
            )

            var tickPath = Path()
            var diamondPath = Path()
            var stepIndex = 0
            var yPos: CGFloat = 66
            while yPos < h - 94 {
                if stepIndex.isMultiple(of: 4) {
                    diamondPath.move(to: CGPoint(x: x, y: yPos))
                    diamondPath.addLine(to: CGPoint(x: x + dir * 5.5, y: yPos - 2))
                    diamondPath.addLine(to: CGPoint(x: x + dir * 8.0, y: yPos))
                    diamondPath.addLine(to: CGPoint(x: x + dir * 5.5, y: yPos + 2))
                    diamondPath.closeSubpath()
                } else {
                    tickPath.move(to: CGPoint(x: x, y: yPos))
                    tickPath.addLine(to: CGPoint(x: x + dir * 4.0, y: yPos))
                }
                yPos += 16
                stepIndex += 1
            }
            context.stroke(tickPath, with: .color(sepia.opacity(railAlpha * 0.85)), lineWidth: 0.65)
            context.stroke(diamondPath, with: .color(gold.opacity(railAlpha * 1.25)), lineWidth: 0.75)
        }

        // Sweeping great-circle cartographic arcs across inter-card gaps
        var upperArc = Path()
        upperArc.move(to: CGPoint(x: -16, y: h * 0.27))
        upperArc.addQuadCurve(to: CGPoint(x: w + 16, y: h * 0.19), control: CGPoint(x: w * 0.52, y: h * 0.35))
        context.stroke(upperArc, with: .color(gold.opacity(arcAlpha)), lineWidth: 0.9)

        var lowerArc = Path()
        lowerArc.move(to: CGPoint(x: -16, y: h * 0.65))
        lowerArc.addQuadCurve(to: CGPoint(x: w + 16, y: h * 0.56), control: CGPoint(x: w * 0.46, y: h * 0.72))
        context.stroke(
            lowerArc,
            with: .color(sepia.opacity(arcAlpha)),
            style: StrokeStyle(lineWidth: 0.85, dash: [4, 6])
        )
    }

    private func drawRivendellArch(
        context: inout GraphicsContext,
        size: CGSize,
        gold: Color,
        forest: Color,
        sepia: Color,
        crimson: Color,
        time: TimeInterval
    ) {
        let w = size.width
        let h = size.height
        let cx = w * 0.5
        let breath = CGFloat(sin(time * 0.35)) * 1.2

        // Symmetric Doors of Durin archway framing header & vertical edges
        let colL: CGFloat = 22
        let colR: CGFloat = w - 22
        let shoulderY: CGFloat = 132
        var outerArch = Path()
        outerArch.move(to: CGPoint(x: colL, y: h - 84))
        outerArch.addLine(to: CGPoint(x: colL, y: shoulderY))
        outerArch.addQuadCurve(to: CGPoint(x: cx, y: 26), control: CGPoint(x: colL, y: 34))
        outerArch.addQuadCurve(to: CGPoint(x: colR, y: shoulderY), control: CGPoint(x: colR, y: 34))
        outerArch.addLine(to: CGPoint(x: colR, y: h - 84))
        context.stroke(outerArch, with: .color(gold.opacity(0.38)), lineWidth: 1.15)

        var innerArch = Path()
        innerArch.move(to: CGPoint(x: colL + 5, y: h - 84))
        innerArch.addLine(to: CGPoint(x: colL + 5, y: shoulderY + 2))
        innerArch.addQuadCurve(to: CGPoint(x: cx, y: 33), control: CGPoint(x: colL + 5, y: 41))
        innerArch.addQuadCurve(to: CGPoint(x: colR - 5, y: shoulderY + 2), control: CGPoint(x: colR - 5, y: 41))
        innerArch.addLine(to: CGPoint(x: colR - 5, y: h - 84))
        context.stroke(
            innerArch,
            with: .color(sepia.opacity(0.28)),
            style: StrokeStyle(lineWidth: 0.7, dash: [3, 4])
        )

        // Pillar capitals + Mallorn vine spirals climbing both upper shoulders
        for (idx, px) in [colL, colR].enumerated() {
            let dir: CGFloat = idx == 0 ? 1 : -1
            let cap = CGRect(x: px - 4, y: shoulderY - 6, width: 10, height: 5)
            context.stroke(Path(cap), with: .color(gold.opacity(0.45)), lineWidth: 0.85)

            var vine = Path()
            vine.move(to: CGPoint(x: px + dir * 4, y: shoulderY - 8))
            vine.addQuadCurve(
                to: CGPoint(x: px + dir * 68, y: shoulderY - 72),
                control: CGPoint(x: px + dir * 28, y: shoulderY - 46)
            )
            context.stroke(vine, with: .color(forest.opacity(0.42)), lineWidth: 1.05)

            for k in stride(from: CGFloat(0.25), through: 0.85, by: 0.20) {
                let lx = px + dir * (12 + k * 52)
                let ly = shoulderY - 12 - k * 54
                var leaf = Path()
                leaf.move(to: CGPoint(x: lx, y: ly))
                leaf.addQuadCurve(to: CGPoint(x: lx + dir * 13, y: ly - 1), control: CGPoint(x: lx + dir * 9, y: ly - 7))
                leaf.addQuadCurve(to: CGPoint(x: lx, y: ly), control: CGPoint(x: lx + dir * 7, y: ly + 4))
                context.stroke(leaf, with: .color(forest.opacity(0.42)), lineWidth: 0.75)
            }
        }

        // Center Feanorian concentric reticle & Seven Stars of Durin around WeekLogo
        let logoCenter = CGPoint(x: cx, y: 78)
        context.stroke(circlePath(logoCenter, 54 + breath), with: .color(gold.opacity(0.36)), lineWidth: 1.0)
        context.stroke(
            circlePath(logoCenter, 46 + breath),
            with: .color(sepia.opacity(0.26)),
            style: StrokeStyle(lineWidth: 0.7, dash: [2.5, 3.5])
        )
        for i in -3...3 {
            let a = -.pi / 2 + CGFloat(i) * 0.27
            let pt = CGPoint(x: cx + cos(a) * 66, y: 84 + sin(a) * 42)
            drawElvenStar(context: &context, center: pt, outer: i == 0 ? 4.6 : 3.4, color: gold.opacity(0.68))
        }

        // Bottom Lonely Mountain & Misty Mountains dense Tolkien crosshatching + Smaug + Compass Rose
        drawTolkienMountains(
            context: &context,
            originX: 16,
            baseY: h - 38,
            span: w - 32,
            peaks: 7,
            maxHeight: 46,
            color: sepia.opacity(0.38)
        )
        drawCompassRose16(
            context: &context,
            center: CGPoint(x: w - 52, y: h - 94),
            radius: 26,
            gold: gold.opacity(0.46),
            sepia: sepia.opacity(0.36)
        )
        // Winged Smaug silhouette sweeping above eastern Erebor peak
        var dragon = Path()
        dragon.move(to: CGPoint(x: w - 82, y: h - 102))
        dragon.addQuadCurve(to: CGPoint(x: w - 66, y: h - 114), control: CGPoint(x: w - 76, y: h - 112))
        dragon.addQuadCurve(to: CGPoint(x: w - 54, y: h - 106), control: CGPoint(x: w - 59, y: h - 111))
        dragon.addQuadCurve(to: CGPoint(x: w - 68, y: h - 98), control: CGPoint(x: w - 61, y: h - 104))
        dragon.closeSubpath()
        context.fill(dragon, with: .color(crimson.opacity(0.46)))
    }

    private func drawRedBookChronicle(
        context: inout GraphicsContext,
        size: CGSize,
        gold: Color,
        sepia: Color,
        crimson: Color
    ) {
        let w = size.width
        let h = size.height
        let hub = CGPoint(x: w * 0.84, y: 102)
        let r: CGFloat = 116

        // Ornate medallion framing White Tree watermark + Seven Stars of Elendil
        context.stroke(circlePath(hub, r), with: .color(gold.opacity(0.40)), lineWidth: 1.2)
        context.stroke(circlePath(hub, r - 6), with: .color(crimson.opacity(0.28)), style: StrokeStyle(lineWidth: 0.85, dash: [3, 4]))

        for i in -3...3 {
            let a = -.pi / 2 + CGFloat(i) * 0.28
            let pt = CGPoint(x: hub.x + cos(a) * (r * 0.62), y: hub.y + sin(a) * (r * 0.62))
            drawElvenStar(context: &context, center: pt, outer: 3.8, color: gold.opacity(0.62))
        }

        // Upper-left 16-ray Copperplate Compass Rose + curved chronicle link
        let roseCenter = CGPoint(x: 56, y: 90)
        drawCompassRose16(context: &context, center: roseCenter, radius: 34, gold: gold.opacity(0.44), sepia: sepia.opacity(0.36))
        var link = Path()
        link.move(to: CGPoint(x: 92, y: 90))
        link.addQuadCurve(to: CGPoint(x: hub.x - 62, y: 94), control: CGPoint(x: w * 0.44, y: 112))
        context.stroke(link, with: .color(crimson.opacity(0.28)), style: StrokeStyle(lineWidth: 0.85, dash: [3, 4]))

        // Bottom: Seven-tiered Minas Tirith technical architectural elevation + White Mountains
        drawMinasTirithEngraving(
            context: &context,
            originX: 18,
            baseY: h - 42,
            gold: gold.opacity(0.44),
            sepia: sepia.opacity(0.36)
        )
        drawTolkienMountains(
            context: &context,
            originX: 112,
            baseY: h - 42,
            span: w - 128,
            peaks: 5,
            maxHeight: 42,
            color: sepia.opacity(0.34)
        )
    }

    private func drawLothlorienMap(
        context: inout GraphicsContext,
        size: CGSize,
        gold: Color,
        forest: Color,
        sepia: Color,
        crimson: Color
    ) {
        let w = size.width
        let h = size.height

        // Upper-left 16-ray Compass Rose
        drawCompassRose16(
            context: &context,
            center: CGPoint(x: 62, y: 94),
            radius: 36,
            gold: gold.opacity(0.48),
            sepia: sepia.opacity(0.38)
        )

        // Upper-right Tolkien crosshatched mountain range + Fellowship dotted trail
        drawTolkienMountains(
            context: &context,
            originX: w * 0.48,
            baseY: 118,
            span: w * 0.48,
            peaks: 5,
            maxHeight: 34,
            color: sepia.opacity(0.36)
        )

        let stops: [CGPoint] = [
            CGPoint(x: w * 0.50, y: 128),
            CGPoint(x: w * 0.65, y: 92),
            CGPoint(x: w * 0.78, y: 108),
            CGPoint(x: w * 0.90, y: 74)
        ]
        var trail = Path()
        for (idx, pt) in stops.enumerated() {
            if idx == 0 { trail.move(to: pt) } else { trail.addLine(to: pt) }
        }
        context.stroke(trail, with: .color(forest.opacity(0.42)), style: StrokeStyle(lineWidth: 1.15, dash: [4, 4]))
        for pt in stops {
            drawDiamond(context: &context, center: pt, rx: 3.6, ry: 3.6, color: gold.opacity(0.65))
        }

        // Right-margin winding River Anduin twin pen strokes
        var riverMain = Path()
        riverMain.move(to: CGPoint(x: w - 18, y: 124))
        riverMain.addCurve(
            to: CGPoint(x: w - 26, y: h * 0.52),
            control1: CGPoint(x: w - 42, y: h * 0.28),
            control2: CGPoint(x: w - 4, y: h * 0.39)
        )
        riverMain.addCurve(
            to: CGPoint(x: w - 22, y: h - 78),
            control1: CGPoint(x: w - 44, y: h * 0.65),
            control2: CGPoint(x: w - 6, y: h * 0.77)
        )
        context.stroke(riverMain, with: .color(sepia.opacity(0.34)), lineWidth: 1.15)
        context.stroke(riverMain.offsetBy(dx: 4, dy: 0), with: .color(gold.opacity(0.28)), lineWidth: 0.7)

        // Left-margin Mirkwood pen-etched woodland canopy cluster
        for i in 0..<12 {
            let tx: CGFloat = 16 + CGFloat(i % 3) * 9
            let ty: CGFloat = 250 + CGFloat(i / 3) * 14
            context.stroke(circlePath(CGPoint(x: tx, y: ty), 4.5), with: .color(forest.opacity(0.32)), lineWidth: 0.85)
            var trunk = Path()
            trunk.move(to: CGPoint(x: tx, y: ty + 4.5))
            trunk.addLine(to: CGPoint(x: tx, y: ty + 8))
            context.stroke(trunk, with: .color(sepia.opacity(0.32)), lineWidth: 0.8)
        }

        // Mid-gap dashed red-ink expedition path
        var midTrail = Path()
        midTrail.move(to: CGPoint(x: 24, y: h * 0.48))
        midTrail.addQuadCurve(to: CGPoint(x: w - 24, y: h * 0.50), control: CGPoint(x: w * 0.5, y: h * 0.46))
        context.stroke(midTrail, with: .color(crimson.opacity(0.30)), style: StrokeStyle(lineWidth: 0.95, dash: [4, 4]))

        // Lower horizon: Hobbiton Bag End copperplate line-engraving + eastern peaks
        drawBagEndLineEngraving(
            context: &context,
            originX: 16,
            baseY: h - 42,
            width: w * 0.52,
            gold: gold.opacity(0.42),
            sepia: sepia.opacity(0.36)
        )
        drawTolkienMountains(
            context: &context,
            originX: w * 0.54,
            baseY: h - 42,
            span: w * 0.42,
            peaks: 4,
            maxHeight: 38,
            color: sepia.opacity(0.36)
        )
    }

    private func drawGaladrielStarlight(
        context: inout GraphicsContext,
        size: CGSize,
        gold: Color,
        forest: Color,
        sepia: Color,
        time: TimeInterval
    ) {
        let w = size.width
        let h = size.height

        // Star of Eärendil burst + compass precision reticle at upper-right
        let starHub = CGPoint(x: w * 0.82, y: 90)
        let pulse: CGFloat = 1.0 + CGFloat(sin(time * 0.6)) * 0.035
        context.stroke(circlePath(starHub, 78 * pulse), with: .color(gold.opacity(0.36)), lineWidth: 1.0)
        context.stroke(circlePath(starHub, 54), with: .color(sepia.opacity(0.28)), style: StrokeStyle(lineWidth: 0.8, dash: [3, 4]))
        drawElvenStar(context: &context, center: starHub, outer: 32 * pulse, color: gold.opacity(0.40))

        for i in 0..<16 {
            let a = CGFloat(i) * (.pi / 8)
            let len: CGFloat = i.isMultiple(of: 4) ? 114 : (i.isMultiple(of: 2) ? 78 : 54)
            var ray = Path()
            ray.move(to: CGPoint(x: starHub.x + cos(a) * 18, y: starHub.y + sin(a) * 18))
            ray.addLine(to: CGPoint(x: starHub.x + cos(a) * len, y: starHub.y + sin(a) * len))
            context.stroke(ray, with: .color(gold.opacity(i.isMultiple(of: 2) ? 0.28 : 0.16)), lineWidth: 0.75)
        }

        // Graceful Mallorn vine arch + leaves at upper-left
        var vine = Path()
        vine.move(to: CGPoint(x: 16, y: 158))
        vine.addCurve(to: CGPoint(x: w * 0.46, y: 42), control1: CGPoint(x: 24, y: 82), control2: CGPoint(x: w * 0.22, y: 46))
        context.stroke(vine, with: .color(forest.opacity(0.38)), lineWidth: 1.15)
        for pt in [CGPoint(x: 34, y: 110), CGPoint(x: 78, y: 72), CGPoint(x: 132, y: 50)] {
            drawDiamond(context: &context, center: pt, rx: 4.5, ry: 2.5, color: forest.opacity(0.45))
        }

        // Mid-page Elven rosette + bottom White Tree engraved vignette
        let mid = CGPoint(x: w * 0.5, y: h * 0.48)
        context.stroke(circlePath(mid, w * 0.40), with: .color(gold.opacity(0.24)), lineWidth: 0.9)
        drawEngravedWhiteTree(
            context: &context,
            center: CGPoint(x: w * 0.5, y: h - 98),
            height: 76,
            gold: gold.opacity(0.36),
            sepia: sepia.opacity(0.32)
        )
    }

    private func drawShireBookbinding(
        context: inout GraphicsContext,
        size: CGSize,
        gold: Color,
        forest: Color,
        sepia: Color
    ) {
        let w = size.width
        let h = size.height

        // Engraved Leaf-of-Lórien medallion at upper-right
        let hub = CGPoint(x: w * 0.84, y: 96)
        context.stroke(circlePath(hub, 108), with: .color(gold.opacity(0.38)), lineWidth: 1.2)
        context.stroke(circlePath(hub, 94), with: .color(gold.opacity(0.26)), style: StrokeStyle(lineWidth: 0.85, dash: [3, 4]))
        context.stroke(circlePath(hub, 62), with: .color(sepia.opacity(0.24)), lineWidth: 0.85)

        var leaf = Path()
        leaf.move(to: CGPoint(x: hub.x - 24, y: hub.y + 26))
        leaf.addQuadCurve(to: CGPoint(x: hub.x + 26, y: hub.y - 26), control: CGPoint(x: hub.x - 16, y: hub.y - 22))
        leaf.addQuadCurve(to: CGPoint(x: hub.x - 24, y: hub.y + 26), control: CGPoint(x: hub.x + 22, y: hub.y + 18))
        context.stroke(leaf, with: .color(forest.opacity(0.46)), lineWidth: 1.15)

        var rib = Path()
        rib.move(to: CGPoint(x: hub.x - 24, y: hub.y + 26))
        rib.addLine(to: CGPoint(x: hub.x + 22, y: hub.y - 22))
        context.stroke(rib, with: .color(gold.opacity(0.40)), lineWidth: 0.9)

        // Lower-left bookbinding arc + Bag End round door engraving
        let lower = CGPoint(x: w * 0.12, y: h * 0.82)
        context.stroke(circlePath(lower, 102), with: .color(gold.opacity(0.28)), lineWidth: 1.0)
        context.stroke(circlePath(lower, 82), with: .color(sepia.opacity(0.22)), lineWidth: 0.8)
        drawBagEndLineEngraving(
            context: &context,
            originX: w * 0.34,
            baseY: h - 46,
            width: w * 0.56,
            gold: gold.opacity(0.36),
            sepia: sepia.opacity(0.32)
        )
    }

    // MARK: Vector Helpers

    private func circlePath(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func drawCompassRose16(
        context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        gold: Color,
        sepia: Color
    ) {
        context.stroke(circlePath(center, radius), with: .color(gold), lineWidth: 0.9)
        context.stroke(circlePath(center, radius * 0.90), with: .color(sepia), style: StrokeStyle(lineWidth: 0.55, dash: [2, 3]))
        context.stroke(circlePath(center, radius * 0.36), with: .color(gold), lineWidth: 0.8)

        for i in 0..<16 {
            let a = CGFloat(i) * (.pi / 8) - .pi / 2
            let len: CGFloat = i.isMultiple(of: 4) ? radius : (i.isMultiple(of: 2) ? radius * 0.76 : radius * 0.52)
            let tip = CGPoint(x: center.x + cos(a) * len, y: center.y + sin(a) * len)
            let baseR: CGFloat = i.isMultiple(of: 2) ? radius * 0.18 : radius * 0.10
            let left = CGPoint(x: center.x + cos(a - 0.16) * baseR, y: center.y + sin(a - 0.16) * baseR)
            let right = CGPoint(x: center.x + cos(a + 0.16) * baseR, y: center.y + sin(a + 0.16) * baseR)

            var darkHalf = Path()
            darkHalf.move(to: center)
            darkHalf.addLine(to: left)
            darkHalf.addLine(to: tip)
            darkHalf.closeSubpath()
            context.fill(darkHalf, with: .color(gold.opacity(0.55)))

            var openHalf = Path()
            openHalf.move(to: center)
            openHalf.addLine(to: right)
            openHalf.addLine(to: tip)
            openHalf.closeSubpath()
            context.stroke(openHalf, with: .color(gold), lineWidth: 0.65)
        }
        context.fill(circlePath(center, 2.2), with: .color(gold))
    }

    private func drawMinasTirithEngraving(
        context: inout GraphicsContext,
        originX: CGFloat,
        baseY: CGFloat,
        gold: Color,
        sepia: Color
    ) {
        for t in 0..<7 {
            let tierW: CGFloat = 94 - CGFloat(t) * 11
            let y = baseY - CGFloat(t) * 8.5
            let rect = CGRect(x: originX, y: y, width: tierW, height: 7)
            context.stroke(Path(rect), with: .color(sepia), lineWidth: 0.85)
            var ticks = Path()
            var bx = originX + 5
            while bx < originX + tierW - 4 {
                ticks.move(to: CGPoint(x: bx, y: y))
                ticks.addLine(to: CGPoint(x: bx, y: y + 3))
                bx += 7
            }
            context.stroke(ticks, with: .color(sepia.opacity(0.7)), lineWidth: 0.55)
        }
        // Bisecting rock prow spur & White Tower of Ecthelion spire
        var prow = Path()
        prow.move(to: CGPoint(x: originX + 22, y: baseY + 7))
        prow.addLine(to: CGPoint(x: originX + 22, y: baseY - 60))
        context.stroke(prow, with: .color(gold), lineWidth: 1.25)

        var spire = Path()
        spire.move(to: CGPoint(x: originX + 6, y: baseY - 52))
        spire.addLine(to: CGPoint(x: originX + 6, y: baseY - 76))
        spire.addLine(to: CGPoint(x: originX + 10, y: baseY - 86))
        spire.addLine(to: CGPoint(x: originX + 14, y: baseY - 76))
        spire.addLine(to: CGPoint(x: originX + 14, y: baseY - 52))
        context.stroke(spire, with: .color(gold), lineWidth: 1.0)
    }

    private func drawBagEndLineEngraving(
        context: inout GraphicsContext,
        originX: CGFloat,
        baseY: CGFloat,
        width: CGFloat,
        gold: Color,
        sepia: Color
    ) {
        var hill = Path()
        hill.move(to: CGPoint(x: originX, y: baseY))
        hill.addQuadCurve(
            to: CGPoint(x: originX + width * 0.56, y: baseY - 12),
            control: CGPoint(x: originX + width * 0.28, y: baseY - 38)
        )
        hill.addQuadCurve(
            to: CGPoint(x: originX + width, y: baseY - 4),
            control: CGPoint(x: originX + width * 0.78, y: baseY + 6)
        )
        context.stroke(hill, with: .color(sepia), lineWidth: 1.05)

        let doorCenter = CGPoint(x: originX + width * 0.34, y: baseY + 4)
        context.stroke(circlePath(doorCenter, 12), with: .color(gold), lineWidth: 1.15)
        context.stroke(circlePath(doorCenter, 8.5), with: .color(sepia), lineWidth: 0.7)

        var chimney = Path()
        chimney.move(to: CGPoint(x: originX + width * 0.46, y: baseY - 22))
        chimney.addLine(to: CGPoint(x: originX + width * 0.46, y: baseY - 31))
        context.stroke(chimney, with: .color(sepia), lineWidth: 1.8)
    }

    private func drawEngravedWhiteTree(
        context: inout GraphicsContext,
        center: CGPoint,
        height: CGFloat,
        gold: Color,
        sepia: Color
    ) {
        var boughs = Path()
        boughs.move(to: CGPoint(x: center.x, y: center.y + height * 0.44))
        boughs.addLine(to: CGPoint(x: center.x, y: center.y - height * 0.36))

        let tiers: [(CGFloat, CGFloat, CGFloat)] = [
            (0.06, 30, -0.20),
            (-0.04, 24, -0.30),
            (-0.14, 18, -0.40),
            (-0.24, 11, -0.48)
        ]
        for (yOff, dx, dy) in tiers {
            for side in [CGFloat(-1), CGFloat(1)] {
                let start = CGPoint(x: center.x, y: center.y + height * yOff)
                let end = CGPoint(x: center.x + side * dx, y: center.y + height * dy)
                boughs.move(to: start)
                boughs.addQuadCurve(
                    to: end,
                    control: CGPoint(x: center.x + side * dx * 0.56, y: start.y - height * 0.04)
                )
                context.fill(circlePath(end, 1.3), with: .color(gold))
            }
        }
        context.stroke(boughs, with: .color(sepia), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))

        for i in -3...3 {
            let a = -.pi / 2 + CGFloat(i) * 0.28
            let pt = CGPoint(x: center.x + cos(a) * (height * 0.56), y: center.y - height * 0.08 + sin(a) * (height * 0.56))
            drawElvenStar(context: &context, center: pt, outer: i == 0 ? 3.2 : 2.3, color: gold)
        }
    }

    private func drawDiamond(context: inout GraphicsContext, center: CGPoint, rx: CGFloat, ry: CGFloat, color: Color) {
        var p = Path()
        p.move(to: CGPoint(x: center.x, y: center.y - ry))
        p.addLine(to: CGPoint(x: center.x + rx, y: center.y))
        p.addLine(to: CGPoint(x: center.x, y: center.y + ry))
        p.addLine(to: CGPoint(x: center.x - rx, y: center.y))
        p.closeSubpath()
        context.fill(p, with: .color(color))
    }

    private func drawElvenStar(context: inout GraphicsContext, center: CGPoint, outer: CGFloat, color: Color) {
        let inner = outer * 0.28
        var star = Path()
        for i in 0..<8 {
            let a = CGFloat(i) * (.pi / 4) - .pi / 2
            let r = i.isMultiple(of: 2) ? outer : inner
            let pt = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
        }
        star.closeSubpath()
        context.fill(star, with: .color(color))
    }

    private func drawTolkienMountains(
        context: inout GraphicsContext,
        originX: CGFloat,
        baseY: CGFloat,
        span: CGFloat,
        peaks: Int,
        maxHeight: CGFloat,
        color: Color
    ) {
        guard peaks > 0 else { return }
        let step = span / CGFloat(peaks)
        var ridge = Path()
        var shadows = Path()
        for i in 0..<peaks {
            let x0 = originX + CGFloat(i) * step
            let xMid = x0 + step * (0.46 + CGFloat((i % 3) - 1) * 0.06)
            let x1 = x0 + step
            let factors: [CGFloat] = [1.0, 0.72, 0.90, 0.58, 0.82]
            let h = maxHeight * factors[i % factors.count]
            let peakY = baseY - h

            ridge.move(to: CGPoint(x: x0 - step * 0.10, y: baseY))
            ridge.addLine(to: CGPoint(x: x0 + (xMid - x0) * 0.45, y: baseY - h * 0.54))
            ridge.addLine(to: CGPoint(x: x0 + (xMid - x0) * 0.62, y: baseY - h * 0.48))
            ridge.addLine(to: CGPoint(x: xMid, y: peakY))
            ridge.addLine(to: CGPoint(x: xMid + (x1 - xMid) * 0.35, y: baseY - h * 0.52))
            ridge.addLine(to: CGPoint(x: xMid + (x1 - xMid) * 0.58, y: baseY - h * 0.40))
            ridge.addLine(to: CGPoint(x: x1 + step * 0.10, y: baseY))

            ridge.move(to: CGPoint(x: xMid, y: peakY))
            ridge.addQuadCurve(
                to: CGPoint(x: xMid - 2, y: baseY),
                control: CGPoint(x: xMid + 2, y: baseY - h * 0.48)
            )

            // Dense Tolkien slope hatch lines
            var t: CGFloat = 0.18
            while t <= 0.86 {
                let hx = xMid + (x1 - xMid) * t * 0.56
                let hy = peakY + h * t
                let len = (x1 - xMid) * (0.32 - t * 0.16)
                shadows.move(to: CGPoint(x: hx, y: hy))
                shadows.addLine(to: CGPoint(x: hx + len, y: hy + len * 0.65))
                t += 0.16
            }
        }
        context.stroke(ridge, with: .color(color), style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round))
        context.stroke(shadows, with: .color(color.opacity(0.65)), lineWidth: 0.65)
    }
}
