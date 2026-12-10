import SwiftUI

// MARK: - FrozenZoneView - 冻结区视图（严格模式也支持分区紧凑视图与 Reshuffle 智能重排）

struct FrozenZoneView: View {
    var day: DayModel? = nil
    var viewModel: TodayViewModel? = nil
    let tasks: [TaskItem]
    var showsProjectOrigin: Bool = false
    var showsHabitOrigin: Bool = false
    var onTapTask: ((TaskItem) -> Void)? = nil
    var onPostponeTask: ((TaskItem) -> Void)? = nil

    @AppStorage("weekyii.today.queueCompactGrouped") private var isGroupedCompactMode = true
    @AppStorage("weekyii.today.queueSortStrategy") private var sortStrategyRaw = QueueSortStrategy.bySource.rawValue

    private var currentSortStrategy: QueueSortStrategy {
        QueueSortStrategy(rawValue: sortStrategyRaw) ?? .bySource
    }

    var body: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
            if let day, let viewModel {
                // Header row with layout switcher + Reshuffle (tap cycles, long-press menu)
                HStack(spacing: 4) {
                    WeekSectionHeader(
                        systemImage: "snowflake",
                        title: String(localized: "frozen.title"),
                        count: tasks.count,
                        tint: .weekyiiPrimary
                    )

                    Spacer(minLength: 4)

                    if !tasks.isEmpty {
                        QueueLayoutToggleButton(isGroupedCompact: $isGroupedCompactMode)

                        QueueReshuffleButton(
                            strategy: currentSortStrategy,
                            isEnabled: tasks.count > 1,
                            onSelect: { strategy in
                                sortStrategyRaw = strategy.rawValue
                                withAnimation(.snappy(duration: 0.26)) {
                                    try? viewModel.reshuffleQueue(using: strategy)
                                }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                        )
                    }
                }

                if !tasks.isEmpty {
                    QueueIntensityTelemetryBar(
                        day: day,
                        queuedTasks: tasks,
                        activeStrategy: currentSortStrategy
                    )
                }
            }

            if tasks.isEmpty {
                Text(String(localized: "zone.frozen.empty"))
                    .font(.bodyMedium)
                    .foregroundColor(.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .weekPaddingVertical(WeekSpacing.md)
            } else if isGroupedCompactMode {
                QueueGroupedSectionList(
                    tasks: tasks,
                    sortStrategy: currentSortStrategy,
                    canEdit: false,
                    onTapTask: { task in
                        onTapTask?(task)
                    },
                    onPromoteToFocus: nil,
                    onPostponeTask: onPostponeTask,
                    onMoveToSuspendedBox: nil
                )
            } else {
                ForEach(tasks) { task in
                    TaskCard(
                        task: task,
                        showStatus: false,
                        showsProjectOrigin: showsProjectOrigin,
                        showsHabitOrigin: showsHabitOrigin,
                        onTap: {
                            onTapTask?(task)
                        }
                    )
                    .contextMenu {
                        if let onPostponeTask {
                            Button("后移任务", systemImage: "calendar.badge.clock") {
                                onPostponeTask(task)
                            }
                        }
                    }
                }
            }
        }
    }
}
