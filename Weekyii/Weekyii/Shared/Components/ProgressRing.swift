import SwiftUI

// MARK: - ProgressRing - 进度环组件

struct ProgressRing: View {
    let progress: Double // 0.0 - 1.0
    let lineWidth: CGFloat
    let size: CGFloat
    let showPercentage: Bool
    @Environment(\.themeSkin) private var skin
    @Environment(\.themePaletteIdentity) private var paletteIdentity
    
    init(
        progress: Double,
        lineWidth: CGFloat = 12,
        size: CGFloat = 120,
        showPercentage: Bool = true
    ) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.lineWidth = lineWidth
        self.size = size
        self.showPercentage = showPercentage
    }
    
    /// Bars and rings follow the active theme's visual language. The theme
    /// returns a scale, not an absolute width, so the ten original themes keep
    /// exactly the weight they have always had.
    private var themedLineWidth: CGFloat {
        WeekTheme.activeTheme.visualStyle.barThickness(lineWidth)
    }

    private var lineCap: CGLineCap {
        (skin.card?.cornerRadius ?? 12) <= 4 ? .butt : .round
    }

    var body: some View {
        let _ = paletteIdentity
        ZStack {
            // 背景环
            Circle()
                .stroke(Color.backgroundTertiary, lineWidth: themedLineWidth)

            // 进度环
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    Color.weekyiiGradient,
                    style: StrokeStyle(lineWidth: themedLineWidth, lineCap: lineCap)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
            
            // 中心文字
            if showPercentage {
                VStack(spacing: WeekSpacing.xxs) {
                    Text("\(Int(progress * 100))%")
                        .font(.titleMedium)
                        .foregroundColor(.textPrimary)
                    Text(String(localized: "progress.complete"))
                        .font(.caption)
                        .foregroundColor(.textSecondary)
                }
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Mini Progress Ring

struct MiniProgressRing: View {
    let progress: Double
    let size: CGFloat
    @Environment(\.themeSkin) private var skin
    @Environment(\.themePaletteIdentity) private var paletteIdentity
    
    init(progress: Double, size: CGFloat = 40) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.size = size
    }
    
    private var themedLineWidth: CGFloat {
        WeekTheme.activeTheme.visualStyle.barThickness(4)
    }

    private var lineCap: CGLineCap {
        (skin.card?.cornerRadius ?? 12) <= 4 ? .butt : .round
    }

    var body: some View {
        let _ = paletteIdentity
        ZStack {
            Circle()
                .stroke(Color.backgroundTertiary, lineWidth: themedLineWidth)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    Color.weekyiiGradient,
                    style: StrokeStyle(lineWidth: themedLineWidth, lineCap: lineCap)
                )
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Progress Bar

struct ProgressBar: View {
    let progress: Double
    let height: CGFloat
    let showPercentage: Bool
    @Environment(\.themeSkin) private var skin
    @Environment(\.themePaletteIdentity) private var paletteIdentity
    
    init(progress: Double, height: CGFloat = 8, showPercentage: Bool = false) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.height = height
        self.showPercentage = showPercentage
    }
    
    /// Themed thickness and corner shape. `barScale` keeps the original weight
    /// under `.classic`; personalised themes can go thinner, thicker or square.
    private var themedHeight: CGFloat {
        WeekTheme.activeTheme.visualStyle.barThickness(height)
    }

    private var themedCornerRadius: CGFloat {
        if let card = skin.card, card.cornerRadius <= 4 {
            return card.cornerRadius == 0 ? 0 : min(1, card.cornerRadius)
        }
        return WeekTheme.activeTheme.visualStyle.barCornerRadius(for: themedHeight)
    }

    var body: some View {
        let _ = paletteIdentity
        VStack(alignment: .leading, spacing: WeekSpacing.xs) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // 背景
                    RoundedRectangle(cornerRadius: themedCornerRadius)
                        .fill(Color.backgroundTertiary)

                    // 进度条
                    RoundedRectangle(cornerRadius: themedCornerRadius)
                        .fill(Color.weekyiiGradient)
                        .frame(width: geometry.size.width * progress)
                        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
                }
            }
            // The frame has to follow the themed thickness or a scaled-up bar
            // (Brutalist runs 1.5x) would be clipped by its own container.
            .frame(height: themedHeight)

            if showPercentage {
                Text("\(Int(progress * 100))%")
                    .font(.caption)
                    .foregroundColor(.textSecondary)
            }
        }
    }
}

// MARK: - Preview

#Preview {
    VStack(spacing: 40) {
        ProgressRing(progress: 0.75)
        
        HStack(spacing: 20) {
            MiniProgressRing(progress: 0.3)
            MiniProgressRing(progress: 0.6)
            MiniProgressRing(progress: 1.0)
        }
        
        VStack(spacing: 16) {
            ProgressBar(progress: 0.25, showPercentage: true)
            ProgressBar(progress: 0.5, showPercentage: true)
            ProgressBar(progress: 0.85, showPercentage: true)
        }
        .padding(.horizontal)
    }
    .padding()
    .background(Color.backgroundPrimary)
}
