import SwiftUI

struct StatusBadge: View {
    let status: DayStatus
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let badge = skin.badge {
            themed(badge)
        } else {
            Text(status.displayName)
                .font(.caption2)
                .fontWeight(.medium)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(status.color.opacity(0.2))
                .foregroundColor(status.color)
                .clipShape(Capsule())
        }
    }

    @ViewBuilder
    private func themed(_ badge: ThemeBadgeSkin) -> some View {
        switch badge.kind {
        case .block:
            Text(status.displayName)
                .font(.caption2.weight(.black))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .foregroundColor(.textPrimary)
                .background(status.color.opacity(0.28))
                .overlay(Rectangle().strokeBorder(badge.border?.color ?? status.color, lineWidth: 2))
        case .outline:
            Text(status.displayName)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .foregroundColor(status.color)
                .overlay(Capsule().strokeBorder(status.color, lineWidth: 1.5))
                .shadow(color: status.color.opacity(0.35), radius: 3)
        case .stamp:
            Text(status.displayName)
                .font(.caption2.weight(.bold))
                .tracking(2)
                .padding(.horizontal, 7)
                .padding(.vertical, 1)
                .foregroundColor(status.color)
                .overlay(Rectangle().strokeBorder(status.color, lineWidth: 1.5))
                .rotationEffect(.degrees(-3))
        case .bracket:
            Text(verbatim: "[\(status.displayName)]")
                .font(.caption2.weight(.bold))
                .foregroundColor(status.color)
        case .softPill:
            HStack(spacing: 4) {
                CatGlyphView(glyph: CatGlyph(status: status))
                    .frame(width: 14, height: 14)
                Text(status.displayName)
                    .font(.caption2.weight(.bold))
            }
            .padding(.leading, 7)
            .padding(.trailing, 9)
            .padding(.vertical, 4)
            .foregroundStyle(status.color)
            .background(status.color.opacity(0.14), in: Capsule())
        case .waxSeal:
            if skin.isQuenya {
                let sealColor = QuenyaWaxSealBadgeColors.fill(for: status, isDark: colorScheme == .dark)
                let ivory = QuenyaWaxSealBadgeColors.ivoryInk
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(sealColor.opacity(0.95))
                        Circle()
                            .strokeBorder(ivory.opacity(0.45), lineWidth: 0.75)
                        LotrGlyphView(glyph: LotrGlyph(status: status))
                            .frame(width: 11, height: 11)
                            .foregroundStyle(ivory)
                    }
                    .frame(width: 20, height: 20)

                    Text(status.displayName)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(ivory)
                }
                .padding(.leading, 4)
                .padding(.trailing, 9)
                .padding(.vertical, 3)
                .background(sealColor, in: Capsule())
                .overlay(Capsule().strokeBorder(ivory.opacity(0.28), lineWidth: 0.75))
            } else {
                // 魔戒 · 玄铁与古金: a small stone disc with a gold glyph, then the
                // status in bold antique gold. No filled seal, no rim shading.
                HStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill(Color.taskRegularBg)
                        Circle()
                            .strokeBorder(skin.card?.border.color ?? Color.backgroundTertiary, lineWidth: 1)
                        LotrGlyphView(glyph: LotrGlyph(status: status))
                            .frame(width: 13, height: 13)
                            .foregroundColor(.weekyiiPrimary)
                    }
                    .frame(width: 24, height: 24)
                    Text(status.displayName)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.weekyiiPrimary)
                }
            }
        case .legend:
            HStack(spacing: 6) {
                Rectangle()
                    .fill(status.color)
                    .frame(width: 12, height: 2)
                Text(status.displayName)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .tracking(0.8)
            }
            .foregroundColor(status.color)
        case .celestialDial:
            let brass = badge.border?.color ?? Color.accentOrange
            HStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(status.color.opacity(colorScheme == .dark ? 0.22 : 0.14))
                    Circle()
                        .strokeBorder(brass.opacity(0.65), lineWidth: 0.8)
                    AstrolabeGlyphView(glyph: AstrolabeGlyph(status: status))
                        .frame(width: 11, height: 11)
                        .foregroundStyle(status.color)
                }
                .frame(width: 18, height: 18)

                Text(status.displayName)
                    .font(.caption2.weight(.semibold))
                    .tracking(0.4)
                    .foregroundStyle(status.color)
            }
            .padding(.leading, 4)
            .padding(.trailing, 9)
            .padding(.vertical, 3)
            .background(status.color.opacity(colorScheme == .dark ? 0.12 : 0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(brass.opacity(0.45), lineWidth: 0.85))
        case .celadonSeal:
            let gold = badge.border?.color ?? Color.accentOrange
            let plaque = RoundedRectangle(cornerRadius: 7, style: .continuous)
            HStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(status.color.opacity(colorScheme == .dark ? 0.24 : 0.15))
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(gold.opacity(0.55), lineWidth: 0.75)
                    CeladonGlyphView(glyph: CeladonGlyph(status: status))
                        .frame(width: 11.5, height: 11.5)
                        .foregroundStyle(status.color)
                }
                .frame(width: 18, height: 18)

                Text(status.displayName)
                    .font(.system(size: 11, weight: .semibold, design: .serif))
                    .tracking(0.8)
                    .foregroundStyle(status.color)
            }
            .padding(.leading, 4)
            .padding(.trailing, 9)
            .padding(.vertical, 3.5)
            .background(status.color.opacity(colorScheme == .dark ? 0.12 : 0.07), in: plaque)
            .overlay(plaque.strokeBorder(gold.opacity(0.48), lineWidth: 0.85))
        }
    }
}
