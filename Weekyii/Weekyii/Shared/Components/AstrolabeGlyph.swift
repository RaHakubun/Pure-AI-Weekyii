import SwiftUI
import UIKit

// MARK: - 星轨 (Astrolabe) glyph set

/// Precision astronomical & horological instruments authored on a 24 × 24 grid
/// for the 星轨 (`.astrolabe`) VIP theme. Combines crisp engraved strokes with
/// solid celestial bodies so every icon reads cleanly from 12 pt chips to 26 pt tab items.
enum AstrolabeGlyph: String, CaseIterable {
    /// 当下 / focus: Meridian sun disc with inner ring and eight rays.
    case sunDisc
    /// 过去: Armillary sphere with tilted ecliptic band and polar axis.
    case armillary
    /// 未来: Astronomical sextant arc sighting a guiding star.
    case sextant
    /// 扩展 / 项目: Four-star diamond constellation linked by chart lines.
    case constellation
    /// 我的 / 设置: Eight-tooth brass planetarium orrery gear.
    case orreryGear
    /// 常规任务: Four-point Polaris compass star within an orbit ring.
    case northStar
    /// 截止任务 / 过期: Corona solar eclipse at totality.
    case eclipse
    /// 休闲任务 / 习惯: Waxing crescent moon cradling an evening star.
    case crescent
    /// 已完成: Six-point stellar burst inside a graduated degree circle.
    case supernova
    /// 时间 / 草稿 / 空白: Horizontal sundial plate and gnomon triangle.
    case sundial
    /// 进行中: Active comet nucleus with curved orbital tail arcs.
    case comet
    /// 冻结: Ringed cryo-moon in quiet orbital stasis.
    case cryoMoon

    /// Maps system SF Symbols used across shared components to Astrolabe instruments.
    init?(systemName: String) {
        switch systemName {
        case "target", "sun.max", "sun.max.fill":
            self = .sunDisc
        case "clock.arrow.circlepath":
            self = .armillary
        case "calendar.badge.clock", "calendar.badge.plus":
            self = .sextant
        case "calendar.badge.checkmark", "checkmark.circle", "checkmark.circle.fill", "checkmark.seal", "checkmark.seal.fill":
            self = .supernova
        case "square.grid.2x2", "circle.grid.2x2", "folder", "folder.fill":
            self = .constellation
        case "gearshape", "gearshape.fill", "bandage", "bandage.fill":
            self = .orreryGear
        case "clock", "clock.fill", "hourglass", "hourglass.circle", "hourglass.circle.fill":
            self = .sundial
        case "flame", "flame.fill":
            self = .comet
        case "snowflake":
            self = .cryoMoon
        case "leaf", "leaf.fill", "repeat", "repeat.circle", "repeat.circle.fill":
            self = .crescent
        default:
            return nil
        }
    }

    /// Tab-bar symbol mapping: `calendar` becomes the sextant on the Future tab,
    /// while inline calendar icons inside pickers stay crisp SF Symbols.
    init?(tabSystemName systemName: String) {
        switch systemName {
        case "calendar":
            self = .sextant
        default:
            self.init(systemName: systemName)
        }
    }

    /// Built-in task types that still wear their shipped default icon.
    init?(builtInType kind: TaskType, iconName: String) {
        guard iconName == kind.iconName else { return nil }
        switch kind {
        case .regular: self = .northStar
        case .ddl: self = .eclipse
        case .leisure: self = .crescent
        }
    }

    /// Celestial mark inside a `DayStatus` dial badge.
    init(status: DayStatus) {
        switch status {
        case .empty: self = .sundial
        case .draft: self = .northStar
        case .execute: self = .comet
        case .completed: self = .supernova
        case .expired: self = .eclipse
        }
    }
}

// MARK: - Vector Drawing Primitives

struct AstrolabeGlyphStep {
    enum Paint {
        case fill
        case stroke(CGFloat)
    }

    let paint: Paint
    let cuts: Bool
    let path: Path
}

extension AstrolabeGlyph {
    private static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }

    private static func fourPointStar(cx: CGFloat, cy: CGFloat, outer: CGFloat, inner: CGFloat) -> Path {
        Path { p in
            for i in 0..<8 {
                let angle = CGFloat(i) * (.pi / 4) - .pi / 2
                let r = i.isMultiple(of: 2) ? outer : inner
                let pt = CGPoint(x: cx + cos(angle) * r, y: cy + sin(angle) * r)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
    }

    var steps: [AstrolabeGlyphStep] {
        switch self {
        case .sunDisc:
            return [
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(12, 12, 3.3)),
                AstrolabeGlyphStep(paint: .stroke(1.5), cuts: false, path: Self.circle(12, 12, 6.2)),
                AstrolabeGlyphStep(paint: .stroke(1.6), cuts: false, path: Path { p in
                    for i in 0..<8 {
                        let a = CGFloat(i) * (.pi / 4)
                        let r1: CGFloat = 8.1
                        let r2: CGFloat = i.isMultiple(of: 2) ? 10.8 : 9.6
                        p.move(to: CGPoint(x: 12 + cos(a) * r1, y: 12 + sin(a) * r1))
                        p.addLine(to: CGPoint(x: 12 + cos(a) * r2, y: 12 + sin(a) * r2))
                    }
                })
            ]

        case .armillary:
            let tiltedBand = Path(ellipseIn: CGRect(x: 3.4, y: 8.3, width: 17.2, height: 7.4))
                .applying(CGAffineTransform(translationX: -12, y: -12)
                    .concatenating(CGAffineTransform(rotationAngle: -.pi / 6))
                    .concatenating(CGAffineTransform(translationX: 12, y: 12)))
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Self.circle(12, 11.2, 7.6)),
                AstrolabeGlyphStep(paint: .stroke(1.45), cuts: false, path: tiltedBand.applying(.identity)),
                AstrolabeGlyphStep(paint: .stroke(1.5), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 12, y: 2.6))
                    p.addLine(to: CGPoint(x: 12, y: 20.8))
                    p.move(to: CGPoint(x: 8.2, y: 21.0))
                    p.addLine(to: CGPoint(x: 15.8, y: 21.0))
                }),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(12, 11.2, 2.0))
            ]

        case .sextant:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.7), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 5.0, y: 5.2))
                    p.addLine(to: CGPoint(x: 5.0, y: 18.8))
                    p.move(to: CGPoint(x: 5.0, y: 5.2))
                    p.addLine(to: CGPoint(x: 18.2, y: 16.6))
                    p.addArc(
                        center: CGPoint(x: 5.0, y: 5.2),
                        radius: 14.0,
                        startAngle: .degrees(41),
                        endAngle: .degrees(90),
                        clockwise: false
                    )
                    // Sighting index arm
                    p.move(to: CGPoint(x: 5.0, y: 5.2))
                    p.addLine(to: CGPoint(x: 13.4, y: 19.2))
                }),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(5.0, 5.2, 1.8)),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.fourPointStar(cx: 18.5, cy: 6.2, outer: 3.1, inner: 1.1))
            ]

        case .constellation:
            let nodes: [CGPoint] = [
                CGPoint(x: 12.0, y: 3.8),
                CGPoint(x: 19.5, y: 10.6),
                CGPoint(x: 14.2, y: 19.6),
                CGPoint(x: 5.0, y: 14.0)
            ]
            return [
                AstrolabeGlyphStep(paint: .stroke(1.45), cuts: false, path: Path { p in
                    p.move(to: nodes[0])
                    p.addLine(to: nodes[1])
                    p.addLine(to: nodes[2])
                    p.addLine(to: nodes[3])
                    p.closeSubpath()
                    p.move(to: nodes[0])
                    p.addLine(to: nodes[2])
                }),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.fourPointStar(cx: nodes[0].x, cy: nodes[0].y, outer: 2.8, inner: 1.0)),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(nodes[1].x, nodes[1].y, 2.0)),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(nodes[2].x, nodes[2].y, 2.1)),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(nodes[3].x, nodes[3].y, 1.9))
            ]

        case .orreryGear:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.8), cuts: false, path: Self.circle(12, 12, 6.4)),
                AstrolabeGlyphStep(paint: .stroke(2.1), cuts: false, path: Path { p in
                    for i in 0..<8 {
                        let a = CGFloat(i) * (.pi / 4)
                        p.move(to: CGPoint(x: 12 + cos(a) * 6.8, y: 12 + sin(a) * 6.8))
                        p.addLine(to: CGPoint(x: 12 + cos(a) * 9.6, y: 12 + sin(a) * 9.6))
                    }
                }),
                AstrolabeGlyphStep(paint: .stroke(1.2), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 6.2, y: 12))
                    p.addLine(to: CGPoint(x: 17.8, y: 12))
                    p.move(to: CGPoint(x: 12, y: 6.2))
                    p.addLine(to: CGPoint(x: 12, y: 17.8))
                }),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(12, 12, 2.3))
            ]

        case .northStar:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.35), cuts: false, path: Self.circle(12, 12, 7.2)),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.fourPointStar(cx: 12, cy: 12, outer: 9.8, inner: 2.5)),
                AstrolabeGlyphStep(paint: .fill, cuts: true, path: Self.circle(12, 12, 1.2))
            ]

        case .eclipse:
            return [
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(12, 12, 7.6)),
                AstrolabeGlyphStep(paint: .fill, cuts: true, path: Self.circle(14.8, 10.4, 6.3)),
                AstrolabeGlyphStep(paint: .stroke(1.35), cuts: false, path: Self.circle(12, 12, 8.8)),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.fourPointStar(cx: 18.2, cy: 6.0, outer: 2.7, inner: 0.95))
            ]

        case .crescent:
            return [
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(11.4, 12.4, 7.8)),
                AstrolabeGlyphStep(paint: .fill, cuts: true, path: Self.circle(15.0, 10.0, 6.6)),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.fourPointStar(cx: 17.4, cy: 7.4, outer: 2.8, inner: 1.0))
            ]

        case .supernova:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.55), cuts: false, path: Self.circle(12, 12, 8.4)),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.fourPointStar(cx: 12, cy: 12, outer: 6.4, inner: 2.0)),
                AstrolabeGlyphStep(paint: .stroke(1.3), cuts: false, path: Path { p in
                    for i in [1, 3, 5, 7] {
                        let a = CGFloat(i) * (.pi / 4)
                        p.move(to: CGPoint(x: 12 + cos(a) * 3.0, y: 12 + sin(a) * 3.0))
                        p.addLine(to: CGPoint(x: 12 + cos(a) * 5.2, y: 12 + sin(a) * 5.2))
                    }
                })
            ]

        case .sundial:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.75), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 3.4, y: 18.2))
                    p.addLine(to: CGPoint(x: 20.6, y: 18.2))
                    p.addArc(
                        center: CGPoint(x: 12, y: 18.2),
                        radius: 8.2,
                        startAngle: .degrees(180),
                        endAngle: .degrees(360),
                        clockwise: false
                    )
                }),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 12.0, y: 18.2))
                    p.addLine(to: CGPoint(x: 12.0, y: 6.8))
                    p.addLine(to: CGPoint(x: 17.4, y: 18.2))
                    p.closeSubpath()
                }),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(7.6, 8.2, 1.5))
            ]

        case .comet:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 14.5, y: 9.2))
                    p.addQuadCurve(to: CGPoint(x: 3.6, y: 16.6), control: CGPoint(x: 8.6, y: 10.6))
                    p.move(to: CGPoint(x: 15.6, y: 11.8))
                    p.addQuadCurve(to: CGPoint(x: 5.8, y: 19.8), control: CGPoint(x: 10.8, y: 15.8))
                    p.move(to: CGPoint(x: 12.6, y: 7.4))
                    p.addQuadCurve(to: CGPoint(x: 4.8, y: 12.2), control: CGPoint(x: 8.2, y: 8.2))
                }),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.fourPointStar(cx: 16.8, cy: 7.4, outer: 4.8, inner: 1.8))
            ]

        case .cryoMoon:
            let ring = Path(ellipseIn: CGRect(x: 2.6, y: 9.4, width: 18.8, height: 5.2))
                .applying(CGAffineTransform(translationX: -12, y: -12)
                    .concatenating(CGAffineTransform(rotationAngle: -.pi / 7))
                    .concatenating(CGAffineTransform(translationX: 12, y: 12)))
            return [
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Self.circle(12, 12, 4.8)),
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: ring),
                AstrolabeGlyphStep(paint: .fill, cuts: true, path: Self.circle(10.5, 10.6, 1.1))
            ]
        }
    }
}

// MARK: - Views & Tab Bar Renderer

struct AstrolabeGlyphView: View {
    let glyph: AstrolabeGlyph

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            guard side > 0 else { return }
            context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            context.scaleBy(x: side / 24, y: side / 24)
            context.drawLayer { layerContext in
                for step in glyph.steps {
                    var ctx = layerContext
                    ctx.blendMode = step.cuts ? .destinationOut : .normal
                    switch step.paint {
                    case .fill:
                        ctx.fill(step.path, with: .foreground)
                    case .stroke(let width):
                        ctx.stroke(
                            step.path,
                            with: .foreground,
                            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

@MainActor
enum AstrolabeTabIcon {
    private static var cache: [AstrolabeGlyph: UIImage] = [:]

    static func image(_ glyph: AstrolabeGlyph, fallbackSystemName: String) -> Image {
        if let cached = cache[glyph] {
            return Image(uiImage: cached)
        }
        let renderer = ImageRenderer(
            content: AstrolabeGlyphView(glyph: glyph)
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

// MARK: - Brand Crest & Observatory Ornaments

/// Tilted brass orbital arc + Polaris star worn above the "W" of `WeekLogo`.
struct AstrolabeOrbitCrest: View {
    let fontSize: CGFloat

    var body: some View {
        let w = fontSize * 1.05
        let h = fontSize * 0.48
        Canvas { context, size in
            let orbit = Path(ellipseIn: CGRect(x: size.width * 0.04, y: size.height * 0.24, width: size.width * 0.84, height: size.height * 0.56))
                .applying(
                    CGAffineTransform(translationX: -size.width * 0.46, y: -size.height * 0.52)
                        .concatenating(CGAffineTransform(rotationAngle: -.pi / 8))
                        .concatenating(CGAffineTransform(translationX: size.width * 0.46, y: size.height * 0.52))
                )
            context.stroke(
                orbit,
                with: .color(Color.accentOrangeLight.opacity(0.85)),
                style: StrokeStyle(lineWidth: max(1.0, fontSize * 0.036), lineCap: .round)
            )

            let starCenter = CGPoint(x: size.width * 0.82, y: size.height * 0.22)
            let outer = max(3.2, fontSize * 0.13)
            let inner = outer * 0.34
            var star = Path()
            for i in 0..<8 {
                let angle = CGFloat(i) * (.pi / 4) - .pi / 2
                let r = i.isMultiple(of: 2) ? outer : inner
                let pt = CGPoint(x: starCenter.x + cos(angle) * r, y: starCenter.y + sin(angle) * r)
                if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
            }
            star.closeSubpath()
            context.fill(star, with: .color(Color.accentOrangeLight))
        }
        .frame(width: w, height: h)
        .offset(x: -fontSize * 0.06, y: -fontSize * 0.16)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Graduated celestial degree ring watermark for Start Flow and MindStamp cards.
struct AstrolabeDegreeWatermark: View {
    var color: Color

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            guard side > 0 else { return }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outerR = side * 0.46
            let innerR = side * 0.36

            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)),
                with: .color(color),
                lineWidth: 1.0
            )
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - innerR, y: center.y - innerR, width: innerR * 2, height: innerR * 2)),
                with: .color(color.opacity(0.75)),
                lineWidth: 0.75
            )
            for i in 0..<24 {
                let a = CGFloat(i) * (.pi / 12)
                let tickStart = i.isMultiple(of: 3) ? innerR : (outerR - (outerR - innerR) * 0.48)
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + cos(a) * tickStart, y: center.y + sin(a) * tickStart))
                tick.addLine(to: CGPoint(x: center.x + cos(a) * outerR, y: center.y + sin(a) * outerR))
                context.stroke(tick, with: .color(color), lineWidth: i.isMultiple(of: 6) ? 1.1 : 0.7)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Full-Screen Celestial Observatory Scene Backgrounds

enum AstrolabeSceneVariant: Equatable {
    /// 当下 / 本周 / 日程详情: Grand zenith planisphere dome & rising horizon sundial.
    case meridianDome
    /// 过去: Interlocking precession armillary rings & Ursa Major (北斗七星) atlas.
    case armillaryArchive
    /// 未来: 16-point mariner's celestial compass rose, rhumb lines & sextant waypoints.
    case navigationChart
    /// 扩展及子模块: Tri-tone nebula wash with Cassiopeia, Cygnus & coordinate rings.
    case nebulaConstellations
    /// 我的 / 设置 / VIP: Meshing brass planetarium clockwork gears & vernier scales.
    case horologyVault
}

struct AstrolabeSceneBackground: View {
    let variant: AstrolabeSceneVariant
    var animationsActive: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shouldAnimate: Bool {
        animationsActive && !reduceMotion
    }

    var body: some View {
        ZStack {
            skyWashLayer
            if shouldAnimate {
                TimelineView(.animation(minimumInterval: 1.0 / 10.0)) { timeline in
                    cartographyCanvas(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                cartographyCanvas(time: 3.6)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Atmospheric Sky & Nebula Washes

    @ViewBuilder
    private var skyWashLayer: some View {
        let isDark = colorScheme == .dark
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [Color(hex: "#14294F"), Color(hex: "#0D1B36"), Color(hex: "#091020"), Color(hex: "#111D38")]
                    : [Color(hex: "#C6D8F2"), Color(hex: "#DCE7F8"), Color(hex: "#E8EEF8"), Color(hex: "#D6E0F3")],
                startPoint: .top,
                endPoint: .bottom
            )

            switch variant {
            case .meridianDome:
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#785119" : "#F6DAA0").opacity(isDark ? 0.36 : 0.60),
                        .clear
                    ],
                    center: .topLeading,
                    startRadius: 8,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#28559E" : "#89B0E6").opacity(isDark ? 0.38 : 0.42),
                        .clear
                    ],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 360
                )

            case .armillaryArchive:
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#6E4916" : "#F5D99E").opacity(isDark ? 0.38 : 0.58),
                        .clear
                    ],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 360
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#234987" : "#96B7E6").opacity(isDark ? 0.32 : 0.38),
                        .clear
                    ],
                    center: .bottomLeading,
                    startRadius: 20,
                    endRadius: 380
                )

            case .navigationChart:
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#155952" : "#A6DFD5").opacity(isDark ? 0.40 : 0.54),
                        .clear
                    ],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 350
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#264F94" : "#92B6E8").opacity(isDark ? 0.34 : 0.42),
                        .clear
                    ],
                    center: .bottomTrailing,
                    startRadius: 20,
                    endRadius: 360
                )

            case .nebulaConstellations:
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#522563" : "#E0C2DC").opacity(isDark ? 0.38 : 0.52),
                        .clear
                    ],
                    center: .topTrailing,
                    startRadius: 12,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#6B4A18" : "#F4DCAA").opacity(isDark ? 0.30 : 0.46),
                        .clear
                    ],
                    center: .bottomLeading,
                    startRadius: 16,
                    endRadius: 340
                )

            case .horologyVault:
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#6E4C19" : "#F5DCA6").opacity(isDark ? 0.36 : 0.55),
                        .clear
                    ],
                    center: .topTrailing,
                    startRadius: 8,
                    endRadius: 330
                )
                RadialGradient(
                    colors: [
                        Color(hex: isDark ? "#214785" : "#98BAE8").opacity(isDark ? 0.32 : 0.38),
                        .clear
                    ],
                    center: .bottomTrailing,
                    startRadius: 20,
                    endRadius: 360
                )
            }
        }
    }

    // MARK: Engraved Celestial Cartography Canvas

    private func cartographyCanvas(time: TimeInterval) -> some View {
        let isDark = colorScheme == .dark
        let brass = Color(hex: isDark ? "#E5B968" : "#A66B14")
        let lapis = Color(hex: isDark ? "#7DB4F5" : "#1B3B6F")

        return Canvas { context, size in
            guard size.width > 20, size.height > 20 else { return }
            drawCommonObservatoryFrame(context: &context, size: size, brass: brass, lapis: lapis, isDark: isDark)

            switch variant {
            case .meridianDome:
                drawMeridianDome(context: &context, size: size, brass: brass, lapis: lapis, time: time)
            case .armillaryArchive:
                drawArmillaryArchive(context: &context, size: size, brass: brass, lapis: lapis, time: time)
            case .navigationChart:
                drawNavigationChart(context: &context, size: size, brass: brass, lapis: lapis)
            case .nebulaConstellations:
                drawNebulaConstellations(context: &context, size: size, brass: brass, lapis: lapis)
            case .horologyVault:
                drawHorologyVault(context: &context, size: size, brass: brass, lapis: lapis, time: time)
            }
        }
    }

    private func drawCommonObservatoryFrame(
        context: inout GraphicsContext,
        size: CGSize,
        brass: Color,
        lapis: Color,
        isDark: Bool
    ) {
        let w = size.width
        let h = size.height
        let scaleAlpha: Double = isDark ? 0.28 : 0.30
        let arcAlpha: Double = isDark ? 0.22 : 0.24

        // Left & right vertical vernier degree scales along screen gutters
        var rails = Path()
        rails.move(to: CGPoint(x: 4.5, y: 52))
        rails.addLine(to: CGPoint(x: 4.5, y: h - 86))
        rails.move(to: CGPoint(x: w - 4.5, y: 52))
        rails.addLine(to: CGPoint(x: w - 4.5, y: h - 86))
        context.stroke(rails, with: .color(lapis.opacity(scaleAlpha * 0.7)), lineWidth: 0.75)

        var stepIndex = 0
        var yPos: CGFloat = 58
        while yPos < h - 90 {
            let isMajor = stepIndex % 5 == 0
            let tickLen: CGFloat = isMajor ? 8.5 : 4.2
            var ticks = Path()
            ticks.move(to: CGPoint(x: 4.5, y: yPos))
            ticks.addLine(to: CGPoint(x: 4.5 + tickLen, y: yPos))
            ticks.move(to: CGPoint(x: w - 4.5, y: yPos))
            ticks.addLine(to: CGPoint(x: w - 4.5 - tickLen, y: yPos))
            let tickColor = isMajor ? brass.opacity(scaleAlpha * 1.25) : lapis.opacity(scaleAlpha * 0.85)
            context.stroke(ticks, with: .color(tickColor), lineWidth: isMajor ? 1.0 : 0.65)
            yPos += 15
            stepIndex += 1
        }

        // Sweeping celestial equator & ecliptic great circles across the page
        var arc1 = Path()
        arc1.move(to: CGPoint(x: -20, y: h * 0.26))
        arc1.addQuadCurve(to: CGPoint(x: w + 20, y: h * 0.15), control: CGPoint(x: w * 0.48, y: h * 0.34))
        context.stroke(arc1, with: .color(brass.opacity(arcAlpha)), lineWidth: 1.0)

        var arc2 = Path()
        arc2.move(to: CGPoint(x: -20, y: h * 0.64))
        arc2.addQuadCurve(to: CGPoint(x: w + 20, y: h * 0.50), control: CGPoint(x: w * 0.52, y: h * 0.72))
        context.stroke(arc2, with: .color(lapis.opacity(arcAlpha)), style: StrokeStyle(lineWidth: 0.9, dash: [5, 6]))

        // Deterministic starfield with four-point flares and pinpricks
        var seed: UInt64 = 0xA57201ABE2026
        func nextUnit() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) % 10_000) / 10_000
        }

        for idx in 0..<38 {
            let sx = nextUnit() * w
            let sy = nextUnit() * h
            if idx % 5 == 0 {
                drawFourPointStar(
                    context: &context,
                    center: CGPoint(x: sx, y: sy),
                    outer: idx % 10 == 0 ? 5.2 : 3.6,
                    color: brass.opacity(isDark ? 0.52 : 0.46)
                )
            } else {
                let r: CGFloat = idx % 3 == 0 ? 1.6 : 1.05
                let starColor = idx % 2 == 0 ? brass.opacity(isDark ? 0.38 : 0.34) : lapis.opacity(isDark ? 0.36 : 0.28)
                context.fill(
                    Path(ellipseIn: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2)),
                    with: .color(starColor)
                )
            }
        }
    }

    private func drawMeridianDome(
        context: inout GraphicsContext,
        size: CGSize,
        brass: Color,
        lapis: Color,
        time: TimeInterval
    ) {
        let w = size.width
        let h = size.height
        let center = CGPoint(x: w * 0.5, y: 74)
        let outerR: CGFloat = min(w * 0.45, 190)
        let midR: CGFloat = outerR * 0.76
        let innerR: CGFloat = outerR * 0.50
        let phase = CGFloat(time * 0.12)

        context.stroke(circlePath(center, outerR), with: .color(brass.opacity(0.38)), lineWidth: 1.3)
        context.stroke(circlePath(center, outerR - 5), with: .color(lapis.opacity(0.22)), lineWidth: 0.75)
        context.stroke(circlePath(center, midR), with: .color(lapis.opacity(0.24)), style: StrokeStyle(lineWidth: 0.9, dash: [4, 5]))
        context.stroke(circlePath(center, innerR), with: .color(brass.opacity(0.28)), lineWidth: 0.9)

        // 72 azimuth bezel ticks + 12 zodiac house spokes
        for i in 0..<72 {
            let a = CGFloat(i) * (.pi / 36) + phase * 0.25
            let isHouse = i.isMultiple(of: 6)
            let rStart: CGFloat = isHouse ? midR : (outerR - 5)
            var tick = Path()
            tick.move(to: CGPoint(x: center.x + cos(a) * rStart, y: center.y + sin(a) * rStart))
            tick.addLine(to: CGPoint(x: center.x + cos(a) * outerR, y: center.y + sin(a) * outerR))
            context.stroke(
                tick,
                with: .color(isHouse ? brass.opacity(0.32) : lapis.opacity(0.22)),
                lineWidth: isHouse ? 0.9 : 0.6
            )
        }

        // Tilted ecliptic band + orbiting bodies
        let ecliptic = Path(ellipseIn: CGRect(x: -outerR * 0.92, y: -outerR * 0.36, width: outerR * 1.84, height: outerR * 0.72))
            .applying(CGAffineTransform(rotationAngle: -0.30).concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
        context.stroke(ecliptic, with: .color(brass.opacity(0.36)), lineWidth: 1.15)

        let body1 = CGPoint(x: center.x + cos(phase + 0.7) * midR, y: center.y + sin(phase + 0.7) * midR)
        context.fill(circlePath(body1, 3.6), with: .color(brass.opacity(0.60)))
        context.stroke(circlePath(body1, 6.8), with: .color(brass.opacity(0.32)), lineWidth: 0.8)

        // Rising horizon sundial arc at bottom
        let bottomHub = CGPoint(x: w * 0.5, y: h + 34)
        let bottomR: CGFloat = w * 0.54
        context.stroke(circlePath(bottomHub, bottomR), with: .color(brass.opacity(0.28)), lineWidth: 1.1)
        context.stroke(circlePath(bottomHub, bottomR * 0.82), with: .color(lapis.opacity(0.20)), style: StrokeStyle(lineWidth: 0.8, dash: [3, 5]))
        for i in -5...5 {
            let a = -.pi / 2 + CGFloat(i) * (.pi / 14)
            var ray = Path()
            ray.move(to: CGPoint(x: bottomHub.x + cos(a) * (bottomR * 0.72), y: bottomHub.y + sin(a) * (bottomR * 0.72)))
            ray.addLine(to: CGPoint(x: bottomHub.x + cos(a) * (bottomR * 1.04), y: bottomHub.y + sin(a) * (bottomR * 1.04)))
            context.stroke(ray, with: .color(brass.opacity(0.22)), lineWidth: 0.75)
        }
    }

    private func drawArmillaryArchive(
        context: inout GraphicsContext,
        size: CGSize,
        brass: Color,
        lapis: Color,
        time: TimeInterval
    ) {
        let w = size.width
        let h = size.height
        let hub = CGPoint(x: w * 0.84, y: 92)
        let r: CGFloat = 136
        let slow = CGFloat(time * 0.08)

        context.stroke(circlePath(hub, r), with: .color(brass.opacity(0.38)), lineWidth: 1.25)
        context.stroke(circlePath(hub, r * 0.74), with: .color(lapis.opacity(0.25)), lineWidth: 0.9)

        for tilt in [CGFloat(-0.45) + slow, CGFloat(0.42) - slow] {
            let band = Path(ellipseIn: CGRect(x: -r * 0.95, y: -r * 0.38, width: r * 1.90, height: r * 0.76))
                .applying(CGAffineTransform(rotationAngle: tilt).concatenating(CGAffineTransform(translationX: hub.x, y: hub.y)))
            context.stroke(band, with: .color(brass.opacity(0.32)), lineWidth: 1.05)
        }

        // Ursa Major (北斗七星) across the upper-left atlas sky
        let dipper: [CGPoint] = [
            CGPoint(x: w * 0.08, y: 66),
            CGPoint(x: w * 0.17, y: 60),
            CGPoint(x: w * 0.25, y: 72),
            CGPoint(x: w * 0.34, y: 82),
            CGPoint(x: w * 0.35, y: 110),
            CGPoint(x: w * 0.48, y: 114),
            CGPoint(x: w * 0.50, y: 86)
        ]
        var line = Path()
        for (idx, pt) in dipper.enumerated() {
            if idx == 0 { line.move(to: pt) } else { line.addLine(to: pt) }
        }
        line.addLine(to: dipper[3])
        context.stroke(line, with: .color(lapis.opacity(0.32)), lineWidth: 1.0)
        for (idx, pt) in dipper.enumerated() {
            drawFourPointStar(context: &context, center: pt, outer: idx == 3 || idx == 6 ? 5.4 : 4.0, color: brass.opacity(0.62))
        }

        // Lower-left retrograde degree ring
        let lower = CGPoint(x: w * 0.12, y: h * 0.84)
        context.stroke(circlePath(lower, 124), with: .color(lapis.opacity(0.24)), lineWidth: 1.0)
        context.stroke(circlePath(lower, 96), with: .color(brass.opacity(0.26)), style: StrokeStyle(lineWidth: 0.85, dash: [4, 4]))
    }

    private func drawNavigationChart(
        context: inout GraphicsContext,
        size: CGSize,
        brass: Color,
        lapis: Color
    ) {
        let w = size.width
        let h = size.height
        let rose = CGPoint(x: w * 0.20, y: 94)
        let r: CGFloat = 122

        context.stroke(circlePath(rose, r), with: .color(brass.opacity(0.38)), lineWidth: 1.2)
        context.stroke(circlePath(rose, r * 0.84), with: .color(lapis.opacity(0.24)), lineWidth: 0.8)
        context.stroke(circlePath(rose, r * 0.32), with: .color(brass.opacity(0.34)), lineWidth: 0.9)

        // Rhumb lines radiating across the navigation chart
        for i in 0..<16 {
            let a = CGFloat(i) * (.pi / 8)
            let isCardinal = i.isMultiple(of: 4)
            let isOrdinal = i.isMultiple(of: 2)
            var rhumb = Path()
            rhumb.move(to: CGPoint(x: rose.x + cos(a) * (r * 0.18), y: rose.y + sin(a) * (r * 0.18)))
            let reach: CGFloat = isOrdinal ? max(w, h) * 0.85 : r
            rhumb.addLine(to: CGPoint(x: rose.x + cos(a) * reach, y: rose.y + sin(a) * reach))
            context.stroke(
                rhumb,
                with: .color(isCardinal ? brass.opacity(0.26) : lapis.opacity(0.14)),
                lineWidth: isCardinal ? 0.95 : 0.6
            )
        }

        // Compass star points at center of rose
        drawFourPointStar(context: &context, center: rose, outer: 22, color: brass.opacity(0.42))

        // Upper-right sextant waypoint trail
        let waypoints: [CGPoint] = [
            CGPoint(x: w * 0.56, y: 98),
            CGPoint(x: w * 0.69, y: 68),
            CGPoint(x: w * 0.82, y: 84),
            CGPoint(x: w * 0.92, y: 56)
        ]
        var route = Path()
        for (idx, pt) in waypoints.enumerated() {
            if idx == 0 { route.move(to: pt) } else { route.addLine(to: pt) }
        }
        context.stroke(route, with: .color(brass.opacity(0.38)), style: StrokeStyle(lineWidth: 1.1, dash: [4, 4]))
        for pt in waypoints {
            drawFourPointStar(context: &context, center: pt, outer: 5.0, color: brass.opacity(0.65))
        }
    }

    private func drawNebulaConstellations(
        context: inout GraphicsContext,
        size: CGSize,
        brass: Color,
        lapis: Color
    ) {
        let w = size.width
        let h = size.height

        // Cassiopeia W-asterism at upper-right
        let cassiopeia: [CGPoint] = [
            CGPoint(x: w * 0.56, y: 62),
            CGPoint(x: w * 0.65, y: 94),
            CGPoint(x: w * 0.74, y: 74),
            CGPoint(x: w * 0.83, y: 102),
            CGPoint(x: w * 0.92, y: 66)
        ]
        var casPath = Path()
        for (idx, pt) in cassiopeia.enumerated() {
            if idx == 0 { casPath.move(to: pt) } else { casPath.addLine(to: pt) }
        }
        context.stroke(casPath, with: .color(brass.opacity(0.36)), lineWidth: 1.05)
        for pt in cassiopeia {
            drawFourPointStar(context: &context, center: pt, outer: 5.0, color: brass.opacity(0.64))
        }

        // Cygnus Northern Cross at upper-left
        let cygnus: [CGPoint] = [
            CGPoint(x: w * 0.22, y: 50),
            CGPoint(x: w * 0.24, y: 84),
            CGPoint(x: w * 0.26, y: 126),
            CGPoint(x: w * 0.11, y: 90),
            CGPoint(x: w * 0.38, y: 78)
        ]
        var cygPath = Path()
        cygPath.move(to: cygnus[0])
        cygPath.addLine(to: cygnus[2])
        cygPath.move(to: cygnus[3])
        cygPath.addLine(to: cygnus[1])
        cygPath.addLine(to: cygnus[4])
        context.stroke(cygPath, with: .color(lapis.opacity(0.32)), lineWidth: 1.0)
        for (idx, pt) in cygnus.enumerated() {
            drawFourPointStar(context: &context, center: pt, outer: idx == 1 ? 5.6 : 4.0, color: lapis.opacity(0.52))
        }

        // Mid & lower orbital coordinate rings peeking between Bento tiles
        let midHub = CGPoint(x: w * 0.50, y: h * 0.46)
        context.stroke(circlePath(midHub, w * 0.42), with: .color(brass.opacity(0.24)), lineWidth: 0.95)
        context.stroke(circlePath(midHub, w * 0.31), with: .color(lapis.opacity(0.20)), style: StrokeStyle(lineWidth: 0.8, dash: [4, 5]))

        let lowHub = CGPoint(x: w * 0.84, y: h * 0.82)
        context.stroke(circlePath(lowHub, 118), with: .color(brass.opacity(0.26)), lineWidth: 1.0)
    }

    private func drawHorologyVault(
        context: inout GraphicsContext,
        size: CGSize,
        brass: Color,
        lapis: Color,
        time: TimeInterval
    ) {
        let w = size.width
        let h = size.height
        let rot = CGFloat(time * 0.06)

        drawGearWheel(
            context: &context,
            center: CGPoint(x: w * 0.84, y: 96),
            radius: 112,
            teeth: 24,
            rotation: rot,
            color: brass.opacity(0.36)
        )
        drawGearWheel(
            context: &context,
            center: CGPoint(x: w * 0.50, y: 64),
            radius: 62,
            teeth: 16,
            rotation: -rot * 1.5,
            color: lapis.opacity(0.28)
        )
        drawGearWheel(
            context: &context,
            center: CGPoint(x: w * 0.14, y: h * 0.80),
            radius: 94,
            teeth: 20,
            rotation: rot * 0.8,
            color: brass.opacity(0.28)
        )
    }

    private func drawGearWheel(
        context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        teeth: Int,
        rotation: CGFloat,
        color: Color
    ) {
        let innerRim = radius * 0.84
        let hubR = radius * 0.22
        context.stroke(circlePath(center, radius), with: .color(color), lineWidth: 1.1)
        context.stroke(circlePath(center, innerRim), with: .color(color), lineWidth: 0.9)
        context.stroke(circlePath(center, hubR), with: .color(color), lineWidth: 1.1)

        var teethPath = Path()
        for i in 0..<teeth {
            let a = CGFloat(i) * (2 * .pi / CGFloat(teeth)) + rotation
            teethPath.move(to: CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius))
            teethPath.addLine(to: CGPoint(x: center.x + cos(a) * (radius + 6.5), y: center.y + sin(a) * (radius + 6.5)))
        }
        context.stroke(teethPath, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .butt))

        var spokes = Path()
        for i in 0..<6 {
            let a = CGFloat(i) * (.pi / 3) + rotation
            spokes.move(to: CGPoint(x: center.x + cos(a) * hubR, y: center.y + sin(a) * hubR))
            spokes.addLine(to: CGPoint(x: center.x + cos(a) * innerRim, y: center.y + sin(a) * innerRim))
        }
        context.stroke(spokes, with: .color(color), lineWidth: 0.9)
    }

    private func circlePath(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func drawFourPointStar(context: inout GraphicsContext, center: CGPoint, outer: CGFloat, color: Color) {
        let inner = outer * 0.32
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
}

// MARK: - 青瓷 (Celadon) Song Porcelain & Literati Glyph Set

/// Hand-crafted Song Dynasty Ru-ware porcelain & literati seal glyphs authored on a 24 × 24 grid
/// for the 青瓷 (`.celadon`) VIP theme.
enum CeladonGlyph: String, CaseIterable {
    /// 当下 / focus: 北宋汝窑莲花式温碗 (Lotus-petal celadon bowl on pedestal).
    case lotusBowl
    /// 过去: 玉璧古瓷环 (Concentric jade bi disc with hairline crackle notch).
    case jadeBi
    /// 未来: 宋代玉壶春瓶 (Slender-neck pear-shaped celadon vase).
    case yuhuchunVase
    /// 扩展 / 项目: 开片方印 (Traditional Song potter's square seal).
    case kilnSeal
    /// 我的 / 设置: 汝窑三足熏炉 (Tripod celadon censer with rising mist curl).
    case incenseCenser
    /// 常规任务: 青瓷莲瓣叶 (Delicate lotus petal with central vein).
    case crackleLeaf
    /// 截止任务 / 过期: 窑火朱印 (Kiln ember diamond inside a seal ring).
    case kilnEmber
    /// 休闲任务 / 习惯: 瓷月涟漪 (Crescent moon over calm water ripple).
    case celadonMoon
    /// 已完成: 金缮圆满印 (Circular ceramic medallion with kintsugi gold star).
    case kintsugiSeal
    /// 时间 / 草稿 / 空白: 汝窑天青盏 (Serene Song teacup profile).
    case teaCup
    /// 进行中: 垂釉露滴 (Luminous celadon glaze droplet).
    case glazeDrop
    /// 冻结: 蝉翼冰裂纹 (Hexagonal porcelain ice-crackle crystal).
    case iceCrackle

    init?(systemName: String) {
        switch systemName {
        case "target", "sun.max", "sun.max.fill":
            self = .lotusBowl
        case "clock.arrow.circlepath":
            self = .jadeBi
        case "calendar.badge.clock", "calendar.badge.plus":
            self = .yuhuchunVase
        case "calendar.badge.checkmark", "checkmark.circle", "checkmark.circle.fill", "checkmark.seal", "checkmark.seal.fill":
            self = .kintsugiSeal
        case "square.grid.2x2", "circle.grid.2x2", "folder", "folder.fill":
            self = .kilnSeal
        case "gearshape", "gearshape.fill", "bandage", "bandage.fill":
            self = .incenseCenser
        case "clock", "clock.fill", "hourglass", "hourglass.circle", "hourglass.circle.fill":
            self = .teaCup
        case "flame", "flame.fill":
            self = .kilnEmber
        case "snowflake":
            self = .iceCrackle
        case "leaf", "leaf.fill", "repeat", "repeat.circle", "repeat.circle.fill":
            self = .celadonMoon
        default:
            return nil
        }
    }

    init?(tabSystemName systemName: String) {
        switch systemName {
        case "calendar":
            self = .yuhuchunVase
        default:
            self.init(systemName: systemName)
        }
    }

    init?(builtInType kind: TaskType, iconName: String) {
        guard iconName == kind.iconName else { return nil }
        switch kind {
        case .regular: self = .crackleLeaf
        case .ddl: self = .kilnEmber
        case .leisure: self = .celadonMoon
        }
    }

    init(status: DayStatus) {
        switch status {
        case .empty: self = .teaCup
        case .draft: self = .crackleLeaf
        case .execute: self = .glazeDrop
        case .completed: self = .kintsugiSeal
        case .expired: self = .kilnEmber
        }
    }

    var steps: [AstrolabeGlyphStep] {
        switch self {
        case .lotusBowl:
            // Classic Song lotus-petal warming bowl on flared foot
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Path { p in
                    // Petal rim wave
                    p.move(to: CGPoint(x: 4.0, y: 10.5))
                    p.addQuadCurve(to: CGPoint(x: 8.5, y: 9.0), control: CGPoint(x: 6.2, y: 7.5))
                    p.addQuadCurve(to: CGPoint(x: 15.5, y: 9.0), control: CGPoint(x: 12.0, y: 6.8))
                    p.addQuadCurve(to: CGPoint(x: 20.0, y: 10.5), control: CGPoint(x: 17.8, y: 7.5))
                    // Bowl body
                    p.addCurve(to: CGPoint(x: 15.2, y: 16.8), control1: CGPoint(x: 19.6, y: 14.4), control2: CGPoint(x: 17.5, y: 16.4))
                    p.addLine(to: CGPoint(x: 8.8, y: 16.8))
                    p.addCurve(to: CGPoint(x: 4.0, y: 10.5), control1: CGPoint(x: 6.5, y: 16.4), control2: CGPoint(x: 4.4, y: 14.4))
                    // Pedestal foot
                    p.move(to: CGPoint(x: 9.2, y: 16.8))
                    p.addLine(to: CGPoint(x: 7.8, y: 19.8))
                    p.addLine(to: CGPoint(x: 16.2, y: 19.8))
                    p.addLine(to: CGPoint(x: 14.8, y: 16.8))
                }),
                AstrolabeGlyphStep(paint: .stroke(1.15), cuts: false, path: Path { p in
                    // Central petal ridge
                    p.move(to: CGPoint(x: 12.0, y: 9.0))
                    p.addLine(to: CGPoint(x: 12.0, y: 16.6))
                })
            ]

        case .jadeBi:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.7), cuts: false, path: Path(ellipseIn: CGRect(x: 4.2, y: 4.2, width: 15.6, height: 15.6))),
                AstrolabeGlyphStep(paint: .stroke(1.5), cuts: false, path: Path(ellipseIn: CGRect(x: 8.8, y: 8.8, width: 6.4, height: 6.4))),
                AstrolabeGlyphStep(paint: .stroke(1.2), cuts: false, path: Path { p in
                    // Kintsugi crackle vein bridging outer and inner ring
                    p.move(to: CGPoint(x: 16.8, y: 6.2))
                    p.addLine(to: CGPoint(x: 14.6, y: 8.8))
                    p.move(to: CGPoint(x: 7.2, y: 17.8))
                    p.addLine(to: CGPoint(x: 9.4, y: 15.2))
                })
            ]

        case .yuhuchunVase:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Path { p in
                    // Flared mouth
                    p.move(to: CGPoint(x: 8.4, y: 4.2))
                    p.addLine(to: CGPoint(x: 15.6, y: 4.2))
                    // Slender neck curving into pear belly
                    p.move(to: CGPoint(x: 9.5, y: 4.2))
                    p.addCurve(to: CGPoint(x: 6.6, y: 14.8), control1: CGPoint(x: 10.6, y: 8.6), control2: CGPoint(x: 6.2, y: 11.2))
                    p.addCurve(to: CGPoint(x: 9.4, y: 19.8), control1: CGPoint(x: 6.8, y: 17.8), control2: CGPoint(x: 8.4, y: 19.2))
                    p.addLine(to: CGPoint(x: 14.6, y: 19.8))
                    p.addCurve(to: CGPoint(x: 17.4, y: 14.8), control1: CGPoint(x: 15.6, y: 19.2), control2: CGPoint(x: 17.2, y: 17.8))
                    p.addCurve(to: CGPoint(x: 14.5, y: 4.2), control1: CGPoint(x: 17.8, y: 11.2), control2: CGPoint(x: 13.4, y: 8.6))
                }),
                AstrolabeGlyphStep(paint: .stroke(1.15), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 8.8, y: 15.0))
                    p.addQuadCurve(to: CGPoint(x: 15.2, y: 15.0), control: CGPoint(x: 12.0, y: 16.4))
                })
            ]

        case .kilnSeal:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Path(roundedRect: CGRect(x: 4.6, y: 4.6, width: 14.8, height: 14.8), cornerRadius: 2.8)),
                AstrolabeGlyphStep(paint: .stroke(1.35), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 12.0, y: 4.8))
                    p.addLine(to: CGPoint(x: 12.0, y: 19.2))
                    p.move(to: CGPoint(x: 4.8, y: 12.0))
                    p.addLine(to: CGPoint(x: 19.2, y: 12.0))
                }),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Path(ellipseIn: CGRect(x: 10.4, y: 10.4, width: 3.2, height: 3.2)))
            ]

        case .incenseCenser:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Path { p in
                    // Censer rim & belly
                    p.move(to: CGPoint(x: 5.5, y: 11.0))
                    p.addLine(to: CGPoint(x: 18.5, y: 11.0))
                    p.addCurve(to: CGPoint(x: 16.5, y: 16.8), control1: CGPoint(x: 18.8, y: 14.4), control2: CGPoint(x: 17.8, y: 16.2))
                    p.addLine(to: CGPoint(x: 7.5, y: 16.8))
                    p.addCurve(to: CGPoint(x: 5.5, y: 11.0), control1: CGPoint(x: 6.2, y: 16.2), control2: CGPoint(x: 5.2, y: 14.4))
                    // Tripod legs
                    p.move(to: CGPoint(x: 8.4, y: 16.8)); p.addLine(to: CGPoint(x: 7.4, y: 20.0))
                    p.move(to: CGPoint(x: 12.0, y: 16.8)); p.addLine(to: CGPoint(x: 12.0, y: 20.0))
                    p.move(to: CGPoint(x: 15.6, y: 16.8)); p.addLine(to: CGPoint(x: 16.6, y: 20.0))
                }),
                AstrolabeGlyphStep(paint: .stroke(1.3), cuts: false, path: Path { p in
                    // Rising incense curl
                    p.move(to: CGPoint(x: 12.0, y: 9.4))
                    p.addCurve(to: CGPoint(x: 12.2, y: 4.0), control1: CGPoint(x: 9.6, y: 7.4), control2: CGPoint(x: 14.6, y: 5.8))
                })
            ]

        case .crackleLeaf:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 12.0, y: 3.8))
                    p.addCurve(to: CGPoint(x: 18.2, y: 13.4), control1: CGPoint(x: 16.4, y: 6.4), control2: CGPoint(x: 18.8, y: 10.2))
                    p.addCurve(to: CGPoint(x: 12.0, y: 20.2), control1: CGPoint(x: 17.6, y: 16.8), control2: CGPoint(x: 15.2, y: 19.2))
                    p.addCurve(to: CGPoint(x: 5.8, y: 13.4), control1: CGPoint(x: 8.8, y: 19.2), control2: CGPoint(x: 6.4, y: 16.8))
                    p.addCurve(to: CGPoint(x: 12.0, y: 3.8), control1: CGPoint(x: 5.2, y: 10.2), control2: CGPoint(x: 7.6, y: 6.4))
                }),
                AstrolabeGlyphStep(paint: .stroke(1.3), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 12.0, y: 6.4))
                    p.addLine(to: CGPoint(x: 12.0, y: 18.6))
                })
            ]

        case .kilnEmber:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.6), cuts: false, path: Path(ellipseIn: CGRect(x: 4.4, y: 4.4, width: 15.2, height: 15.2))),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 12.0, y: 7.0))
                    p.addLine(to: CGPoint(x: 16.2, y: 12.0))
                    p.addLine(to: CGPoint(x: 12.0, y: 17.0))
                    p.addLine(to: CGPoint(x: 7.8, y: 12.0))
                    p.closeSubpath()
                })
            ]

        case .celadonMoon:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Path { p in
                    p.addArc(center: CGPoint(x: 12.6, y: 10.2), radius: 5.2, startAngle: .degrees(35), endAngle: .degrees(245), clockwise: false)
                    p.addQuadCurve(to: CGPoint(x: 16.8, y: 13.2), control: CGPoint(x: 11.4, y: 11.6))
                }),
                AstrolabeGlyphStep(paint: .stroke(1.45), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 5.0, y: 17.6))
                    p.addQuadCurve(to: CGPoint(x: 19.0, y: 17.6), control: CGPoint(x: 12.0, y: 15.6))
                    p.move(to: CGPoint(x: 8.2, y: 20.2))
                    p.addLine(to: CGPoint(x: 15.8, y: 20.2))
                })
            ]

        case .kintsugiSeal:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Path(ellipseIn: CGRect(x: 4.4, y: 4.4, width: 15.2, height: 15.2))),
                AstrolabeGlyphStep(paint: .stroke(1.75), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 8.2, y: 12.2))
                    p.addLine(to: CGPoint(x: 11.0, y: 15.0))
                    p.addLine(to: CGPoint(x: 16.4, y: 9.2))
                })
            ]

        case .teaCup:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.65), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 4.8, y: 9.6))
                    p.addLine(to: CGPoint(x: 19.2, y: 9.6))
                    p.addCurve(to: CGPoint(x: 14.8, y: 17.2), control1: CGPoint(x: 18.8, y: 14.2), control2: CGPoint(x: 17.0, y: 16.8))
                    p.addLine(to: CGPoint(x: 9.2, y: 17.2))
                    p.addCurve(to: CGPoint(x: 4.8, y: 9.6), control1: CGPoint(x: 7.0, y: 16.8), control2: CGPoint(x: 5.2, y: 14.2))
                    p.move(to: CGPoint(x: 8.6, y: 19.4))
                    p.addLine(to: CGPoint(x: 15.4, y: 19.4))
                })
            ]

        case .glazeDrop:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.7), cuts: false, path: Path { p in
                    p.move(to: CGPoint(x: 12.0, y: 4.0))
                    p.addCurve(to: CGPoint(x: 17.6, y: 14.2), control1: CGPoint(x: 14.8, y: 8.2), control2: CGPoint(x: 17.6, y: 11.0))
                    p.addArc(center: CGPoint(x: 12.0, y: 14.2), radius: 5.6, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
                    p.addCurve(to: CGPoint(x: 12.0, y: 4.0), control1: CGPoint(x: 6.4, y: 11.0), control2: CGPoint(x: 9.2, y: 8.2))
                }),
                AstrolabeGlyphStep(paint: .fill, cuts: false, path: Path(ellipseIn: CGRect(x: 10.6, y: 13.0, width: 2.8, height: 2.8)))
            ]

        case .iceCrackle:
            return [
                AstrolabeGlyphStep(paint: .stroke(1.55), cuts: false, path: Path { p in
                    for i in 0..<6 {
                        let a = CGFloat(i) * (.pi / 3) - .pi / 2
                        let pt = CGPoint(x: 12 + cos(a) * 7.6, y: 12 + sin(a) * 7.6)
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    p.closeSubpath()
                    p.move(to: CGPoint(x: 12.0, y: 4.4)); p.addLine(to: CGPoint(x: 12.0, y: 12.0))
                    p.move(to: CGPoint(x: 12.0, y: 12.0)); p.addLine(to: CGPoint(x: 18.6, y: 15.8))
                    p.move(to: CGPoint(x: 12.0, y: 12.0)); p.addLine(to: CGPoint(x: 5.4, y: 15.8))
                })
            ]
        }
    }
}

struct CeladonGlyphView: View {
    let glyph: CeladonGlyph

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let scale = side / 24
            let dx = (size.width - side) / 2
            let dy = (size.height - side) / 2

            context.translateBy(x: dx, y: dy)
            context.scaleBy(x: scale, y: scale)

            for step in glyph.steps {
                switch step.paint {
                case .fill:
                    context.fill(step.path, with: .foreground)
                case .stroke(let width):
                    context.stroke(
                        step.path,
                        with: .foreground,
                        style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
                    )
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

@MainActor
enum CeladonTabIcon {
    private static var cache: [CeladonGlyph: UIImage] = [:]

    static func image(_ glyph: CeladonGlyph, fallbackSystemName: String) -> Image {
        if let cached = cache[glyph] {
            return Image(uiImage: cached)
        }
        let renderer = ImageRenderer(
            content: CeladonGlyphView(glyph: glyph)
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
