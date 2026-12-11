import SwiftUI
import SwiftData

/// Per-day facts the Past month calendar can mark. Derived on read from
/// existing `DayModel` fields; never written back.
struct PastMonthDaySummary: Equatable {
    let dayId: String
    let completedCount: Int
    let expiredCount: Int
    let hasRecord: Bool
    let failure: PastDayFailureKind?
}

/// Which markers the Past month calendar draws. Every flag is an independent,
/// device-local preference in `UserSettings`; none of it lives in SwiftData
/// or travels through iCloud sync.
struct PastMonthMarkerOptions: Equatable {
    /// Frowning face on days that ended with unfinished tasks.
    var showsUnfinishedFace: Bool
    /// Muted face on days that expired without ever being started.
    var showsNotStartedFace: Bool
    /// Completed-task count badge at the date's top-right corner.
    var showsCompletedCount: Bool
    /// Dot for any day that has a plan, execution or completion record.
    var showsRecordDot: Bool
    /// Flame for days with expired tasks (same condition as the unfinished face).
    var showsExpiredFlame: Bool

    static let `default` = PastMonthMarkerOptions(
        showsUnfinishedFace: true,
        showsNotStartedFace: false,
        showsCompletedCount: false,
        showsRecordDot: false,
        showsExpiredFlame: false
    )

    var enabledCount: Int {
        [showsUnfinishedFace, showsNotStartedFace, showsCompletedCount, showsRecordDot, showsExpiredFlame]
            .filter { $0 }
            .count
    }

    var isEmpty: Bool { enabledCount == 0 }

    func showsFace(for kind: PastDayFailureKind) -> Bool {
        switch kind {
        case .unfinished: return showsUnfinishedFace
        case .notStarted: return showsNotStartedFace
        }
    }

    /// Short value for the Settings root row.
    var summaryText: String {
        if isEmpty {
            return String(localized: "settings.past.markers.summary.none", defaultValue: "不显示")
        }
        if self == .default {
            return String(localized: "settings.past.markers.summary.default", defaultValue: "失败提醒")
        }
        return String(
            format: String(localized: "settings.past.markers.summary.count", defaultValue: "显示 %lld 项"),
            enabledCount
        )
    }
}

enum PastDayFailureKind: Equatable {
    /// Started (or reached kill time) with tasks still open: `expiredCount > 0`.
    case unfinished
    /// Expired without ever being started. Often produced by habit drafts the
    /// app materialized on its own, so its marker is off by default.
    case notStarted
}

/// Read-only interpretation of the state machine's persisted day outcome.
/// It derives everything from existing fields (`status`, `expiredCount`,
/// `initiatedAt`) and never writes back, so it stays correct when sync or
/// invariant repair later settles a day as completed.
enum PastDayFailureRule {
    static func kind(for day: DayModel, todayId: String, includeNotStarted: Bool) -> PastDayFailureKind? {
        kind(
            dayId: day.dayId,
            status: day.status,
            expiredCount: day.expiredCount,
            initiatedAt: day.initiatedAt,
            todayId: todayId,
            includeNotStarted: includeNotStarted
        )
    }

    static func kind(
        dayId: String,
        status: DayStatus,
        expiredCount: Int,
        initiatedAt: Date?,
        todayId: String,
        includeNotStarted: Bool
    ) -> PastDayFailureKind? {
        guard !dayId.isEmpty, dayId <= todayId else { return nil }
        // An open day has not reached its kill time yet; its outcome is undecided.
        guard status != .draft && status != .execute else { return nil }
        if expiredCount > 0 {
            return .unfinished
        }
        if includeNotStarted, status == .expired, initiatedAt == nil {
            return .notStarted
        }
        return nil
    }
}

struct PastView: View {
    @EnvironmentObject private var userSettings: UserSettings
    @Environment(\.themeSkin) private var skin
    @Query(sort: \WeekModel.startDate, order: .reverse) private var allWeeks: [WeekModel]
    @Query(sort: \DayModel.date, order: .reverse) private var allDays: [DayModel]
    @State private var selectedMonth = Date()
    @State private var selectedDate = Date()
    @State private var showsMonthAnalytics = false
    @State private var analyticsExpandedAt: Date?
    @State private var analyticsContentHeight: CGFloat = 0
    private let analyticsHeaderID = "pastAnalyticsHeader"
    private let analyticsExpandedID = "pastAnalyticsExpanded"
    private let analyticsService = PastAnalyticsService()
    @Environment(\.weekyiiReduceMotion) private var reduceMotion
    @Namespace private var pastZoomNamespace
    private let calendar = Calendar(identifier: .iso8601)

    /// Week list or month calendar. Stored in `UserSettings` (device-local), so
    /// the last chosen view is restored after the app restarts.
    private var displayMode: WeekBrowseMode {
        get { userSettings.pastBrowseMode }
        nonmutating set { userSettings.pastBrowseMode = newValue }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                        monthReviewCard

                        if displayMode == .weekList {
                            let weeks = weeksInSelectedMonth
                            Group {
                                if weeks.isEmpty {
                                    emptyStateView
                                } else {
                                    weeksList(weeks: weeks)
                                }
                            }
                            .transition(WeekMotion.modeSwitchTransition(reduceMotion: reduceMotion))
                        } else {
                            monthOverview
                                .transition(WeekMotion.modeSwitchTransition(reduceMotion: reduceMotion))
                        }

                        analyticsHeaderButton
                            .id(analyticsHeaderID)

                        if showsMonthAnalytics {
                            PastAnalyticsExpandedPanel(
                                monthStats: monthStats,
                                monthTrendData: monthTrendData,
                                monthHeatmapData: monthHeatmapData,
                                selectedMonth: selectedMonth,
                                monthRange: monthRange
                            )
                            .id(analyticsExpandedID)
                            .padding(.top, WeekSpacing.md - WeekSpacing.lg)
                            .onGeometryChange(for: CGFloat.self) { geometry in
                                geometry.size.height
                            } action: { newHeight in
                                analyticsContentHeight = newHeight
                            }
                        }
                    }
                    .weekPadding(WeekSpacing.base)
                }
                .task(id: showsMonthAnalytics) {
                    guard showsMonthAnalytics else { return }
                    try? await Task.sleep(for: .milliseconds(100))
                    guard !Task.isCancelled, showsMonthAnalytics else { return }
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) {
                        proxy.scrollTo(analyticsHeaderID, anchor: .top)
                    }
                }
                .onChange(of: analyticsContentHeight) { oldHeight, newHeight in
                    guard showsMonthAnalytics,
                          newHeight > oldHeight + 1,
                          let expandedAt = analyticsExpandedAt,
                          Date().timeIntervalSince(expandedAt) <= 0.4 else { return }
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) {
                        proxy.scrollTo(analyticsHeaderID, anchor: .top)
                    }
                }
            }
            .weekSceneBackground(.armillaryArchive)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.backgroundPrimary, for: .navigationBar)
            .toolbarBackground(skin.hasSceneBackdrop ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    WeekLogo(size: .small, animated: false)
                }
                ToolbarItem(placement: .topBarLeading) {
                    switchModeButton
                }
            }
        }
        .onAppear {
            normalizeSelectedDateForMonth()
        }
        .onChange(of: selectedMonth) { _, _ in
            normalizeSelectedDateForMonth()
        }
    }

    private var monthRange: ClosedRange<Date> {
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: selectedMonth)) ?? selectedMonth
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        let monthEnd = calendar.date(byAdding: .day, value: -1, to: nextMonth) ?? monthStart
        return calendar.startOfDay(for: monthStart)...calendar.startOfDay(for: monthEnd)
    }

    private var monthDays: [DayModel] {
        let range = monthRange
        return allDays.filter { day in
            guard let weekStatus = day.week?.status, weekStatus == .past else { return false }
            let date = calendar.startOfDay(for: day.date)
            return date >= range.lowerBound && date <= range.upperBound
        }
    }

    /// Days the calendar may mark or open: this month, up to and including
    /// today, regardless of week status. The current week and today (once past
    /// kill time) therefore show up immediately, while the review statistics
    /// above keep using archived weeks only via `monthDays`. Matching on
    /// `dayId` keeps the calendar aligned with the anchored Weekyii time zone.
    private var calendarScopedDays: [DayModel] {
        let range = monthRange
        let lowerId = range.lowerBound.dayId
        let upperId = min(range.upperBound.dayId, Date().dayId)
        return allDays.filter { $0.dayId >= lowerId && $0.dayId <= upperId }
    }

    private var monthSummaries: [String: PastMonthDaySummary] {
        let todayId = Date().dayId
        var result: [String: PastMonthDaySummary] = [:]
        for day in calendarScopedDays {
            let completedCount = day.completedTasks.count
            let expiredCount = day.expiredCount
            result[day.dayId] = PastMonthDaySummary(
                dayId: day.dayId,
                completedCount: completedCount,
                expiredCount: expiredCount,
                hasRecord: completedCount > 0 || expiredCount > 0 || day.status != .empty,
                failure: PastDayFailureRule.kind(for: day, todayId: todayId, includeNotStarted: true)
            )
        }
        return result
    }

    private var selectedDay: DayModel? {
        let targetId = calendar.startOfDay(for: selectedDate).dayId
        return calendarScopedDays.first(where: { $0.dayId == targetId })
    }

    private var selectedDaySummary: PastMonthDaySummary? {
        let targetId = calendar.startOfDay(for: selectedDate).dayId
        return monthSummaries[targetId]
    }

    private var monthStats: PastAnalyticsService.OverviewStats? {
        let stats = analyticsService.getOverviewStats(days: monthDays)
        return stats.totalStartedDays > 0 ? stats : nil
    }

    private var previousMonthStats: PastAnalyticsService.OverviewStats? {
        guard let previousMonth = calendar.date(byAdding: .month, value: -1, to: selectedMonth) else { return nil }
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: previousMonth)) ?? previousMonth
        let next = calendar.date(byAdding: .month, value: 1, to: start) ?? start
        let end = calendar.date(byAdding: .day, value: -1, to: next) ?? start
        let days = allDays.filter { day in
            guard day.week?.status == .past else { return false }
            let date = calendar.startOfDay(for: day.date)
            return date >= calendar.startOfDay(for: start) && date <= calendar.startOfDay(for: end)
        }
        let stats = analyticsService.getOverviewStats(days: days)
        return stats.totalStartedDays > 0 ? stats : nil
    }

    private var monthComparisonText: String? {
        guard let current = monthStats, let previous = previousMonthStats else { return nil }
        let delta = current.completionRate - previous.completionRate
        if abs(delta) < 0.005 {
            return "完成率与上月持平"
        }
        let value = abs(delta).formatted(.percent.precision(.fractionLength(0)))
        return delta > 0 ? "完成率较上月提升 \(value)" : "完成率较上月下降 \(value)"
    }

    private var monthTrendData: [DayTaskDataPoint] {
        let totalTasks = monthDays.reduce(0) { $0 + $1.completedTasks.count + $1.expiredCount }
        guard totalTasks > 0 else { return [] }
        return analyticsService.getMonthTrendData(days: monthDays, month: selectedMonth)
    }

    private var monthHeatmapData: [DayHeatmapDataPoint] {
        let totalTasks = monthDays.reduce(0) { $0 + $1.completedTasks.count + $1.expiredCount }
        guard totalTasks > 0 else { return [] }
        return analyticsService.getHeatmapData(days: monthDays, startDate: monthRange.lowerBound, endDate: monthRange.upperBound)
    }

    private var weeksInSelectedMonth: [WeekModel] {
        let range = monthRange
        return allWeeks.filter { week in
            week.status == .past && week.startDate <= range.upperBound && week.endDate >= range.lowerBound
        }.sorted { $0.startDate < $1.startDate }
    }

    private var switchModeButton: some View {
        Button {
            withAnimation(WeekMotion.snappy(reduceMotion: reduceMotion)) {
                displayMode = displayMode == .weekList ? .month : .weekList
            }
        } label: {
            HStack(spacing: WeekSpacing.xs) {
                Image(systemName: displayMode == .weekList ? "calendar" : "list.bullet.rectangle")
                    .contentTransition(.symbolEffect(.replace))
                Text(displayMode == .weekList ? "月历" : "周列表")
            }
            .font(.subheadline.weight(.semibold))
        }
        .accessibilityLabel(
            displayMode == .weekList
                ? String(localized: "past.switch.month", defaultValue: "切换到月视图")
                : String(localized: "past.switch.week", defaultValue: "切换到周列表")
        )
    }

    private var monthOverview: some View {
        let isCeladon = skin.glyphs == .celadon
        return VStack(spacing: WeekSpacing.md) {
            pastSurface(tint: isCeladon ? Color(hex: "#2A7771") : nil) {
                PastMonthCalendarView(
                    selectedDate: $selectedDate,
                    selectedMonth: $selectedMonth,
                    summaries: monthSummaries,
                    markerOptions: userSettings.pastMonthMarkerOptions
                )
            }
            .overlay {
                if skin.isQuenya {
                    QuenyaCornerFiligree(color: Color(hex: "#C49A58").opacity(0.42), inset: 7, armLength: 12)
                }
            }

            selectedDayDetailCard
        }
    }

    private var selectedDayDetailCard: some View {
        let title = selectedDate.formatted(Date.FormatStyle().month().day().weekday(.abbreviated))
        let completedCount = selectedDaySummary?.completedCount ?? 0
        let expiredCount = selectedDaySummary?.expiredCount ?? 0
        let tasks = selectedDay?.completedTasks ?? []
        let celadonTint: Color? = {
            guard skin.glyphs == .celadon else { return nil }
            switch selectedDay?.status {
            case .completed: return Color(hex: "#216E57")
            case .expired: return Color(hex: "#B64A3E")
            case .execute: return Color(hex: "#1E6B6E")
            default: return Color(hex: "#B07D2E")
            }
        }()

        return pastSurface(tint: celadonTint) {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                        Text(String(localized: "past.month.selected", defaultValue: "已选日期"))
                            .font(.caption)
                            .foregroundColor(.textSecondary)
                        Text(title)
                            .font(.titleMedium)
                            .foregroundColor(.textPrimary)
                    }

                    Spacer()

                    if let selectedDay {
                        StatusBadge(status: selectedDay.status)
                    }
                }

                HStack(spacing: WeekSpacing.md) {
                    statBlock(
                        title: String(localized: "past.completed"),
                        value: completedCount,
                        color: .accentGreen
                    )

                    statBlock(
                        title: String(localized: "past.expired"),
                        value: expiredCount,
                        color: .taskDDL
                    )
                }

                if selectedDay == nil || (tasks.isEmpty && expiredCount == 0) {
                    Text(String(localized: "past.week.no_records"))
                        .font(.bodyMedium)
                        .foregroundColor(.textTertiary)
                } else {
                    if !tasks.isEmpty {
                        VStack(spacing: WeekSpacing.sm) {
                            ForEach(tasks) { task in
                                TaskRowView(task: task)
                            }
                        }
                    }

                    if expiredCount > 0 {
                        Text(String(format: String(localized: "past.week.expired_count"), expiredCount))
                            .font(.caption)
                            .foregroundColor(.taskDDL)
                    }
                }
            }
        }
    }

    private func statBlock(title: String, value: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.xxs) {
            Text(title)
                .font(.caption)
                .foregroundColor(.textSecondary)
            Text("\(value)")
                .font(.titleMedium)
                .foregroundColor(color)
        }
    }

    private var analyticsHeaderButton: some View {
        let isQuenya = skin.isQuenya
        let isCeladon = skin.glyphs == .celadon
        let titleColor = isQuenya ? Color(hex: "#F8EEDB") : Color.textPrimary
        let subtitleColor = isQuenya ? Color(hex: "#D9C8AE") : (isCeladon ? Color(hex: "#584829") : Color.textSecondary)
        let chevronColor: AnyShapeStyle = isQuenya
            ? AnyShapeStyle(Color(hex: "#E2BD74"))
            : (isCeladon ? AnyShapeStyle(Color(hex: "#9E6E22")) : AnyShapeStyle(Color.weekyiiGradient))

        let inner = VStack(alignment: .leading, spacing: WeekSpacing.xs) {
            HStack {
                VStack(alignment: .leading, spacing: WeekSpacing.xxs) {
                    if isQuenya {
                        Text("趋势与洞察")
                            .font(.titleSmall)
                            .foregroundStyle(titleColor)
                    } else if isCeladon {
                        HStack(spacing: 6) {
                            CeladonGlyphView(glyph: .crackleLeaf)
                                .frame(width: 16, height: 16)
                                .foregroundStyle(Color(hex: "#9E6E22"))
                            Text("趋势与洞察")
                                .font(.titleSmall.weight(.semibold))
                                .foregroundStyle(Color(hex: "#2B2214"))
                        }
                    } else {
                        ThemedSectionTitle(title: "趋势与洞察")
                    }
                    Text(String(localized: "past.analytics.subtitle", defaultValue: "趋势、热力与效率统计"))
                        .font(.caption)
                        .foregroundColor(subtitleColor)
                }

                Spacer()

                Image(systemName: showsMonthAnalytics ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(chevronColor)
            }

            Text("完成任务保留详情；过期任务仅保留数量。")
                .font(.caption2)
                .foregroundStyle(subtitleColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())

        return Button {
            if showsMonthAnalytics {
                analyticsExpandedAt = nil
                analyticsContentHeight = 0
                withAnimation(.easeInOut(duration: 0.22)) {
                    showsMonthAnalytics = false
                }
            } else {
                analyticsExpandedAt = Date()
                showsMonthAnalytics = true
            }
        } label: {
            if isQuenya {
                inner
                    .padding(WeekSpacing.base)
                    .quenyaRealmSurface(.bronzeArchive, cornerRadius: skin.card?.cornerRadius ?? 16)
            } else if isCeladon {
                inner
                    .padding(WeekSpacing.base)
                    .celadonKilnPlaque(.geWareRice, cornerRadius: skin.card?.cornerRadius ?? 16)
            } else {
                pastSurface(tint: .accentOrange) {
                    inner
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("pastAnalyticsToggleButton")
        .accessibilityLabel(
            showsMonthAnalytics
                ? String(localized: "past.analytics.collapse", defaultValue: "收起分析")
                : String(localized: "past.analytics.expand", defaultValue: "展开分析")
        )
    }

    private func normalizeSelectedDateForMonth() {
        let selectedMonthKey = calendar.dateComponents([.year, .month], from: selectedMonth)
        let selectedDateKey = calendar.dateComponents([.year, .month], from: selectedDate)
        let today = calendar.startOfDay(for: Date())
        let monthStart = calendar.date(from: selectedMonthKey) ?? selectedMonth
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        let monthEnd = calendar.date(byAdding: .day, value: -1, to: nextMonth) ?? monthStart
        let targetDate = min(today, monthEnd)

        if selectedMonthKey != selectedDateKey || selectedDate > targetDate {
            selectedDate = targetDate
        }
    }

    // MARK: - Empty State

    @ViewBuilder
    private var monthReviewCard: some View {
        let isQuenya = skin.isQuenya
        let isCeladon = skin.glyphs == .celadon
        let hasDarkPlaque = isQuenya || isCeladon
        let ivory = Color(hex: isCeladon ? "#F0F7F5" : "#F8EEDB")
        let gold = Color(hex: isCeladon ? "#E8C37B" : "#E9CA8D")
        let muted = Color(hex: isCeladon ? "#B2D2CD" : "#DFC8A6")

        let cardBody = VStack(alignment: .leading, spacing: WeekSpacing.md) {
            MonthPickerView(
                month: $selectedMonth,
                restriction: .pastOnly,
                presentation: .integrated,
                titleColor: hasDarkPlaque ? gold : nil,
                controlColor: hasDarkPlaque ? gold : nil,
                showsButtonBackground: !hasDarkPlaque
            )

            if let stats = monthStats {
                HStack(spacing: WeekSpacing.md) {
                    reviewMetric(
                        "完成",
                        value: "\(stats.totalCompletedTasks)",
                        valueColor: isCeladon ? Color(hex: "#7EE0BE") : (isQuenya ? ivory : .accentGreen),
                        labelColor: hasDarkPlaque ? muted : .textSecondary
                    )
                    reviewMetric(
                        "完成率",
                        value: stats.completionRate.formatted(.percent.precision(.fractionLength(0))),
                        valueColor: hasDarkPlaque ? gold : .weekyiiPrimary,
                        labelColor: hasDarkPlaque ? muted : .textSecondary
                    )
                    reviewMetric(
                        "专注",
                        value: String(format: "%.1fh", stats.totalFocusHours),
                        valueColor: hasDarkPlaque ? ivory : .textPrimary,
                        labelColor: hasDarkPlaque ? muted : .textSecondary
                    )
                    reviewMetric(
                        "活跃",
                        value: "\(stats.totalStartedDays)天",
                        valueColor: hasDarkPlaque ? ivory : .weekyiiPrimary,
                        labelColor: hasDarkPlaque ? muted : .textSecondary
                    )
                }

                if let monthComparisonText {
                    Label(monthComparisonText, systemImage: "arrow.left.arrow.right")
                        .font(.caption)
                        .foregroundStyle(hasDarkPlaque ? muted : Color.textSecondary)
                }
            } else {
                Text("这个月还没有可以回顾的记录。")
                    .font(.bodyMedium)
                    .foregroundStyle(hasDarkPlaque ? muted : Color.textSecondary)
            }
        }

        if isQuenya {
            cardBody
                .padding(WeekSpacing.base)
                .quenyaRealmSurface(.redBook, cornerRadius: skin.card?.cornerRadius ?? 16)
        } else if isCeladon {
            cardBody
                .padding(WeekSpacing.base)
                .celadonKilnPlaque(.imperialTeal, cornerRadius: skin.card?.cornerRadius ?? 16)
        } else {
            pastSurface(tint: .accentGreen) {
                cardBody
            }
        }
    }

    private func reviewMetric(
        _ title: String,
        value: String,
        valueColor: Color,
        labelColor: Color
    ) -> some View {
        VStack(alignment: .center, spacing: 3) {
            Text(value)
                .font(.titleSmall.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption2)
                .foregroundStyle(labelColor)
        }
        .frame(maxWidth: .infinity)
    }

    /// 保留过去页既有卡片与信息顺序，只统一其表面材质、圆角、边界和阴影。
    private func pastSurface<Content: View>(tint: Color? = nil, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(WeekSpacing.base)
            .weekPageSurface(tint: tint)
    }

    private var emptyStateView: some View {
        WeekCard {
            VStack(spacing: WeekSpacing.xl) {
                CatCoveredSymbol(systemName: "clock.arrow.circlepath", pointSize: 60)
                    .font(.system(size: 60))
                    .foregroundStyle(Color.weekyiiGradient)
                
                VStack(spacing: WeekSpacing.sm) {
                    Text(String(localized: "past.empty.title"))
                        .font(.titleMedium)
                        .foregroundColor(.textPrimary)
                    
                    Text(String(localized: "past.empty.subtitle"))
                        .font(.bodyMedium)
                        .foregroundColor(.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .weekPaddingVertical(WeekSpacing.xl)
        }
    }

    // MARK: - Weeks List

    private func weeksList(weeks: [WeekModel]) -> some View {
        VStack(spacing: WeekSpacing.md) {
            ForEach(weeks) { week in
                PastWeekCard(week: week, zoomNamespace: pastZoomNamespace)
            }
        }
    }
}

/// Pure value-type summary for a single Past week card.
/// Kept separate from SwiftUI views so analytics are computed once per render
/// and can be unit-tested without SwiftUI or stack pressure.
struct PastWeekCardMetrics: Equatable {
    enum DayOutcome: Equatable {
        case completed
        case expired
        case inactive
    }

    struct DayDot: Identifiable, Equatable {
        let id: String
        let weekdayLabel: String
        let outcome: DayOutcome
    }

    let completedCount: Int
    let expiredCount: Int
    let focusDurationSeconds: TimeInterval
    let completionRate: Double?
    let isPerfectWeek: Bool
    let dayDots: [DayDot]
    let completedHighlights: [String]
    let extraCompletedCount: Int

    var totalTrackedCount: Int { completedCount + expiredCount }

    var formattedCompletionPercent: String {
        guard let rate = completionRate else { return "—" }
        return "\(Int((rate * 100).rounded()))%"
    }

    var formattedFocusDuration: String {
        let totalMinutes = Int((focusDurationSeconds / 60).rounded())
        guard totalMinutes > 0 else { return "0m" }
        if totalMinutes < 60 {
            return "\(totalMinutes)m"
        }
        let hours = Double(totalMinutes) / 60.0
        return String(format: "%.1fh", hours)
    }

    static func build(
        from week: WeekModel,
        weekdaySymbols: [String] = ["一", "二", "三", "四", "五", "六", "日"]
    ) -> PastWeekCardMetrics {
        let sortedDays = week.days.sorted { $0.date < $1.date }
        let completed = max(0, week.completedTasksCount)
        let expired = max(0, week.expiredTasksCount)
        let total = completed + expired
        let rate: Double? = total > 0 ? Double(completed) / Double(total) : nil
        let isPerfect = completed > 0 && expired == 0

        var focusSeconds: TimeInterval = 0
        var completedTitles: [String] = []
        let calendar = Calendar(identifier: .iso8601)

        let dots: [DayDot] = sortedDays.map { day in
            let weekday = calendar.component(.weekday, from: day.date)
            // ISO 8601: Sunday = 1, Monday = 2 ... Saturday = 7 -> map to 0...6 (Mon...Sun)
            let mondayIndex = (weekday + 5) % 7
            let label = weekdaySymbols.indices.contains(mondayIndex) ? weekdaySymbols[mondayIndex] : ""

            for task in day.completedTasks {
                let trimmed = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    completedTitles.append(trimmed)
                }
                if let start = task.startedAt, let end = task.endedAt, end > start {
                    focusSeconds += end.timeIntervalSince(start)
                }
            }

            let outcome: DayOutcome
            switch day.status {
            case .completed:
                outcome = .completed
            case .expired:
                outcome = .expired
            case .empty, .draft, .execute:
                outcome = day.expiredCount > 0 ? .expired : (!day.completedTasks.isEmpty ? .completed : .inactive)
            }

            return DayDot(id: day.dayId, weekdayLabel: label, outcome: outcome)
        }

        let maxHighlights = 2
        let highlights = Array(completedTitles.prefix(maxHighlights))
        let extra = max(0, completedTitles.count - highlights.count)

        return PastWeekCardMetrics(
            completedCount: completed,
            expiredCount: expired,
            focusDurationSeconds: focusSeconds,
            completionRate: rate,
            isPerfectWeek: isPerfect,
            dayDots: dots,
            completedHighlights: highlights,
            extraCompletedCount: extra
        )
    }
}

private struct PastWeekCard: View {
    @Environment(\.weekyiiReduceMotion) private var reduceMotion
    let week: WeekModel
    let zoomNamespace: Namespace.ID?

    init(week: WeekModel, zoomNamespace: Namespace.ID? = nil) {
        self.week = week
        self.zoomNamespace = zoomNamespace
    }

    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("Md")
        return formatter
    }()

    private static let weekdaySymbols: [String] = {
        let isChinese = Locale.current.language.languageCode?.identifier.hasPrefix("zh") == true
        return isChinese
            ? ["一", "二", "三", "四", "五", "六", "日"]
            : ["M", "T", "W", "T", "F", "S", "S"]
    }()

    var body: some View {
        let metrics = PastWeekCardMetrics.build(from: week, weekdaySymbols: Self.weekdaySymbols)
        let accent: Color = metrics.isPerfectWeek
            ? .accentGreen
            : (metrics.expiredCount > 0 ? .taskDDL : .weekyiiPrimary)

        NavigationLink {
            PastWeekDetailView(week: week)
                .weekZoomNavigationDestination(
                    sourceID: week.weekId,
                    in: zoomNamespace,
                    reduceMotion: reduceMotion
                )
        } label: {
            WeekCard(accentColor: accent) {
                erasedCardBody(metrics: metrics)
            }
            .weekZoomTransitionSource(id: week.weekId, in: zoomNamespace)
        }
        .buttonStyle(ScaleButtonStyle())
    }

    // Erased on entry to keep NavigationLink + WeekCard frames shallow on device
    // (1 MB main-thread stack budget).
    @inline(never)
    private func erasedCardBody(metrics: PastWeekCardMetrics) -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                erasedHeader(metrics: metrics)
                erasedAnalyticsRow(metrics: metrics)
                if !metrics.dayDots.isEmpty {
                    erasedWeekdayStrip(dots: metrics.dayDots)
                }
                if !metrics.completedHighlights.isEmpty {
                    erasedCompletedHighlights(
                        titles: metrics.completedHighlights,
                        extraCount: metrics.extraCompletedCount
                    )
                }
            }
        )
    }

    @inline(never)
    private func erasedHeader(metrics: PastWeekCardMetrics) -> AnyView {
        AnyView(
            HStack(alignment: .center, spacing: WeekSpacing.xs) {
                Text(formatDateRange())
                    .font(.titleSmall.weight(.semibold))
                    .monospacedDigit()
                    .foregroundColor(.textPrimary)

                Text(week.relativeWeekLabel(referenceDate: Date()))
                    .font(.caption2.weight(.medium))
                    .foregroundColor(.textSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color.backgroundSecondary)
                    )

                if metrics.isPerfectWeek {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(String(localized: "past.week.perfect", defaultValue: "全完成"))
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundColor(.accentGreen)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color.accentGreen.opacity(0.14))
                    )
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.textTertiary)
            }
        )
    }

    @inline(never)
    private func erasedAnalyticsRow(metrics: PastWeekCardMetrics) -> AnyView {
        let ringColor: Color = {
            guard let rate = metrics.completionRate else { return .textTertiary }
            if rate >= 0.8 { return .accentGreen }
            if rate >= 0.4 { return .accentOrange }
            return .taskDDL
        }()

        return AnyView(
            HStack(alignment: .center, spacing: WeekSpacing.md) {
                // Real completion rate ring
                ZStack {
                    Circle()
                        .stroke(Color.backgroundTertiary, lineWidth: 5)
                    if let rate = metrics.completionRate {
                        Circle()
                            .trim(from: 0, to: max(0.02, min(1, rate)))
                            .stroke(
                                ringColor,
                                style: StrokeStyle(lineWidth: 5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                    }
                    Text(metrics.formattedCompletionPercent)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(metrics.completionRate == nil ? .textTertiary : .textPrimary)
                }
                .frame(width: 50, height: 50)

                VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                    HStack(spacing: WeekSpacing.md) {
                        compactMetric(
                            title: String(localized: "past.completed"),
                            value: "\(metrics.completedCount)",
                            color: .accentGreen
                        )
                        compactMetric(
                            title: String(localized: "past.expired"),
                            value: "\(metrics.expiredCount)",
                            color: metrics.expiredCount > 0 ? .taskDDL : .textTertiary
                        )
                        compactMetric(
                            title: String(localized: "past.focus_duration", defaultValue: "专注"),
                            value: metrics.formattedFocusDuration,
                            color: .weekyiiPrimary
                        )
                        Spacer(minLength: 0)
                    }

                    // Completed vs expired ratio bar
                    GeometryReader { proxy in
                        let total = max(1, metrics.totalTrackedCount)
                        let completedRatio = metrics.totalTrackedCount > 0
                            ? CGFloat(metrics.completedCount) / CGFloat(total)
                            : 0
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(metrics.expiredCount > 0 ? Color.taskDDL.opacity(0.32) : Color.backgroundTertiary)
                            if completedRatio > 0 {
                                Capsule()
                                    .fill(Color.accentGreen)
                                    .frame(width: max(6, proxy.size.width * completedRatio))
                            }
                        }
                    }
                    .frame(height: 5)
                }
            }
        )
    }

    @inline(never)
    private func erasedWeekdayStrip(dots: [PastWeekCardMetrics.DayDot]) -> AnyView {
        AnyView(
            HStack(spacing: 6) {
                ForEach(dots) { dot in
                    VStack(spacing: 4) {
                        Text(dot.weekdayLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.textTertiary)
                        Capsule()
                            .fill(dotColor(for: dot.outcome))
                            .frame(height: 6)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: WeekRadius.scaled(10), style: .continuous)
                    .fill(Color.backgroundSecondary.opacity(0.7))
            )
        )
    }

    @inline(never)
    private func erasedCompletedHighlights(titles: [String], extraCount: Int) -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: 5) {
                Divider()
                ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.accentGreen.opacity(0.85))
                        Text(title)
                            .font(.caption)
                            .foregroundColor(.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if index == titles.count - 1, extraCount > 0 {
                            Text("+\(extraCount)")
                                .font(.caption2.weight(.semibold))
                                .monospacedDigit()
                                .foregroundColor(.textTertiary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule()
                                        .fill(Color.backgroundSecondary)
                                )
                        }
                    }
                }
            }
        )
    }

    private func dotColor(for outcome: PastWeekCardMetrics.DayOutcome) -> Color {
        switch outcome {
        case .completed:
            return .accentGreen
        case .expired:
            return .taskDDL.opacity(0.85)
        case .inactive:
            return Color.textTertiary.opacity(0.22)
        }
    }

    private func compactMetric(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.textSecondary)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundColor(color)
        }
    }

    private func formatDateRange() -> String {
        let sortedDays = week.days.sorted { $0.date < $1.date }
        guard let first = sortedDays.first, let last = sortedDays.last else { return "" }
        let start = Self.monthDayFormatter.string(from: first.date)
        let end = Self.monthDayFormatter.string(from: last.date)
        return "\(start) - \(end)"
    }
}

private struct PastMonthCalendarView: View {
    @Binding var selectedDate: Date
    @Binding var selectedMonth: Date
    let summaries: [String: PastMonthDaySummary]
    let markerOptions: PastMonthMarkerOptions

    @Environment(\.weekyiiReduceMotion) private var reduceMotion
    @Namespace private var pastZoomNamespace
    private let calendar = Calendar(identifier: .iso8601)

    private struct CalendarWeekRow: Identifiable {
        let id: String
        let days: [PastCalendarDay]
    }

    private let weekdaySymbols: [String] = {
        var cal = Calendar(identifier: .iso8601)
        cal.locale = Locale.current
        return cal.shortWeekdaySymbols
    }()

    private var monthStart: Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: selectedMonth)) ?? selectedMonth
    }

    private var monthEnd: Date {
        calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
    }

    private var calendarDays: [PastCalendarDay] {
        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let leadingOffset = firstWeekday - 1

        var days: [PastCalendarDay] = []
        if leadingOffset > 0 {
            for i in (1...leadingOffset).reversed() {
                guard let date = calendar.date(byAdding: .day, value: -i, to: monthStart) else { continue }
                days.append(PastCalendarDay(date: date, isCurrentMonth: false))
            }
        }

        var cursor = monthStart
        while cursor < monthEnd {
            days.append(PastCalendarDay(date: cursor, isCurrentMonth: true))
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? monthEnd
        }

        let remainder = days.count % 7
        if remainder > 0 {
            let trailing = 7 - remainder
            for i in 0..<trailing {
                guard let date = calendar.date(byAdding: .day, value: i, to: monthEnd) else { continue }
                days.append(PastCalendarDay(date: date, isCurrentMonth: false))
            }
        }

        return days
    }

    private var calendarWeeks: [CalendarWeekRow] {
        let days = calendarDays
        return stride(from: 0, to: days.count, by: 7).map { start in
            let slice = Array(days[start..<min(start + 7, days.count)])
            return CalendarWeekRow(id: slice.first?.id ?? "\(start)", days: slice)
        }
    }

    var body: some View {
        VStack(spacing: WeekSpacing.sm) {
            weekdayHeader

            VStack(spacing: 0) {
                ForEach(calendarWeeks) { week in
                    HStack(spacing: 0) {
                        ForEach(week.days) { day in
                            dayCell(day)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            legend
        }
    }

    private var legend: some View {
        PastMarkerLegend(options: markerOptions)
            .padding(.top, WeekSpacing.xs)
    }

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(weekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.caption)
                    .foregroundColor(.textTertiary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func dayCell(_ day: PastCalendarDay) -> some View {
        let dayId = day.date.dayId
        let isSelected = calendar.isDate(day.date, inSameDayAs: selectedDate)
        let isToday = calendar.isDateInToday(day.date)
        let today = calendar.startOfDay(for: Date())
        let isFutureDate = calendar.startOfDay(for: day.date) > today
        let isInteractive = day.isCurrentMonth && !isFutureDate
        let summary = isInteractive ? summaries[dayId] : nil
        let highlight: PastCalendarDayLabel.Highlight = !isInteractive
            ? .none
            : (isSelected ? .selected : (isToday ? .today : .none))

        Button {
            guard isInteractive else { return }
            withAnimation(.snappy(duration: 0.22)) {
                selectedDate = day.date
            }
        } label: {
            PastCalendarDayLabel(
                dayNumber: calendar.component(.day, from: day.date),
                numberColor: dayNumberColor(
                    day: day,
                    isSelected: isSelected,
                    isToday: isToday,
                    isFutureDate: isFutureDate
                ),
                isEmphasized: isToday,
                highlight: highlight,
                summary: summary,
                options: markerOptions
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel(for: day.date, summary: summary))
            .accessibilityAddTraits(isSelected && isInteractive ? .isSelected : [])
        }
        .buttonStyle(.plain)
        .disabled(!isInteractive)
    }

    /// VoiceOver reads only what is visible, so the spoken markers always
    /// match the user's own display choices.
    private func accessibilityLabel(for date: Date, summary: PastMonthDaySummary?) -> String {
        var parts = [date.formatted(Date.FormatStyle().month().day())]
        guard let summary else { return parts[0] }
        if let failure = summary.failure, markerOptions.showsFace(for: failure) {
            parts.append(failure.legendText)
        }
        if markerOptions.showsCompletedCount && summary.completedCount > 0 {
            parts.append(String(
                format: String(localized: "past.month.a11y.completed_count", defaultValue: "完成 %lld 项"),
                summary.completedCount
            ))
        }
        if markerOptions.showsRecordDot && summary.hasRecord {
            parts.append(String(localized: "past.month.legend.record", defaultValue: "有记录"))
        }
        if markerOptions.showsExpiredFlame && summary.expiredCount > 0 {
            parts.append(String(
                format: String(localized: "past.month.a11y.expired_count", defaultValue: "过期 %lld 项"),
                summary.expiredCount
            ))
        }
        return parts.joined(separator: ", ")
    }

    private func dayNumberColor(day: PastCalendarDay, isSelected: Bool, isToday: Bool, isFutureDate: Bool) -> Color {
        if !day.isCurrentMonth {
            return .textTertiary.opacity(0.52)
        }
        if isFutureDate {
            return .textTertiary.opacity(0.68)
        }
        if isSelected {
            return .weekyiiOnPrimary
        }
        if isToday {
            return .weekyiiPrimary
        }
        return .textPrimary
    }
}

extension PastDayFailureKind {
    var legendText: String {
        switch self {
        case .unfinished:
            return String(localized: "past.month.legend.failed", defaultValue: "没完成的一天")
        case .notStarted:
            return String(localized: "past.month.legend.not_started", defaultValue: "未启动")
        }
    }
}

/// One calendar day: the number with its selection/today frame plus every
/// marker the options allow. Shared by the Past calendar and the Settings
/// preview so the preview is always exactly what the calendar will draw.
struct PastCalendarDayLabel: View {
    enum Highlight {
        case none
        case selected
        case today
    }

    let dayNumber: Int
    let numberColor: Color
    let isEmphasized: Bool
    let highlight: Highlight
    let summary: PastMonthDaySummary?
    let options: PastMonthMarkerOptions
    @Environment(\.themeSkin) private var skin

    /// 魔戒：选中日的数字压在绿皮面上，用皮面自己的墨色。
    private var resolvedNumberColor: Color {
        if highlight == .selected, let gilded = skin.gildedFill {
            return gilded.ink.color
        }
        return numberColor
    }

    private var visibleFace: PastDayFailureKind? {
        guard let failure = summary?.failure, options.showsFace(for: failure) else { return nil }
        return failure
    }

    var body: some View {
        VStack(spacing: 3) {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    switch highlight {
                    case .selected:
                        if skin.isQuenya, let gilded = skin.gildedFill {
                            Circle()
                                .fill(gilded.gradient)
                                .frame(width: 36, height: 36)
                                .overlay {
                                    Circle()
                                        .strokeBorder(gilded.hairline.color, lineWidth: 1)
                                        .padding(2.5)
                                }
                                .shadow(color: Color(hex: "#6B4E1B").opacity(0.28), radius: 3, y: 1.5)
                        } else if let gilded = skin.gildedFill {
                            RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
                                .fill(gilded.gradient)
                                .overlay(
                                    RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
                                        .strokeBorder(gilded.hairline.color, lineWidth: 1)
                                )
                        } else {
                            RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
                                .fill(Color.weekyiiPrimary)
                        }
                    case .today:
                        if skin.isQuenya {
                            Circle()
                                .stroke(Color(hex: "#C49A58"), lineWidth: 1.5)
                                .frame(width: 36, height: 36)
                        } else {
                            RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
                                .stroke(skin.gildedFill != nil ? Color.weekyiiGilt : Color.weekyiiPrimary, lineWidth: 1.5)
                        }
                    case .none:
                        EmptyView()
                    }

                    Text("\(dayNumber)")
                        .font(.body)
                        .fontWeight(isEmphasized ? .semibold : .regular)
                        .foregroundStyle(resolvedNumberColor)
                }
                .frame(width: 38, height: 40)

                if options.showsCompletedCount, let count = summary?.completedCount, count > 0 {
                    PastCompletedCountBadge(count: count)
                        .offset(x: 5, y: -4)
                }
            }

            // Fixed height: toggling markers in Settings never shifts the grid.
            HStack(spacing: 3) {
                if options.showsRecordDot, summary?.hasRecord == true {
                    PastRecordDotMark()
                }
                if options.showsExpiredFlame, (summary?.expiredCount ?? 0) > 0 {
                    PastExpiredFlameMark()
                }
                if let visibleFace {
                    PastFailureFaceMark(kind: visibleFace)
                        .frame(width: 13, height: 13)
                }
            }
            .frame(height: 13)
        }
        // Keep each marker visually attached to its own date rather than
        // floating toward the next row.
        .padding(.bottom, WeekSpacing.xs)
    }
}

struct PastCompletedCountBadge: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.system(size: 9, weight: .semibold))
            .foregroundColor(.weekyiiOnSuccess)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(Color.accentGreen, in: Capsule())
    }
}

struct PastRecordDotMark: View {
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if skin.isQuenya {
            LotrGlyphView(glyph: .whiteTree)
                .frame(width: 10, height: 10)
                .foregroundStyle(Color(hex: colorScheme == .dark ? "#7EC494" : "#3E6B4E"))
        } else {
            Circle()
                .fill(Color.accentGreen)
                .frame(width: 6, height: 6)
        }
    }
}

struct PastExpiredFlameMark: View {
    var size: CGFloat = 8

    var body: some View {
        Image(systemName: "flame.fill")
            .font(.system(size: size))
            .foregroundStyle(Color.taskDDL)
    }
}

/// Lists only the markers the user turned on, in the same order they are
/// configured in Settings. Hidden entirely when nothing is shown.
struct PastMarkerLegend: View {
    let options: PastMonthMarkerOptions

    var body: some View {
        if !options.isEmpty {
            FlowLayout(spacing: WeekSpacing.lg, lineSpacing: WeekSpacing.xs) {
                if options.showsUnfinishedFace {
                    item(text: PastDayFailureKind.unfinished.legendText) {
                        PastFailureFaceMark(kind: .unfinished).frame(width: 11, height: 11)
                    }
                }
                if options.showsNotStartedFace {
                    item(text: PastDayFailureKind.notStarted.legendText) {
                        PastFailureFaceMark(kind: .notStarted).frame(width: 11, height: 11)
                    }
                }
                if options.showsCompletedCount {
                    item(text: String(localized: "past.month.legend.completed_count", defaultValue: "完成数量")) {
                        PastCompletedCountBadge(count: 3)
                    }
                }
                if options.showsRecordDot {
                    item(text: String(localized: "past.month.legend.record", defaultValue: "有记录")) {
                        PastRecordDotMark()
                    }
                }
                if options.showsExpiredFlame {
                    item(text: String(localized: "past.month.legend.expired", defaultValue: "有过期")) {
                        PastExpiredFlameMark(size: 10)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func item<Mark: View>(text: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 4) {
            mark()
            Text(text)
                .font(.caption)
                .foregroundColor(.textSecondary)
                .lineLimit(1)
        }
    }
}

/// Small frowning face drawn with shapes so it follows the theme's DDL tint
/// (SF Symbols has no sad face). Not-started days use a muted outline.
struct PastFailureFaceMark: View {
    let kind: PastDayFailureKind
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    private var tint: Color {
        kind == .unfinished ? .taskDDL : .textTertiary
    }

    var body: some View {
        if skin.isQuenya {
            let emberColor = Color(hex: colorScheme == .dark ? "#D6705E" : "#A83B2B")
            let mutedDiamond = Color(hex: colorScheme == .dark ? "#998672" : "#7E715E")
            GeometryReader { proxy in
                let side = min(proxy.size.width, proxy.size.height) * 0.56
                Group {
                    if kind == .unfinished {
                        Rectangle()
                            .fill(emberColor)
                    } else {
                        Rectangle()
                            .stroke(mutedDiamond, lineWidth: 1.1)
                    }
                }
                .frame(width: side, height: side)
                .rotationEffect(.degrees(45))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .accessibilityHidden(true)
        } else {
            GeometryReader { proxy in
                let size = min(proxy.size.width, proxy.size.height)
                let line = max(size * 0.1, 1)
                ZStack {
                    Circle()
                        .fill(kind == .unfinished ? tint.opacity(0.18) : Color.clear)
                    Circle()
                        .stroke(tint, lineWidth: line)
                    HStack(spacing: size * 0.22) {
                        Circle().fill(tint).frame(width: size * 0.13, height: size * 0.13)
                        Circle().fill(tint).frame(width: size * 0.13, height: size * 0.13)
                    }
                    .offset(y: -size * 0.1)
                    PastFrownShape()
                        .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                        .frame(width: size * 0.42, height: size * 0.16)
                        .offset(y: size * 0.2)
                }
                .frame(width: size, height: size)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .accessibilityHidden(true)
        }
    }
}

private struct PastAnalyticsExpandedPanel: View {
    let monthStats: PastAnalyticsService.OverviewStats?
    let monthTrendData: [DayTaskDataPoint]
    let monthHeatmapData: [DayHeatmapDataPoint]
    let selectedMonth: Date
    let monthRange: ClosedRange<Date>

    var body: some View {
        VStack(spacing: WeekSpacing.md) {
            if let stats = monthStats {
                PastStatsOverview(stats: stats)
            }
            MonthTrendChart(dataPoints: monthTrendData, month: selectedMonth)
            ContributionHeatmap(data: monthHeatmapData, dateRange: monthRange)
        }
    }
}

private struct PastFrownShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.6)
        )
        return path
    }
}

private struct PastCalendarDay: Identifiable {
    let date: Date
    let isCurrentMonth: Bool

    var id: String { date.dayId + (isCurrentMonth ? "_current" : "_adjacent") }
}

private struct PastWeekDetailView: View {
    let week: WeekModel
    @State private var selectedDayId: String = ""
    @State private var showsWeekAnalytics = true

    @Environment(\.weekyiiReduceMotion) private var reduceMotion
    @Namespace private var pastZoomNamespace
    private let calendar = Calendar(identifier: .iso8601)
    private let analyticsService = PastAnalyticsService()

    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("Md")
        return formatter
    }()
    private static let monthDayWeekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MdE")
        return formatter
    }()

    private var selectedDay: DayModel? {
        sortedDays.first(where: { $0.dayId == selectedDayId }) ?? sortedDays.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                overviewAndDayPickerCard

                if let selectedDay {
                    selectedDayDetailCard(selectedDay)
                }

                weekAnalyticsSection
            }
            .weekPadding(WeekSpacing.base)
        }
        .weekSceneBackground(.armillaryArchive)
        .navigationTitle(week.relativeWeekLabel(referenceDate: Date()))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            initializeDaySelectionIfNeeded()
        }
    }

    private var sortedDays: [DayModel] {
        week.days.sorted { $0.date < $1.date }
    }
    
    private var weekRange: ClosedRange<Date> {
        let start = calendar.startOfDay(for: week.startDate)
        let end = calendar.startOfDay(for: week.endDate)
        return start...end
    }
    
    private var weekStats: PastAnalyticsService.OverviewStats? {
        let stats = analyticsService.getOverviewStats(days: week.days)
        return stats.totalStartedDays > 0 ? stats : nil
    }
    
    private var weekTrendData: [DayTaskDataPoint] {
        let totalTasks = week.days.reduce(0) { $0 + $1.completedTasks.count + $1.expiredCount }
        guard totalTasks > 0 else { return [] }
        let weekStart = calendar.startOfDay(for: week.startDate)
        return analyticsService.getWeekTrendData(days: week.days, weekStart: weekStart)
    }
    
    private var weekHeatmapData: [DayHeatmapDataPoint] {
        let totalTasks = week.days.reduce(0) { $0 + $1.completedTasks.count + $1.expiredCount }
        guard totalTasks > 0 else { return [] }
        return analyticsService.getHeatmapData(days: week.days, startDate: weekRange.lowerBound, endDate: weekRange.upperBound)
    }

    private var completedTasksCount: Int {
        week.days.reduce(0) { $0 + $1.completedTasks.count }
    }

    private var expiredTasksCount: Int {
        week.days.reduce(0) { $0 + $1.expiredCount }
    }

    private var startedDaysCount: Int {
        week.days.filter { [.execute, .completed, .expired].contains($0.status) }.count
    }

    private var overviewAndDayPickerCard: some View {
        WeekCard {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                Text(String(localized: "past.week.summary"))
                    .font(.titleSmall)
                    .foregroundColor(.textPrimary)

                Text(formatDateRange())
                    .font(.bodyMedium)
                    .foregroundColor(.textSecondary)

                HStack(spacing: WeekSpacing.lg) {
                    statBlock(title: String(localized: "past.completed"), value: completedTasksCount, color: .accentGreen)
                    statBlock(title: String(localized: "past.expired"), value: expiredTasksCount, color: .taskDDL)
                    statBlock(title: String(localized: "past.week.started_days"), value: startedDaysCount, color: .weekyiiPrimary)
                }

                Divider()
                    .padding(.vertical, WeekSpacing.xxs)

                HStack(alignment: .firstTextBaseline, spacing: WeekSpacing.sm) {
                    Text(String(localized: "pending.timeline.title"))
                        .font(.bodyMedium.weight(.semibold))
                        .foregroundColor(.textPrimary)

                    Spacer()

                    if let selectedDay {
                        Text(Self.monthDayWeekdayFormatter.string(from: selectedDay.date))
                            .font(.caption)
                            .foregroundColor(.textSecondary)
                    }
                }

                dayPickerStrip
            }
        }
    }

    private func statBlock(title: String, value: Int, color: Color) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.xxs) {
            Text(title)
                .font(.caption)
                .foregroundColor(.textSecondary)
            Text("\(value)")
                .font(.titleMedium)
                .foregroundColor(color)
        }
    }

    private var dayPickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: WeekSpacing.sm) {
                ForEach(sortedDays) { day in
                    dayPickerChip(day)
                }
            }
            .padding(.horizontal, WeekSpacing.xs)
            .padding(.vertical, WeekSpacing.xs)
        }
        .background(Color.backgroundTertiary.opacity(0.5))
        .clipShape(.rect(cornerRadius: WeekRadius.medium))
        .overlay(
            RoundedRectangle(cornerRadius: WeekRadius.medium)
                .stroke(Color.backgroundTertiary, lineWidth: 1)
        )
    }

    private func dayPickerChip(_ day: DayModel) -> some View {
        let isSelected = day.dayId == selectedDay?.dayId
        let hasCompleted = !day.completedTasks.isEmpty

        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                selectedDayId = day.dayId
            }
        } label: {
            VStack(spacing: WeekSpacing.xxs) {
                Text(weekdaySymbol(for: day.date))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(isSelected ? .weekyiiOnPrimary : .textPrimary)

                Text(Self.monthDayFormatter.string(from: day.date))
                    .font(.caption)
                    .foregroundColor(isSelected ? .weekyiiOnPrimary : .textSecondary)

                HStack(spacing: 3) {
                    Circle()
                        .fill(hasCompleted ? (isSelected ? Color.weekyiiOnPrimary : .accentGreen) : .clear)
                        .frame(width: 6, height: 6)

                    if day.expiredCount > 0 {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(isSelected ? Color.weekyiiOnPrimary : .taskDDL)
                    }
                }
                .frame(height: 10)
            }
            .frame(width: 60, height: 70)
            .background(isSelected ? Color.weekyiiPrimary : Color.backgroundSecondary)
            .clipShape(.rect(cornerRadius: WeekRadius.medium))
            .overlay(
                RoundedRectangle(cornerRadius: WeekRadius.medium)
                    .stroke(isSelected ? Color.weekyiiPrimary : Color.backgroundTertiary, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func selectedDayDetailCard(_ day: DayModel) -> some View {
        WeekCard {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                HStack {
                    Text(formatDay(day.date))
                        .font(.titleSmall)
                        .foregroundColor(.textPrimary)
                    Spacer()
                    StatusBadge(status: day.status)
                }

                HStack(spacing: WeekSpacing.lg) {
                    statBlock(title: String(localized: "past.completed"), value: day.completedTasks.count, color: .accentGreen)
                    statBlock(title: String(localized: "past.expired"), value: day.expiredCount, color: .taskDDL)
                }

                if day.completedTasks.isEmpty && day.expiredCount == 0 {
                    Text(String(localized: "past.week.no_records"))
                        .font(.bodyMedium)
                        .foregroundColor(.textSecondary)
                } else {
                    if !day.completedTasks.isEmpty {
                        Text(String(localized: "past.week.completed_list"))
                            .font(.caption)
                            .foregroundColor(.textSecondary)
                        VStack(spacing: WeekSpacing.sm) {
                            ForEach(day.completedTasks) { task in
                                TaskRowView(task: task)
                            }
                        }
                    }

                    if day.expiredCount > 0 {
                        Text(String(format: String(localized: "past.week.expired_count"), day.expiredCount))
                            .font(.caption)
                            .foregroundColor(.taskDDL)
                    }
                }
            }
        }
    }

    private var weekAnalyticsSection: some View {
        VStack(spacing: WeekSpacing.md) {
            WeekCard {
                HStack {
                    VStack(alignment: .leading, spacing: WeekSpacing.xxs) {
                        Text(String(localized: "past.analytics.title", defaultValue: "过去分析"))
                            .font(.titleSmall)
                            .foregroundColor(.textPrimary)
                        Text(String(localized: "past.analytics.subtitle", defaultValue: "趋势、热力与效率统计"))
                            .font(.caption)
                            .foregroundColor(.textSecondary)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showsWeekAnalytics.toggle()
                        }
                    } label: {
                        Image(systemName: showsWeekAnalytics ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Color.weekyiiGradient)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        showsWeekAnalytics
                            ? String(localized: "past.analytics.collapse", defaultValue: "收起分析")
                            : String(localized: "past.analytics.expand", defaultValue: "展开分析")
                    )
                }
            }

            if showsWeekAnalytics {
                if let stats = weekStats {
                    PastStatsOverview(stats: stats)
                }
                WeekTrendChart(dataPoints: weekTrendData)
                ContributionHeatmap(data: weekHeatmapData, dateRange: weekRange)
            }
        }
    }

    private func formatDateRange() -> String {
        let start = Self.monthDayFormatter.string(from: week.startDate)
        let end = Self.monthDayFormatter.string(from: week.endDate)
        return "\(start) - \(end)"
    }

    private func formatDay(_ date: Date) -> String {
        Self.monthDayWeekdayFormatter.string(from: date)
    }

    private func initializeDaySelectionIfNeeded() {
        guard !sortedDays.isEmpty else { return }
        if sortedDays.contains(where: { $0.dayId == selectedDayId }) {
            return
        }
        if let lastRecorded = sortedDays.last(where: { !$0.completedTasks.isEmpty || $0.expiredCount > 0 }) {
            selectedDayId = lastRecorded.dayId
        } else if let firstDay = sortedDays.first {
            selectedDayId = firstDay.dayId
        }
    }

    private func weekdaySymbol(for date: Date) -> String {
        let weekdayIndex = calendar.component(.weekday, from: date) - 1
        let symbols = calendar.veryShortWeekdaySymbols
        if symbols.indices.contains(weekdayIndex) {
            return symbols[weekdayIndex]
        }
        return ""
    }
}
