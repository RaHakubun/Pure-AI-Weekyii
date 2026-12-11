import SwiftUI

/// 让首页模块在用户停留时轮换真实内容；不写入任何业务状态。
/// WP8.1 磁贴式：卡片外壳（背景/圆角/描边/阴影）由本容器持有且全程静止，
/// 内容面只在固定框内纵向滚动切换——离场面向上滚出、新面自下方滚入，卡槽永不空白。
/// Decorative motifs are confined to the Quenya theme and carry no interaction.
enum QuenyaHubMotif {
    case star, rings, inscription, tree
}

struct LiveModuleTile<Item: Identifiable, Content: View, EmptyContent: View>: View where Item.ID: Hashable {
    let items: [Item]
    let initialDelay: Duration
    let isActive: Bool
    let accessibilityIdentifier: String
    /// 非 nil 时卡片为固定比例框（原 HubSquareSurface 的几何）。
    var aspectRatio: CGFloat? = nil
    var minHeight: CGFloat = 0
    /// 拉伸卡：容器高度 = max(minHeight, 当前内容自然高度)，内容永不被裁切。
    var stretches: Bool = false
    /// 填满父容器剩余高度（用于单屏 Bento 布局，高度恒定不抖动）。
    var fillsAvailableHeight: Bool = false
    let tint: (Item) -> Color
    let emptyTint: Color
    var quenyaMotif: QuenyaHubMotif? = nil
    var showsTopAccent: Bool = false
    @ViewBuilder let content: (Item) -> Content
    @ViewBuilder let emptyContent: () -> EmptyContent

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.weekyiiReduceMotion) private var appReduceMotion
    @Environment(\.themeSkin) private var skin
    @Environment(\.themePaletteIdentity) private var paletteIdentity
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedIndex = 0
    @State private var rotationQueue: [Int] = []
    @State private var naturalHeight: CGFloat = 0

    /// System “reduce motion” and Weekyii's own switch both degrade the roll to an instant swap.
    private var reduceMotion: Bool {
        systemReduceMotion || appReduceMotion
    }

    private var itemIDs: [Item.ID] { items.map(\.id) }

    private var rotationIdentity: String {
        "\(isActive)-\(itemIDs.map { String(describing: $0) }.joined(separator: "|"))"
    }

    private var selectedItem: Item? {
        guard items.indices.contains(selectedIndex) else { return items.first }
        return items[selectedIndex]
    }

    /// 描边色跟随当前内容面，只随换面事务做颜色过渡，不产生任何运动。
    private var currentTint: Color {
        guard let selectedItem else { return emptyTint }
        return tint(selectedItem)
    }

    private var faceTransition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .bottom).combined(with: .opacity),
            removal: .move(edge: .top).combined(with: .opacity)
        )
    }

    var body: some View {
        tileSurface
            .overlay(alignment: .topLeading) {
                if showsTopAccent {
                    Capsule()
                        .fill(currentTint.opacity(colorScheme == .dark ? 0.65 : 0.55))
                        .frame(width: 54, height: 3)
                        .padding(.leading, WeekSpacing.md)
                        .padding(.top, 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .overlay { naturalHeightProbe }
            .accessibilityIdentifier(accessibilityIdentifier)
            .task(id: rotationIdentity) {
                normalizeSelection()
                await rotateWhileVisible()
            }
    }

    /// 红皮书把模块瓦片画成中土四境多材质书封/饰板，
    /// 其他主题保持原来的圆角卡片与内容色描边。
    @ViewBuilder
    private var tileSurface: some View {
        if skin.isQuenya, let card = skin.card {
            quenyaRealmTileSurface(card: card)
        } else if skin.glyphs == .cat, let card = skin.card {
            // 猫猫：阳光软垫材质，三段暖调渐变 + 左上日光高光 + 柔化斜切描边。
            catPlushTileSurface(card: card)
        } else if skin.glyphs == .celadon, let card = skin.card {
            // 青瓷：宋代四大名窑釉色（哥窑米黄 / 钧窑玫瑰 / 龙泉梅青 / 汝窑天青）+ 冰裂开片 + 委角金丝。
            celadonKilnTileSurface(card: card)
        } else if skin.glyphs == .lotr, let card = skin.card {
            // The selected basalt design uses one quiet surface across modules.
            shapedFaces.themedSurface(card)
        } else if let card = skin.card {
            // Personalised skins (brutal, neon, paper, terminal) keep their own surface.
            shapedFaces.themedSurface(
                card,
                tint: card.tintsWithAccent ? (card.hidesAccentBar ? currentTint : currentTint.weekPaperDye) : nil,
                tintOpacity: (colorScheme == .dark ? 0.16 : 0.18) * 0.55
            )
        } else {
            // Classic themes: clean elevated Bento card surface with subtle hairline
            // border and layered soft shadow, letting internal content carry color.
            let _ = paletteIdentity
            let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
            shapedFaces
                .background(Color.backgroundSecondary, in: shape)
                .clipShape(shape)
                .overlay {
                    shape
                        .strokeBorder(
                            colorScheme == .dark
                                ? Color.white.opacity(0.08)
                                : Color.textPrimary.opacity(0.06),
                            lineWidth: 0.75
                        )
                        .allowsHitTesting(false)
                }
                .weekSoftShadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.035),
                    radius: 2,
                    y: 1
                )
                .weekSoftShadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.065),
                    radius: 14,
                    y: 6
                )
        }
    }

    @ViewBuilder
    private func catPlushTileSurface(card: ThemeSurfaceSkin) -> some View {
        let isDark = colorScheme == .dark
        let cornerRadius = max(card.cornerRadius, 22)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let baseTop = isDark ? Color(hex: "#352922") : Color(hex: "#FFFDF9")
        let baseBottom = isDark ? Color(hex: "#271E19") : Color(hex: "#FAF0E4")
        let rimHighlight = isDark ? Color(hex: "#B58D70") : Color(hex: "#FFFFFF")
        let rimMid = isDark ? Color(hex: "#8E6D56") : Color(hex: "#E6D2BE")
        let rimShadow = isDark ? Color(hex: "#4D392C") : Color(hex: "#D6BDA6")

        shapedFaces
            .background {
                ZStack {
                    LinearGradient(
                        colors: [baseTop, baseBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    // Soft module-color cushion dye
                    LinearGradient(
                        colors: [
                            currentTint.opacity(isDark ? 0.13 : 0.11),
                            currentTint.opacity(isDark ? 0.05 : 0.04)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    // Warm sunlit catch-light from top-leading corner
                    RadialGradient(
                        colors: [
                            Color.white.opacity(isDark ? 0.065 : 0.65),
                            .clear
                        ],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: 210
                    )
                }
            }
            .clipShape(shape)
            .overlay {
                // Beveled soft cushion rim
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            rimHighlight.opacity(isDark ? 0.55 : 0.90),
                            rimMid.opacity(isDark ? 0.50 : 0.72),
                            rimShadow.opacity(isDark ? 0.40 : 0.62)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
                .allowsHitTesting(false)
            }
            .overlay {
                // Subtle stitched inner cushion seam
                RoundedRectangle(cornerRadius: max(0, cornerRadius - 4.5), style: .continuous)
                    .strokeBorder(currentTint.opacity(isDark ? 0.14 : 0.11), lineWidth: 0.5)
                    .padding(4.5)
                    .allowsHitTesting(false)
            }
            .shadow(
                color: Color(hex: isDark ? "#000000" : "#7A4A2A").opacity(isDark ? 0.40 : 0.09),
                radius: isDark ? 12 : 11,
                x: 0,
                y: 5
            )
            .shadow(
                color: Color(hex: isDark ? "#000000" : "#7A4A2A").opacity(isDark ? 0.22 : 0.04),
                radius: 2,
                x: 0,
                y: 1
            )
    }

    @ViewBuilder
    private func celadonKilnTileSurface(card: ThemeSurfaceSkin) -> some View {
        let isDark = colorScheme == .dark
        let spec = celadonTileMaterialSpec(isDark: isDark)
        let cornerRadius = max(card.cornerRadius, 18)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        shapedFaces
            .background {
                ZStack {
                    LinearGradient(
                        colors: spec.fills,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    // Porcelain glaze luster from upper-left
                    RadialGradient(
                        colors: [
                            spec.sheen.opacity(isDark ? 0.14 : 0.62),
                            .clear
                        ],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: 220
                    )

                    // Song ceramic crackle & kiln emblem watermark
                    CeladonHubDecoration(
                        motif: quenyaMotif ?? .tree,
                        crackleInk: spec.crackleInk,
                        kintsugiGold: spec.kintsugiGold
                    )
                }
            }
            .clipShape(shape)
            .overlay {
                // Glazed porcelain beveled rim
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            spec.borderHighlight.opacity(isDark ? 0.72 : 0.90),
                            spec.border.opacity(isDark ? 0.56 : 0.64),
                            spec.kintsugiGold.opacity(isDark ? 0.42 : 0.44)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
                .allowsHitTesting(false)
            }
            .overlay {
                // Song indented-corner inner hairline (海棠委角线)
                Canvas { context, size in
                    let w = size.width
                    let h = size.height
                    guard w > 64, h > 44 else { return }
                    let pad: CGFloat = 5.0
                    let notch: CGFloat = 5.0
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
                    context.stroke(frame, with: .color(spec.innerRule), lineWidth: 0.65)
                }
                .allowsHitTesting(false)
            }
            .shadow(
                color: Color(hex: isDark ? "#000000" : "#15393C").opacity(isDark ? 0.44 : 0.09),
                radius: isDark ? 12 : 10,
                x: 0,
                y: 5
            )
    }

    private struct CeladonTileMaterialSpec {
        let fills: [Color]
        let sheen: Color
        let borderHighlight: Color
        let border: Color
        let crackleInk: Color
        let kintsugiGold: Color
        let innerRule: Color
    }

    private func celadonTileMaterialSpec(isDark: Bool) -> CeladonTileMaterialSpec {
        switch quenyaMotif {
        case .rings:
            // 哥窑米黄 · 悬置箱（金丝铁线暖米瓷釉）
            return isDark
                ? CeladonTileMaterialSpec(
                    fills: [Color(hex: "#2D2518"), Color(hex: "#211B11"), Color(hex: "#16110A")],
                    sheen: Color(hex: "#E8C589"),
                    borderHighlight: Color(hex: "#DFB874"),
                    border: Color(hex: "#8A6D3F"),
                    crackleInk: Color(hex: "#9B7B47"),
                    kintsugiGold: Color(hex: "#DFB36B"),
                    innerRule: Color(hex: "#DFB36B").opacity(0.22)
                )
                : CeladonTileMaterialSpec(
                    fills: [Color(hex: "#FCF6E8"), Color(hex: "#F5E7C9"), Color(hex: "#ECD6AD")],
                    sheen: Color(hex: "#FFFFFF"),
                    borderHighlight: Color(hex: "#FFFFFF"),
                    border: Color(hex: "#C5A16A"),
                    crackleInk: Color(hex: "#9E7A45"),
                    kintsugiGold: Color(hex: "#B8893A"),
                    innerRule: Color(hex: "#B8893A").opacity(0.22)
                )
        case .star:
            // 钧窑玫瑰紫 · 呆胶布（釉里红微霞暖瓷）
            return isDark
                ? CeladonTileMaterialSpec(
                    fills: [Color(hex: "#311C24"), Color(hex: "#23131A"), Color(hex: "#170B10")],
                    sheen: Color(hex: "#E69AA5"),
                    borderHighlight: Color(hex: "#D68592"),
                    border: Color(hex: "#7D4652"),
                    crackleInk: Color(hex: "#9B5C6A"),
                    kintsugiGold: Color(hex: "#DFB36B"),
                    innerRule: Color(hex: "#D88996").opacity(0.22)
                )
                : CeladonTileMaterialSpec(
                    fills: [Color(hex: "#FDF2F4"), Color(hex: "#F5E0E4"), Color(hex: "#EBCDD3")],
                    sheen: Color(hex: "#FFFFFF"),
                    borderHighlight: Color(hex: "#FFFFFF"),
                    border: Color(hex: "#C48A95"),
                    crackleInk: Color(hex: "#9D606C"),
                    kintsugiGold: Color(hex: "#B8893A"),
                    innerRule: Color(hex: "#AE6472").opacity(0.20)
                )
        case .inscription:
            // 龙泉梅子青 · 习惯追踪（翠润粉青釉）
            return isDark
                ? CeladonTileMaterialSpec(
                    fills: [Color(hex: "#143027"), Color(hex: "#0E221C"), Color(hex: "#081612")],
                    sheen: Color(hex: "#79CAA9"),
                    borderHighlight: Color(hex: "#6BBFA0"),
                    border: Color(hex: "#2E6A56"),
                    crackleInk: Color(hex: "#458A72"),
                    kintsugiGold: Color(hex: "#DFB36B"),
                    innerRule: Color(hex: "#6AC2A5").opacity(0.22)
                )
                : CeladonTileMaterialSpec(
                    fills: [Color(hex: "#EFF8F2"), Color(hex: "#DBEFE2"), Color(hex: "#C6E3D1")],
                    sheen: Color(hex: "#FFFFFF"),
                    borderHighlight: Color(hex: "#FFFFFF"),
                    border: Color(hex: "#7AB399"),
                    crackleInk: Color(hex: "#4E8A70"),
                    kintsugiGold: Color(hex: "#B8893A"),
                    innerRule: Color(hex: "#2C6D5B").opacity(0.20)
                )
        case .tree, .none:
            // 汝窑雨过天青 · 项目推进（御用天青正釉 + 金缮）
            return isDark
                ? CeladonTileMaterialSpec(
                    fills: [Color(hex: "#143035"), Color(hex: "#0D2226"), Color(hex: "#081619")],
                    sheen: Color(hex: "#7EC9C3"),
                    borderHighlight: Color(hex: "#74C0B9"),
                    border: Color(hex: "#2D6166"),
                    crackleInk: Color(hex: "#4A868B"),
                    kintsugiGold: Color(hex: "#DFB36B"),
                    innerRule: Color(hex: "#DFB36B").opacity(0.24)
                )
                : CeladonTileMaterialSpec(
                    fills: [Color(hex: "#ECF6F4"), Color(hex: "#D4EAE5"), Color(hex: "#BEDCD6")],
                    sheen: Color(hex: "#FFFFFF"),
                    borderHighlight: Color(hex: "#FFFFFF"),
                    border: Color(hex: "#72A8A1"),
                    crackleInk: Color(hex: "#467B75"),
                    kintsugiGold: Color(hex: "#B8893A"),
                    innerRule: Color(hex: "#1E5054").opacity(0.22)
                )
        }
    }

    @ViewBuilder
    private func quenyaRealmTileSurface(card: ThemeSurfaceSkin) -> some View {
        let isDark = colorScheme == .dark
        let spec = quenyaTileMaterialSpec(isDark: isDark)
        let cornerRadius = max(card.cornerRadius, 18)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        shapedFaces
            .background {
                if let quenyaMotif {
                    QuenyaHubDecoration(motif: quenyaMotif, tintOverride: spec.border)
                }
            }
            .background {
                ZStack {
                    // Rich 3-stop dimensional leather / illuminated vellum base
                    LinearGradient(
                        colors: spec.fills,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    // Subtle top-leading warm specular sheen for curved tactile depth
                    RadialGradient(
                        colors: [
                            spec.sheen.opacity(isDark ? 0.12 : 0.48),
                            .clear
                        ],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: 210
                    )

                    // Fine calfskin grain (softened so it reads tactile, never rough)
                    if isDark {
                        LeatherGrain()
                            .opacity(0.42)
                    }

                    // Smoothly clipped book-spine shading along the leading edge
                    HStack(spacing: 0) {
                        LinearGradient(
                            colors: [
                                spec.spine.opacity(isDark ? 0.34 : 0.18),
                                spec.spine.opacity(0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 12)
                        Spacer(minLength: 0)
                    }
                }
            }
            .clipShape(shape)
            .overlay {
                // Beveled metallic gilt rim: brighter at top-left catch-light, deeper at bottom-right
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            spec.borderHighlight.opacity(isDark ? 0.78 : 0.85),
                            spec.border.opacity(isDark ? 0.52 : 0.58),
                            spec.borderShadow.opacity(isDark ? 0.36 : 0.42)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
                .allowsHitTesting(false)
            }
            .overlay {
                // Whisper-thin recessed inner gold-leaf tooling line
                RoundedRectangle(cornerRadius: max(0, cornerRadius - 4.5), style: .continuous)
                    .strokeBorder(spec.innerRule, lineWidth: 0.5)
                    .padding(4.5)
                    .allowsHitTesting(false)
            }
            .shadow(
                color: Color.black.opacity(isDark ? 0.44 : 0.08),
                radius: isDark ? 12 : 10,
                x: 0,
                y: 5
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.28 : 0.04),
                radius: 2,
                x: 0,
                y: 1
            )
    }

    private struct QuenyaTileMaterialSpec {
        let fills: [Color]
        let sheen: Color
        let borderHighlight: Color
        let border: Color
        let borderShadow: Color
        let innerRule: Color
        let spine: Color
    }

    private func quenyaTileMaterialSpec(isDark: Bool) -> QuenyaTileMaterialSpec {
        switch quenyaMotif {
        case .inscription:
            // 西境红皮书 · 习惯
            return isDark
                ? QuenyaTileMaterialSpec(
                    fills: [Color(hex: "#4B1E1A"), Color(hex: "#361411"), Color(hex: "#260D0B")],
                    sheen: Color(hex: "#F2C691"),
                    borderHighlight: Color(hex: "#DFB874"),
                    border: Color(hex: "#A88147"),
                    borderShadow: Color(hex: "#5E3824"),
                    innerRule: Color(hex: "#DBB66D").opacity(0.18),
                    spine: Color(hex: "#B5453A")
                )
                : QuenyaTileMaterialSpec(
                    fills: [Color(hex: "#FCF5EE"), Color(hex: "#F7EAE0"), Color(hex: "#F0DDD0")],
                    sheen: Color(hex: "#FFFFFF"),
                    borderHighlight: Color(hex: "#D4A383"),
                    border: Color(hex: "#B57E64"),
                    borderShadow: Color(hex: "#8F5A46"),
                    innerRule: Color(hex: "#8F2F26").opacity(0.14),
                    spine: Color(hex: "#8F2F26")
                )
        case .tree:
            // 洛丝罗瑞恩森绿 · 项目
            return isDark
                ? QuenyaTileMaterialSpec(
                    fills: [Color(hex: "#203A2D"), Color(hex: "#162A20"), Color(hex: "#0F1D16")],
                    sheen: Color(hex: "#C5E2C8"),
                    borderHighlight: Color(hex: "#B9CE9E"),
                    border: Color(hex: "#7E9C72"),
                    borderShadow: Color(hex: "#3A5440"),
                    innerRule: Color(hex: "#A6B88C").opacity(0.18),
                    spine: Color(hex: "#4A805D")
                )
                : QuenyaTileMaterialSpec(
                    fills: [Color(hex: "#F6F8F0"), Color(hex: "#EDF2E4"), Color(hex: "#E1EAD8")],
                    sheen: Color(hex: "#FFFFFF"),
                    borderHighlight: Color(hex: "#A6BF96"),
                    border: Color(hex: "#7A946E"),
                    borderShadow: Color(hex: "#566F4D"),
                    innerRule: Color(hex: "#3E6B4E").opacity(0.14),
                    spine: Color(hex: "#3E6B4E")
                )
        case .rings:
            // 末日锻炉赤铜 · 悬置
            return isDark
                ? QuenyaTileMaterialSpec(
                    fills: [Color(hex: "#462A1B"), Color(hex: "#331D12"), Color(hex: "#24130B")],
                    sheen: Color(hex: "#F5C48E"),
                    borderHighlight: Color(hex: "#E4A86B"),
                    border: Color(hex: "#B87A44"),
                    borderShadow: Color(hex: "#633B20"),
                    innerRule: Color(hex: "#E5B58C").opacity(0.18),
                    spine: Color(hex: "#C76D2C")
                )
                : QuenyaTileMaterialSpec(
                    fills: [Color(hex: "#FDF5EA"), Color(hex: "#F8EAD8"), Color(hex: "#F1DCC5")],
                    sheen: Color(hex: "#FFFFFF"),
                    borderHighlight: Color(hex: "#D6A372"),
                    border: Color(hex: "#BA8052"),
                    borderShadow: Color(hex: "#915E38"),
                    innerRule: Color(hex: "#B55E22").opacity(0.14),
                    spine: Color(hex: "#B55E22")
                )
        case .star, .none:
            // 刚铎玄铁古金 · 灵光/默认
            return isDark
                ? QuenyaTileMaterialSpec(
                    fills: [Color(hex: "#2D2722"), Color(hex: "#211D19"), Color(hex: "#181512")],
                    sheen: Color(hex: "#F0D59E"),
                    borderHighlight: Color(hex: "#E2BE78"),
                    border: Color(hex: "#AD8D53"),
                    borderShadow: Color(hex: "#5B4A32"),
                    innerRule: Color(hex: "#DBB66D").opacity(0.18),
                    spine: Color(hex: "#B8924C")
                )
                : QuenyaTileMaterialSpec(
                    fills: [Color(hex: "#F9F4EA"), Color(hex: "#F2E9D7"), Color(hex: "#E8DAC2")],
                    sheen: Color(hex: "#FFFFFF"),
                    borderHighlight: Color(hex: "#D4BD8E"),
                    border: Color(hex: "#B69D70"),
                    borderShadow: Color(hex: "#8A724B"),
                    innerRule: Color(hex: "#80602E").opacity(0.14),
                    spine: Color(hex: "#80602E")
                )
        }
    }

    @ViewBuilder
    private var shapedFaces: some View {
        if let aspectRatio {
            // Color.clear locks the exact aspect-ratio box so sibling grid tiles
            // never diverge in height due to differing child intrinsic sizes.
            Color.clear
                .aspectRatio(aspectRatio, contentMode: .fit)
                .overlay {
                    faceStack
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
        } else if fillsAvailableHeight {
            faceStack
                .frame(
                    maxWidth: .infinity,
                    minHeight: minHeight,
                    maxHeight: .infinity,
                    alignment: .topLeading
                )
        } else {
            // 拉伸卡用 topLeading 保持原 ProjectEmptyLiveTile 的顶对齐；其余沿用原 Surface 的 .leading。
            faceStack
                .frame(
                    maxWidth: .infinity,
                    minHeight: resolvedMinHeight,
                    alignment: stretches ? .topLeading : .leading
                )
        }
    }

    private var resolvedMinHeight: CGFloat {
        guard stretches else { return minHeight }
        return max(minHeight, naturalHeight)
    }

    @ViewBuilder
    private var faceStack: some View {
        ZStack {
            if let selectedItem {
                content(selectedItem)
                    .id(selectedItem.id)
                    .transition(faceTransition)
            } else {
                emptyContent()
                    .transition(faceTransition)
            }
        }
        .clipped()
    }

    /// 隐藏副本测量当前面的自然高度，保证拉伸 frame 永不小于内容。
    @ViewBuilder
    private var naturalHeightProbe: some View {
        if stretches, let selectedItem {
            content(selectedItem)
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { proxy in
                    Color.clear.preference(
                        key: HubTileNaturalHeightKey.self,
                        value: proxy.size.height
                    )
                })
                .onPreferenceChange(HubTileNaturalHeightKey.self) { newValue in
                    naturalHeight = newValue
                }
                .opacity(0)
                .allowsHitTesting(false)
        }
    }

    @MainActor
    private func normalizeSelection() {
        guard !items.isEmpty else {
            selectedIndex = 0
            rotationQueue = []
            return
        }
        if !items.indices.contains(selectedIndex) {
            selectedIndex = 0
        }
        rotationQueue.removeAll { !items.indices.contains($0) || $0 == selectedIndex }
    }

    private func rotateWhileVisible() async {
        guard isActive, items.count > 1 else { return }
        guard await pause(for: initialDelay) else { return }

        while !Task.isCancelled {
            guard await advanceToRandomItem() else { return }
            guard await pause(for: .seconds(Double.random(in: 6...10))) else { return }
        }
    }

    private func pause(for duration: Duration) async -> Bool {
        do {
            try await Task.sleep(for: duration)
            return !Task.isCancelled
        } catch {
            return false
        }
    }

    @MainActor
    private func advanceToRandomItem() async -> Bool {
        guard items.count > 1 else { return false }

        let currentIndex = items.indices.contains(selectedIndex) ? selectedIndex : 0
        let nextIndex = nextRotationIndex(excluding: currentIndex)

        if reduceMotion {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                selectedIndex = nextIndex
            }
            return true
        }

        withAnimation(.spring(response: 0.46, dampingFraction: 0.90)) {
            selectedIndex = nextIndex
        }
        return true
    }

    @MainActor
    private func nextRotationIndex(excluding currentIndex: Int) -> Int {
        if rotationQueue.isEmpty {
            rotationQueue = items.indices.filter { $0 != currentIndex }.shuffled()
        }

        let nextIndex = rotationQueue.removeFirst()
        return nextIndex
    }
}

/// 上报当前内容面的自然高度，保证拉伸框永不小于内容。
private struct HubTileNaturalHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Background-only engravings: their GeometryReader takes the existing tile
/// bounds, never reserves space, and is excluded from touch and accessibility.
private struct QuenyaHubDecoration: View {
    let motif: QuenyaHubMotif
    var tintOverride: Color? = nil
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let baseInk = tintOverride ?? Color.weekyiiPrimary
        GeometryReader { proxy in
            switch motif {
            case .star:
                QuenyaEightPointStar()
                    .stroke(baseInk.opacity(colorScheme == .dark ? 0.22 : 0.16), lineWidth: 0.85)
                    .frame(width: 24, height: 24)
                    .position(x: proxy.size.width - 22, y: 48)
            case .rings:
                ZStack {
                    Circle().stroke(lineWidth: 0.85)
                    Circle().inset(by: 7).stroke(lineWidth: 0.85)
                }
                .foregroundStyle(baseInk.opacity(colorScheme == .dark ? 0.22 : 0.16))
                .frame(width: 24, height: 24)
                .position(x: proxy.size.width - 22, y: 48)
            case .inscription:
                if proxy.size.width >= 240 {
                    Text("\u{E02E}\u{E046}\u{E022}\u{E046}\u{E010} \u{E024}\u{E02C}\u{E044}\u{E022}\u{E040} \u{E022}\u{E02C}\u{E04C}\u{E011}\u{E046}\u{E010}\u{E051} \u{E02E}\u{E04A}\u{E011}\u{E046}\u{E00C}\u{E044}\u{E02E}\u{E046}\u{E022}\u{E015}\u{E04A}")
                        .font(.custom("AlcarinTengwar-Regular", size: 13))
                        .foregroundStyle(baseInk.opacity(colorScheme == .dark ? 0.22 : 0.16))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(width: 132, alignment: .trailing)
                        .position(x: proxy.size.width - 80, y: 52)
                }
            case .tree:
                Image("QuenyaWhiteTree")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(colorScheme == .dark ? baseInk : baseInk)
                    .opacity(colorScheme == .dark ? 0.14 : 0.12)
                    .frame(width: min(proxy.size.width * 0.18, 56), height: 68)
                    .position(x: proxy.size.width - 35, y: min(proxy.size.height * 0.56, 150))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct CeladonHubDecoration: View {
    let motif: QuenyaHubMotif
    let crackleInk: Color
    let kintsugiGold: Color
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let glyphAlpha = isDark ? 0.16 : 0.13
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            Canvas { context, size in
                // Delicate porcelain ice-crackle facets in lower-right corner
                let ox = size.width
                let oy = size.height
                var crackle = Path()
                crackle.move(to: CGPoint(x: ox - 6, y: oy - 54))
                crackle.addLine(to: CGPoint(x: ox - 28, y: oy - 36))
                crackle.addLine(to: CGPoint(x: ox - 20, y: oy - 8))
                crackle.move(to: CGPoint(x: ox - 28, y: oy - 36))
                crackle.addLine(to: CGPoint(x: ox - 56, y: oy - 24))
                context.stroke(crackle, with: .color(crackleInk.opacity(isDark ? 0.28 : 0.24)), lineWidth: 0.75)

                if motif == .tree {
                    // Ru-ware centerpiece gets a delicate diagonal Kintsugi gold vein
                    var kintsugi = Path()
                    kintsugi.move(to: CGPoint(x: ox - 4, y: oy - 78))
                    kintsugi.addLine(to: CGPoint(x: ox - 32, y: oy - 54))
                    kintsugi.addLine(to: CGPoint(x: ox - 52, y: oy - 62))
                    kintsugi.addLine(to: CGPoint(x: ox - 76, y: oy - 34))
                    context.stroke(
                        kintsugi,
                        with: .color(kintsugiGold.opacity(isDark ? 0.45 : 0.40)),
                        style: StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round)
                    )
                }
            }

            switch motif {
            case .rings:
                CeladonGlyphView(glyph: .jadeBi)
                    .foregroundStyle(crackleInk.opacity(glyphAlpha))
                    .frame(width: 40, height: 40)
                    .position(x: w - 28, y: h - 30)
            case .star:
                CeladonGlyphView(glyph: .kilnSeal)
                    .foregroundStyle(crackleInk.opacity(glyphAlpha))
                    .frame(width: 38, height: 38)
                    .position(x: w - 28, y: h - 30)
            case .inscription:
                CeladonGlyphView(glyph: .celadonMoon)
                    .foregroundStyle(crackleInk.opacity(glyphAlpha))
                    .frame(width: 40, height: 40)
                    .position(x: w - 34, y: h * 0.56)
            case .tree:
                CeladonGlyphView(glyph: .lotusBowl)
                    .foregroundStyle(crackleInk.opacity(glyphAlpha * 1.05))
                    .frame(width: min(w * 0.22, 68), height: min(w * 0.22, 68))
                    .position(x: w - 40, y: min(h * 0.62, 146))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Eight-point star, drawn as linework to match the approved preview.
private struct QuenyaEightPointStar: Shape {
    func path(in rect: CGRect) -> Path {
        let points: [(CGFloat, CGFloat)] = [
            (0.50, 0.04), (0.56, 0.40), (0.82, 0.18), (0.60, 0.44),
            (0.96, 0.50), (0.60, 0.56), (0.82, 0.82), (0.56, 0.60),
            (0.50, 0.96), (0.44, 0.60), (0.18, 0.82), (0.40, 0.56),
            (0.04, 0.50), (0.40, 0.44), (0.18, 0.18), (0.44, 0.40)
        ]
        var path = Path()
        for (index, point) in points.enumerated() {
            let p = CGPoint(x: rect.minX + point.0 * rect.width,
                            y: rect.minY + point.1 * rect.height)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        path.addEllipse(in: CGRect(x: rect.midX - rect.width * 0.1,
                                   y: rect.midY - rect.height * 0.1,
                                   width: rect.width * 0.2, height: rect.height * 0.2))
        return path
    }
}


/// A theme-aware, presentation-only wash for extension surfaces. Theme skins
/// keep their existing material; the default uses semantic colors in both modes.
private struct ExtensionAccentSurface: ViewModifier {
    let tint: Color
    let strength: Double
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.themeSkin) private var skin

    @ViewBuilder
    func body(content: Content) -> some View {
        if let card = skin.card {
            content.themedSurface(
                card,
                tint: card.tintsWithAccent ? (card.hidesAccentBar ? tint : tint.weekPaperDye) : nil,
                tintOpacity: (colorScheme == .dark ? 0.18 : 0.20) * strength
            )
        } else {
            let shape = RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
            content
                .background {
                    shape.fill(Color.backgroundSecondary)
                        .overlay {
                            shape.fill(LinearGradient(
                                colors: [tint.opacity((colorScheme == .dark ? 0.22 : 0.30) * strength),
                                         tint.opacity((colorScheme == .dark ? 0.09 : 0.12) * strength)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                        }
                        .overlay(alignment: .topTrailing) {
                            if strength >= 0.8 {
                                Circle()
                                    .stroke(tint.opacity(colorScheme == .dark ? 0.12 : 0.10), lineWidth: 14)
                                    .frame(width: 92, height: 92)
                                    .offset(x: 24, y: -28)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                        }
                }
                .clipShape(shape)
                .overlay { shape.stroke(tint.opacity(0.16 * strength), lineWidth: 1) }
                .weekSoftShadow(color: Color.black.opacity(0.04), radius: 4, y: 2)
        }
    }
}

extension View {
    func extensionAccentSurface(_ tint: Color, strength: Double = 1) -> some View {
        modifier(ExtensionAccentSurface(tint: tint, strength: strength))
    }
}
