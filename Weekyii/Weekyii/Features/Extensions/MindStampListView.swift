import SwiftUI
import UIKit

enum MindStampBrowseMode: String, CaseIterable, Identifiable {
    case list
    case deck

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: return String(localized: "mindstamp.mode.list", defaultValue: "列表")
        case .deck: return String(localized: "mindstamp.mode.deck", defaultValue: "叠卡")
        }
    }

    var systemImage: String {
        switch self {
        case .list: return "rectangle.grid.1x2"
        case .deck: return "square.stack.3d.up"
        }
    }
}

struct MindStampListView: View {
    let viewModel: MindStampViewModel
    var browseMode: MindStampBrowseMode = .list

    @EnvironmentObject private var settings: UserSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.themeSkin) private var skin
    @Environment(\.themePaletteIdentity) private var paletteIdentity

    @State private var editingItem: MindStampItem?
    @State private var deletingItem: MindStampItem?
    @State private var imagePreviewItem: ImagePreviewItem?

    // Game-card deck state
    @State private var deckIndex: Int = 0
    @State private var deckDragOffset: CGSize = .zero
    @State private var isDraggingCard: Bool = false
    @State private var isTransitioningCard: Bool = false
    @State private var didTriggerThresholdHaptic: Bool = false
    @State private var shuffleSpinDegrees: Double = 0

    private var activeTheme: WeekTheme {
        let _ = paletteIdentity
        return settings.selectedTheme
    }

    var body: some View {
        Group {
            if viewModel.stamps.isEmpty {
                emptyState
            } else {
                switch browseMode {
                case .list:
                    stampList
                case .deck:
                    stampDeck
                }
            }
        }
        .onChange(of: viewModel.stamps.count) { _, newCount in
            if newCount == 0 {
                deckIndex = 0
            } else if deckIndex >= newCount {
                deckIndex = 0
            }
        }
        .sheet(item: $editingItem, onDismiss: {
            viewModel.refresh()
        }) { item in
            MindStampEditorSheet(viewModel: viewModel, editingItem: item)
        }
        .alert(
            String(localized: "mindstamp.delete.title"),
            isPresented: Binding(get: { deletingItem != nil }, set: { if !$0 { deletingItem = nil } })
        ) {
            Button(String(localized: "mindstamp.delete.confirm"), role: .destructive) {
                if let item = deletingItem {
                    viewModel.deleteStamp(item)
                    deletingItem = nil
                }
            }
            Button(String(localized: "action.cancel"), role: .cancel) {
                deletingItem = nil
            }
        } message: {
            Text(String(localized: "mindstamp.delete.message"))
        }
        .fullScreenCover(item: $imagePreviewItem) { item in
            ImageViewerScreen(image: item.image)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        WeekCard {
            VStack(spacing: WeekSpacing.xl) {
                Image(systemName: "bandage.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(Color.weekyiiGradient)

                VStack(spacing: WeekSpacing.sm) {
                    Text(String(localized: "mindstamp.empty.title"))
                        .font(.titleMedium)
                        .foregroundColor(.textPrimary)

                    Text(String(localized: "mindstamp.empty.subtitle"))
                        .font(.bodyMedium)
                        .foregroundColor(.textSecondary)
                        .multilineTextAlignment(.center)
                }

                Text("右上角点 + 新建呆胶布")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.textTertiary)
                    .padding(.horizontal, WeekSpacing.md)
                    .padding(.vertical, WeekSpacing.xs)
                    .background(Color.backgroundTertiary)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("mindstampEmptyCreateHint")
            }
            .frame(maxWidth: .infinity)
            .weekPaddingVertical(WeekSpacing.xl)
        }
    }

    // MARK: - 1. List Mode (VIP Theme-Aware)

    private var stampList: some View {
        VStack(spacing: WeekSpacing.md) {
            ForEach(Array(viewModel.stamps.enumerated()), id: \.element.id) { index, stamp in
                listStampCard(stamp, index: index)
            }
        }
    }

    private func listStampCard(_ stamp: MindStampItem, index: Int) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            vipListTopAccessory(index: index, hasImage: stamp.imageBlob != nil)

            HStack(alignment: .center, spacing: WeekSpacing.md) {
                if let blob = stamp.imageBlob {
                    Button {
                        openImagePreview(blob)
                    } label: {
                        themedPhotoThumbnail(data: blob, size: 84)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("预览呆胶布图片")
                    .accessibilityIdentifier("mindstampImagePreviewButton_\(index)")
                }

                Button {
                    editingItem = stamp
                } label: {
                    VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                        if stamp.imageBlob == nil && showsClassicQuoteMark {
                            themedQuoteMark(size: 16)
                        }
                        Text(stamp.text.isEmpty ? "仅图片记录" : stamp.text)
                            .font(cardQuoteFont(isDeck: false))
                            .foregroundStyle(stamp.text.isEmpty ? Color.textSecondary : cardPrimaryInk)
                            .lineSpacing(4)
                            .multilineTextAlignment(.leading)
                            .lineLimit(4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("mindstampItemCard_\(index)")
            }

            cardFooter(stamp: stamp, index: index, isDeck: false)
        }
        .padding(.leading, activeTheme == .paper ? WeekSpacing.lg + 6 : WeekSpacing.base)
        .padding(.trailing, WeekSpacing.base)
        .padding(.top, WeekSpacing.base)
        .padding(.bottom, WeekSpacing.md)
        .modifier(MindStampThemedCardSurface(
            theme: activeTheme,
            isDeck: false,
            isLifted: false,
            hasImage: stamp.imageBlob != nil,
            dragWidth: 0
        ))
    }

    // MARK: - 2. Game-Card Deck Mode (叠卡翻阅)

    private var stampDeck: some View {
        let stamps = viewModel.stamps
        let count = stamps.count
        let safeIndex = count > 0 ? ((deckIndex % count) + count) % count : 0
        let visibleDepth = min(count, 3)
        let dragProgress = min(abs(deckDragOffset.width) / 110.0, 1.0)

        return VStack(spacing: WeekSpacing.lg) {
            ZStack {
                ForEach((0..<visibleDepth).reversed(), id: \.self) { layer in
                    let itemIndex = (safeIndex + layer) % count
                    let stamp = stamps[itemIndex]
                    let isTop = layer == 0

                    // Under-deck cards rise, scale up, and straighten live as the top card is pulled away.
                    let restScale: CGFloat = layer == 0 ? 1.0 : (layer == 1 ? 0.93 : 0.86)
                    let activeScale: CGFloat = layer == 0
                        ? (isDraggingCard ? 1.035 : 1.0)
                        : restScale + (layer == 1 ? 0.07 : 0.06) * dragProgress

                    let restOffsetY: CGFloat = layer == 0 ? 0 : (layer == 1 ? 16 : 30)
                    let activeOffsetY: CGFloat = layer == 0
                        ? deckDragOffset.height * 0.28
                        : restOffsetY - (layer == 1 ? 16 : 14) * dragProgress

                    let restOffsetX: CGFloat = layer == 0 ? 0 : (layer == 1 ? 8 : -9)
                    let activeOffsetX: CGFloat = layer == 0
                        ? deckDragOffset.width
                        : restOffsetX * (1.0 - dragProgress)

                    let restRotationZ: Double = layer == 0 ? 0 : (layer == 1 ? 2.6 : -3.2)
                    let activeRotationZ: Double = layer == 0
                        ? Double(deckDragOffset.width / 15.0)
                        : restRotationZ * Double(1.0 - dragProgress)

                    let tiltY: Double = isTop
                        ? max(-18, min(18, Double(deckDragOffset.width / 14.0))) + shuffleSpinDegrees
                        : 0
                    let tiltX: Double = isTop
                        ? max(-10, min(10, Double(-deckDragOffset.height / 22.0)))
                        : 0

                    let cardOpacity: Double = layer == 0
                        ? 1.0
                        : (layer == 1 ? 0.86 + 0.14 * Double(dragProgress) : 0.64 + 0.20 * Double(dragProgress))

                    deckCard(stamp: stamp, index: itemIndex, total: count, isTop: isTop)
                        .overlay {
                            if isTop && abs(deckDragOffset.width) > 22 {
                                dragDirectionOverlay(dragWidth: deckDragOffset.width)
                            }
                        }
                        .scaleEffect(activeScale)
                        .rotation3DEffect(.degrees(tiltY), axis: (x: 0, y: 1, z: 0), perspective: 0.48)
                        .rotation3DEffect(.degrees(tiltX), axis: (x: 1, y: 0, z: 0), perspective: 0.48)
                        .rotationEffect(.degrees(activeRotationZ))
                        .offset(x: activeOffsetX, y: activeOffsetY)
                        .opacity(cardOpacity)
                        .allowsHitTesting(isTop)
                        .highPriorityGesture(isTop && count > 1 ? deckDragGesture(count: count) : nil)
                        .zIndex(Double(visibleDepth - layer))
                }
            }
            .frame(height: 430)
            .padding(.top, activeTheme == .cat ? WeekSpacing.lg : WeekSpacing.sm)
            .padding(.bottom, WeekSpacing.md)

            deckControls(current: safeIndex, total: count)
        }
        .padding(.horizontal, WeekSpacing.xs)
    }

    private func deckCard(stamp: MindStampItem, index: Int, total: Int, isTop: Bool) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            vipDeckHeader(index: index, total: total)

            if let blob = stamp.imageBlob {
                Button {
                    openImagePreview(blob)
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        AttachmentThumbnail(data: blob)
                            .frame(maxWidth: .infinity)
                            .frame(height: 200)
                            .clipShape(RoundedRectangle(cornerRadius: photoInnerRadius, style: .continuous))
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(6)
                            .background(Color.black.opacity(0.45), in: Circle())
                            .padding(8)
                    }
                    .padding(6)
                    .background(
                        photoFrameFill,
                        in: RoundedRectangle(cornerRadius: photoOuterRadius, style: .continuous)
                    )
                    .overlay {
                        if let photoBorder = photoFrameBorder {
                            RoundedRectangle(cornerRadius: photoOuterRadius, style: .continuous)
                                .strokeBorder(photoBorder, lineWidth: activeTheme == .brutal ? 2 : 1)
                        }
                    }
                    .weekSoftShadow(color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.09), radius: 8, y: 3)
                }
                .buttonStyle(.plain)

                // Deck mode: card body is strictly non-editing so dragging never triggers editor!
                Text(stamp.text.isEmpty ? "仅图片记录" : stamp.text)
                    .font(cardQuoteFont(isDeck: true))
                    .foregroundStyle(stamp.text.isEmpty ? Color.textSecondary : cardPrimaryInk)
                    .lineSpacing(5)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: WeekSpacing.md) {
                    if showsClassicQuoteMark {
                        themedQuoteMark(size: 28)
                    }

                    Spacer(minLength: 0)

                    Text(stamp.text)
                        .font(cardQuoteFont(isDeck: true))
                        .foregroundStyle(cardPrimaryInk)
                        .lineSpacing(7)
                        .multilineTextAlignment(.leading)
                        .lineLimit(7)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }

            cardFooter(stamp: stamp, index: index, isDeck: true)
        }
        .padding(.leading, activeTheme == .paper ? WeekSpacing.lg + 8 : WeekSpacing.lg)
        .padding(.trailing, WeekSpacing.lg)
        .padding(.vertical, WeekSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .modifier(MindStampThemedCardSurface(
            theme: activeTheme,
            isDeck: true,
            isLifted: isTop && isDraggingCard,
            hasImage: stamp.imageBlob != nil,
            dragWidth: isTop ? deckDragOffset.width : 0
        ))
    }

    @ViewBuilder
    private func dragDirectionOverlay(dragWidth: CGFloat) -> some View {
        let strength = min(abs(dragWidth) / 110.0, 1.0)
        let isRight = dragWidth > 0
        let label = isRight
            ? String(localized: "mindstamp.deck.prev", defaultValue: "上一张")
            : String(localized: "mindstamp.deck.next", defaultValue: "下一张")
        let icon = isRight ? "arrow.uturn.left" : "arrow.right"

        VStack {
            HStack {
                if !isRight { Spacer() }
                HStack(spacing: 4) {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .bold))
                    Text(label)
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(themeAccentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Color.backgroundSecondary.opacity(0.92),
                    in: RoundedRectangle(cornerRadius: activeTheme == .terminal || activeTheme == .brutal ? 2 : 99, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: activeTheme == .terminal || activeTheme == .brutal ? 2 : 99, style: .continuous)
                        .strokeBorder(themeAccentColor.opacity(0.65), lineWidth: 1.2)
                }
                .opacity(Double(strength))
                .scaleEffect(0.88 + 0.12 * strength)
                if isRight { Spacer() }
            }
            .padding(14)
            Spacer()
        }
        .allowsHitTesting(false)
    }

    private func deckDragGesture(count: Int) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard !isTransitioningCard else { return }
                if !isDraggingCard {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                        isDraggingCard = true
                    }
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                }
                deckDragOffset = value.translation

                let crossedThreshold = abs(value.translation.width) >= 78
                if crossedThreshold && !didTriggerThresholdHaptic {
                    didTriggerThresholdHaptic = true
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                } else if !crossedThreshold && didTriggerThresholdHaptic {
                    didTriggerThresholdHaptic = false
                }
            }
            .onEnded { value in
                guard !isTransitioningCard else { return }
                didTriggerThresholdHaptic = false
                let threshold: CGFloat = 78
                if abs(value.translation.width) > threshold || abs(value.predictedEndTranslation.width) > 150 {
                    let direction: CGFloat = value.translation.width < 0 ? -1 : 1
                    flingDeckCard(direction: direction, verticalThrow: value.translation.height * 0.45, count: count)
                } else {
                    withAnimation(.spring(response: 0.40, dampingFraction: 0.68)) {
                        isDraggingCard = false
                        deckDragOffset = .zero
                    }
                }
            }
    }

    private func flingDeckCard(direction: CGFloat, verticalThrow: CGFloat = -28, count: Int) {
        guard count > 1, !isTransitioningCard else { return }
        isTransitioningCard = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        withAnimation(.timingCurve(0.22, 0.85, 0.36, 1.0, duration: 0.24)) {
            deckDragOffset = CGSize(width: direction * 520, height: verticalThrow)
            isDraggingCard = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.21) {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                deckIndex = direction < 0
                    ? (deckIndex + 1) % count
                    : (deckIndex - 1 + count) % count
                deckDragOffset = .zero
                isDraggingCard = false
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            isTransitioningCard = false
        }
    }

    private func shuffleDrawCard(current: Int, total: Int) {
        guard total > 1, !isTransitioningCard else { return }
        let candidates = (0..<total).filter { $0 != current }
        guard let target = candidates.randomElement() else { return }

        isTransitioningCard = true
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()

        // 3D card flip burst!
        withAnimation(.easeIn(duration: 0.16)) {
            shuffleSpinDegrees = 90
            isDraggingCard = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            deckIndex = target
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                shuffleSpinDegrees = -90
            }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.spring(response: 0.38, dampingFraction: 0.70)) {
                shuffleSpinDegrees = 0
                isDraggingCard = false
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
                isTransitioningCard = false
            }
        }
    }

    private func deckControls(current: Int, total: Int) -> some View {
        let controlRadius: CGFloat = activeTheme == .terminal ? 0 : (activeTheme == .brutal ? 4 : 99)
        return HStack(spacing: WeekSpacing.md) {
            Button {
                flingDeckCard(direction: 1, count: total)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(total > 1 ? Color.textPrimary : Color.textTertiary.opacity(0.4))
                    .frame(width: 42, height: 42)
                    .background(Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: controlRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: controlRadius, style: .continuous)
                            .strokeBorder(deckControlBorder, lineWidth: activeTheme == .brutal ? 2 : 1)
                    }
            }
            .buttonStyle(.plain)
            .disabled(total <= 1 || isTransitioningCard)

            HStack(spacing: WeekSpacing.sm) {
                Text("\(current + 1) / \(total)")
                    .font(.system(size: 13, weight: .semibold, design: activeTheme == .terminal ? .monospaced : .default))
                    .foregroundStyle(Color.textSecondary)
                    .monospacedDigit()

                if total > 1 {
                    Circle()
                        .fill(Color.textTertiary.opacity(0.4))
                        .frame(width: 3, height: 3)

                    Button {
                        shuffleDrawCard(current: current, total: total)
                    } label: {
                        Label(
                            activeTheme == .terminal
                                ? "[SHUFFLE]"
                                : String(localized: "mindstamp.deck.shuffle", defaultValue: "随手抽一张"),
                            systemImage: "sparkles"
                        )
                        .font(.system(size: 13, weight: .semibold, design: activeTheme == .terminal ? .monospaced : .default))
                        .foregroundStyle(themeAccentColor)
                    }
                    .buttonStyle(.plain)
                    .disabled(isTransitioningCard)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: controlRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: controlRadius, style: .continuous)
                    .strokeBorder(deckControlBorder, lineWidth: activeTheme == .brutal ? 2 : 1)
            }

            Button {
                flingDeckCard(direction: -1, count: total)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(total > 1 ? Color.textPrimary : Color.textTertiary.opacity(0.4))
                    .frame(width: 42, height: 42)
                    .background(Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: controlRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: controlRadius, style: .continuous)
                            .strokeBorder(deckControlBorder, lineWidth: activeTheme == .brutal ? 2 : 1)
                    }
            }
            .buttonStyle(.plain)
            .disabled(total <= 1 || isTransitioningCard)
        }
    }

    // MARK: - VIP Theme Card Accessories & Typography

    private var themeAccentColor: Color {
        switch activeTheme {
        case .quenya:
            return Color.dynamic(lightHex: "#80602E", darkHex: "#DBB66D")
        case .astrolabe:
            return Color.dynamic(lightHex: "#1B3B6F", darkHex: "#E5B968")
        case .cat:
            return Color.dynamic(lightHex: "#D46A32", darkHex: "#F29A5E")
        case .brutal:
            return Color.dynamic(lightHex: "#111111", darkHex: "#FFD43B")
        case .neon:
            return Color.dynamic(lightHex: "#0091A8", darkHex: "#00F0FF")
        case .paper:
            return Color.dynamic(lightHex: "#B23A2E", darkHex: "#E0705F")
        case .terminal:
            return Color.dynamic(lightHex: "#1B7F3B", darkHex: "#33FF66")
        default:
            return Color.accentPink
        }
    }

    private var cardPrimaryInk: Color {
        switch activeTheme {
        case .terminal:
            return Color.dynamic(lightHex: "#0F1A12", darkHex: "#D6FFE1")
        case .neon:
            return Color.dynamic(lightHex: "#0A1A20", darkHex: "#E8FDFF")
        default:
            return Color.textPrimary
        }
    }

    private var deckControlBorder: Color {
        switch activeTheme {
        case .brutal:
            return Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2")
        case .terminal:
            return Color.dynamic(lightHex: "#1B7F3B", darkHex: "#33FF66").opacity(0.75)
        case .neon:
            return Color.dynamic(lightHex: "#0091A8", darkHex: "#00F0FF").opacity(0.55)
        default:
            return themeAccentColor.opacity(0.24)
        }
    }

    private var showsClassicQuoteMark: Bool {
        switch activeTheme {
        case .terminal, .brutal, .neon:
            return false
        default:
            return true
        }
    }

    private var photoInnerRadius: CGFloat {
        switch activeTheme {
        case .terminal: return 0
        case .brutal, .paper: return 2
        case .cat: return 14
        default: return 8
        }
    }

    private var photoOuterRadius: CGFloat {
        switch activeTheme {
        case .terminal: return 0
        case .brutal, .paper: return 3
        case .cat: return 18
        default: return 12
        }
    }

    private var photoFrameFill: Color {
        switch activeTheme {
        case .terminal:
            return Color.dynamic(lightHex: "#E6EFE7", darkHex: "#081C11")
        case .neon:
            return Color.dynamic(lightHex: "#E8F6F9", darkHex: "#131C33")
        case .quenya:
            return Color.dynamic(lightHex: "#EFE6D4", darkHex: "#332820")
        case .astrolabe:
            return Color.dynamic(lightHex: "#EEF3FA", darkHex: "#16233D")
        case .celadon:
            return Color.dynamic(lightHex: "#E5F1ED", darkHex: "#15292D")
        case .brutal:
            return Color.dynamic(lightHex: "#FFD43B", darkHex: "#222222")
        default:
            return colorScheme == .dark ? Color.backgroundSecondary : Color.white
        }
    }

    private var photoFrameBorder: Color? {
        switch activeTheme {
        case .brutal: return Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2")
        case .terminal: return Color.dynamic(lightHex: "#1B7F3B", darkHex: "#33FF66")
        case .neon: return Color.dynamic(lightHex: "#0091A8", darkHex: "#00F0FF").opacity(0.7)
        case .quenya: return Color.dynamic(lightHex: "#A78346", darkHex: "#9D7944").opacity(0.75)
        case .astrolabe: return Color.dynamic(lightHex: "#B57D28", darkHex: "#D8A956").opacity(0.65)
        case .celadon: return Color.dynamic(lightHex: "#B8893A", darkHex: "#DFB36B").opacity(0.65)
        default: return nil
        }
    }

    private func cardQuoteFont(isDeck: Bool) -> Font {
        let size: CGFloat = isDeck ? 22 : 17
        switch activeTheme {
        case .terminal:
            return .system(size: isDeck ? 19 : 15, weight: .medium, design: .monospaced)
        case .brutal:
            return .system(size: isDeck ? 23 : 18, weight: .black, design: .default)
        case .neon:
            return .system(size: isDeck ? 21 : 17, weight: .semibold, design: .default)
        case .cat:
            return .system(size: isDeck ? 21 : 17, weight: .semibold, design: .rounded)
        case .paper:
            return .system(size: isDeck ? 22 : 17, weight: .regular, design: .serif)
        case .quenya, .astrolabe, .celadon:
            return .system(size: isDeck ? 22 : 17, weight: .medium, design: .serif)
        default:
            return .system(size: size, weight: .medium, design: skin.typography.titleDesign)
        }
    }

    @ViewBuilder
    private func themedQuoteMark(size: CGFloat) -> some View {
        switch activeTheme {
        case .cat:
            CatGlyphView(glyph: .paw)
                .foregroundStyle(themeAccentColor.opacity(0.65))
                .frame(width: size + 2, height: size + 2)
                .accessibilityHidden(true)
        case .astrolabe:
            AstrolabeGlyphView(glyph: .northStar)
                .foregroundStyle(Color.dynamic(lightHex: "#B57D28", darkHex: "#E5B968").opacity(0.78))
                .frame(width: size + 2, height: size + 2)
                .accessibilityHidden(true)
        case .celadon:
            CeladonGlyphView(glyph: .lotusBowl)
                .foregroundStyle(Color.dynamic(lightHex: "#1E5054", darkHex: "#DFB36B").opacity(0.80))
                .frame(width: size + 3, height: size + 3)
                .accessibilityHidden(true)
        case .quenya:
            HStack(spacing: 6) {
                Image(systemName: "quote.opening")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(themeAccentColor.opacity(0.75))
                Text("\u{E02E}\u{E046}\u{E022}\u{E046}\u{E010}")
                    .font(.custom("AlcarinTengwar-Regular", size: size * 0.72))
                    .foregroundStyle(themeAccentColor.opacity(0.45))
            }
            .accessibilityHidden(true)
        default:
            Image(systemName: "quote.opening")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(themeAccentColor.opacity(0.55))
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func vipListTopAccessory(index: Int, hasImage: Bool) -> some View {
        let num = String(format: "%02d", index + 1)
        switch activeTheme {
        case .terminal:
            HStack(spacing: 6) {
                Text("> mindstamp --id \(num)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(themeAccentColor)
                Rectangle()
                    .fill(themeAccentColor)
                    .frame(width: 6, height: 11)
                Spacer()
            }
        case .brutal:
            HStack {
                Text("STAMP // \(num)")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(Color.dynamic(lightHex: "#FFD43B", darkHex: "#111111"))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.dynamic(lightHex: "#111111", darkHex: "#FFD43B"))
                Spacer()
            }
        case .neon:
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(hex: "#FF4DA6"))
                    .frame(width: 6, height: 6)
                    .shadow(color: Color(hex: "#FF4DA6"), radius: 4)
                Text("MEM.\(num)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(themeAccentColor)
                Spacer()
            }
        case .paper:
            HStack {
                Text("No. \(num)")
                    .font(.system(size: 11, weight: .medium, design: .serif).italic())
                    .foregroundStyle(themeAccentColor.opacity(0.85))
                Spacer()
            }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func vipDeckHeader(index: Int, total: Int) -> some View {
        let num = String(format: "%02d", index + 1)
        let tot = String(format: "%02d", total)
        switch activeTheme {
        case .quenya:
            HStack {
                Text("CHRONICLE · \(num)")
                    .font(.custom("Cinzel", size: 11))
                    .tracking(1.6)
                    .foregroundStyle(themeAccentColor)
                Spacer()
                Text("\u{E02E}\u{E046}\u{E022}\u{E046}\u{E010} \u{E024}\u{E02C}\u{E044}")
                    .font(.custom("AlcarinTengwar-Regular", size: 13))
                    .foregroundStyle(themeAccentColor.opacity(0.55))
            }
        case .cat:
            HStack(spacing: 6) {
                CatGlyphView(glyph: .face)
                    .foregroundStyle(themeAccentColor)
                    .frame(width: 16, height: 16)
                Text("呆胶布 · \(index + 1)/\(total)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(themeAccentColor)
                Spacer()
            }
        case .brutal:
            HStack {
                Text("CARD #\(num)")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(Color.dynamic(lightHex: "#FFD43B", darkHex: "#111111"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.dynamic(lightHex: "#111111", darkHex: "#FFD43B"))
                Spacer()
                Text("\(num)/\(tot)")
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundStyle(Color.textPrimary)
            }
        case .neon:
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(hex: "#FF4DA6"))
                    .frame(width: 7, height: 7)
                    .shadow(color: Color(hex: "#FF4DA6"), radius: 5)
                Text("MEMORY_NODE // \(num)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(themeAccentColor)
                Spacer()
                Text("\(num)/\(tot)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color(hex: "#FF85C2"))
            }
        case .paper:
            HStack {
                Text("Excerpt No. \(num)")
                    .font(.system(size: 12, weight: .medium, design: .serif).italic())
                    .foregroundStyle(themeAccentColor)
                Spacer()
                Text("\(index + 1) / \(total)")
                    .font(.system(size: 11, design: .serif).italic())
                    .foregroundStyle(Color.textTertiary)
            }
        case .terminal:
            HStack(spacing: 6) {
                Text("> cat /mindstamps/\(num).log")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(themeAccentColor)
                Rectangle()
                    .fill(themeAccentColor)
                    .frame(width: 7, height: 12)
                Spacer()
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Shared Subviews

    private func themedPhotoThumbnail(data: Data, size: CGFloat) -> some View {
        VStack(spacing: 0) {
            AttachmentThumbnail(data: data)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: photoInnerRadius, style: .continuous))
        }
        .padding(.top, 5)
        .padding(.horizontal, 5)
        .padding(.bottom, activeTheme == .terminal || activeTheme == .brutal ? 5 : 12)
        .background(
            photoFrameFill,
            in: RoundedRectangle(cornerRadius: photoOuterRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: photoOuterRadius, style: .continuous)
                .strokeBorder(
                    photoFrameBorder ?? Color.textPrimary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                    lineWidth: activeTheme == .brutal ? 2 : 0.75
                )
        }
        .weekSoftShadow(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.09), radius: 6, y: 2)
    }

    @ViewBuilder
    private func cardDivider() -> some View {
        switch activeTheme {
        case .cat:
            HStack(spacing: 5) {
                ForEach(0..<14, id: \.self) { _ in
                    Circle()
                        .fill(themeAccentColor.opacity(0.28))
                        .frame(width: 3, height: 3)
                }
                Spacer(minLength: 4)
                CatGlyphView(glyph: .paw)
                    .foregroundStyle(themeAccentColor.opacity(0.45))
                    .frame(width: 11, height: 11)
            }
        case .quenya:
            HStack(spacing: 6) {
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [themeAccentColor.opacity(0.45), themeAccentColor.opacity(0.08)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 0.75)
                Rectangle()
                    .fill(themeAccentColor.opacity(0.65))
                    .frame(width: 5, height: 5)
                    .rotationEffect(.degrees(45))
            }
        case .brutal:
            Rectangle()
                .fill(Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2"))
                .frame(height: 2)
        case .terminal:
            Rectangle()
                .fill(themeAccentColor.opacity(0.45))
                .frame(height: 1)
        case .neon:
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#FF4DA6").opacity(0.55), Color(hex: "#00F0FF").opacity(0.55)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 1)
        default:
            Rectangle()
                .fill(themeAccentColor.opacity(colorScheme == .dark ? 0.18 : 0.14))
                .frame(height: 0.75)
        }
    }

    private func cardFooter(stamp: MindStampItem, index: Int, isDeck: Bool) -> some View {
        VStack(spacing: 10) {
            cardDivider()

            HStack(spacing: WeekSpacing.sm) {
                Text(stamp.createdAt, format: .dateTime.month().day().hour().minute())
                    .font(.system(size: 12, weight: .regular, design: activeTheme == .terminal ? .monospaced : (activeTheme == .paper ? .serif : .default)))
                    .foregroundStyle(Color.textTertiary)
                    .monospacedDigit()
                    .accessibilityIdentifier("mindstampItemMeta_\(index)")

                Spacer(minLength: 0)

                if activeTheme == .terminal {
                    Button {
                        editingItem = stamp
                    } label: {
                        Text("[\(String(localized: "action.edit", defaultValue: "编辑"))]")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(themeAccentColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mindstampEditButton_\(index)")

                    Button {
                        deletingItem = stamp
                    } label: {
                        Text("[\(String(localized: "action.delete", defaultValue: "删除"))]")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color.taskDDL)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mindstampDeleteButton_\(index)")
                } else if activeTheme == .brutal {
                    Button {
                        editingItem = stamp
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.textPrimary)
                            .frame(width: 30, height: 28)
                            .background(Color.backgroundPrimary)
                            .overlay(Rectangle().strokeBorder(Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2"), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "action.edit", defaultValue: "编辑"))
                    .accessibilityIdentifier("mindstampEditButton_\(index)")

                    Button {
                        deletingItem = stamp
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.taskDDL)
                            .frame(width: 30, height: 28)
                            .background(Color.backgroundPrimary)
                            .overlay(Rectangle().strokeBorder(Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2"), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "action.delete", defaultValue: "删除"))
                    .accessibilityIdentifier("mindstampDeleteButton_\(index)")
                } else {
                    Button {
                        editingItem = stamp
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "pencil")
                                .font(.system(size: 13, weight: .medium))
                            if isDeck {
                                Text(String(localized: "action.edit", defaultValue: "编辑"))
                                    .font(.caption.weight(.medium))
                            }
                        }
                        .foregroundStyle(Color.textSecondary.opacity(0.9))
                        .padding(.horizontal, isDeck ? 10 : 6)
                        .padding(.vertical, 5)
                        .background {
                            if isDeck {
                                Capsule()
                                    .fill(themeAccentColor.opacity(colorScheme == .dark ? 0.18 : 0.12))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "action.edit", defaultValue: "编辑"))
                    .accessibilityIdentifier("mindstampEditButton_\(index)")

                    Button {
                        deletingItem = stamp
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(Color.taskDDL.opacity(0.78))
                            .frame(width: 30, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "action.delete", defaultValue: "删除"))
                    .accessibilityIdentifier("mindstampDeleteButton_\(index)")
                }
            }
        }
    }

    // 看大图时才在后台解码原图
    private func openImagePreview(_ data: Data) {
        Task {
            if let image = await ImageDataDecoder.fullImage(from: data) {
                imagePreviewItem = ImagePreviewItem(image: image)
            }
        }
    }
}

// MARK: - VIP Theme-Specific Card Surface + Dynamic Foil Sheen

private struct MindStampThemedCardSurface: ViewModifier {
    let theme: WeekTheme
    let isDeck: Bool
    let isLifted: Bool
    let hasImage: Bool
    let dragWidth: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        switch theme {
        case .quenya:
            quenyaSurface(content)
        case .astrolabe:
            astrolabeSurface(content)
        case .cat:
            catSurface(content)
        case .brutal:
            brutalSurface(content)
        case .neon:
            neonSurface(content)
        case .paper:
            paperSurface(content)
        case .terminal:
            terminalSurface(content)
        default:
            classicSurface(content)
        }
    }

    // 1. Quenya: Parchment + double antique-gold filigree frame + White Tree watermark + gold foil sheen
    private func quenyaSurface(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let gold = Color.dynamic(lightHex: "#A78346", darkHex: "#DBB66D")
        let fill = Color.dynamic(lightHex: "#F7F1E5", darkHex: "#29201A")
        return content
            .background {
                ZStack {
                    shape.fill(fill)
                    if isDeck {
                        Image("QuenyaWhiteTree")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(colorScheme == .dark ? Color.white : gold)
                            .opacity(0.06)
                            .frame(width: 110, height: 130)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                            .padding(18)
                    }
                }
            }
            .overlay { foilSheen(color: gold, cornerRadius: 16) }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(gold.opacity(0.65), lineWidth: 1.2)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(gold.opacity(0.28), lineWidth: 0.6)
                    .padding(5)
                    .allowsHitTesting(false)
            }
            .shadow(
                color: Color.black.opacity(isLifted ? 0.34 : (colorScheme == .dark ? 0.30 : 0.10)),
                radius: isLifted ? 22 : 10,
                y: isLifted ? 14 : 5
            )
    }

    // 2. Cat: Cozy cushion card + peeking ginger ears on Deck + warm shadow
    private func catSurface(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let ginger = Color.dynamic(lightHex: "#D46A32", darkHex: "#F29A5E")
        let fill = Color.dynamic(lightHex: "#FFFDF9", darkHex: "#30251F")
        let border = Color.dynamic(lightHex: "#E9D8C9", darkHex: "#8E6D56")
        return content
            .background {
                shape.fill(fill)
                    .overlay {
                        shape.fill(ginger.opacity(colorScheme == .dark ? 0.10 : 0.07))
                    }
            }
            .overlay { foilSheen(color: .white, cornerRadius: 24) }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(border, lineWidth: 1)
            }
            .background(alignment: .topTrailing) {
                if isDeck {
                    MindStampCatEars(
                        fur: Color.dynamic(lightHex: "#F2A26A", darkHex: "#A97655"),
                        innerEar: Color.dynamic(lightHex: "#F7B8A6", darkHex: "#D7977D")
                    )
                    .offset(x: -24, y: -16)
                    .allowsHitTesting(false)
                }
            }
            .shadow(
                color: Color.dynamic(lightHex: "#7A4A2A", darkHex: "#000000").opacity(isLifted ? 0.28 : 0.14),
                radius: isLifted ? 20 : 12,
                y: isLifted ? 12 : 6
            )
    }

    // 3. Brutal: Heavy ink border + solid hard offset shadow that expands when lifted!
    private func brutalSurface(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        let ink = Color.dynamic(lightHex: "#111111", darkHex: "#F2F2F2")
        let hardShadow = Color.dynamic(lightHex: "#111111", darkHex: "#2B50FF")
        let fill = isDeck
            ? Color.dynamic(lightHex: "#FFFDF5", darkHex: "#181818")
            : Color.backgroundSecondary
        let offset: CGFloat = isLifted ? 10 : (isDeck ? 6 : 4)
        return content
            .background(fill, in: shape)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(ink, lineWidth: 2.5)
            }
            .shadow(color: hardShadow, radius: 0, x: offset, y: offset)
    }

    // 4. Neon: Dark cyber panel + magenta-cyan gradient border + HUD corner brackets + holo foil sheen
    private func neonSurface(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let fill = Color.dynamic(lightHex: "#F4FBFD", darkHex: "#0E1426")
        let cyan = Color(hex: "#00F0FF")
        let magenta = Color(hex: "#FF4DA6")
        return content
            .background(fill, in: shape)
            .overlay {
                CornerBracketsShape(inset: 9, arm: 14, radius: 3)
                    .stroke(cyan.opacity(colorScheme == .dark ? 0.55 : 0.45), lineWidth: 1.2)
                    .allowsHitTesting(false)
            }
            .overlay { foilSheen(color: cyan, secondary: magenta, cornerRadius: 14) }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [magenta, cyan],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
            }
            .shadow(
                color: cyan.opacity(isLifted ? 0.42 : (colorScheme == .dark ? 0.24 : 0.14)),
                radius: isLifted ? 22 : 12,
                y: isLifted ? 8 : 0
            )
    }

    // 5. Paper: Notebook ruled lines + vermilion left margin rule + stacked-page bottom edge
    private func paperSurface(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
        let rule = Color.dynamic(lightHex: "#D6C9B4", darkHex: "#4A453D")
        let red = Color.dynamic(lightHex: "#B23A2E", darkHex: "#E0705F")
        let stack = Color.dynamic(lightHex: "#E9DFCC", darkHex: "#3A352C")
        return content
            .background {
                ZStack(alignment: .leading) {
                    shape.fill(Color.backgroundSecondary)
                    // Faint horizontal stationery lines
                    GeometryReader { proxy in
                        Path { path in
                            var y: CGFloat = 34
                            while y < proxy.size.height - 20 {
                                path.move(to: CGPoint(x: 0, y: y))
                                path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                                y += 28
                            }
                        }
                        .stroke(rule.opacity(0.28), lineWidth: 0.5)
                    }
                    // Signature vermilion margin rule
                    Rectangle()
                        .fill(red.opacity(0.55))
                        .frame(width: 1.2)
                        .padding(.leading, 18)
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(rule, lineWidth: 0.75)
            }
            .background(alignment: .bottom) {
                Rectangle()
                    .fill(stack)
                    .frame(height: 3)
                    .padding(.horizontal, 4)
                    .offset(y: 3)
            }
            .shadow(
                color: Color.black.opacity(isLifted ? 0.20 : 0.06),
                radius: isLifted ? 16 : 6,
                y: isLifted ? 10 : 3
            )
    }

    // 6. Terminal: Sharp 0pt phosphor green frame + scanline wash
    private func terminalSurface(_ content: Content) -> some View {
        let green = Color.dynamic(lightHex: "#1B7F3B", darkHex: "#33FF66")
        let fill = Color.dynamic(lightHex: "#F2F5F2", darkHex: "#05100A")
        return content
            .background(fill)
            .overlay { foilSheen(color: green, cornerRadius: 0) }
            .overlay {
                Rectangle().strokeBorder(green.opacity(colorScheme == .dark ? 0.85 : 0.65), lineWidth: 1.2)
            }
            .shadow(
                color: green.opacity(isLifted ? 0.30 : (colorScheme == .dark ? 0.16 : 0.05)),
                radius: isLifted ? 18 : 8,
                y: 0
            )
    }

    // 6b. Astrolabe: Ivory planisphere / deep lapis card + brass degree ring watermark + starlight brass sheen
    private func astrolabeSurface(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let fill = Color.dynamic(lightHex: "#FAFCFF", darkHex: "#111A2E")
        let border = Color.dynamic(lightHex: "#C5CFE0", darkHex: "#2C3E63")
        let brass = Color.dynamic(lightHex: "#B57D28", darkHex: "#E5B968")
        return content
            .background {
                ZStack(alignment: .bottomTrailing) {
                    shape.fill(fill)
                    if isDeck {
                        AstrolabeDegreeWatermark(color: brass.opacity(colorScheme == .dark ? 0.15 : 0.12))
                            .frame(width: 112, height: 112)
                            .offset(x: 16, y: 16)
                    }
                }
            }
            .overlay { foilSheen(color: brass, cornerRadius: 16) }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(isDeck ? brass.opacity(0.55) : border, lineWidth: 1.1)
            }
            .shadow(
                color: Color(hex: "#0D1B36").opacity(isLifted ? 0.28 : (colorScheme == .dark ? 0.32 : 0.08)),
                radius: isLifted ? 18 : 10,
                y: isLifted ? 10 : 4
            )
    }

    // 7. Classic 9 free themes: preserve Weekyii's signature warm rose-tinted soft-wash material
    private func classicSurface(_ content: Content) -> some View {
        content
            .overlay { foilSheen(color: .white, cornerRadius: WeekRadius.medium) }
            .extensionAccentSurface(.accentPink, strength: isDeck ? 0.72 : (hasImage ? 0.48 : 0.65))
            .shadow(
                color: Color.black.opacity(isLifted ? 0.16 : 0.0),
                radius: isLifted ? 18 : 0,
                y: isLifted ? 10 : 0
            )
    }

    /// Dynamic game-card foil specular sheen that glides across the card as the user drags.
    @ViewBuilder
    private func foilSheen(color: Color, secondary: Color? = nil, cornerRadius: CGFloat) -> some View {
        if isDeck && abs(dragWidth) > 4 {
            let progress = max(-1.0, min(1.0, dragWidth / 160.0))
            GeometryReader { proxy in
                LinearGradient(
                    colors: [
                        .clear,
                        color.opacity(0.22 * abs(progress)),
                        (secondary ?? color).opacity(0.14 * abs(progress)),
                        .clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: proxy.size.width * 1.4)
                .offset(x: progress * proxy.size.width * 0.65 - proxy.size.width * 0.2)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .allowsHitTesting(false)
        }
    }
}

private struct MindStampCatEars: View {
    let fur: Color
    let innerEar: Color

    var body: some View {
        HStack(spacing: 14) {
            ear
            ear
        }
    }

    private var ear: some View {
        ZStack {
            MindStampEarTriangle()
                .fill(fur)
                .frame(width: 22, height: 18)
            MindStampEarTriangle()
                .fill(innerEar)
                .frame(width: 11, height: 10)
                .offset(y: 2)
        }
    }
}

private struct MindStampEarTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.maxX * 0.85, y: rect.midY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX, y: rect.minY),
            control: CGPoint(x: rect.maxX * 0.15, y: rect.midY)
        )
        path.closeSubpath()
        return path
    }
}
