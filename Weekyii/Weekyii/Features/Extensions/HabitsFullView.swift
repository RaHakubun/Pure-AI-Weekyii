import SwiftUI

// MARK: - Habits Full View - 习惯管理页

struct HabitsFullView: View {
    @State private var viewModel: HabitViewModel
    @State private var showingEditor = false
    @State private var showingQuotaPaywall = false
    @State private var errorMessage: String?
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var settings: UserSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.themeSkin) private var skin
    @Environment(\.themePaletteIdentity) private var paletteIdentity
    @Environment(\.colorScheme) private var colorScheme

    init(viewModel: HabitViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        let _ = paletteIdentity
        ScrollView {
            VStack(spacing: WeekSpacing.lg) {
                progressCard

                if viewModel.activeHabits.isEmpty && viewModel.archivedHabits.isEmpty {
                    emptyState
                } else {
                    if !viewModel.activeHabits.isEmpty {
                        activeHabitsSection(
                            title: String(localized: "habits.section.active", defaultValue: "进行中"),
                            habits: viewModel.activeHabits
                        )
                    }
                    if !viewModel.archivedHabits.isEmpty {
                        archivedHabitsSection(
                            title: String(localized: "habits.archived.section", defaultValue: "已停用"),
                            habits: viewModel.archivedHabits
                        )
                    }
                }
            }
            .padding(.horizontal, WeekSpacing.base)
            .padding(.vertical, WeekSpacing.md)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .weekSceneBackground(.nebulaConstellations)
        .navigationTitle(String(localized: "habits.title", defaultValue: "我的习惯"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("habitsFullView")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if VIPQuotaPolicy.canCreateHabit(activeHabitCount: viewModel.activeHabits.count, hasVIP: settings.hasVIPAccess) {
                        showingEditor = true
                    } else {
                        showingQuotaPaywall = true
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.accentGreen)
                }
                .buttonStyle(ScaleButtonStyle())
                .accessibilityLabel(String(localized: "habits.empty.action", defaultValue: "新建习惯"))
                .accessibilityIdentifier("habitsToolbarCreateButton")
            }
        }
        .sheet(isPresented: $showingEditor, onDismiss: {
            viewModel.refresh()
        }) {
            HabitEditorSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showingQuotaPaywall) {
            NavigationStack {
                VIPServiceView(highlightedFeature: .unlimitedExtensions, showsCloseButton: true)
            }
            .environment(PurchaseService.shared)
        }
        .onAppear {
            viewModel.refresh()
        }
        .refreshOnStateTransitions(using: appState) {
            viewModel.refresh()
        }
        .onChange(of: viewModel.errorMessage) { _, newValue in
            if let newValue { errorMessage = newValue }
        }
        .alert(String(localized: "alert.title"), isPresented: Binding(get: {
            errorMessage != nil
        }, set: { newValue in
            if !newValue { errorMessage = nil }
        })) {
            Button(String(localized: "action.ok"), role: .cancel) { }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Today & Weekly Dashboard

    private var todayProgress: (completed: Int, scheduled: Int) {
        var completed = 0
        var scheduled = 0
        for habit in viewModel.activeHabits {
            let status = viewModel.statistics(for: habit).todayStatus
            guard status != .notScheduled else { continue }
            scheduled += 1
            if status == .completed { completed += 1 }
        }
        return (completed, scheduled)
    }

    private var bestCurrentStreak: Int {
        viewModel.activeHabits.map { viewModel.statistics(for: $0).currentStreak }.max() ?? 0
    }

    private var totalCompletions: Int {
        viewModel.activeHabits.reduce(0) { $0 + viewModel.statistics(for: $1).completedCount }
    }

    /// Per-day summary across all active habits for the current ISO week.
    private var weeklyAggregateDays: [(isoWeekday: Int, isToday: Bool, completed: Int, scheduled: Int)] {
        let allWeeks = viewModel.activeHabits.map { HabitWeekStripDay.currentWeek(for: $0) }
        let todayStart = Date().startOfDay
        let weekStart = todayStart.startOfWeek
        return (0..<7).map { offset in
            let date = weekStart.addingDays(offset).startOfDay
            let isToday = date.dayId == todayStart.dayId
            var scheduled = 0
            var completed = 0
            for week in allWeeks where offset < week.count {
                switch week[offset].state {
                case .completed:
                    scheduled += 1
                    completed += 1
                case .missed, .pendingToday, .upcoming:
                    scheduled += 1
                case .rest:
                    break
                }
            }
            return (date.isoWeekday, isToday, completed, scheduled)
        }
    }

    private var progressCard: some View {
        let progress = todayProgress
        let fraction: Double = progress.scheduled == 0 ? 0 : Double(progress.completed) / Double(progress.scheduled)
        let percent = Int((fraction * 100).rounded())
        let isTerminal = settings.selectedTheme == .terminal

        return VStack(alignment: .leading, spacing: WeekSpacing.md) {
            HStack(alignment: .center, spacing: WeekSpacing.md) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "habits.visual.today", defaultValue: "今日完成"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.textSecondary)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(progress.completed)")
                            .font(.system(size: 32, weight: .bold, design: skin.typography.bodyDesign))
                            .foregroundStyle(Color.accentGreen)
                            .monospacedDigit()
                        Text("/ \(progress.scheduled)")
                            .font(.system(size: 18, weight: .semibold, design: skin.typography.bodyDesign))
                            .foregroundStyle(Color.textSecondary)
                            .monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text(String(format: String(localized: "habits.today.progress", defaultValue: "今日完成 %lld/%lld"), locale: Locale.current, Int64(progress.completed), Int64(progress.scheduled))))

                    HStack(spacing: 8) {
                        dashboardMetricChip(
                            icon: "repeat",
                            text: String(
                                format: String(localized: "habits.dashboard.active_count", defaultValue: "%lld 个进行中"),
                                locale: Locale.current,
                                Int64(viewModel.activeHabits.count)
                            )
                        )
                        if bestCurrentStreak > 0 {
                            dashboardMetricChip(
                                icon: "flame.fill",
                                text: String(
                                    format: String(localized: "habits.dashboard.best_streak", defaultValue: "连胜 %lld 天"),
                                    locale: Locale.current,
                                    Int64(bestCurrentStreak)
                                ),
                                tint: .accentOrange
                            )
                        } else if totalCompletions > 0 {
                            dashboardMetricChip(
                                icon: "checkmark.circle.fill",
                                text: String(
                                    format: String(localized: "habits.dashboard.total_done", defaultValue: "累计 %lld 次"),
                                    locale: Locale.current,
                                    Int64(totalCompletions)
                                ),
                                tint: .accentGreen
                            )
                        }
                    }
                }

                Spacer(minLength: WeekSpacing.sm)

                if isTerminal {
                    terminalProgressBlock(fraction: fraction, percent: percent)
                } else {
                    ZStack {
                        Circle()
                            .stroke(Color.accentGreen.opacity(colorScheme == .dark ? 0.22 : 0.16), lineWidth: 6.5)
                        Circle()
                            .trim(from: 0, to: min(max(fraction, 0), 1))
                            .stroke(
                                Color.accentGreen,
                                style: StrokeStyle(lineWidth: 6.5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: fraction)

                        Text("\(percent)%")
                            .font(.system(size: 14, weight: .bold, design: skin.typography.bodyDesign))
                            .foregroundStyle(Color.textPrimary)
                            .monospacedDigit()
                    }
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                }
            }

            if !viewModel.activeHabits.isEmpty {
                Rectangle()
                    .fill(Color.accentGreen.opacity(colorScheme == .dark ? 0.22 : 0.16))
                    .frame(height: 0.75)

                weeklyOverviewStrip
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(WeekSpacing.base)
        .extensionAccentSurface(.accentGreen)
    }

    private func dashboardMetricChip(icon: String, text: String, tint: Color = .textSecondary) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.caption2.weight(.medium))
                .foregroundStyle(Color.textSecondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Color.backgroundSecondary.opacity(colorScheme == .dark ? 0.55 : 0.72),
            in: Capsule()
        )
    }

    private func terminalProgressBlock(fraction: Double, percent: Int) -> some View {
        let filled = Int((fraction * 6).rounded())
        let bar = String(repeating: "█", count: min(6, max(0, filled)))
            + String(repeating: "░", count: max(0, 6 - min(6, max(0, filled))))
        return VStack(alignment: .trailing, spacing: 3) {
            Text("[\(bar)]")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.accentGreen)
            Text("\(percent)%")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.textSecondary)
        }
    }

    private var weeklyOverviewStrip: some View {
        let days = weeklyAggregateDays
        return HStack(spacing: 6) {
            ForEach(days, id: \.isoWeekday) { day in
                let ratio: CGFloat = day.scheduled == 0 ? 0 : CGFloat(day.completed) / CGFloat(day.scheduled)
                VStack(spacing: 5) {
                    ZStack(alignment: .bottom) {
                        Capsule()
                            .fill(Color.accentGreen.opacity(colorScheme == .dark ? 0.16 : 0.12))
                            .frame(width: 8, height: 22)
                        if ratio > 0 {
                            Capsule()
                                .fill(Color.accentGreen)
                                .frame(width: 8, height: max(6, 22 * ratio))
                        } else if day.isToday && day.scheduled > 0 {
                            Circle()
                                .strokeBorder(Color.accentGreen.opacity(0.75), lineWidth: 1.5)
                                .frame(width: 8, height: 8)
                        }
                    }
                    Text(WeekyiiWeekday.localizedSymbol(for: day.isoWeekday))
                        .font(.system(size: 10, weight: day.isToday ? .bold : .medium))
                        .foregroundStyle(day.isToday ? Color.accentGreen : Color.textTertiary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Active Habits (Individual Rhythm Cards)

    private func activeHabitsSection(title: String, habits: [HabitModel]) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.sm + 2) {
            HStack {
                Text(title)
                    .font(.titleSmall)
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                Text("\(habits.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.textTertiary)
                    .monospacedDigit()
            }

            VStack(spacing: WeekSpacing.md) {
                ForEach(habits) { habit in
                    activeHabitCard(habit)
                }
            }
        }
    }

    private func activeHabitCard(_ habit: HabitModel) -> some View {
        let stats = viewModel.statistics(for: habit)
        let weekDays = HabitWeekStripDay.currentWeek(for: habit)

        return NavigationLink {
            HabitDetailView(habit: habit, viewModel: viewModel)
        } label: {
            VStack(alignment: .leading, spacing: WeekSpacing.md) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                        habitIdentity(habit, stats: stats)
                        HabitTodayStatusChip(status: stats.todayStatus)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(alignment: .center, spacing: WeekSpacing.md) {
                        habitIdentity(habit, stats: stats)
                        Spacer(minLength: WeekSpacing.xs)
                        HStack(spacing: 6) {
                            HabitTodayStatusChip(status: stats.todayStatus)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.textTertiary.opacity(0.75))
                        }
                    }
                }

                habitCardWeekStrip(days: weekDays, accent: habit.habitColor)
            }
            .padding(WeekSpacing.md + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .modifier(HabitCardSurfaceModifier(accent: habit.habitColor))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("habitRow_\(habit.id.uuidString)")
    }

    private func habitCardWeekStrip(days: [HabitWeekStripDay], accent: Color) -> some View {
        let slotRadius = max(WeekRadius.small, 8)
        return HStack(spacing: 6) {
            ForEach(days) { day in
                VStack(spacing: 5) {
                    Text(WeekyiiWeekday.localizedSymbol(for: day.isoWeekday))
                        .font(.system(size: 10, weight: day.isToday ? .semibold : .medium))
                        .foregroundStyle(day.isToday ? Color.textPrimary : Color.textSecondary)

                    habitDayMark(for: day.state, accent: accent)
                        .frame(width: 18, height: 18)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background {
                    let shape = RoundedRectangle(cornerRadius: slotRadius, style: .continuous)
                    if day.isToday {
                        shape
                            .fill(accent.opacity(colorScheme == .dark ? 0.18 : 0.10))
                            .overlay {
                                shape.strokeBorder(accent.opacity(0.45), lineWidth: 1)
                            }
                    } else {
                        shape.fill(Color.backgroundTertiary.opacity(colorScheme == .dark ? 0.45 : 0.52))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func habitDayMark(for state: HabitWeekStripDay.State, accent: Color) -> some View {
        switch state {
        case .completed:
            ZStack {
                Circle().fill(accent)
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 16, height: 16)
        case .missed:
            ZStack {
                Circle()
                    .fill(Color.taskDDL.opacity(colorScheme == .dark ? 0.24 : 0.14))
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(Color.taskDDL)
            }
            .frame(width: 16, height: 16)
        case .pendingToday:
            Circle()
                .stroke(accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 3]))
                .padding(1)
        case .upcoming:
            Circle()
                .strokeBorder(Color.textTertiary.opacity(0.28), lineWidth: 1.25)
                .frame(width: 9, height: 9)
        case .rest:
            Capsule()
                .fill(Color.textTertiary.opacity(0.26))
                .frame(width: 8, height: 2)
        }
    }

    // MARK: - Archived Habits (Compact Grouped List)

    private func archivedHabitsSection(title: String, habits: [HabitModel]) -> some View {
        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            Text(title)
                .font(.titleSmall)
                .foregroundStyle(Color.textSecondary)

            VStack(spacing: 0) {
                ForEach(habits) { habit in
                    let stats = viewModel.statistics(for: habit)
                    NavigationLink {
                        HabitDetailView(habit: habit, viewModel: viewModel)
                    } label: {
                        HStack(spacing: WeekSpacing.md) {
                            habitIdentity(habit, stats: stats)
                            Spacer(minLength: WeekSpacing.sm)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.textTertiary)
                        }
                        .padding(.horizontal, WeekSpacing.md)
                        .padding(.vertical, WeekSpacing.md)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("habitRow_\(habit.id.uuidString)")

                    if habit.id != habits.last?.id {
                        Divider()
                            .padding(.leading, 60)
                    }
                }
            }
            .background(Color.backgroundSecondary)
            .clipShape(RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
                    .stroke(Color.backgroundTertiary, lineWidth: 1)
            )
            .opacity(0.82)
        }
    }

    // MARK: - Identity Row

    private func habitIdentity(_ habit: HabitModel, stats: HabitStatistics) -> some View {
        HStack(alignment: .center, spacing: WeekSpacing.md) {
            Image(systemName: habit.iconName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(habit.habitColor)
                .frame(width: 38, height: 38)
                .background(
                    habit.habitColor.opacity(colorScheme == .dark ? 0.22 : 0.14),
                    in: RoundedRectangle(cornerRadius: max(WeekRadius.small, 11), style: .continuous)
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(habit.name)
                    .font(.system(size: 16, weight: .semibold, design: skin.typography.bodyDesign))
                    .foregroundStyle(habit.isActive ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Text(habit.scheduleSummary)
                        .font(.caption)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                    if let rate = stats.completionRatePercent, stats.totalRecordedCount >= 2 {
                        Text("· \(rate)%")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(habit.habitColor)
                            .monospacedDigit()
                    }
                    streakChip(stats.currentStreak)
                }
            }
        }
    }

    @ViewBuilder
    private func streakChip(_ streak: Int) -> some View {
        if streak > 0 {
            HStack(spacing: 3) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 9, weight: .semibold))
                Text(
                    String(
                        format: String(localized: "habit.stats.days %lld", defaultValue: "%lld 天"),
                        locale: Locale.current,
                        Int64(streak)
                    )
                )
                .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(Color.accentOrange)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Color.accentOrange.opacity(0.14), in: Capsule())
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        WeekCard {
            VStack(spacing: WeekSpacing.xl) {
                Image(systemName: "repeat.circle.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(Color.accentGreen)

                VStack(spacing: WeekSpacing.sm) {
                    Text(String(localized: "habits.empty.title", defaultValue: "还没有习惯"))
                        .font(.titleMedium)
                        .foregroundColor(.textPrimary)

                    Text(String(localized: "habits.subtitle", defaultValue: "习惯按重复计划在当天自动加入草稿区"))
                        .font(.bodyMedium)
                        .foregroundColor(.textSecondary)
                        .multilineTextAlignment(.center)
                }

                Button {
                    showingEditor = true
                } label: {
                    HStack(spacing: WeekSpacing.xs) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 16))
                        Text(String(localized: "habits.empty.action", defaultValue: "新建习惯"))
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(.weekyiiOnSuccess)
                    .padding(.horizontal, WeekSpacing.xl)
                    .padding(.vertical, WeekSpacing.md)
                    .background(Color.accentGreen)
                    .clipShape(Capsule())
                    .weekSoftShadow(color: Color.accentGreen.opacity(0.3), radius: 8, x: 0, y: 4)
                }
                .accessibilityIdentifier("habitsEmptyCreateButton")
                .buttonStyle(ScaleButtonStyle())
            }
            .frame(maxWidth: .infinity)
            .weekPaddingVertical(WeekSpacing.xl)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("habitsEmptyState")
    }
}

// MARK: - Theme-Aware Habit Card Surface

private struct HabitCardSurfaceModifier: ViewModifier {
    let accent: Color
    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        if let card = skin.card {
            content.themedSurface(
                card,
                tint: card.tintsWithAccent ? accent : nil,
                tintOpacity: colorScheme == .dark ? 0.10 : 0.08
            )
        } else {
            let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            content
                .background(Color.backgroundSecondary, in: shape)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(
                        colorScheme == .dark
                            ? Color.white.opacity(0.08)
                            : Color.textPrimary.opacity(0.06),
                        lineWidth: 0.75
                    )
                }
                .weekSoftShadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.03),
                    radius: 2,
                    y: 1
                )
                .weekSoftShadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.06),
                    radius: 12,
                    y: 5
                )
        }
    }
}

// MARK: - HabitTodayStatusChip

/// 今日状态 chip，HabitsFullView 与 HabitDetailView 共用。
struct HabitTodayStatusChip: View {
    let status: HabitTodayStatus

    var body: some View {
        let presentation = presentation
        return Text(presentation.text)
            .font(.caption2.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(presentation.tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(presentation.tint.opacity(0.12), in: Capsule())
    }

    private var presentation: (text: String, tint: Color) {
        switch status {
        case .completed:
            return (String(localized: "habit.today.completed", defaultValue: "今日已完成"), .accentGreen)
        case .pending:
            return (String(localized: "habit.today.pending", defaultValue: "今日待完成"), .accentOrange)
        case .missed:
            return (String(localized: "habit.today.missed", defaultValue: "今日已中断"), .taskDDL)
        case .notScheduled:
            return (String(localized: "habit.today.not_scheduled", defaultValue: "今日无需"), .textTertiary)
        }
    }
}
