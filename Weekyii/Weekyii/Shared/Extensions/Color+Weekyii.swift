import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum WeekTheme: String, CaseIterable, Codable, Identifiable {
    case amber
    case ocean
    case forest
    case rose
    case lavender
    case graphite
    case sunset
    case mint
    case midnight
    case lotr
    // Personalised themes: these ship with their own visual language, not just a palette.
    case astrolabe
    case brutal
    case neon
    case paper
    case terminal
    case cat
    case quenya
    case celadon
    /// Retired identifier, kept only to decode and migrate existing selections.
    case ring
    /// Retired from 外观与主题. The case stays so a stored `"blueprint"` still
    /// decodes; `resolvedTheme` and the settings list both send it to amber.
    case blueprint

    var id: String { rawValue }

    /// Retired identifiers remain decodable, but are not offered in settings.
    var isSelectable: Bool { self != .blueprint && self != .ring && self != .lotr }

    var displayName: String {
        switch self {
        case .amber: return "琥珀"
        case .ocean: return "海蓝"
        case .forest: return "森绿"
        case .rose: return "玫瑰"
        case .lavender: return "薰紫"
        case .graphite: return "石墨"
        case .sunset: return "落日"
        case .mint: return "薄荷"
        case .midnight: return "极夜"
        case .lotr: return String(localized: "theme.lotr.name", defaultValue: "魔戒")
        case .astrolabe: return String(localized: "theme.astrolabe.name", defaultValue: "星轨")
        case .brutal: return String(localized: "theme.brutal.name", defaultValue: "粗野")
        case .neon: return String(localized: "theme.neon.name", defaultValue: "霓虹")
        case .paper: return String(localized: "theme.paper.name", defaultValue: "纸感")
        case .terminal: return String(localized: "theme.terminal.name", defaultValue: "终端")
        case .cat: return String(localized: "theme.cat.name", defaultValue: "猫猫")
        case .quenya: return String(localized: "theme.quenya.name", defaultValue: "昆雅")
        case .celadon: return String(localized: "theme.celadon.name", defaultValue: "青瓷")
        case .ring: return String(localized: "theme.ring.name", defaultValue: "指环王")
        case .blueprint: return String(localized: "theme.blueprint.name", defaultValue: "蓝图")
        }
    }

    var isPremiumTheme: Bool {
        self == .lotr
    }

    /// Visual form (not colour): corner radius, borders, shadows and icon style.
    /// The ten original themes keep `.classic` so their appearance never changes;
    /// personalised themes override it to ship a different visual language.
    var visualStyle: ThemeVisualStyle {
        switch self {
        case .quenya: return .classic
        case .astrolabe:
            return .astrolabe
        case .brutal:
            return .brutalist
        case .neon:
            return .neon
        case .paper:
            return .paper
        case .terminal:
            return .terminal
        case .blueprint:
            return .drafting
        case .amber, .ocean, .forest, .rose, .lavender, .graphite, .sunset, .mint, .midnight, .lotr, .cat, .ring, .celadon:
            return .classic
        }
    }

    var primaryColor: Color {
        Color(hex: palettePair.light.primary)
    }

    var accentColor: Color {
        Color(hex: palettePair.light.accentOrange)
    }

    var backgroundColor: Color {
        Color(hex: palettePair.light.backgroundSecondary)
    }

    var primaryThemeHex: String {
        palettePair.light.primary
    }

    var primaryThemeLightHex: String {
        palettePair.light.primaryLight
    }

    var widgetAccentHex: String {
        palettePair.light.accentOrange
    }

    var widgetBackgroundHex: String {
        palettePair.light.backgroundSecondary
    }

    var widgetTextPrimaryHex: String {
        palettePair.light.textPrimary
    }

    var widgetTextSecondaryHex: String {
        palettePair.light.textSecondary
    }

    var suspendedModulePalette: SemanticModulePalette {
        SemanticModulePalette(
            tintHex: primaryThemeHex,
            tintLightHex: primaryThemeLightHex
        )
    }

    func palette(for appearanceMode: AppearanceMode, systemIsDark: Bool) -> WeekThemePalette {
        switch appearanceMode {
        case .light:
            return palettePair.light
        case .dark:
            return palettePair.dark
        case .system:
            return systemIsDark ? palettePair.dark : palettePair.light
        }
    }

    func widgetThemeSnapshot(appearanceMode: AppearanceMode) -> WidgetThemeSnapshot {
        WidgetThemeSnapshot(
            primaryHex: palettePair.light.primary,
            primaryLightHex: palettePair.light.primaryLight,
            accentHex: palettePair.light.accentOrange,
            backgroundHex: palettePair.light.backgroundSecondary,
            textPrimaryHex: palettePair.light.textPrimary,
            textSecondaryHex: palettePair.light.textSecondary,
            darkPrimaryHex: palettePair.dark.primary,
            darkPrimaryLightHex: palettePair.dark.primaryLight,
            darkAccentHex: palettePair.dark.accentOrange,
            darkBackgroundHex: palettePair.dark.backgroundSecondary,
            darkTextPrimaryHex: palettePair.dark.textPrimary,
            darkTextSecondaryHex: palettePair.dark.textSecondary,
            successHex: palettePair.light.accentGreen,
            darkSuccessHex: palettePair.dark.accentGreen,
            appearanceModeRaw: appearanceMode.rawValue
        )
    }

    func liveActivityThemeSnapshot(appearanceMode: AppearanceMode) -> LiveActivityThemeSnapshot {
        LiveActivityThemeSnapshot(
            islandTextPrimaryHex: palettePair.dark.textPrimary,
            islandTextSecondaryHex: palettePair.dark.textSecondary,
            islandAccentHex: palettePair.dark.primary,
            islandWarningHex: palettePair.dark.taskDDL,
            islandSuccessHex: self == .lotr || self == .ring ? palettePair.dark.primaryLight : palettePair.dark.taskRegular,
            islandChipPrimaryHex: palettePair.dark.primary,
            islandChipSecondaryHex: palettePair.dark.accentOrange,
            islandKeylineHex: palettePair.dark.primaryLight,
            lockBackgroundHex: palettePair.light.backgroundSecondary,
            lockSurfaceHex: palettePair.light.backgroundTertiary,
            lockTextPrimaryHex: palettePair.light.textPrimary,
            lockTextSecondaryHex: palettePair.light.textSecondary,
            lockAccentHex: palettePair.light.primary,
            lockProgressTrackHex: palettePair.light.primaryLight,
            darkLockBackgroundHex: palettePair.dark.backgroundSecondary,
            darkLockSurfaceHex: palettePair.dark.backgroundTertiary,
            darkLockTextPrimaryHex: palettePair.dark.textPrimary,
            darkLockTextSecondaryHex: palettePair.dark.textSecondary,
            darkLockAccentHex: palettePair.dark.primary,
            darkLockProgressTrackHex: palettePair.dark.primaryLight,
            appearanceModeRaw: appearanceMode.rawValue,
            gildedActions: self == .lotr || self == .ring ? true : nil
        )
    }

    /// Whether this theme recolours the three built-in task types with its own
    /// palette (魔戒 / 昆雅: mithril / ember / elven leaf).
    var themesBuiltInTypeColors: Bool {
        self == .lotr || self == .ring || self == .quenya || self == .astrolabe
    }

    /// Built-in task types keep a fixed stored colour. Themes that recolour the
    /// built-in types swap that untouched default for their own palette colour;
    /// colours the user picked are kept.
    func themedTypeColorHex(storedHex: String?, baseKind: TaskType, isDark: Bool) -> String? {
        guard themesBuiltInTypeColors,
              let storedHex,
              TaskTypeDefinition.isBuiltInDefaultColor(storedHex, for: baseKind) else {
            return storedHex
        }
        let palette = isDark ? palettePair.dark : palettePair.light
        switch baseKind {
        case .regular: return palette.taskRegular
        case .ddl: return palette.taskDDL
        case .leisure: return palette.taskLeisure
        }
    }

    private var palettePair: WeekThemePalettePair {
        WeekThemePalettePair.forTheme(self)
    }

    /// `premiumThemeUnlocked` mirrors the resolved VIP access (written only by
    /// `PurchaseService`). A locked VIP theme falls back to amber for display while
    /// the user's stored choice is kept, so renewing restores it automatically.
    /// Migrate retired selections before checking the current VIP entitlement.
    static func canonicalStoredThemeRaw(_ raw: String) -> String {
        switch raw {
        case WeekTheme.blueprint.rawValue: return WeekTheme.amber.rawValue
        case WeekTheme.ring.rawValue, WeekTheme.lotr.rawValue: return WeekTheme.amber.rawValue
        default: return raw
        }
    }

    static func resolvedTheme(rawValue: String?, premiumThemeUnlocked: Bool) -> WeekTheme {
        let canonical = canonicalStoredThemeRaw(rawValue ?? "")
        let requestedTheme = WeekTheme(rawValue: canonical) ?? .amber
        guard requestedTheme.isSelectable else { return .amber }
        guard requestedTheme.requiresVIP, !premiumThemeUnlocked else {
            return requestedTheme
        }
        return .amber
    }

    static var activeTheme: WeekTheme {
        WeekThemeRuntime.currentTheme()
    }
}

// MARK: - Theme visual language (form, not colour)

/// How a theme renders frames, bars and icons. Deliberately separated from
/// `WeekThemePalette` so a theme can change its *shape* without touching its colours.
struct ThemeVisualStyle: Equatable {
    /// Corner radius for cards and frames.
    var cornerRadius: CGFloat
    /// Border width; `0` renders no stroke.
    var borderWidth: CGFloat
    /// Border colour in light mode. `nil` falls back to `backgroundTertiary`.
    var borderColorHexLight: String?
    /// Border colour in dark mode. Kept separate because an ink border vanishes on a dark surface.
    var borderColorHexDark: String?
    /// `nil` renders no shadow.
    var shadow: ThemeShadowStyle?
    /// SF Symbol variant applied app-wide through `.symbolVariant(_:)`.
    var symbolVariant: ThemeSymbolVariant
    /// Multiplier applied to the thickness a caller asked for on rings/bars.
    /// `1.0` keeps the original Weekyii weight, which is why this is a scale
    /// rather than an absolute width: call sites pass 4, 8, 12 … and every one
    /// of them has to stay pixel-identical under `.classic`.
    var barScale: CGFloat
    /// Bar corner radius in points. `nil` keeps the pill shape (half the height).
    var barCornerRadius: CGFloat?

    /// The original Weekyii look: soft radius, hairline border, diffuse shadow, outline icons.
    static let classic = ThemeVisualStyle(
        cornerRadius: 12,
        borderWidth: 1,
        borderColorHexLight: nil,
        borderColorHexDark: nil,
        shadow: ThemeShadowStyle(colorHex: "#3A2A22", opacity: 0.08, radius: 10, x: 0, y: 3),
        symbolVariant: .none,
        barScale: 1.0,
        barCornerRadius: nil
    )

    /// Neo-brutalism: near-square corners, heavy ink border, hard offset shadow, filled icons.
    static let brutalist = ThemeVisualStyle(
        cornerRadius: 4,
        borderWidth: 2.5,
        borderColorHexLight: "#111111",
        borderColorHexDark: "#F2F2F2",
        shadow: ThemeShadowStyle(colorHex: "#000000", opacity: 1.0, radius: 0, x: 4, y: 4),
        symbolVariant: .fill,
        barScale: 1.5,
        barCornerRadius: 0
    )

    /// Cyberpunk neon: medium radius, glowing accent border, neon bloom, filled icons.
    static let neon = ThemeVisualStyle(
        cornerRadius: 14,
        borderWidth: 1.5,
        borderColorHexLight: "#007C91",
        borderColorHexDark: "#00F0FF",
        shadow: ThemeShadowStyle(colorHex: "#00F0FF", opacity: 0.35, radius: 16, x: 0, y: 0),
        symbolVariant: .fill,
        barScale: 1.25,
        barCornerRadius: nil
    )

    /// Printed page: near-square cards, hairline rules, no elevation, thin square bars.
    static let paper = ThemeVisualStyle(
        cornerRadius: 2,
        borderWidth: 0.75,
        borderColorHexLight: "#D6C9B4",
        borderColorHexDark: "#4A453D",
        shadow: .flat,
        symbolVariant: .none,
        barScale: 0.6,
        barCornerRadius: 0.5
    )

    /// Phosphor terminal: absolute right angles, 1pt phosphor rule, filled glyphs.
    static let terminal = ThemeVisualStyle(
        cornerRadius: 0,
        borderWidth: 1,
        borderColorHexLight: "#2F7A3F",
        borderColorHexDark: "#33FF66",
        shadow: .flat,
        symbolVariant: .fill,
        barScale: 0.8,
        barCornerRadius: 0
    )

    /// Drafting sheet: a small radius (drawn by hand, not by a stamp), one hairline
    /// rule, no elevation, hairline outline glyphs and square-capped bars.
    static let drafting = ThemeVisualStyle(
        cornerRadius: 4,
        borderWidth: 1,
        borderColorHexLight: "#C3D2DA",
        borderColorHexDark: "#23343E",
        shadow: .flat,
        symbolVariant: .none,
        barScale: 0.75,
        barCornerRadius: 0.5
    )

    /// Celestial observatory: refined medium radius, hairline brass/slate rule, soft navy shadow, slim bars.
    static let astrolabe = ThemeVisualStyle(
        cornerRadius: 14,
        borderWidth: 1,
        borderColorHexLight: "#C5CFE0",
        borderColorHexDark: "#2C3E63",
        shadow: ThemeShadowStyle(colorHex: "#0E1D38", opacity: 0.10, radius: 10, x: 0, y: 4),
        symbolVariant: .none,
        barScale: 0.9,
        barCornerRadius: nil
    )

    func borderColor(isDark: Bool) -> Color? {
        let hex = isDark ? borderColorHexDark : borderColorHexLight
        return hex.map { Color(hex: $0) }
    }
}

struct ThemeShadowStyle: Equatable {
    var colorHex: String
    var opacity: Double
    /// `0` produces a hard, unblurred offset shadow (the brutalist signature).
    var radius: CGFloat
    var x: CGFloat
    var y: CGFloat

    var color: Color {
        Color(hex: colorHex).opacity(opacity)
    }

    /// The original diffuse Weekyii shadow, used whenever a theme does not define one.
    static let classic = ThemeShadowStyle(colorHex: "#3A2A22", opacity: 0.08, radius: 10, x: 0, y: 3)

    /// No elevation. Expressed as a zeroed style rather than `nil`, because a
    /// `nil` shadow falls back to `.classic` and would silently re-add one.
    static let flat = ThemeShadowStyle(colorHex: "#000000", opacity: 0, radius: 0, x: 0, y: 0)
}

extension ThemeVisualStyle {
    /// Shadow to render, falling back to the classic diffuse shadow.
    var resolvedShadow: ThemeShadowStyle {
        shadow ?? .classic
    }

    /// Thickness for a ring/bar that the call site sized at `base`.
    /// Scaling (rather than an absolute width) is what keeps `.classic` unchanged
    /// across every call site, which pass 4, 8 and 12 points.
    func barThickness(_ base: CGFloat) -> CGFloat {
        base * barScale
    }

    /// Corner radius for a bar: `nil` means the pill shape the original used.
    func barCornerRadius(for thickness: CGFloat) -> CGFloat {
        barCornerRadius ?? thickness / 2
    }

    // MARK: - Settings picker swatch

    /// The 30pt theme swatch in 设置 is derived from the card form, so the picker
    /// previews the shape language too. Both factors are chosen so `.classic`
    /// reproduces the 7pt radius / 0.5pt rule the swatch has always had.
    var swatchRadius: CGFloat { cornerRadius * (7.0 / 12.0) }
    var swatchBorderWidth: CGFloat { borderWidth * 0.5 }

    /// Border colour that adapts to light/dark, falling back to `backgroundTertiary`.
    var resolvedBorderColor: Color {
        if let light = borderColorHexLight, let dark = borderColorHexDark {
            return Color.dynamic(lightHex: light, darkHex: dark)
        }
        return Color.backgroundTertiary
    }
}

enum ThemeSymbolVariant: Equatable {
    case none
    case fill
    case circle
    case square

    var symbolVariants: SymbolVariants {
        switch self {
        case .none: return .none
        case .fill: return .fill
        case .circle: return .circle
        case .square: return .square
        }
    }
}

// MARK: - Theme skin (how shared components draw themselves)

/// A light/dark hex pair. Resolves through the same appearance rules as the
/// palette colours, so an explicit 浅色/深色 setting wins over the system trait.
struct ThemeHexPair: Equatable {
    var light: String
    var dark: String

    init(_ light: String, _ dark: String) {
        self.light = light
        self.dark = dark
    }

    init(_ both: String) {
        self.init(both, both)
    }

    var color: Color {
        WeekThemeRuntime.color(lightHex: light, darkHex: dark)
    }
}

struct ThemeShadowSkin: Equatable {
    /// ARGB hex is allowed, so a glow can be visible in dark mode only.
    var color: ThemeHexPair
    var radius: CGFloat
    var x: CGFloat
    var y: CGFloat
}

/// A framed surface: cards, task rows and the feature panel.
struct ThemeSurfaceSkin: Equatable {
    var cornerRadius: CGFloat
    var borderWidth: CGFloat
    var border: ThemeHexPair
    /// `nil` keeps `backgroundSecondary`.
    var fill: ThemeHexPair? = nil
    var shadow: ThemeShadowSkin? = nil
    /// Drawn instead of `border` when set (neon sign tube).
    var borderGradient: [String]? = nil
    /// A second sheet peeking out under the bottom edge (paper).
    var stackLine: ThemeHexPair? = nil
    /// Gilded inner hairline (魔戒). The four corner brackets this used to draw
    /// alongside the hairline have been removed.
    var ornament: ThemeHexPair? = nil
    /// Warm glow rising from the top trailing corner inside the surface (魔戒 forge).
    var innerGlow: ThemeHexPair? = nil
    /// Which edges carry the border. `.horizontalRules` draws the surface as a
    /// block of a book page: a rule above and below, nothing at the sides.
    var edges: ThemeSurfaceEdges = .all
    /// A physical material drawn under the content (魔戒 red-book leather).
    var material: ThemeSurfaceMaterial? = nil
    /// A double gilt rule tooled just inside the edge, as on a bound cover.
    var tooling: ThemeHexPair? = nil
    /// Organic branching Kintsugi gold-leaf crackle vein + notched frame etched on Focus hero (青瓷).
    var kintsugiCrackle: ThemeHexPair? = nil
    /// Song porcelain stepped notched-corner inner hairline & faint corner ice-crackle filigree (青瓷普通卡).
    var celadonFiligree: ThemeHexPair? = nil
    /// The card's accent colour hangs from the top edge as a silk bookmark
    /// ribbon instead of the short 40 × 4 bar.
    var ribbonAccent: Bool = false
    /// The caller's accent washes the whole surface, so a page of cards shows
    /// several materials instead of one flat sheet (魔戒 paper stock).
    var tintsWithAccent: Bool = false
    /// The bookmark ribbon hangs near the top trailing corner instead of the
    /// leading one, so it never covers a header icon (指环王).
    var ribbonTrailing: Bool = false
    /// The caller's accent only tints the surface: no 40 × 4 bar on the top edge
    /// (猫猫). Has no effect unless `tintsWithAccent` is also set.
    var hidesAccentBar: Bool = false
    /// Allows a background decoration to show subtly through the bottom of a status card.
    var translucentBottom: Bool = false
}

/// Green leather with a gilt hairline for filled, selected controls (魔戒).
struct ThemeGildedFill: Equatable {
    var top: ThemeHexPair
    var bottom: ThemeHexPair
    /// Text and glyphs on the leather.
    var ink: ThemeHexPair
    /// Hairline just inside the edge.
    var hairline: ThemeHexPair

    var gradient: LinearGradient {
        LinearGradient(colors: [top.color, bottom.color], startPoint: .top, endPoint: .bottom)
    }
}

enum ThemeSurfaceEdges: Equatable {
    /// Border all round the rounded rect.
    case all
    /// Only a rule along the top and bottom edges.
    case horizontalRules
    /// Only a rule along the bottom edge (ledger rows).
    case bottomRule
}

enum ThemeSurfaceMaterial: Equatable {
    /// Tanned leather: a vertical two-tone fill with a fine pore grain.
    case leather(top: ThemeHexPair, bottom: ThemeHexPair)
    /// A smooth diagonal wash from the top leading to the bottom trailing
    /// corner, no grain (猫猫 ginger fur).
    case gradient(top: ThemeHexPair, bottom: ThemeHexPair)
}

/// Task rows: a surface plus the task-type bar on the leading edge.
struct ThemeRowSkin: Equatable {
    var surface: ThemeSurfaceSkin
    var barWidth: CGFloat
    var barCornerRadius: CGFloat
    var barGlows: Bool = false
    /// Bar runs edge to edge down the leading side with a divider in the border
    /// colour, instead of floating inside the padding (brutalist).
    var barFlush: Bool = false
    /// Built-in types still on their shipped colour take the theme's task-type
    /// colours and glyphs instead (魔戒).
    var themesBuiltInTypes: Bool = false
    /// The type colour washes the whole row and the type icon sits in a soft
    /// rounded chip, instead of a bar on the leading edge (猫猫).
    var typeChip: Bool = false
    /// Chip geometry and inks for `typeChip`. The defaults are 猫猫's soft
    /// chip; 指环王 uses a smaller ruled stamp with no row wash.
    var chipSize: CGFloat = 32
    var chipCornerRadius: CGFloat = 11
    var chipFillOpacity: Double = 0.16
    var chipBorderOpacity: Double = 0
    var rowWashOpacity: Double = 0.07
}

enum ThemeLabelKind: Equatable {
    /// Plain text in the label colour.
    case plain
    /// Inverted block behind the text (brutalist).
    case block
    /// Small letter-spaced caps (neon, paper).
    case spaced
    /// `> ` prompt in front of the text (terminal).
    case prompt
}

struct ThemeLabelSkin: Equatable {
    var kind: ThemeLabelKind
    var ink: ThemeHexPair
    var fill: ThemeHexPair? = nil
}

enum ThemeActionKind: Equatable {
    case capsule
    /// A rounded rectangle at the skin's medium radius (指环王).
    case roundedRect
    case rect
    case underline
    case stamp
    case bracket
}

/// One button look on the feature panel (secondary or primary action).
struct ThemeActionLook: Equatable {
    var kind: ThemeActionKind
    var ink: ThemeHexPair
    var fill: ThemeHexPair? = nil
    var border: ThemeHexPair? = nil
    var borderWidth: CGFloat = 0
    var hardShadow: ThemeHexPair? = nil
    /// A filled capsule casts a soft halo in its own colour.
    var glows: Bool = true
}

/// The emphasised surface that classic themes draw as a primary gradient with
/// white text (focus task, day completed, project hero).
struct ThemeFeatureSkin: Equatable {
    var surface: ThemeSurfaceSkin
    var ink: ThemeHexPair
    var secondaryInk: ThemeHexPair
    var label: ThemeLabelSkin
    var action: ThemeActionLook
    var primaryAction: ThemeActionLook
    /// Double rule down the leading edge (paper notebook margin).
    var marginRule: ThemeHexPair? = nil
    /// Block cursor after the title (terminal).
    var cursor: ThemeHexPair? = nil
    /// A band of Elvish-looking letter strokes tooled along the top edge, like
    /// the fire-letters on the Ring (魔戒). Pure ornament, never readable text.
    var inscription: ThemeHexPair? = nil
    /// Two ears peeking over the top edge and a tail curling out of the bottom
    /// trailing corner, so the panel itself reads as a cat (猫猫).
    var catEars: ThemeCatEars? = nil
}

/// Fur and inner-ear colours for `ThemeFeatureSkin.catEars`.
struct ThemeCatEars: Equatable {
    var fur: ThemeHexPair
    var innerEar: ThemeHexPair
    var tail: ThemeHexPair
}

enum ThemeBadgeKind: Equatable {
    /// Square tag: tinted fill, ink border, heavy text.
    case block
    /// Capsule outline in the status colour.
    case outline
    /// Rotated rubber stamp in the status colour.
    case stamp
    /// `[执行中]` in the status colour.
    case bracket
    /// A wax seal in the status colour with the status glyph pressed in,
    /// followed by the label (魔戒).
    case waxSeal
    /// A soft capsule tinted with the status colour, the status glyph in front
    /// of the label (猫猫).
    case softPill
    /// Map-legend key: a short colour sample before the label (蓝图).
    case legend
    /// Brass-rimmed astronomical dial pill with circular meridian mark (星轨).
    case celestialDial
    /// Song Ru-ware porcelain medallion with Celadon vessel glyph and Kintsugi rim (青瓷).
    case celadonSeal
}

struct ThemeBadgeSkin: Equatable {
    var kind: ThemeBadgeKind
    /// Border for `.block`; other kinds use the status colour.
    var border: ThemeHexPair? = nil
}

/// The small icon chip at the head of a settings row.
///
/// `nil` keeps the classic saturated square: the caller's tint behind a white
/// glyph. A skin can strip the colour and draw a ruled stamp instead, so a
/// column of rows stops reading as a rainbow against a monochrome page.
struct ThemeIconSkin: Equatable {
    var cornerRadius: CGFloat = 7
    var borderWidth: CGFloat = 0.5
    var border: ThemeHexPair? = nil
    /// `nil` leaves the chip unfilled.
    var fill: ThemeHexPair? = nil
    /// Fill the chip with a soft wash of the caller's tint and draw the glyph in
    /// the tint itself, instead of `fill` behind a white glyph (猫猫).
    var tintsFill: Bool = false
    /// Explicit glyph ink override; `nil` keeps caller tint or primary ink.
    var ink: ThemeHexPair? = nil
    /// Draw the glyph in `weekyiiPrimary` instead of the caller's rainbow tint.
    var usesPrimaryInk: Bool = false
    /// Hard offset shadow under the icon chip (brutalist).
    var hardShadow: ThemeHexPair? = nil
    /// Stroke the chip border with the row's own ink (neon).
    var tintsBorder: Bool = false
}

enum ThemeCountKind: Equatable {
    case plain
    /// Count on an inverted block (brutalist).
    case block
    /// `[3]` (terminal).
    case bracket
    /// Italic serif numeral (paper).
    case italic
    /// Upright serif numeral (魔戒).
    case serif
    /// Heavy numeral on a soft capsule of the accent colour (猫猫).
    case capsule
    /// Quiet "3 项" caption in the secondary ink (魔戒 · 玄铁与古金).
    case itemCaption
}

struct ThemeSectionSkin: Equatable {
    /// Text drawn before the title, e.g. `## `.
    var titlePrefix: String? = nil
    var count: ThemeCountKind = .plain
    /// Rule under the header row.
    var rule: ThemeHexPair? = nil
    /// The rule fades out towards the trailing edge.
    var ruleFades: Bool = false
    /// Keep the section icon in front of the title.
    var showsIcon: Bool = false
    /// Ink for the icon / count instead of the caller's tint, so a skin can keep
    /// headers monochrome. `nil` keeps the tint.
    var iconInk: ThemeHexPair? = nil
    var countInk: ThemeHexPair? = nil
    /// The title's first character is drawn in this colour (rubricated initial).
    var rubric: ThemeHexPair? = nil
    var titleTracking: CGFloat = 0
    /// Height of a solid (non-fading) rule.
    var ruleWidth: CGFloat = 1.5
    /// A small ring drawn where the header rule ends (魔戒).
    var ruleEndMark: ThemeHexPair? = nil
    /// The rule is a row of round dots instead of a solid line (猫猫).
    var ruleDotted: Bool = false
}

/// A theme-drawn icon set that replaces selected SF Symbols.
enum ThemeGlyphSet: Equatable {
    /// Hand-drawn forge, ring and elven glyphs (魔戒), see `LotrGlyph`.
    case lotr
    /// Die-cut cat silhouettes (猫猫), see `CatGlyph`.
    case cat
    /// Engraved brass astronomical & horological instruments (星轨), see `AstrolabeGlyph`.
    case astrolabe
    /// Song Dynasty Ru-ware porcelain vessels & literati seals (青瓷), see `CeladonGlyph`.
    case celadon
}

enum ThemeBackdrop: Equatable {
    case none
    /// Faint horizontal paper fibres.
    case paperGrain(ThemeHexPair)
    /// CRT scanlines.
    case scanlines(ThemeHexPair)
    /// Drafting grid: a 10pt minor square with a 50pt major every fifth line.
    case draftingGrid(ThemeHexPair)
    /// Vellum: short scattered fibres, a darkened edge and an optional warm
    /// light falling from the top (魔戒).
    case vellum(fibre: ThemeHexPair, vignette: ThemeHexPair, topLight: ThemeHexPair)
    /// Celestial planisphere: faint ecliptic latitude arcs, degree ticks, and pinprick stars (星轨).
    case starChart(line: ThemeHexPair, star: ThemeHexPair)
}

/// The `WeekRadius` scale for a skin. Every page reads its corner radii through
/// `WeekRadius`, so a square-cornered theme squares chips, cells and inset panels
/// too, not only the shared cards.
struct ThemeRadii: Equatable {
    var small: CGFloat
    var medium: CGFloat
    var large: CGFloat
    var xlarge: CGFloat
}

struct ThemeTypography: Equatable {
    var titleDesign: Font.Design
    /// `nil` keeps each role's own weight.
    var titleWeight: Font.Weight?
    var bodyDesign: Font.Design

    /// Serif titles over system body text: the original Weekyii typography.
    static let classic = ThemeTypography(titleDesign: .serif, titleWeight: nil, bodyDesign: .default)

    /// Design published through `.fontDesign(_:)` at the app root, so system text
    /// styles (`.caption2`, `.subheadline`, Form rows …) follow the theme too.
    /// `nil` for the default design, which leaves the environment untouched.
    var environmentDesign: Font.Design? {
        bodyDesign == .default ? nil : bodyDesign
    }
}

/// Everything a shared component needs to draw itself for a theme.
///
/// Components read these tokens and never switch on `WeekTheme`, so a theme's
/// look lives entirely in `WeekTheme.skin`. A `nil` token means "draw the
/// classic Weekyii way": the ten classic themes resolve to `.classic`, where
/// every token is `nil` and each component keeps its original code path.
/// Full-screen 5-realm scene background identity for VIP themes.
enum ThemeSceneBackdrop: Equatable {
    case astrolabe
    case quenya
    case cat
    case brutal
    case neon
    case paper
    case terminal
    case celadon
}

struct ThemeSkin: Equatable {
    var typography: ThemeTypography = .classic
    /// `nil` keeps the original 8 / 12 / 16 / 24 scale.
    var radii: ThemeRadii? = nil
    var card: ThemeSurfaceSkin? = nil
    var row: ThemeRowSkin? = nil
    var feature: ThemeFeatureSkin? = nil
    var badge: ThemeBadgeSkin? = nil
    var section: ThemeSectionSkin? = nil
    /// Text/icons on a `weekyiiPrimary` fill. `nil` keeps white.
    var onPrimary: ThemeHexPair? = nil
    /// Text/icons on an `accentGreen` fill. `nil` keeps white.
    var onSuccess: ThemeHexPair? = nil
    var backdrop: ThemeBackdrop = .none
    /// Decorative blurred drop shadows (buttons, tiles, floating panels). Flat
    /// and hard-shadow skins turn them off; see `weekSoftShadow`.
    var softShadows: Bool = true
    /// `nil` keeps SF Symbols everywhere.
    var glyphs: ThemeGlyphSet? = nil
    /// Settings-row icon chip. `nil` keeps the tinted square.
    var icon: ThemeIconSkin? = nil
    /// Filled selected controls (segmented indicator, primary button, selected
    /// calendar day) drawn as green leather with a gilt hairline instead of a
    /// flat primary fill. `nil` keeps the primary fill and `onPrimary` ink.
    var gildedFill: ThemeGildedFill? = nil

    /// Quenya-only decorative elements; no effect on other themes.
    var isQuenya: Bool = false

    /// Multi-realm full-screen scene background renderer, if this VIP skin defines one.
    var sceneBackdrop: ThemeSceneBackdrop? = nil

    var hasSceneBackdrop: Bool { sceneBackdrop != nil }

    static let classic = ThemeSkin()

    /// Whether glyph call sites draw the Middle-earth set (`LotrGlyph`).
    var drawsMiddleEarthGlyphs: Bool { glyphs == .lotr }

    /// Skin of the theme currently stored in shared defaults. Views should prefer
    /// `@Environment(\.themeSkin)`, which re-renders them when the theme changes.
    static var active: ThemeSkin { WeekTheme.activeTheme.skin }
}

extension WeekTheme {
    var skin: ThemeSkin {
        switch self {
        case .astrolabe: return .astrolabe
        case .brutal: return .brutalist
        case .neon: return .neon
        case .paper: return .paper
        case .terminal: return .terminal
        case .blueprint: return .drafting
        case .lotr: return .lotr
        case .cat: return .cat
        case .quenya: return .quenya
        case .celadon: return .celadon
        case .ring: return .lotr
        case .amber, .ocean, .forest, .rose, .lavender, .graphite, .sunset, .mint, .midnight:
            return .classic
        }
    }
}

extension ThemeSkin {
    /// 魔戒 · 玄铁与古金: neutral stone in light mode and basalt at night.
    /// The original animated ring and Mount Doom artwork stays independent.
    static let lotr: ThemeSkin = {
        let line = ThemeHexPair("#DED9CE", "#443A2A")
        let ink = ThemeHexPair("#292720", "#ECE6DB")
        let muted = ThemeHexPair("#6F6A60", "#B0A798")
        let gold = ThemeHexPair("#80642D", "#CBA552")
        let selection = ThemeHexPair("#866629", "#CBA552")
        let onGold = ThemeHexPair("#FFFDF6", "#211A0D")
        return ThemeSkin(
            typography: ThemeTypography(titleDesign: .default, titleWeight: .semibold, bodyDesign: .default),
            radii: ThemeRadii(small: 8, medium: 10, large: 14, xlarge: 14),
            card: ThemeSurfaceSkin(
                cornerRadius: 18, borderWidth: 1, border: line,
                fill: ThemeHexPair("#FCFBF8", "#1C1A18")
            ),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 0, borderWidth: 0.5, border: line,
                    fill: ThemeHexPair("#00000000"), edges: .bottomRule
                ),
                barWidth: 0, barCornerRadius: 0, themesBuiltInTypes: true,
                typeChip: true, chipSize: 30, chipCornerRadius: 8,
                chipFillOpacity: 0.10, chipBorderOpacity: 0, rowWashOpacity: 0
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 18, borderWidth: 1, border: line,
                    fill: ThemeHexPair("#F5F2EB", "#211E1A")
                ),
                ink: ink, secondaryInk: muted,
                label: ThemeLabelSkin(kind: .spaced, ink: gold),
                action: ThemeActionLook(
                    kind: .capsule, ink: ink, fill: ThemeHexPair("#E5E1D8", "#29251D"),
                    border: line, borderWidth: 1, glows: false
                ),
                primaryAction: ThemeActionLook(
                    kind: .capsule, ink: onGold, fill: selection, glows: false
                )
            ),
            badge: ThemeBadgeSkin(kind: .waxSeal),
            // Plain bold title with a quiet "3 项" on the right: no icon, no rule.
            section: ThemeSectionSkin(count: .itemCaption, countInk: muted),
            onPrimary: onGold, onSuccess: onGold, backdrop: .none, softShadows: false,
            glyphs: .lotr,
            icon: ThemeIconSkin(cornerRadius: 9, borderWidth: 0, fill: ThemeHexPair("#F1EBE0", "#29241B")),
            gildedFill: ThemeGildedFill(
                top: selection, bottom: selection, ink: onGold,
                hairline: ThemeHexPair("#00000000")
            )
        )
    }()

    static let brutalist: ThemeSkin = {
        let ink = ThemeHexPair("#111111", "#F2F2F2")
        let cobalt = ThemeHexPair("#233C75", "#89A3DC")
        let hardShadow = ThemeShadowSkin(color: ThemeHexPair("#14161D", "#2D3954"), radius: 0, x: 3.5, y: 3.5)
        return ThemeSkin(
            typography: ThemeTypography(titleDesign: .default, titleWeight: .black, bodyDesign: .default),
            radii: ThemeRadii(small: 2, medium: 3, large: 4, xlarge: 4),
            card: ThemeSurfaceSkin(cornerRadius: 4, borderWidth: 2, border: ink, shadow: hardShadow, tintsWithAccent: true),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 2,
                    borderWidth: 1.75,
                    border: ink,
                    shadow: ThemeShadowSkin(color: ThemeHexPair("#14161D", "#2D3954"), radius: 0, x: 2.5, y: 2.5)
                ),
                barWidth: 6,
                barCornerRadius: 0,
                barFlush: true
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 4,
                    borderWidth: 2,
                    border: ink,
                    fill: ThemeHexPair("#F3EFE6", "#181A20"),
                    shadow: hardShadow
                ),
                ink: ink,
                secondaryInk: ThemeHexPair("#4A4A4A", "#C4C4C9"),
                label: ThemeLabelSkin(kind: .block, ink: ThemeHexPair("#FFFFFF", "#111111"), fill: cobalt),
                action: ThemeActionLook(
                    kind: .rect,
                    ink: ink,
                    fill: ThemeHexPair("#FFFFFF", "#232630"),
                    border: ink,
                    borderWidth: 1.75,
                    hardShadow: ThemeHexPair("#14161D", "#2D3954")
                ),
                primaryAction: ThemeActionLook(
                    kind: .rect,
                    ink: ThemeHexPair("#FFFFFF", "#111111"),
                    fill: cobalt,
                    border: ink,
                    borderWidth: 1.75,
                    hardShadow: ThemeHexPair("#14161D", "#2D3954")
                )
            ),
            badge: ThemeBadgeSkin(kind: .block, border: ink),
            section: ThemeSectionSkin(count: .block),
            onPrimary: ThemeHexPair("#FFFFFF", "#111111"),
            onSuccess: ThemeHexPair("#FFFFFF", "#111111"),
            softShadows: false,
            icon: ThemeIconSkin(
                cornerRadius: 2,
                borderWidth: 1.75,
                border: ink,
                fill: ThemeHexPair("#E7E3DA", "#232630"),
                ink: ink,
                hardShadow: ThemeHexPair("#14161D", "#2D3954")
            ),
            sceneBackdrop: .brutal
        )
    }()

    static let neon: ThemeSkin = {
        let line = ThemeHexPair("#7AB6C7", "#18889E")
        return ThemeSkin(
            typography: ThemeTypography(titleDesign: .default, titleWeight: .bold, bodyDesign: .default),
            radii: ThemeRadii(small: 8, medium: 10, large: 14, xlarge: 18),
            card: ThemeSurfaceSkin(
                cornerRadius: 14,
                borderWidth: 1,
                border: line,
                fill: ThemeHexPair("#F5FAFC", "#121B2B"),
                shadow: nil,
                innerGlow: ThemeHexPair("#FFFFFF", "#154B5C"),
                material: .gradient(
                    top: ThemeHexPair("#FAFDFF", "#162438"),
                    bottom: ThemeHexPair("#EAF4F8", "#0E1624")
                ),
                tintsWithAccent: true
            ),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 10,
                    borderWidth: 1,
                    border: ThemeHexPair("#C7E1EB", "#1E3048"),
                    fill: ThemeHexPair("#FFFFFF", "#152134")
                ),
                barWidth: 3,
                barCornerRadius: 1.5,
                barGlows: false
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 14,
                    borderWidth: 1.2,
                    border: ThemeHexPair("#0F7B8F", "#00D8EB"),
                    fill: ThemeHexPair("#0B1624", "#0A1320"),
                    shadow: nil,
                    innerGlow: ThemeHexPair("#1A6B82", "#165C73"),
                    material: .gradient(
                        top: ThemeHexPair("#102338", "#0E1D30"),
                        bottom: ThemeHexPair("#07101C", "#060C16")
                    ),
                    tooling: ThemeHexPair("#4AD8E8", "#00D8EB")
                ),
                ink: ThemeHexPair("#ECF9FC"),
                secondaryInk: ThemeHexPair("#A5C5CF"),
                label: ThemeLabelSkin(kind: .spaced, ink: ThemeHexPair("#68E5F2")),
                action: ThemeActionLook(
                    kind: .capsule,
                    ink: ThemeHexPair("#D8F6FA"),
                    fill: ThemeHexPair("#152A42"),
                    border: ThemeHexPair("#2E8DA1"),
                    borderWidth: 1
                ),
                primaryAction: ThemeActionLook(
                    kind: .capsule,
                    ink: ThemeHexPair("#04121A"),
                    fill: ThemeHexPair("#00E5F5"),
                    border: ThemeHexPair("#6AF0FC"),
                    borderWidth: 1
                )
            ),
            badge: ThemeBadgeSkin(kind: .outline),
            section: ThemeSectionSkin(
                count: .capsule,
                showsIcon: true,
                iconInk: ThemeHexPair("#00697D", "#00E5F5"),
                countInk: ThemeHexPair("#00697D", "#00E5F5")
            ),
            onPrimary: ThemeHexPair("#FFFFFF", "#04121A"),
            onSuccess: ThemeHexPair("#FFFFFF", "#04121A"),
            softShadows: false,
            icon: ThemeIconSkin(
                cornerRadius: 8,
                borderWidth: 1,
                border: ThemeHexPair("#00697D", "#00D8EB"),
                fill: ThemeHexPair("#E0F2F7", "#112033"),
                tintsBorder: true
            ),
            gildedFill: ThemeGildedFill(
                top: ThemeHexPair("#0E7B91", "#00E5F5"),
                bottom: ThemeHexPair("#085464", "#00B6C7"),
                ink: ThemeHexPair("#FFFFFF", "#04121A"),
                hairline: ThemeHexPair("#5096EAFA", "#60FFFFFF")
            ),
            sceneBackdrop: .neon
        )
    }()

    static let paper: ThemeSkin = {
        let rule = ThemeHexPair("#CBBFA8", "#4A453D")
        let red = ThemeHexPair("#A83328", "#E37666")
        let ink = ThemeHexPair("#2C2A26", "#F0EADF")
        return ThemeSkin(
            typography: ThemeTypography(titleDesign: .serif, titleWeight: nil, bodyDesign: .serif),
            radii: ThemeRadii(small: 1, medium: 2, large: 2, xlarge: 2),
            card: ThemeSurfaceSkin(cornerRadius: 2, borderWidth: 0.75, border: rule, stackLine: nil, tintsWithAccent: true),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(cornerRadius: 1, borderWidth: 0.75, border: ThemeHexPair("#DFD3BC", "#3A352C")),
                barWidth: 2,
                barCornerRadius: 0
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(cornerRadius: 2, borderWidth: 0.75, border: rule, stackLine: nil),
                ink: ink,
                secondaryInk: ThemeHexPair("#595349", "#B8AFA1"),
                label: ThemeLabelSkin(kind: .spaced, ink: red),
                action: ThemeActionLook(kind: .underline, ink: ink, border: rule, borderWidth: 1),
                primaryAction: ThemeActionLook(kind: .stamp, ink: red, border: red, borderWidth: 1.5),
                marginRule: red
            ),
            badge: ThemeBadgeSkin(kind: .stamp),
            section: ThemeSectionSkin(count: .italic, rule: ink),
            onPrimary: ThemeHexPair("#FFFFFF", "#1B1917"),
            onSuccess: ThemeHexPair("#FFFFFF", "#1B1917"),
            backdrop: .paperGrain(ThemeHexPair("#0A785A32", "#08F0EADF")),
            softShadows: false,
            icon: ThemeIconSkin(
                cornerRadius: 2,
                borderWidth: 0.75,
                border: rule,
                fill: ThemeHexPair("#F4EBDC", "#242019"),
                ink: ink
            ),
            sceneBackdrop: .paper
        )
    }()

    static let terminal: ThemeSkin = {
        let line = ThemeHexPair("#2F7A3F", "#1E9442")
        return ThemeSkin(
            typography: ThemeTypography(titleDesign: .monospaced, titleWeight: nil, bodyDesign: .monospaced),
            radii: ThemeRadii(small: 0, medium: 0, large: 0, xlarge: 0),
            card: ThemeSurfaceSkin(cornerRadius: 0, borderWidth: 1, border: line, tintsWithAccent: true),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(cornerRadius: 0, borderWidth: 1, border: ThemeHexPair("#C9D6CB", "#12291A")),
                barWidth: 2,
                barCornerRadius: 0
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 0,
                    borderWidth: 1,
                    border: ThemeHexPair("#33FF66"),
                    fill: ThemeHexPair("#05100A")
                ),
                ink: ThemeHexPair("#D6FFE1"),
                secondaryInk: ThemeHexPair("#7FB892"),
                label: ThemeLabelSkin(kind: .prompt, ink: ThemeHexPair("#33FF66")),
                action: ThemeActionLook(kind: .bracket, ink: ThemeHexPair("#8CFFA8")),
                primaryAction: ThemeActionLook(kind: .bracket, ink: ThemeHexPair("#05100A"), fill: ThemeHexPair("#33FF66")),
                cursor: ThemeHexPair("#33FF66")
            ),
            badge: ThemeBadgeSkin(kind: .bracket),
            section: ThemeSectionSkin(titlePrefix: "## ", count: .bracket),
            onPrimary: ThemeHexPair("#FFFFFF", "#05100A"),
            onSuccess: ThemeHexPair("#FFFFFF", "#05100A"),
            backdrop: .none,
            softShadows: false,
            icon: ThemeIconSkin(
                cornerRadius: 0,
                borderWidth: 1,
                border: line,
                fill: ThemeHexPair("#E2E9E2", "#0A1A10"),
                usesPrimaryInk: true
            ),
            sceneBackdrop: .terminal
        )
    }()

    /// 蓝图: a drafting sheet. Cool paper, hairline rules, monospaced lettering and
    /// a single construction-orange marker. The focus panel is a cyanotype print:
    /// deep blue in both appearances, so it stays the one dark mass on the page.
    static let drafting: ThemeSkin = {
        let rule = ThemeHexPair("#C3D2DA", "#23343E")
        let line = ThemeHexPair("#D5E1E7", "#1C2C35")
        let sheet = ThemeHexPair("#F9FBFC", "#0F1A21")
        let cyan = ThemeHexPair("#2F8CB4", "#6FB4D6")
        let marker = ThemeHexPair("#B64B24", "#E08A5C")
        return ThemeSkin(
            typography: ThemeTypography(titleDesign: .monospaced, titleWeight: .medium, bodyDesign: .default),
            radii: ThemeRadii(small: 2, medium: 3, large: 4, xlarge: 6),
            card: ThemeSurfaceSkin(cornerRadius: 4, borderWidth: 1, border: rule, fill: sheet),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(cornerRadius: 3, borderWidth: 1, border: line, fill: sheet),
                barWidth: 2.5,
                barCornerRadius: 0
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 4,
                    borderWidth: 1,
                    border: cyan,
                    fill: ThemeHexPair("#0E2836")
                ),
                ink: ThemeHexPair("#DCEEF7"),
                secondaryInk: ThemeHexPair("#9CC2D2"),
                label: ThemeLabelSkin(kind: .spaced, ink: ThemeHexPair("#8FD3E8")),
                action: ThemeActionLook(
                    kind: .rect,
                    ink: ThemeHexPair("#B7E3F2"),
                    border: ThemeHexPair("#3D7E99"),
                    borderWidth: 1
                ),
                primaryAction: ThemeActionLook(
                    kind: .rect,
                    ink: ThemeHexPair("#1C0E06"),
                    fill: marker,
                    border: marker,
                    borderWidth: 1
                )
            ),
            badge: ThemeBadgeSkin(kind: .legend),
            section: ThemeSectionSkin(count: .bracket, rule: ThemeHexPair("#9FBDCB", "#28414E")),
            onPrimary: ThemeHexPair("#F1FAFF", "#06202B"),
            onSuccess: ThemeHexPair("#FFFFFF", "#06202B"),
            backdrop: .draftingGrid(ThemeHexPair("#141D5C82", "#146FB4D6")),
            softShadows: false
        )
    }()

    /// 昆雅: parchment by day, warm hearth-shadow at night.
    static let quenya: ThemeSkin = {
        let ink = ThemeHexPair("#F8EEDB", "#F8EEDB")
        let gold = ThemeHexPair("#C49A58", "#DBB66D")
        return ThemeSkin(
            radii: ThemeRadii(small: 8, medium: 10, large: 14, xlarge: 18),
            card: ThemeSurfaceSkin(cornerRadius: 16, borderWidth: 1,
                border: ThemeHexPair("#CBBD9D", "#69523A"),
                fill: ThemeHexPair("#F7F1E5", "#29201A"),
                tintsWithAccent: true),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 0,
                    borderWidth: 0.5,
                    border: ThemeHexPair("#DDD0B7", "#4D3B2C"),
                    fill: ThemeHexPair("#00000000"),
                    edges: .bottomRule
                ),
                barWidth: 0,
                barCornerRadius: 0,
                themesBuiltInTypes: true,
                typeChip: true,
                chipSize: 30,
                chipCornerRadius: 8,
                chipFillOpacity: 0.14,
                chipBorderOpacity: 0.22,
                rowWashOpacity: 0
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(cornerRadius: 16, borderWidth: 1,
                    border: ThemeHexPair("#A78346", "#9D7944"),
                    material: .gradient(top: ThemeHexPair("#493D2B", "#47352A"),
                                        bottom: ThemeHexPair("#33271D", "#33271D"))),
                ink: ink,
                secondaryInk: ThemeHexPair("#D9C8AE", "#D9C8AE"),
                label: ThemeLabelSkin(kind: .plain, ink: gold),
                action: ThemeActionLook(kind: .roundedRect, ink: ink, glows: false),
                primaryAction: ThemeActionLook(kind: .roundedRect,
                    ink: ThemeHexPair("#251B13", "#251B13"), fill: gold, glows: false)
            ),
            badge: ThemeBadgeSkin(kind: .waxSeal),
            section: ThemeSectionSkin(count: .itemCaption, showsIcon: false),
            onPrimary: ThemeHexPair("#FFFFFF", "#251B13"),
            onSuccess: ThemeHexPair("#FFFFFF", "#251B13"),
            softShadows: false,
            glyphs: .lotr,
            icon: ThemeIconSkin(
                cornerRadius: 9,
                borderWidth: 0.5,
                border: ThemeHexPair("#D5C4A5", "#5A4634"),
                fill: ThemeHexPair("#EFE6D5", "#33261D")
            ),
            gildedFill: ThemeGildedFill(
                top: ThemeHexPair("#7D5D2B", "#E2BD74"),
                bottom: ThemeHexPair("#694C21", "#C89F52"),
                ink: ThemeHexPair("#FFFDF6", "#251B13"),
                hairline: ThemeHexPair("#40F8EEDB", "#50251B13")
            ),
            isQuenya: true,
            sceneBackdrop: .quenya
        )
    }()

    /// 猫猫 v2 "午睡橘猫": a sunny room with a ginger cat asleep in it. The page is
    /// warm cream (light) or a dusky room (dark). Cards are soft rounded cushions
    /// with a subtle warm outline, task rows wear their type colour as a pale wash with the
    /// type glyph in a chip, and the focus panel is the cat itself: ginger fur,
    /// two ears peeking over the top edge and a tail curling out of the corner.
    /// Glyphs are die-cut cat silhouettes, see `CatGlyph`.
    static let cat: ThemeSkin = {
        let ginger = ThemeHexPair("#A84616", "#F29A5E")
        let gingerLight = ThemeHexPair("#D87D42", "#F7B27E")
        let featureInk = ThemeHexPair("#FFFFFF", "#F5EBDD")
        let warmShadow = ThemeShadowSkin(color: ThemeHexPair("#1A7A4A2A", "#50000000"), radius: 12, x: 0, y: 5)
        return ThemeSkin(
            typography: ThemeTypography(titleDesign: .rounded, titleWeight: .bold, bodyDesign: .rounded),
            radii: ThemeRadii(small: 10, medium: 14, large: 20, xlarge: 24),
            card: ThemeSurfaceSkin(
                cornerRadius: 22,
                borderWidth: 1,
                border: ThemeHexPair("#E9D8C9", "#8E6D56"),
                fill: ThemeHexPair("#FFFDF9", "#30251F"),
                shadow: warmShadow,
                edges: .all,
                // The accent tints the cushion; no bar on the top edge.
                tintsWithAccent: true,
                hidesAccentBar: true
            ),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 16,
                    borderWidth: 1,
                    border: ThemeHexPair("#E8DDD1", "#8E6D56"),
                    edges: .all
                ),
                barWidth: 0,
                barCornerRadius: 0,
                themesBuiltInTypes: true,
                typeChip: true
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 24,
                    borderWidth: 1,
                    border: ThemeHexPair("#994015", "#AA8267"),
                    shadow: ThemeShadowSkin(color: ThemeHexPair("#30A84616", "#60000000"), radius: 14, x: 0, y: 6),
                    innerGlow: ThemeHexPair("#C46331", "#493226"),
                    edges: .all,
                    material: .gradient(top: ThemeHexPair("#B04C1D", "#493226"), bottom: ThemeHexPair("#963B12", "#39281F"))
                ),
                ink: featureInk,
                secondaryInk: ThemeHexPair("#FFF2E6", "#C7B5A4"),
                label: ThemeLabelSkin(kind: .plain, ink: featureInk),
                action: ThemeActionLook(
                    kind: .capsule,
                    ink: ThemeHexPair("#3A2015", "#F6E7D9"),
                    fill: ThemeHexPair("#ED9767", "#654838"),
                    border: ThemeHexPair("#ED9767", "#775340"),
                    borderWidth: 1,
                    glows: false
                ),
                primaryAction: ThemeActionLook(
                    kind: .capsule,
                    ink: ThemeHexPair("#963B12", "#2A1A10"),
                    fill: ThemeHexPair("#FFFFFF", "#F29A5E"),
                    border: nil,
                    borderWidth: 0,
                    glows: false
                ),
                catEars: ThemeCatEars(
                    fur: ThemeHexPair("#E28E54", "#A97655"),
                    innerEar: ThemeHexPair("#F5AF9C", "#D7977D"),
                    tail: ThemeHexPair("#B04C1D", "#A97655")
                )
            ),
            badge: ThemeBadgeSkin(kind: .softPill),
            section: ThemeSectionSkin(
                count: .capsule,
                rule: ThemeHexPair("#E3D3C2", "#876755"),
                showsIcon: true,
                iconInk: ginger,
                countInk: ThemeHexPair("#C25E2A", "#F29A5E"),
                ruleWidth: 3,
                // A filled paw where the dotted rule ends.
                ruleEndMark: ThemeHexPair("#EE9558", "#F29A5E"),
                ruleDotted: true
            ),
            // White on #D46A32 is ~3.5:1, fine for the bold labels it carries;
            // dark mode's light ginger takes the dark ink.
            onPrimary: ThemeHexPair("#FFFFFF", "#2A1A10"),
            onSuccess: ThemeHexPair("#FFFFFF", "#1B1613"),
            backdrop: .none,
            softShadows: true,
            glyphs: .cat,
            // A soft wash of the row's tint with the glyph in the tint.
            icon: ThemeIconSkin(cornerRadius: 10, borderWidth: 0, border: nil, fill: nil, tintsFill: true),
            gildedFill: ThemeGildedFill(
                top: gingerLight,
                bottom: ginger,
                ink: ThemeHexPair("#FFFFFF", "#2A1A10"),
                hairline: ThemeHexPair("#40FFFFFF", "#80FFFFFF")
            ),
            sceneBackdrop: .cat
        )
    }()

    /// 星轨 (Astrolabe): ivory planisphere & Prussian lapis by day, nocturnal celestial
    /// vault & starlight brass by night. The focus panel is a deep lapis armillary sphere
    /// framed in burnished brass, paired with `AstrolabeGlyph` horological instruments.
    static let astrolabe: ThemeSkin = {
        let border = ThemeHexPair("#C5CFE0", "#2C3E63")
        let brass = ThemeHexPair("#B57D28", "#E5B968")
        let primaryInk = ThemeHexPair("#1B3B6F", "#E5B968")
        return ThemeSkin(
            typography: ThemeTypography(titleDesign: .serif, titleWeight: .semibold, bodyDesign: .default),
            radii: ThemeRadii(small: 8, medium: 12, large: 16, xlarge: 20),
            card: ThemeSurfaceSkin(
                cornerRadius: 16,
                borderWidth: 1,
                border: border,
                fill: ThemeHexPair("#FAFCFF", "#111A2E"),
                shadow: ThemeShadowSkin(color: ThemeHexPair("#14102549", "#4D000000"), radius: 12, x: 0, y: 5),
                tintsWithAccent: true
            ),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 12,
                    borderWidth: 0.85,
                    border: ThemeHexPair("#D8E1F0", "#233354"),
                    fill: ThemeHexPair("#FFFFFF", "#152038")
                ),
                barWidth: 0,
                barCornerRadius: 0,
                themesBuiltInTypes: true,
                typeChip: true,
                chipSize: 30,
                chipCornerRadius: 9,
                chipFillOpacity: 0.13,
                chipBorderOpacity: 0.24,
                rowWashOpacity: 0
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 18,
                    borderWidth: 1.2,
                    border: ThemeHexPair("#C9973E", "#D8A956"),
                    shadow: ThemeShadowSkin(color: ThemeHexPair("#2E102549", "#66000000"), radius: 16, x: 0, y: 7),
                    material: .gradient(
                        top: ThemeHexPair("#162B52", "#172A4F"),
                        bottom: ThemeHexPair("#0C1830", "#0B1428")
                    ),
                    tooling: ThemeHexPair("#E5B968", "#E5B968")
                ),
                ink: ThemeHexPair("#F4F7FC"),
                secondaryInk: ThemeHexPair("#B8C7E0"),
                label: ThemeLabelSkin(kind: .spaced, ink: ThemeHexPair("#EAC278")),
                action: ThemeActionLook(
                    kind: .capsule,
                    ink: ThemeHexPair("#E8EFFA"),
                    fill: ThemeHexPair("#1E3663", "#1C325C"),
                    border: ThemeHexPair("#5674A8", "#4B689B"),
                    borderWidth: 1,
                    glows: false
                ),
                primaryAction: ThemeActionLook(
                    kind: .capsule,
                    ink: ThemeHexPair("#0D182B"),
                    fill: ThemeHexPair("#E5B968"),
                    border: ThemeHexPair("#F2D28B"),
                    borderWidth: 1,
                    glows: false
                )
            ),
            badge: ThemeBadgeSkin(kind: .celestialDial, border: brass),
            section: ThemeSectionSkin(
                count: .capsule,
                rule: border,
                showsIcon: true,
                iconInk: primaryInk,
                countInk: primaryInk,
                titleTracking: 0.6,
                ruleWidth: 1,
                ruleEndMark: brass
            ),
            onPrimary: ThemeHexPair("#FFFFFF", "#0B1324"),
            onSuccess: ThemeHexPair("#FFFFFF", "#071815"),
            backdrop: .none,
            softShadows: true,
            glyphs: .astrolabe,
            icon: ThemeIconSkin(
                cornerRadius: 9,
                borderWidth: 0.85,
                border: border,
                fill: ThemeHexPair("#EEF3FA", "#17233D"),
                usesPrimaryInk: true
            ),
            gildedFill: ThemeGildedFill(
                top: ThemeHexPair("#254B8A", "#ECC474"),
                bottom: ThemeHexPair("#163161", "#CFA04A"),
                ink: ThemeHexPair("#FFFFFF", "#0B1324"),
                hairline: ThemeHexPair("#66E5B968", "#66FFFDF6")
            ),
            sceneBackdrop: .astrolabe
        )
    }()

    /// 青瓷 · 宋代汝窑天青 × 金缮：每张瓷卡均带温润釉面渐变、轻薄开片冰裂角纹与宋式海棠委角线；
    /// 专注主卡独享深窑曜变孔雀青与金缮断金脉，与名窑四色扩展看板共同构成高记忆点宋瓷美学。
    static let celadon: ThemeSkin = {
        let glazeBorder = ThemeHexPair("#78ACA0", "#326266")
        let kintsugi = ThemeHexPair("#B8893A", "#DFB36B")
        let primaryInk = ThemeHexPair("#17464A", "#74C0B9")
        return ThemeSkin(
            typography: ThemeTypography(titleDesign: .serif, titleWeight: .semibold, bodyDesign: .default),
            radii: ThemeRadii(small: 8, medium: 12, large: 16, xlarge: 20),
            card: ThemeSurfaceSkin(
                cornerRadius: 16,
                borderWidth: 1.05,
                border: glazeBorder,
                fill: ThemeHexPair("#DCEEE8", "#12262A"),
                shadow: ThemeShadowSkin(color: ThemeHexPair("#2212383A", "#58000000"), radius: 14, x: 0, y: 5),
                innerGlow: ThemeHexPair("#F2FAF7", "#2C676D"),
                material: .gradient(
                    top: ThemeHexPair("#E7F5F0", "#183338"),
                    bottom: ThemeHexPair("#C4E2D9", "#0E2024")
                ),
                celadonFiligree: ThemeHexPair("#4F8A80", "#559496"),
                tintsWithAccent: true
            ),
            row: ThemeRowSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 12,
                    borderWidth: 0.9,
                    border: ThemeHexPair("#A4CCC0", "#2A4D52"),
                    fill: ThemeHexPair("#EDF8F4", "#172E33")
                ),
                barWidth: 0,
                barCornerRadius: 0,
                themesBuiltInTypes: true,
                typeChip: true,
                chipSize: 30,
                chipCornerRadius: 9,
                chipFillOpacity: 0.18,
                chipBorderOpacity: 0.34,
                rowWashOpacity: 0.09
            ),
            feature: ThemeFeatureSkin(
                surface: ThemeSurfaceSkin(
                    cornerRadius: 18,
                    borderWidth: 1.15,
                    border: ThemeHexPair("#C89B54", "#DFB36B"),
                    shadow: ThemeShadowSkin(color: ThemeHexPair("#30123134", "#66000000"), radius: 18, x: 0, y: 8),
                    innerGlow: ThemeHexPair("#346E72", "#2C6266"),
                    material: .gradient(
                        top: ThemeHexPair("#1D474B", "#183B3F"),
                        bottom: ThemeHexPair("#0E2629", "#0A1C1F")
                    ),
                    kintsugiCrackle: ThemeHexPair("#EBC77F", "#F2D28E")
                ),
                ink: ThemeHexPair("#F4F8F7"),
                secondaryInk: ThemeHexPair("#BCD4D0"),
                label: ThemeLabelSkin(kind: .spaced, ink: ThemeHexPair("#ECC882")),
                action: ThemeActionLook(
                    kind: .capsule,
                    ink: ThemeHexPair("#E6F2F0"),
                    fill: ThemeHexPair("#234E53", "#1F4448"),
                    border: ThemeHexPair("#5D8E8A", "#4F7E7B"),
                    borderWidth: 1,
                    glows: false
                ),
                primaryAction: ThemeActionLook(
                    kind: .capsule,
                    ink: ThemeHexPair("#152A2C"),
                    fill: ThemeHexPair("#ECCB88", "#DFB36B"),
                    border: ThemeHexPair("#F7E2B4"),
                    borderWidth: 1,
                    glows: false
                )
            ),
            badge: ThemeBadgeSkin(kind: .celadonSeal, border: kintsugi),
            section: ThemeSectionSkin(
                count: .capsule,
                rule: glazeBorder,
                showsIcon: true,
                iconInk: primaryInk,
                countInk: primaryInk,
                titleTracking: 0.6,
                ruleWidth: 0.75,
                ruleEndMark: kintsugi
            ),
            onPrimary: ThemeHexPair("#FFFFFF", "#0D181A"),
            onSuccess: ThemeHexPair("#FFFFFF", "#0A1B17"),
            backdrop: .none,
            softShadows: true,
            glyphs: .celadon,
            icon: ThemeIconSkin(
                cornerRadius: 10,
                borderWidth: 0.75,
                border: glazeBorder,
                fill: ThemeHexPair("#E5F1ED", "#192F33"),
                usesPrimaryInk: true
            ),
            gildedFill: ThemeGildedFill(
                top: ThemeHexPair("#255B5F", "#DFB36B"),
                bottom: ThemeHexPair("#184246", "#C49548"),
                ink: ThemeHexPair("#FFFFFF", "#0D181A"),
                hairline: ThemeHexPair("#70DFB36B", "#70FFF9EE")
            ),
            sceneBackdrop: .celadon
        )
    }()
}

private struct ThemeSkinKey: EnvironmentKey {
    static let defaultValue = ThemeSkin.classic
}

private struct ThemePaletteIdentityKey: EnvironmentKey {
    static let defaultValue = ""
}

extension EnvironmentValues {
    /// The active theme's skin, published once at the app root. Reading it from
    /// the environment (rather than `ThemeSkin.active`) makes a view re-render the
    /// moment the theme changes, so nothing keeps the previous theme's look.
    ///
    /// Caveat: all classic themes share the *same* `ThemeSkin.classic` value, so
    /// switching between two classic themes does **not** invalidate readers.
    /// Anything reading the static `Color.background*` palette must also read
    /// `themePaletteIdentity` to be re-evaluated on those switches.
    var themeSkin: ThemeSkin {
        get { self[ThemeSkinKey.self] }
        set { self[ThemeSkinKey.self] = newValue }
    }

    /// Changes on every theme / appearance switch, including between classic
    /// themes whose skin is identical. `Color.backgroundPrimary` and friends are
    /// static computed properties backed by shared defaults, not SwiftUI
    /// dependencies: reading this in a `body` is what makes them resolve fresh.
    ///
    /// It also reaches views already pushed in a `NavigationStack`: SwiftUI keeps
    /// a `NavigationLink` destination's constructed view even when its parent
    /// re-renders, so the theme picker would otherwise keep the old artwork and
    /// checkmark. `.themedGroupedList()` / `.themedListRows()` read this value,
    /// which invalidates that whole destination subtree.
    var themePaletteIdentity: String {
        get { self[ThemePaletteIdentityKey.self] }
        set { self[ThemePaletteIdentityKey.self] = newValue }
    }
}

struct SemanticModulePalette: Equatable {
    let tintHex: String
    let tintLightHex: String
}

struct WeekThemePalette {
    let primary: String
    let primaryLight: String
    let primaryDark: String
    let accentOrange: String
    let accentOrangeLight: String
    let accentGreen: String
    let accentGreenLight: String
    let accentPink: String
    let backgroundPrimary: String
    let backgroundSecondary: String
    let backgroundTertiary: String
    let textPrimary: String
    let textSecondary: String
    let textTertiary: String
    let taskRegular: String
    let taskRegularBg: String
    let taskDDL: String
    let taskDDLBg: String
    let taskLeisure: String
    let taskLeisureBg: String
}

private struct WeekThemePalettePair {
    let light: WeekThemePalette
    let dark: WeekThemePalette

    static func forTheme(_ theme: WeekTheme) -> WeekThemePalettePair {
        switch theme {
        case .amber:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#C46A1A",
                    primaryLight: "#E0A35B",
                    primaryDark: "#8A4A13",
                    accentOrange: "#F08A3C",
                    accentOrangeLight: "#F4AE77",
                    accentGreen: "#3FA67A",
                    accentGreenLight: "#6DC7A3",
                    accentPink: "#D97A6C",
                    backgroundPrimary: "#FFF7EE",
                    backgroundSecondary: "#FFFDF9",
                    backgroundTertiary: "#F6EDE3",
                    textPrimary: "#2A1D16",
                    textSecondary: "#6B5A4F",
                    textTertiary: "#9B887C",
                    taskRegular: "#2F7E79",
                    taskRegularBg: "#D9F0EC",
                    taskDDL: "#D05C3E",
                    taskDDLBg: "#F8E1DB",
                    taskLeisure: "#8C6AD9",
                    taskLeisureBg: "#EFE8FB"
                ),
                dark: WeekThemePalette(
                    primary: "#E0A35B",
                    primaryLight: "#F2C284",
                    primaryDark: "#8A4A13",
                    accentOrange: "#F4AE77",
                    accentOrangeLight: "#F7C9A5",
                    accentGreen: "#62C9A0",
                    accentGreenLight: "#8FDCBC",
                    accentPink: "#E39B8E",
                    backgroundPrimary: "#18120E",
                    backgroundSecondary: "#221A14",
                    backgroundTertiary: "#2E241D",
                    textPrimary: "#F7EBDD",
                    textSecondary: "#D2BDA9",
                    textTertiary: "#A98F79",
                    taskRegular: "#6ECBC3",
                    taskRegularBg: "#1E3C3A",
                    taskDDL: "#F18B70",
                    taskDDLBg: "#3D241F",
                    taskLeisure: "#B99AF0",
                    taskLeisureBg: "#2F2644"
                )
            )
        case .ocean:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#2A6FA1",
                    primaryLight: "#5AA3D1",
                    primaryDark: "#1D4F73",
                    accentOrange: "#F28D49",
                    accentOrangeLight: "#F7B787",
                    accentGreen: "#2E9B8C",
                    accentGreenLight: "#66C3B7",
                    accentPink: "#D86F8B",
                    backgroundPrimary: "#F2F8FD",
                    backgroundSecondary: "#FCFEFF",
                    backgroundTertiary: "#E7F0F7",
                    textPrimary: "#172A3A",
                    textSecondary: "#4B667A",
                    textTertiary: "#7D93A2",
                    taskRegular: "#2A7A91",
                    taskRegularBg: "#D8EDF4",
                    taskDDL: "#D36345",
                    taskDDLBg: "#F9E3DC",
                    taskLeisure: "#6E78D8",
                    taskLeisureBg: "#E8EBFB"
                ),
                dark: WeekThemePalette(
                    primary: "#5AA3D1",
                    primaryLight: "#8EC5E6",
                    primaryDark: "#1D4F73",
                    accentOrange: "#F7B787",
                    accentOrangeLight: "#F9CCAB",
                    accentGreen: "#5BC4B2",
                    accentGreenLight: "#85D8CB",
                    accentPink: "#E59BB0",
                    backgroundPrimary: "#0F1A24",
                    backgroundSecondary: "#15222F",
                    backgroundTertiary: "#1E2F40",
                    textPrimary: "#EAF4FC",
                    textSecondary: "#BED3E3",
                    textTertiary: "#8BA4B8",
                    taskRegular: "#73C8DE",
                    taskRegularBg: "#183543",
                    taskDDL: "#F19174",
                    taskDDLBg: "#3A2520",
                    taskLeisure: "#98A0EE",
                    taskLeisureBg: "#252B45"
                )
            )
        case .forest:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#2E7D4E",
                    primaryLight: "#5BA879",
                    primaryDark: "#205737",
                    accentOrange: "#D9903D",
                    accentOrangeLight: "#E8B37A",
                    accentGreen: "#2F9B6A",
                    accentGreenLight: "#66C394",
                    accentPink: "#C97563",
                    backgroundPrimary: "#F4FAF6",
                    backgroundSecondary: "#FEFFFE",
                    backgroundTertiary: "#E8F1EA",
                    textPrimary: "#1E2C22",
                    textSecondary: "#4F6657",
                    textTertiary: "#7A8F80",
                    taskRegular: "#2E8071",
                    taskRegularBg: "#D7EFE9",
                    taskDDL: "#C95D3E",
                    taskDDLBg: "#F5E2DB",
                    taskLeisure: "#7B70CC",
                    taskLeisureBg: "#EAE7F7"
                ),
                dark: WeekThemePalette(
                    primary: "#5BA879",
                    primaryLight: "#83C59A",
                    primaryDark: "#205737",
                    accentOrange: "#E8B37A",
                    accentOrangeLight: "#EEC79D",
                    accentGreen: "#63C995",
                    accentGreenLight: "#8BDCB3",
                    accentPink: "#DFA090",
                    backgroundPrimary: "#111B15",
                    backgroundSecondary: "#18251D",
                    backgroundTertiary: "#223328",
                    textPrimary: "#E8F5EC",
                    textSecondary: "#B6CFBC",
                    textTertiary: "#869E8B",
                    taskRegular: "#74CEBE",
                    taskRegularBg: "#173833",
                    taskDDL: "#E98669",
                    taskDDLBg: "#3A2520",
                    taskLeisure: "#A39AE8",
                    taskLeisureBg: "#272544"
                )
            )
        case .rose:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#B85C7A",
                    primaryLight: "#D98EA8",
                    primaryDark: "#7E3F54",
                    accentOrange: "#E18A4E",
                    accentOrangeLight: "#F0B88D",
                    accentGreen: "#3A9A7B",
                    accentGreenLight: "#70C2A6",
                    accentPink: "#D86B87",
                    backgroundPrimary: "#FFF5F8",
                    backgroundSecondary: "#FFFDFE",
                    backgroundTertiary: "#F6EAF0",
                    textPrimary: "#321D27",
                    textSecondary: "#6E4D5B",
                    textTertiary: "#9B7C89",
                    taskRegular: "#337E83",
                    taskRegularBg: "#DDF0F1",
                    taskDDL: "#D16449",
                    taskDDLBg: "#F9E5DF",
                    taskLeisure: "#8A69CB",
                    taskLeisureBg: "#EFE8FA"
                ),
                dark: WeekThemePalette(
                    primary: "#D98EA8",
                    primaryLight: "#EAB4C6",
                    primaryDark: "#7E3F54",
                    accentOrange: "#F0B88D",
                    accentOrangeLight: "#F4CCAD",
                    accentGreen: "#67C3A2",
                    accentGreenLight: "#90D8BE",
                    accentPink: "#EB9EB5",
                    backgroundPrimary: "#1C1217",
                    backgroundSecondary: "#261920",
                    backgroundTertiary: "#33222B",
                    textPrimary: "#F9EAF0",
                    textSecondary: "#D8B8C6",
                    textTertiary: "#AA8796",
                    taskRegular: "#73C1C7",
                    taskRegularBg: "#1B363B",
                    taskDDL: "#EE8F73",
                    taskDDLBg: "#3C2521",
                    taskLeisure: "#B49CE8",
                    taskLeisureBg: "#2C2842"
                )
            )
        case .lavender:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#7C5295",
                    primaryLight: "#9E7BB5",
                    primaryDark: "#5A3870",
                    accentOrange: "#E68C55",
                    accentOrangeLight: "#F2B99C",
                    accentGreen: "#4B9A84",
                    accentGreenLight: "#7DC4B1",
                    accentPink: "#CF729C",
                    backgroundPrimary: "#F8F5FA",
                    backgroundSecondary: "#FEFDFE",
                    backgroundTertiary: "#EFEAF4",
                    textPrimary: "#291F2F",
                    textSecondary: "#605068",
                    textTertiary: "#8C7B94",
                    taskRegular: "#4B7C95",
                    taskRegularBg: "#E0EFF5",
                    taskDDL: "#C36154",
                    taskDDLBg: "#F8E6E3",
                    taskLeisure: "#9162CC",
                    taskLeisureBg: "#F2EBFC"
                ),
                dark: WeekThemePalette(
                    primary: "#9E7BB5",
                    primaryLight: "#B89BCC",
                    primaryDark: "#5A3870",
                    accentOrange: "#F2B99C",
                    accentOrangeLight: "#F5CDB7",
                    accentGreen: "#77C8AF",
                    accentGreenLight: "#9ADDC8",
                    accentPink: "#E09EBE",
                    backgroundPrimary: "#16131B",
                    backgroundSecondary: "#201A28",
                    backgroundTertiary: "#2B2336",
                    textPrimary: "#EFE8F6",
                    textSecondary: "#C9BCD8",
                    textTertiary: "#9888AA",
                    taskRegular: "#8CBEDC",
                    taskRegularBg: "#1D3340",
                    taskDDL: "#E58679",
                    taskDDLBg: "#392523",
                    taskLeisure: "#B79AEF",
                    taskLeisureBg: "#2E2745"
                )
            )
        case .graphite:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#444A52",
                    primaryLight: "#6B727A",
                    primaryDark: "#2B3036",
                    accentOrange: "#D48B4C",
                    accentOrangeLight: "#E8B78C",
                    accentGreen: "#449277",
                    accentGreenLight: "#77BB9F",
                    accentPink: "#C56877",
                    backgroundPrimary: "#F5F6F8",
                    backgroundSecondary: "#FFFFFF",
                    backgroundTertiary: "#EBECEF",
                    textPrimary: "#1C1F22",
                    textSecondary: "#565D65",
                    textTertiary: "#828991",
                    taskRegular: "#4A7885",
                    taskRegularBg: "#E2F0F4",
                    taskDDL: "#C55B51",
                    taskDDLBg: "#F7E6E5",
                    taskLeisure: "#7A6CB8",
                    taskLeisureBg: "#EDEAF6"
                ),
                dark: WeekThemePalette(
                    primary: "#8D96A1",
                    primaryLight: "#B0B7C0",
                    primaryDark: "#2B3036",
                    accentOrange: "#E8B78C",
                    accentOrangeLight: "#F1CFB0",
                    accentGreen: "#74C7A7",
                    accentGreenLight: "#9ADABD",
                    accentPink: "#DA9DA8",
                    backgroundPrimary: "#111214",
                    backgroundSecondary: "#181A1E",
                    backgroundTertiary: "#24272D",
                    textPrimary: "#E7EAF0",
                    textSecondary: "#BDC4CF",
                    textTertiary: "#8E97A5",
                    taskRegular: "#84B8C8",
                    taskRegularBg: "#1C3139",
                    taskDDL: "#E6847A",
                    taskDDLBg: "#372423",
                    taskLeisure: "#A99EE0",
                    taskLeisureBg: "#2B2840"
                )
            )
        case .sunset:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#C74D3E",
                    primaryLight: "#E57D5E",
                    primaryDark: "#8F2F25",
                    accentOrange: "#E18A4D",
                    accentOrangeLight: "#F0B98A",
                    accentGreen: "#4B8D78",
                    accentGreenLight: "#7CBBA5",
                    accentPink: "#CF6A74",
                    backgroundPrimary: "#F8F8F7",
                    backgroundSecondary: "#FFF9F5",
                    backgroundTertiary: "#F5E1D7",
                    textPrimary: "#351D19",
                    textSecondary: "#755149",
                    textTertiary: "#A27D72",
                    taskRegular: "#356F86",
                    taskRegularBg: "#D9EAF2",
                    taskDDL: "#CB5843",
                    taskDDLBg: "#F7E1DA",
                    taskLeisure: "#8C67C8",
                    taskLeisureBg: "#EFE8FA"
                ),
                dark: WeekThemePalette(
                    primary: "#DE7658",
                    primaryLight: "#EDA688",
                    primaryDark: "#8F2F25",
                    accentOrange: "#EEB37F",
                    accentOrangeLight: "#F4C79F",
                    accentGreen: "#74BA9F",
                    accentGreenLight: "#94D0B6",
                    accentPink: "#E09AA4",
                    backgroundPrimary: "#171717",
                    backgroundSecondary: "#211714",
                    backgroundTertiary: "#2E1F1B",
                    textPrimary: "#F8E8E2",
                    textSecondary: "#D5B8AD",
                    textTertiary: "#AA8A80",
                    taskRegular: "#78C2D3",
                    taskRegularBg: "#1A333F",
                    taskDDL: "#ED8A73",
                    taskDDLBg: "#37231F",
                    taskLeisure: "#B39AEB",
                    taskLeisureBg: "#2D2644"
                )
            )
        case .mint:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#2E8F84",
                    primaryLight: "#61B6A8",
                    primaryDark: "#1F5F58",
                    accentOrange: "#DF8D48",
                    accentOrangeLight: "#EDB987",
                    accentGreen: "#349F79",
                    accentGreenLight: "#6FCAA5",
                    accentPink: "#CC718A",
                    backgroundPrimary: "#F2FBF8",
                    backgroundSecondary: "#FCFFFE",
                    backgroundTertiary: "#E5F3EF",
                    textPrimary: "#1B2D2A",
                    textSecondary: "#4A6A64",
                    textTertiary: "#79968F",
                    taskRegular: "#2E7E93",
                    taskRegularBg: "#D8EEF4",
                    taskDDL: "#C9644B",
                    taskDDLBg: "#F8E4DE",
                    taskLeisure: "#7A6ED0",
                    taskLeisureBg: "#ECE9FB"
                ),
                dark: WeekThemePalette(
                    primary: "#61B6A8",
                    primaryLight: "#8BD0C4",
                    primaryDark: "#1F5F58",
                    accentOrange: "#EDB987",
                    accentOrangeLight: "#F2CAA6",
                    accentGreen: "#65CEAB",
                    accentGreenLight: "#8FE0C1",
                    accentPink: "#E2A6B8",
                    backgroundPrimary: "#0F1917",
                    backgroundSecondary: "#162421",
                    backgroundTertiary: "#20332E",
                    textPrimary: "#E8F6F2",
                    textSecondary: "#BCD9D1",
                    textTertiary: "#8EA9A2",
                    taskRegular: "#7CCBE0",
                    taskRegularBg: "#183542",
                    taskDDL: "#EA8D78",
                    taskDDLBg: "#392522",
                    taskLeisure: "#AA9CEE",
                    taskLeisureBg: "#282643"
                )
            )
        case .midnight:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#33558C",
                    primaryLight: "#678BC6",
                    primaryDark: "#223A60",
                    accentOrange: "#D98A49",
                    accentOrangeLight: "#EAB88D",
                    accentGreen: "#3F8F79",
                    accentGreenLight: "#73BDA4",
                    accentPink: "#B76C8D",
                    backgroundPrimary: "#F2F5FB",
                    backgroundSecondary: "#FCFDFF",
                    backgroundTertiary: "#E6EBF5",
                    textPrimary: "#1A2334",
                    textSecondary: "#4B5D79",
                    textTertiary: "#7688A4",
                    taskRegular: "#3B7894",
                    taskRegularBg: "#DCECF4",
                    taskDDL: "#C45D4C",
                    taskDDLBg: "#F8E5E1",
                    taskLeisure: "#7668C7",
                    taskLeisureBg: "#EBE8FA"
                ),
                dark: WeekThemePalette(
                    primary: "#7DA2DF",
                    primaryLight: "#A2BDEB",
                    primaryDark: "#223A60",
                    accentOrange: "#EAB88D",
                    accentOrangeLight: "#F0CAAA",
                    accentGreen: "#73C2A8",
                    accentGreenLight: "#98D7BF",
                    accentPink: "#DAA1B8",
                    backgroundPrimary: "#070C14",
                    backgroundSecondary: "#0E1521",
                    backgroundTertiary: "#172235",
                    textPrimary: "#E8F0FF",
                    textSecondary: "#BDCCE6",
                    textTertiary: "#8999B5",
                    taskRegular: "#7FBFDC",
                    taskRegularBg: "#173243",
                    taskDDL: "#E38E7E",
                    taskDDLBg: "#372422",
                    taskLeisure: "#A99BE9",
                    taskLeisureBg: "#272543"
                )
            )
        case .lotr:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#80642D", primaryLight: "#9A7C43", primaryDark: "#60491F",
                    accentOrange: "#80642D", accentOrangeLight: "#9A7C43",
                    accentGreen: "#80642D", accentGreenLight: "#9A7C43", accentPink: "#80642D",
                    backgroundPrimary: "#EEEDE8", backgroundSecondary: "#FCFBF8", backgroundTertiary: "#E5E1D8",
                    textPrimary: "#292720", textSecondary: "#6F6A60", textTertiary: "#81796D",
                    taskRegular: "#80642D", taskRegularBg: "#F1EBE0",
                    taskDDL: "#80642D", taskDDLBg: "#F1EBE0",
                    taskLeisure: "#80642D", taskLeisureBg: "#F1EBE0"
                ),
                dark: WeekThemePalette(
                    primary: "#CBA552", primaryLight: "#DFC078", primaryDark: "#997A3A",
                    accentOrange: "#CBA552", accentOrangeLight: "#DFC078",
                    accentGreen: "#CBA552", accentGreenLight: "#DFC078", accentPink: "#CBA552",
                    backgroundPrimary: "#11100F", backgroundSecondary: "#1C1A18", backgroundTertiary: "#29251D",
                    textPrimary: "#ECE6DB", textSecondary: "#B0A798", textTertiary: "#A0988A",
                    taskRegular: "#CBA552", taskRegularBg: "#29241B",
                    taskDDL: "#CBA552", taskDDLBg: "#29241B",
                    taskLeisure: "#CBA552", taskLeisureBg: "#29241B"
                )
            )
        case .brutal:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#233C75",
                    primaryLight: "#4D66A0",
                    primaryDark: "#162852",
                    accentOrange: "#B84930",
                    accentOrangeLight: "#D67761",
                    accentGreen: "#236B4E",
                    accentGreenLight: "#4F9B7B",
                    accentPink: "#8F405B",
                    backgroundPrimary: "#E7E3DA",
                    backgroundSecondary: "#F9F7F3",
                    backgroundTertiary: "#DAD5CA",
                    textPrimary: "#111111",
                    textSecondary: "#4A4A4A",
                    textTertiary: "#616161",
                    taskRegular: "#233C75",
                    taskRegularBg: "#DFE5F0",
                    taskDDL: "#B03B25",
                    taskDDLBg: "#F3E0DB",
                    taskLeisure: "#5D4F85",
                    taskLeisureBg: "#E6E3F0"
                ),
                dark: WeekThemePalette(
                    primary: "#89A3DC",
                    primaryLight: "#AFC2EB",
                    primaryDark: "#3F5994",
                    accentOrange: "#D8765E",
                    accentOrangeLight: "#E89984",
                    accentGreen: "#55B38D",
                    accentGreenLight: "#80CFAF",
                    accentPink: "#CF7B97",
                    backgroundPrimary: "#090A0D",
                    backgroundSecondary: "#1B1E26",
                    backgroundTertiary: "#272B36",
                    textPrimary: "#F5F4F0",
                    textSecondary: "#C4C4C9",
                    textTertiary: "#8F939E",
                    taskRegular: "#89A3DC",
                    taskRegularBg: "#1B243A",
                    taskDDL: "#D8765E",
                    taskDDLBg: "#381D18",
                    taskLeisure: "#B4A3DF",
                    taskLeisureBg: "#272238"
                )
            )
        case .neon:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#00697D",
                    primaryLight: "#268FA3",
                    primaryDark: "#004C5B",
                    accentOrange: "#0E7A8E",
                    accentOrangeLight: "#3EA3B5",
                    accentGreen: "#167A5C",
                    accentGreenLight: "#42A688",
                    accentPink: "#B83B66",
                    backgroundPrimary: "#D7E6EE",
                    backgroundSecondary: "#F5FAFC",
                    backgroundTertiary: "#C5DBE6",
                    textPrimary: "#0A1A20",
                    textSecondary: "#3E5A63",
                    textTertiary: "#516E78",
                    taskRegular: "#00697D",
                    taskRegularBg: "#D6ECF2",
                    taskDDL: "#A6335A",
                    taskDDLBg: "#F6DFE7",
                    taskLeisure: "#4E4CA8",
                    taskLeisureBg: "#E3E3F5"
                ),
                dark: WeekThemePalette(
                    primary: "#00E5F5",
                    primaryLight: "#7DF5FF",
                    primaryDark: "#00A8B8",
                    accentOrange: "#3CE8B5",
                    accentOrangeLight: "#7BF2CE",
                    accentGreen: "#2BE0A5",
                    accentGreenLight: "#78F0C8",
                    accentPink: "#F2638E",
                    backgroundPrimary: "#050911",
                    backgroundSecondary: "#121B2B",
                    backgroundTertiary: "#1B273E",
                    textPrimary: "#E8FDFF",
                    textSecondary: "#A8C4CC",
                    textTertiary: "#75929C",
                    taskRegular: "#00E5F5",
                    taskRegularBg: "#0E2A33",
                    taskDDL: "#F2638E",
                    taskDDLBg: "#331424",
                    taskLeisure: "#A29BFF",
                    taskLeisureBg: "#201E3F"
                )
            )
        case .paper:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#A83328",
                    primaryLight: "#CD6456",
                    primaryDark: "#82231B",
                    accentOrange: "#B57E33",
                    accentOrangeLight: "#D9AE72",
                    accentGreen: "#426651",
                    accentGreenLight: "#7A9A85",
                    accentPink: "#AC4D61",
                    backgroundPrimary: "#EFE6D5",
                    backgroundSecondary: "#FFFDF8",
                    backgroundTertiary: "#E4D8C4",
                    textPrimary: "#2C2A26",
                    textSecondary: "#595349",
                    textTertiary: "#686055",
                    taskRegular: "#3F6B62",
                    taskRegularBg: "#E2EDE7",
                    taskDDL: "#A83328",
                    taskDDLBg: "#F7E2DE",
                    taskLeisure: "#7257A0",
                    taskLeisureBg: "#EAE3F2"
                ),
                dark: WeekThemePalette(
                    primary: "#E37666",
                    primaryLight: "#F0A091",
                    primaryDark: "#B23A2E",
                    accentOrange: "#D9AE72",
                    accentOrangeLight: "#E8C79B",
                    accentGreen: "#8FBF9F",
                    accentGreenLight: "#B5D8BF",
                    accentPink: "#DE8D9C",
                    backgroundPrimary: "#151311",
                    backgroundSecondary: "#242019",
                    backgroundTertiary: "#312C23",
                    textPrimary: "#F0EADF",
                    textSecondary: "#B8AFA1",
                    textTertiary: "#998F82",
                    taskRegular: "#8FBF9F",
                    taskRegularBg: "#223029",
                    taskDDL: "#E37666",
                    taskDDLBg: "#3A221E",
                    taskLeisure: "#B79AE0",
                    taskLeisureBg: "#2C2438"
                )
            )
        case .terminal:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#167534",
                    primaryLight: "#379B55",
                    primaryDark: "#0F5A28",
                    accentOrange: "#8F5600", // #B26A00 was 4.15:1 on the card; #8F5600 is 5.9:1
                    accentOrangeLight: "#D18F2E",
                    accentGreen: "#167534",
                    accentGreenLight: "#379B55",
                    accentPink: "#A31F5B",
                    backgroundPrimary: "#E1ECE2",
                    backgroundSecondary: "#FBFDFB",
                    backgroundTertiary: "#D3E2D5",
                    textPrimary: "#0F1A12",
                    textSecondary: "#3A4B3E",
                    textTertiary: "#526557",
                    taskRegular: "#167534",
                    taskRegularBg: "#DCEDE1",
                    taskDDL: "#A32B1B",
                    taskDDLBg: "#F5DFDB",
                    taskLeisure: "#5A4FA8",
                    taskLeisureBg: "#E4E2F5"
                ),
                dark: WeekThemePalette(
                    primary: "#33FF66",
                    primaryLight: "#8CFFA8",
                    primaryDark: "#1FA84A",
                    accentOrange: "#FFB000",
                    accentOrangeLight: "#FFC94D",
                    accentGreen: "#33FF66",
                    accentGreenLight: "#8CFFA8",
                    accentPink: "#FF4D9E",
                    backgroundPrimary: "#030A06",
                    backgroundSecondary: "#0D2015",
                    backgroundTertiary: "#153020",
                    textPrimary: "#D6FFE1",
                    textSecondary: "#86BE98",
                    textTertiary: "#699C7A",
                    taskRegular: "#33FF66",
                    taskRegularBg: "#0C2415",
                    taskDDL: "#FF5A5A",
                    taskDDLBg: "#2A0F0F",
                    taskLeisure: "#9D8CFF",
                    taskLeisureBg: "#171334"
                )
            )
        case .quenya:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#80602E", primaryLight: "#AD884A", primaryDark: "#684B24",
                    accentOrange: "#AD7043", accentOrangeLight: "#D2A77A",
                    accentGreen: "#73815B", accentGreenLight: "#A0AC89", accentPink: "#B98573",
                    backgroundPrimary: "#E9DFCB", backgroundSecondary: "#F7F1E5", backgroundTertiary: "#E4D7BE",
                    textPrimary: "#302A22", textSecondary: "#635A4B", textTertiary: "#695C4A",
                    taskRegular: "#758268", taskRegularBg: "#E9ECDD", taskDDL: "#A3745E", taskDDLBg: "#F0E2D8",
                    taskLeisure: "#8D7E60", taskLeisureBg: "#EDE6D8"),
                dark: WeekThemePalette(
                    primary: "#DBB66D", primaryLight: "#E9CA8D", primaryDark: "#A78045",
                    accentOrange: "#D49562", accentOrangeLight: "#E5B58C",
                    accentGreen: "#A6B88C", accentGreenLight: "#C0CEA8", accentPink: "#D7A38E",
                    backgroundPrimary: "#1B1512", backgroundSecondary: "#29201A", backgroundTertiary: "#342820",
                    textPrimary: "#F0E5D4", textSecondary: "#C5B29A", textTertiary: "#9E8B76",
                    taskRegular: "#A6B797", taskRegularBg: "#283023", taskDDL: "#D5A28D", taskDDLBg: "#392720",
                    taskLeisure: "#C0AC83", taskLeisureBg: "#302A21")
            )
        case .celadon:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#17464A",
                    primaryLight: "#357276",
                    primaryDark: "#0E3033",
                    accentOrange: "#A87024",
                    accentOrangeLight: "#D19D4E",
                    accentGreen: "#1F6351",
                    accentGreenLight: "#499681",
                    accentPink: "#AD3F37",
                    backgroundPrimary: "#BBD9D0",
                    backgroundSecondary: "#DCEEE8",
                    backgroundTertiary: "#CCE3DC",
                    textPrimary: "#112224",
                    textSecondary: "#324D4F",
                    textTertiary: "#4A6668",
                    taskRegular: "#17464A",
                    taskRegularBg: "#C7E3DB",
                    taskDDL: "#9F352B",
                    taskDDLBg: "#F1D4CE",
                    taskLeisure: "#5B4E8A",
                    taskLeisureBg: "#DFD9F0"
                ),
                dark: WeekThemePalette(
                    primary: "#74C7BF",
                    primaryLight: "#A6E2DC",
                    primaryDark: "#45948E",
                    accentOrange: "#E2B466",
                    accentOrangeLight: "#F2D19A",
                    accentGreen: "#63C7A6",
                    accentGreenLight: "#96E2C8",
                    accentPink: "#E57A6E",
                    backgroundPrimary: "#0A171A",
                    backgroundSecondary: "#12262A",
                    backgroundTertiary: "#1B353B",
                    textPrimary: "#ECF5F3",
                    textSecondary: "#A3C0BE",
                    textTertiary: "#7A9C9A",
                    taskRegular: "#74C7BF",
                    taskRegularBg: "#173639",
                    taskDDL: "#E87D70",
                    taskDDLBg: "#3B1E1B",
                    taskLeisure: "#B6A5E6",
                    taskLeisureBg: "#26203C"
                )
            )
        case .astrolabe:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#1B3B6F",
                    primaryLight: "#3560A0",
                    primaryDark: "#102549",
                    accentOrange: "#A66B14",
                    accentOrangeLight: "#D89E3F",
                    accentGreen: "#166E5E",
                    accentGreenLight: "#44A08E",
                    accentPink: "#9E4268",
                    backgroundPrimary: "#DDE5F2",
                    backgroundSecondary: "#FAFCFF",
                    backgroundTertiary: "#CED9EC",
                    textPrimary: "#111C2E",
                    textSecondary: "#3E4F6B",
                    textTertiary: "#566885",
                    taskRegular: "#1B4D8C",
                    taskRegularBg: "#E2ECF8",
                    taskDDL: "#AD3124",
                    taskDDLBg: "#F9E3DF",
                    taskLeisure: "#8C6218",
                    taskLeisureBg: "#F5ECDA"
                ),
                dark: WeekThemePalette(
                    primary: "#E5B968",
                    primaryLight: "#F2D28B",
                    primaryDark: "#B38332",
                    accentOrange: "#ECA04B",
                    accentOrangeLight: "#F6BE7A",
                    accentGreen: "#52C7B2",
                    accentGreenLight: "#82DEC9",
                    accentPink: "#E084A8",
                    backgroundPrimary: "#060913",
                    backgroundSecondary: "#111A2E",
                    backgroundTertiary: "#1B2845",
                    textPrimary: "#ECF1FA",
                    textSecondary: "#A9B8D4",
                    textTertiary: "#7F91AD",
                    taskRegular: "#7DB4F5",
                    taskRegularBg: "#152642",
                    taskDDL: "#F07568",
                    taskDDLBg: "#361B1D",
                    taskLeisure: "#E5B968",
                    taskLeisureBg: "#2E2618"
                )
            )
        case .cat:
            // 午睡橘猫。浅色是暖麦奶霜底，橘猫深赭毛色确保按钮与主色均达 WCAG AA。
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#A84616",
                    primaryLight: "#D87D42",
                    primaryDark: "#87350E",
                    accentOrange: "#B8531E",
                    accentOrangeLight: "#E8935B",
                    accentGreen: "#4B723A",
                    accentGreenLight: "#7BA16C",
                    accentPink: "#C86761",
                    backgroundPrimary: "#F1E3CF",
                    backgroundSecondary: "#FFFDF9",
                    backgroundTertiary: "#E7D6C1",
                    textPrimary: "#3A2B22",
                    textSecondary: "#614E40",
                    textTertiary: "#6F5C4E",
                    taskRegular: "#4B6780",
                    taskRegularBg: "#E4EBF1",
                    taskDDL: "#C64534",
                    taskDDLBg: "#FAE1DC",
                    taskLeisure: "#507B3F",
                    taskLeisureBg: "#E5EFDF"
                ),
                dark: WeekThemePalette(
                    primary: "#F29A5E",
                    primaryLight: "#F7B27E",
                    primaryDark: "#D46A32",
                    accentOrange: "#F29A5E",
                    accentOrangeLight: "#F7B27E",
                    accentGreen: "#A5C68F",
                    accentGreenLight: "#C1D9B0",
                    accentPink: "#F2A7A0",
                    backgroundPrimary: "#16110E",
                    backgroundSecondary: "#30251F",
                    backgroundTertiary: "#403128",
                    textPrimary: "#F5EBDD",
                    textSecondary: "#C7B5A4",
                    textTertiary: "#A99585",
                    taskRegular: "#9DB4CC",
                    taskRegularBg: "#1F2833",
                    taskDDL: "#F08C78",
                    taskDDLBg: "#3A231E",
                    taskLeisure: "#A5C68F",
                    taskLeisureBg: "#232E1E"
                )
            )
        case .ring:
            return forTheme(.lotr)
        case .blueprint:
            return WeekThemePalettePair(
                light: WeekThemePalette(
                    primary: "#1D5C82",
                    primaryLight: "#4C8DB4",
                    primaryDark: "#123C56",
                    accentOrange: "#B64B24",
                    accentOrangeLight: "#D98055",
                    accentGreen: "#2E7D63",
                    accentGreenLight: "#5AA88C",
                    accentPink: "#A05672",
                    backgroundPrimary: "#EDF2F5",
                    backgroundSecondary: "#F9FBFC",
                    backgroundTertiary: "#E1E9ED",
                    textPrimary: "#14262F",
                    textSecondary: "#48616E",
                    textTertiary: "#7A8F9A",
                    taskRegular: "#2E6D86",
                    taskRegularBg: "#DCEBF2",
                    taskDDL: "#A63A2E",
                    taskDDLBg: "#F5DED8",
                    taskLeisure: "#5B5FA8",
                    taskLeisureBg: "#E5E5F5"
                ),
                dark: WeekThemePalette(
                    primary: "#6FB4D6",
                    primaryLight: "#9BCEE6",
                    primaryDark: "#2A6C8C",
                    accentOrange: "#E08A5C",
                    accentOrangeLight: "#EDA981",
                    accentGreen: "#6BBFA2",
                    accentGreenLight: "#94D6BE",
                    accentPink: "#D08BA3",
                    backgroundPrimary: "#0A1116",
                    backgroundSecondary: "#0F1A21",
                    backgroundTertiary: "#16252E",
                    textPrimary: "#DBE8EE",
                    textSecondary: "#A6BAC4",
                    textTertiary: "#6F8590",
                    taskRegular: "#6FC0DA",
                    taskRegularBg: "#12303C",
                    taskDDL: "#E98F6E",
                    taskDDLBg: "#38211A",
                    taskLeisure: "#A6A8E8",
                    taskLeisureBg: "#232441"
                )
            )
        }
    }
}

enum WeekThemeRuntime {
    private static let lock = NSLock()
    private static var overrideTheme: WeekTheme?
    private static var overrideAppearanceMode: AppearanceMode?
    private static var cachedThemeRaw = ""
    private static var cachedPalettePair = WeekThemePalettePair.forTheme(.amber)

    /// Keeps the in-process colour/skin runtime aligned with `UserSettings`, even
    /// when launch arguments (`-selectedTheme`) shadow `UserDefaults.standard`.
    static func sync(theme: WeekTheme, appearanceMode: AppearanceMode) {
        lock.lock()
        overrideTheme = theme
        overrideAppearanceMode = appearanceMode
        if theme.rawValue != cachedThemeRaw {
            cachedThemeRaw = theme.rawValue
            cachedPalettePair = WeekThemePalettePair.forTheme(theme)
        }
        lock.unlock()
    }

    static func clearOverrides() {
        lock.lock()
        overrideTheme = nil
        overrideAppearanceMode = nil
        cachedThemeRaw = ""
        cachedPalettePair = WeekThemePalettePair.forTheme(.amber)
        lock.unlock()
    }

    static func currentTheme() -> WeekTheme {
        lock.lock()
        defer { lock.unlock() }
        return resolvedThemeLocked()
    }

    private static func resolvedThemeLocked() -> WeekTheme {
        let theme: WeekTheme
        if let overrideTheme {
            theme = overrideTheme
        } else {
            let defaults = WeekyiiWidgetBridge.sharedDefaults()
            let raw = defaults.string(forKey: WeekyiiWidgetBridge.selectedThemeKey) ?? WeekTheme.amber.rawValue
            let premiumThemeUnlocked = defaults.bool(forKey: WeekyiiWidgetBridge.premiumThemeUnlockedKey)
            theme = WeekTheme.resolvedTheme(rawValue: raw, premiumThemeUnlocked: premiumThemeUnlocked)
        }
        if theme.rawValue != cachedThemeRaw {
            cachedThemeRaw = theme.rawValue
            cachedPalettePair = WeekThemePalettePair.forTheme(theme)
        }
        return theme
    }

    private static var appearanceModeLocked: AppearanceMode {
        if let overrideAppearanceMode {
            return overrideAppearanceMode
        }
        let raw = WeekyiiWidgetBridge.sharedDefaults().string(forKey: WeekyiiWidgetBridge.appearanceModeKey) ?? AppearanceMode.system.rawValue
        return AppearanceMode(rawValue: raw) ?? .system
    }

    static func semanticColor(_ keyPath: KeyPath<WeekThemePalette, String>) -> Color {
        lock.lock()
        _ = resolvedThemeLocked()
        let pair = cachedPalettePair
        let mode = appearanceModeLocked
        lock.unlock()
        return color(lightHex: pair.light[keyPath: keyPath], darkHex: pair.dark[keyPath: keyPath], mode: mode)
    }

    /// Resolves a light/dark pair the way palette colours do: an explicit
    /// appearance setting wins, `.system` follows the trait collection.
    static func color(lightHex: String, darkHex: String) -> Color {
        lock.lock()
        let mode = appearanceModeLocked
        lock.unlock()
        return color(lightHex: lightHex, darkHex: darkHex, mode: mode)
    }

    private static func color(lightHex: String, darkHex: String, mode: AppearanceMode) -> Color {
        switch mode {
        case .light:
            return Color(hex: lightHex)
        case .dark:
            return Color(hex: darkHex)
        case .system:
            return Color.dynamic(lightHex: lightHex, darkHex: darkHex)
        }
    }
}

// MARK: - Weekyii Design System - Colors

extension Color {
    // MARK: Primary Colors - 主品牌色

    /// 深琥珀 - 主品牌色
    static var weekyiiPrimary: Color { WeekThemeRuntime.semanticColor(\.primary) }

    /// 主色填充上的文字和图标。经典主题保持白色；个性主题按对比度换成深色墨（例如霓虹、终端的深色模式）。
    static var weekyiiOnPrimary: Color { ThemeSkin.active.onPrimary?.color ?? .white }

    /// `accentGreen` 填充上的文字和图标，规则同 `weekyiiOnPrimary`。
    static var weekyiiOnSuccess: Color { ThemeSkin.active.onSuccess?.color ?? .white }

    /// 旧金：红皮书封面上那道烫金线。只有给了 `tooling` 的皮肤才有这层金，
    /// 其余主题退回主色，免得凭空冒出一块不属于它的黄。
    static var weekyiiGilt: Color {
        ThemeSkin.active.feature?.surface.tooling?.color ?? .weekyiiPrimary
    }

    /// 特色面板（经典主题的主色渐变卡）上的文字和图标。经典主题保持白色。
    static var weekyiiOnFeature: Color { ThemeSkin.active.feature?.ink.color ?? .white }

    /// 特色面板上的次要文字（时间、说明）。经典主题保持白色 90%。
    static var weekyiiOnFeatureSecondary: Color { ThemeSkin.active.feature?.secondaryInk.color ?? .white.opacity(0.9) }

    /// 亮琥珀 - 主品牌色(浅色)
    static var weekyiiPrimaryLight: Color { WeekThemeRuntime.semanticColor(\.primaryLight) }

    /// 深琥珀 - 主品牌色(深色)
    static var weekyiiPrimaryDark: Color { WeekThemeRuntime.semanticColor(\.primaryDark) }

    /// 悬置箱模块主色，跟随应用主题主色切换
    static var suspendedModuleTint: Color { .weekyiiPrimary }

    /// 悬置箱模块浅色停靠点
    static var suspendedModuleTintLight: Color { .weekyiiPrimaryLight }

    // MARK: Accent Colors - 强调色

    /// 温暖橙 - 强调色,用于重要操作
    static var accentOrange: Color { WeekThemeRuntime.semanticColor(\.accentOrange) }

    /// 浅橙色
    static var accentOrangeLight: Color { WeekThemeRuntime.semanticColor(\.accentOrangeLight) }

    /// 温润绿 - 成功/完成状态
    static var accentGreen: Color { WeekThemeRuntime.semanticColor(\.accentGreen) }

    /// 浅绿色
    static var accentGreenLight: Color { WeekThemeRuntime.semanticColor(\.accentGreenLight) }

    /// 柔和珊瑚 - 休闲/轻松元素
    static var accentPink: Color { WeekThemeRuntime.semanticColor(\.accentPink) }

    // MARK: Background Colors - 背景色系

    /// 主背景色
    static var backgroundPrimary: Color { WeekThemeRuntime.semanticColor(\.backgroundPrimary) }

    /// 卡片背景色
    static var backgroundSecondary: Color { WeekThemeRuntime.semanticColor(\.backgroundSecondary) }

    /// 次级区域背景色
    static var backgroundTertiary: Color { WeekThemeRuntime.semanticColor(\.backgroundTertiary) }

    // MARK: Text Colors - 文字色系

    /// 主文字颜色
    static var textPrimary: Color { WeekThemeRuntime.semanticColor(\.textPrimary) }

    /// 次要文字颜色
    static var textSecondary: Color { WeekThemeRuntime.semanticColor(\.textSecondary) }

    /// 辅助文字颜色
    static var textTertiary: Color { WeekThemeRuntime.semanticColor(\.textTertiary) }

    // MARK: Task Type Colors - 任务类型色彩

    /// Regular 任务 - 青蓝色系
    static var taskRegular: Color { WeekThemeRuntime.semanticColor(\.taskRegular) }
    static var taskRegularBg: Color { WeekThemeRuntime.semanticColor(\.taskRegularBg) }

    /// DDL 任务 - 锈橙色系
    static var taskDDL: Color { WeekThemeRuntime.semanticColor(\.taskDDL) }
    static var taskDDLBg: Color { WeekThemeRuntime.semanticColor(\.taskDDLBg) }

    /// Leisure 任务 - 李子色系
    static var taskLeisure: Color { WeekThemeRuntime.semanticColor(\.taskLeisure) }
    static var taskLeisureBg: Color { WeekThemeRuntime.semanticColor(\.taskLeisureBg) }

    // MARK: Gradients - 渐变

    /// Weekyii 主渐变
    static var weekyiiGradient: LinearGradient {
        LinearGradient(
            colors: [Color.weekyiiPrimary, Color.weekyiiPrimaryLight],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// 橙色渐变
    static var orangeGradient: LinearGradient {
        LinearGradient(
            colors: [Color.accentOrange, Color.accentOrangeLight],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// 绿色渐变
    static var greenGradient: LinearGradient {
        LinearGradient(
            colors: [Color.accentGreen, Color.accentGreenLight],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// 悬置箱模块渐变，跟随应用主题主色切换
    static var suspendedModuleGradient: LinearGradient {
        LinearGradient(
            colors: [Color.suspendedModuleTint, Color.suspendedModuleTintLight],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: - Helper: Hex Color Initializer

    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    static func dynamic(lightHex: String, darkHex: String) -> Color {
        #if canImport(UIKit)
        return Color(
            uiColor: UIColor { trait in
                UIColor(hex: trait.userInterfaceStyle == .dark ? darkHex : lightHex)
            }
        )
        #else
        return Color(hex: lightHex)
        #endif
    }

    // MARK: - 卡片纸染色

    /// Card stock is dyed, not painted. Washing a dark accent (forest green,
    /// rust red) straight over paper just greys it; lifting the accent towards
    /// its own brightest form first keeps the hue when it lands on the sheet.
    var weekPaperDye: Color {
        #if canImport(UIKit)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(self).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else {
            return self
        }
        return Color(
            hue: hue,
            saturation: min(1, saturation * 1.25),
            brightness: min(1, brightness + 0.30),
            opacity: alpha
        )
        #else
        return self
        #endif
    }

    // MARK: - Helper: 项目色亮度适配

    /// 磁贴上唯一的文字/图形颜色：暖调近黑，与外观模式无关。
    /// 底色会被抬到 `weekyiiTileLuminanceFloor` 之上，因此不需要逐块判断深浅配两种墨色。
    static var weekyiiTileInk: Color { Color(hex: "#1F1712") }

    /// 磁贴底色的相对亮度下限，低于它的项目色在渲染时向白色提亮（存储值不变）。
    static var weekyiiTileLuminanceFloor: Double { 0.28 }

    /// 浅色卡片上文字/描边的相对亮度上限，高于它的项目色向黑色压暗。
    /// 取 0.22 是因为现成深色系本来就落在此值附近，新色系被拉到同一可读档位。
    static var weekyiiEmphasisLuminanceCeiling: Double { 0.22 }

    /// 磁贴底色：仅亮度不足时提亮，已达标的色值保持原样。
    static func weekyiiTileSurface(hex: String) -> Color {
        guard let source = WeekyiiSRGB(hex: hex) else { return Color(hex: hex) }
        let target = weekyiiTileLuminanceFloor
        guard source.luminance < target else { return source.color }
        return weekyiiBlendToThreshold(source, toward: WeekyiiSRGB(r: 1, g: 1, b: 1)) {
            $0.luminance >= target
        }.color
    }

    /// 浅色背景上的项目色前景：仅过亮时压暗，深色系列表项逐字节不变。
    static func weekyiiEmphasis(hex: String) -> Color {
        guard let source = WeekyiiSRGB(hex: hex) else { return Color(hex: hex) }
        let ceiling = weekyiiEmphasisLuminanceCeiling
        guard source.luminance > ceiling else { return source.color }
        return weekyiiBlendToThreshold(source, toward: WeekyiiSRGB(r: 0, g: 0, b: 0)) {
            $0.luminance <= ceiling
        }.color
    }
}

/// sRGB 分量，用于按 WCAG 相对亮度做阈值判断；与 `init(hex:)` 同为 .sRGB 空间。
private struct WeekyiiSRGB {
    var r: Double
    var g: Double
    var b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var raw: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&raw) else { return nil }
        switch cleaned.count {
        case 3:
            (r, g, b) = (
                Double((raw >> 8) & 0xF) * 17 / 255,
                Double((raw >> 4) & 0xF) * 17 / 255,
                Double(raw & 0xF) * 17 / 255
            )
        case 6:
            (r, g, b) = (
                Double((raw >> 16) & 0xFF) / 255,
                Double((raw >> 8) & 0xFF) / 255,
                Double(raw & 0xFF) / 255
            )
        default:
            return nil
        }
    }

    var luminance: Double {
        0.2126 * Self.linearize(r) + 0.7152 * Self.linearize(g) + 0.0722 * Self.linearize(b)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }

    func blending(to anchor: WeekyiiSRGB, by amount: Double) -> WeekyiiSRGB {
        WeekyiiSRGB(
            r: r + (anchor.r - r) * amount,
            g: g + (anchor.g - g) * amount,
            b: b + (anchor.b - b) * amount
        )
    }

    private static func linearize(_ channel: Double) -> Double {
        channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}

/// 二分出满足阈值的最小插值量，保证同一 hex 每次得到同一个颜色。
private func weekyiiBlendToThreshold(
    _ source: WeekyiiSRGB,
    toward anchor: WeekyiiSRGB,
    satisfying isEnough: (WeekyiiSRGB) -> Bool
) -> WeekyiiSRGB {
    var low = 0.0
    var high = 1.0
    for _ in 0..<20 {
        let middle = (low + high) / 2
        if isEnough(source.blending(to: anchor, by: middle)) {
            high = middle
        } else {
            low = middle
        }
    }
    return source.blending(to: anchor, by: high)
}

#if canImport(UIKit)
private extension UIColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch cleaned.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }

        self.init(
            red: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: CGFloat(a) / 255.0
        )
    }
}
#endif
