import SwiftUI

// MARK: - WeekLogo - Weekyii 品牌标识

struct WeekLogo: View {
    enum Size {
        case small, medium, large
        
        var fontSize: CGFloat {
            switch self {
            case .small: return 24
            case .medium: return 36
            case .large: return 48
            }
        }
    }
    
    let size: Size
    let animated: Bool
    
    @State private var isAnimating = false
    @Environment(\.themeSkin) private var skin

    private var isLotr: Bool { skin.glyphs == .lotr }
    private var isCat: Bool { skin.glyphs == .cat }
    private var isAstrolabe: Bool { skin.glyphs == .astrolabe }
    private var isCeladon: Bool { skin.glyphs == .celadon }

    private var logoGradient: LinearGradient {
        if isLotr || skin.typography.titleDesign == .monospaced || skin.typography.titleWeight == .black {
            // Solid primary ink for engraved stone, brutalist blocks, and phosphor terminals.
            return LinearGradient(
                colors: [Color.weekyiiPrimary, Color.weekyiiPrimary],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        if isAstrolabe {
            // Prussian lapis to celestial cobalt in light; luminous brass to Polaris gold in dark.
            return LinearGradient(
                colors: [Color.weekyiiPrimary, Color.weekyiiPrimaryLight],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        if isCeladon {
            // Song Ru-ware celadon glaze gradient.
            return LinearGradient(
                colors: [Color.weekyiiPrimaryDark, Color.weekyiiPrimary, Color.weekyiiPrimaryLight],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        if isCat {
            // Ginger fur, lighter at the top like a sunlit back.
            return LinearGradient(
                colors: [Color.weekyiiPrimaryLight, Color.weekyiiPrimary],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        return LinearGradient(
            colors: [Color.weekyiiPrimary, Color.weekyiiPrimaryLight],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
    
    init(size: Size = .large, animated: Bool = true) {
        self.size = size
        self.animated = animated
    }
    
    @ViewBuilder
    private var wordmark: some View {
        if skin.isQuenya {
            Text("Weekyii")
                .font(.custom("Cinzel-Regular", size: size.fontSize * 1.05))
        } else if isAstrolabe {
            Text("Weekyii")
                .font(.system(size: size.fontSize * 1.02, weight: .semibold, design: .serif))
                .tracking(size.fontSize * 0.045)
        } else if isCeladon {
            Text("Weekyii")
                .font(.system(size: size.fontSize * 1.04, weight: .semibold, design: .serif))
                .tracking(size.fontSize * 0.06)
        } else if isCat {
            // A round, upright wordmark; the ears sit on the W.
            Text("Weekyii")
                .font(.system(size: size.fontSize * 1.05, weight: .heavy, design: .rounded))
        } else if skin.typography.titleDesign == .monospaced {
            Text("Weekyii")
                .font(.system(size: size.fontSize * 0.96, weight: .bold, design: .monospaced))
        } else if skin.typography.titleDesign == .default {
            Text("Weekyii")
                .font(.system(size: size.fontSize * 1.02, weight: skin.typography.titleWeight ?? .bold, design: .default))
        } else {
            Text("Weekyii")
                .font(.system(size: size.fontSize * 1.05, weight: isLotr ? .bold : .semibold, design: .serif))
                .italic()
        }
    }

    var body: some View {
        wordmark
            .foregroundStyle(logoGradient)
            .overlay(alignment: .topLeading) { catEars }
            .overlay(alignment: .topLeading) { astrolabeCrest }
            .overlay(alignment: .topTrailing) { celadonSealCrest }
            .weekSoftShadow(color: Color.weekyiiPrimary.opacity(0.25), radius: 10, x: 0, y: 6)
            .offset(y: animated && isAnimating ? -3 : 3)
            .animation(
                animated ? .easeInOut(duration: 2.0).repeatForever(autoreverses: true) : .default,
                value: isAnimating
            )
            .onAppear {
                if animated {
                    isAnimating = true
                }
            }
    }
}

extension WeekLogo {
    /// 猫猫：两只耳朵立在 "W" 的两个尖上。只是叠加层，不改变字标尺寸。
    @ViewBuilder
    fileprivate var catEars: some View {
        if isCat {
            CatEarPairShape()
                .fill(Color.weekyiiPrimaryLight)
                .frame(width: size.fontSize * 0.95, height: size.fontSize * 0.3)
                .padding(.leading, size.fontSize * 0.04)
                .offset(y: -size.fontSize * 0.08)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// 星轨：倾斜黄铜星轨环与北极星掠过 "W" 左上角，零占位叠加。
    @ViewBuilder
    fileprivate var astrolabeCrest: some View {
        if isAstrolabe {
            AstrolabeOrbitCrest(fontSize: size.fontSize)
        }
    }

    /// 青瓷：宋代朱红「汝」字小窑印轻落字标右上角，零占位叠加。
    @ViewBuilder
    fileprivate var celadonSealCrest: some View {
        if isCeladon {
            let sealSide = max(12, size.fontSize * 0.42)
            Text("汝")
                .font(.system(size: sealSide * 0.62, weight: .bold, design: .serif))
                .foregroundStyle(Color(hex: "#FBF4E9"))
                .frame(width: sealSide, height: sealSide)
                .background(
                    RoundedRectangle(cornerRadius: max(2, sealSide * 0.18), style: .continuous)
                        .fill(Color.dynamic(lightHex: "#B54336", darkHex: "#D16254"))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: max(1.5, sealSide * 0.14), style: .continuous)
                        .strokeBorder(Color(hex: "#FBF4E9").opacity(0.65), lineWidth: 0.6)
                        .padding(1.5)
                )
                .offset(x: sealSide * 0.92, y: -sealSide * 0.12)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - WeekLogoWithIcon - 带图标的品牌标识

struct WeekLogoWithIcon: View {
    let size: WeekLogo.Size
    
    init(size: WeekLogo.Size = .medium) {
        self.size = size
    }
    
    var body: some View {
        HStack(spacing: WeekSpacing.sm) {
            CatCoveredSymbol(systemName: "calendar", pointSize: size.fontSize)
                .font(.system(size: size.fontSize))
                .foregroundStyle(Color.weekyiiPrimary)
            
            WeekLogo(size: size, animated: false)
        }
    }
}

// MARK: - Preview

#Preview {
    VStack(spacing: 40) {
        WeekLogo(size: .large, animated: true)
        
        WeekLogo(size: .medium, animated: false)
        
        WeekLogo(size: .small, animated: false)
        
        Divider()
        
        WeekLogoWithIcon(size: .large)
        
        WeekLogoWithIcon(size: .medium)
    }
    .padding()
    .background(Color.backgroundPrimary)
}
