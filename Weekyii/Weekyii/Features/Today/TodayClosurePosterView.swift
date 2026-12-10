import SwiftUI

// MARK: - Closure Poster Model (Pure, Unit-Testable)

enum TodayClosurePosterAspect: String, CaseIterable, Identifiable, Sendable {
    case social3x4
    case story9x16

    var id: String { rawValue }

    var title: String {
        switch self {
        case .social3x4: return String(localized: "poster.aspect.3x4", defaultValue: "3:4 社交图")
        case .story9x16: return String(localized: "poster.aspect.9x16", defaultValue: "9:16 故事图")
        }
    }

    var canvasSize: CGSize {
        switch self {
        case .social3x4: return CGSize(width: 360, height: 480)
        case .story9x16: return CGSize(width: 360, height: 640)
        }
    }
}

struct TodayClosurePosterPayload: Equatable, Sendable, Identifiable {
    enum Outcome: Equatable, Sendable {
        case completed
        case expired
    }

    let date: Date
    let weekId: String
    let outcome: Outcome
    let completedTitles: [String]
    let expiredCount: Int
    let daysStartedCount: Int
    let theme: WeekTheme

    var id: String { "\(weekId)-\(outcome)-\(completedCount)-\(expiredCount)-\(theme.rawValue)" }
    var completedCount: Int { completedTitles.count }

    /// Strictly builds a closure poster payload from a `DayModel`.
    /// By design, unfinished/expired task titles are NEVER included — only `expiredCount`.
    static func make(from day: DayModel, daysStartedCount: Int, theme: WeekTheme) -> TodayClosurePosterPayload {
        let outcome: Outcome = (day.status == .completed) ? .completed : .expired
        let completedTitles = day.completedTasks
            .map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return TodayClosurePosterPayload(
            date: day.date,
            weekId: day.week?.weekId ?? day.date.weekId,
            outcome: outcome,
            completedTitles: completedTitles,
            expiredCount: outcome == .expired ? max(day.expiredCount, 0) : 0,
            daysStartedCount: max(daysStartedCount, 1),
            theme: theme
        )
    }
}

// MARK: - Editorial Theme-Reactive Poster Canvas

struct TodayClosurePosterView: View {
    let payload: TodayClosurePosterPayload
    let aspect: TodayClosurePosterAspect
    let isDark: Bool

    private var palette: WeekThemePalette {
        payload.theme.palette(for: .system, systemIsDark: isDark)
    }

    private var accentColor: Color { Color(hex: palette.primary) }
    private var bgPrimary: Color { Color(hex: palette.backgroundPrimary) }
    private var bgSecondary: Color { Color(hex: palette.backgroundSecondary) }
    private var textPrimary: Color { Color(hex: palette.textPrimary) }
    private var textSecondary: Color { Color(hex: palette.textSecondary) }
    private var textTertiary: Color { Color(hex: palette.textTertiary) }

    private var visibleTaskLimit: Int {
        aspect == .story9x16 ? 6 : 4
    }

    var body: some View {
        let size = aspect.canvasSize
        let skin = payload.theme.skin
        let cardRadius = min(skin.card?.cornerRadius ?? 18, 22)

        ZStack {
            bgPrimary

            ThemeSceneBackdropCanvas(
                backdrop: skin.sceneBackdrop,
                variant: .horologyVault
            )

            RadialGradient(
                colors: [accentColor.opacity(isDark ? 0.24 : 0.16), .clear],
                center: .top,
                startRadius: 10,
                endRadius: size.height * 0.6
            )

            VStack(alignment: .leading, spacing: aspect == .story9x16 ? 18 : 14) {
                // 1. Editorial Date & Milestone Masthead
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(payload.date.formatted(.dateTime.year().month().day().weekday(.abbreviated)))
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)
                        Text(payload.weekId)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(textTertiary)
                    }
                    Spacer()
                    Text(String(format: String(localized: "poster.day_count", defaultValue: "第 %lld 天启程"), Int64(payload.daysStartedCount)))
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(accentColor.opacity(0.14), in: Capsule())
                }

                // 2. Theme Artwork Banner
                ThemeStatusArtwork(theme: payload.theme, renderingMode: .staticImage)
                    .frame(height: aspect == .story9x16 ? 116 : 86)
                    .clipShape(RoundedRectangle(cornerRadius: max(cardRadius - 4, 12), style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: max(cardRadius - 4, 12), style: .continuous)
                            .strokeBorder(textPrimary.opacity(0.08), lineWidth: 1)
                    )

                // 3. Outcome Headline & Metrics Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: payload.outcome == .completed ? "checkmark.seal.fill" : "flame.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(payload.outcome == .completed ? Color.accentGreen : Color.taskDDL)

                        Text(
                            payload.outcome == .completed
                                ? String(localized: "poster.outcome.completed", defaultValue: "今日承诺 · 全部兑现")
                                : String(localized: "poster.outcome.expired", defaultValue: "到达截止 · 轻装重启")
                        )
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(textPrimary)
                    }

                    HStack(spacing: 12) {
                        metricBadge(
                            label: String(localized: "poster.metric.completed", defaultValue: "已完成"),
                            value: "\(payload.completedCount)",
                            color: Color.accentGreen
                        )
                        if payload.outcome == .expired {
                            metricBadge(
                                label: String(localized: "poster.metric.forgotten", defaultValue: "已遗忘"),
                                value: "\(payload.expiredCount)",
                                color: Color.taskDDL
                            )
                        }
                    }

                    if !payload.completedTitles.isEmpty {
                        Divider().overlay(textPrimary.opacity(0.08))

                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(Array(payload.completedTitles.prefix(visibleTaskLimit).enumerated()), id: \.offset) { _, title in
                                HStack(spacing: 8) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(Color.accentGreen)
                                    Text(title)
                                        .font(.system(size: 13, weight: .medium, design: .rounded))
                                        .foregroundStyle(textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                            }
                            if payload.completedTitles.count > visibleTaskLimit {
                                Text(String(
                                    format: String(localized: "poster.more_tasks", defaultValue: "以及其他 %lld 项已完成任务"),
                                    Int64(payload.completedTitles.count - visibleTaskLimit)
                                ))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(textTertiary)
                                .padding(.leading, 20)
                            }
                        }
                    } else if payload.outcome == .expired {
                        Text(String(localized: "poster.expired.whisper", defaultValue: "未完成的事项已随截止时间清零，只留数字，不留负担。"))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(bgSecondary.opacity(0.92), in: RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                        .strokeBorder(textPrimary.opacity(0.08), lineWidth: 0.75)
                )

                Spacer(minLength: 0)

                // 4. Minimalist Brand Colophon
                HStack(alignment: .center) {
                    HStack(spacing: 6) {
                        Image(systemName: "sun.horizon.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(accentColor)
                        Text("Weekyii")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(textPrimary)
                    }
                    Spacer()
                    Text(
                        payload.outcome == .completed
                            ? String(localized: "poster.footer.completed", defaultValue: "只兑现今天的承诺")
                            : String(localized: "poster.footer.expired", defaultValue: "到点遗忘 · 明天轻装重启")
                    )
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(textTertiary)
                }
                .padding(.top, 4)
            }
            .padding(22)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private func metricBadge(label: String, value: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundStyle(textSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.11), in: Capsule())
    }
}

// MARK: - High-Resolution Image Renderer

@MainActor
enum TodayClosurePosterRenderer {
    static func renderImage(
        payload: TodayClosurePosterPayload,
        aspect: TodayClosurePosterAspect,
        isDark: Bool,
        scale: CGFloat = 3.0
    ) -> UIImage? {
        let view = TodayClosurePosterView(payload: payload, aspect: aspect, isDark: isDark)
            .environment(\.colorScheme, isDark ? .dark : .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return renderer.uiImage
    }
}

// MARK: - Preview & Native Share Sheet

struct TodayClosurePosterSheet: View {
    let payload: TodayClosurePosterPayload

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedAspect: TodayClosurePosterAspect = .social3x4
    @State private var renderedImage: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("", selection: $selectedAspect) {
                    ForEach(TodayClosurePosterAspect.allCases) { aspect in
                        Text(aspect.title).tag(aspect)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.top, 4)

                Spacer(minLength: 0)

                TodayClosurePosterView(
                    payload: payload,
                    aspect: selectedAspect,
                    isDark: colorScheme == .dark
                )
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: .black.opacity(0.16), radius: 22, x: 0, y: 10)
                .scaleEffect(selectedAspect == .story9x16 ? 0.72 : 0.88)
                .frame(maxHeight: 470)
                .animation(.snappy(duration: 0.25), value: selectedAspect)

                Spacer(minLength: 0)

                if let renderedImage {
                    let shareImage = Image(uiImage: renderedImage)
                    ShareLink(
                        item: shareImage,
                        preview: SharePreview(
                            String(localized: "poster.share.subject", defaultValue: "我的 Weekyii 今日结案"),
                            image: shareImage
                        )
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 15, weight: .bold))
                            Text(String(localized: "poster.share.cta", defaultValue: "分享或保存结案海报"))
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color.weekyiiPrimary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    .accessibilityIdentifier("closurePosterShareButton")
                } else {
                    ProgressView()
                        .padding(.bottom, 24)
                }
            }
            .background(Color.backgroundPrimary.ignoresSafeArea())
            .navigationTitle(String(localized: "poster.sheet.title", defaultValue: "今日结案海报"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "action.close", defaultValue: "关闭")) {
                        dismiss()
                    }
                }
            }
            .task(id: "\(selectedAspect.rawValue)-\(colorScheme == .dark)") {
                renderedImage = TodayClosurePosterRenderer.renderImage(
                    payload: payload,
                    aspect: selectedAspect,
                    isDark: colorScheme == .dark
                )
            }
        }
    }
}
