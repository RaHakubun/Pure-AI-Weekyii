import XCTest
import SwiftData
@testable import Weekyii

final class StateMachineTests: XCTestCase {
    private var container: ModelContainer!
    private static let sharedViewModelSettings = UserSettings()
    private static var retainedTodayViewModels: [TodayViewModel] = []
    private static var retainedWeekViewModels: [WeekViewModel] = []
    // Deallocating an @MainActor class from a test crashes the process on the
    // iOS 26.2 simulator (isolated-deinit back-deploy shim double-free);
    // reconcile tests keep the coordinator alive for the whole run.
    private static var retainedCoordinators: [AppHealthCoordinator] = []

    private final class TestAppState: AppStateStore {
        var systemStartDate: Date?
        var lastProcessedDate: Date?
        var lastRolloverAt: Date?
        var runtimeErrorMessage: String?
        var stateTransitionRevision: Int = 0

        func save() {}

        func markProcessed(at date: Date) {
            let calendar = Calendar(identifier: .iso8601)
            lastProcessedDate = calendar.startOfDay(for: date)
            lastRolloverAt = date
        }

        func markRollover(at date: Date) {
            lastRolloverAt = date
        }

        func incrementDaysStarted() {}

        func bumpStateTransitionRevision() {
            stateTransitionRevision += 1
        }
    }

    private final class TestNotificationService: NotificationScheduling {
        struct KillTimeSnapshot {
            let dayID: String
            let status: DayStatus
            let unfinishedCount: Int
        }

        var scheduledKillTimeSnapshots: [KillTimeSnapshot] = []
        var cancelledKillTimeDayIDs: [String] = []
        var removedDeliveredKillTimeDayIDs: [String] = []

        func scheduleKillTimeNotification(for day: DayModel, reminderMinutes: Int, fixedReminder: DateComponents?) {
            scheduledKillTimeSnapshots.append(
                KillTimeSnapshot(
                    dayID: day.dayId,
                    status: day.status,
                    unfinishedCount: day.sortedDraftTasks.count + day.frozenTasks.count + (day.focusTask == nil ? 0 : 1)
                )
            )
        }

        func cancelKillTimeNotification(for day: DayModel) {
            cancelledKillTimeDayIDs.append(day.dayId)
        }

        func removeDeliveredKillTimeNotifications(for day: DayModel) {
            removedDeliveredKillTimeDayIDs.append(day.dayId)
        }

        func scheduleSuspendedTaskNotifications(for task: SuspendedTaskItem) {}
        func cancelSuspendedTaskNotifications(for task: SuspendedTaskItem) {}
    }

    private struct TestSettings: KillTimeSettings, NotificationSettingsReadable, LiveActivityThemeReadable {
        var defaultKillTimeHour: Int = 23
        var defaultKillTimeMinute: Int = 45
        var killTimeReminderMinutes: Int = 15
        var fixedReminderEnabled: Bool = false
        var fixedReminderHour: Int = 9
        var fixedReminderMinute: Int = 0
        var selectedThemeRaw: String = "system"
        var appearanceModeRaw: String = "system"
        var premiumThemeUnlocked: Bool = false
    }

    @MainActor
    private struct NoopLiveActivityService: LiveActivityManaging {
        func reconcile(
            modelContext: ModelContext,
            now: Date,
            selectedThemeRaw: String,
            appearanceModeRaw: String,
            premiumThemeUnlocked: Bool
        ) {}

        func reconcileImmediately(
            modelContext: ModelContext,
            now: Date,
            selectedThemeRaw: String,
            appearanceModeRaw: String,
            premiumThemeUnlocked: Bool
        ) async {}

        func endAll() {}
    }

    @MainActor
    private final class RecordingLiveActivityService: LiveActivityManaging {
        var immediateReconcileCount: Int = 0
        var onImmediateReconcile: ((Int) -> Void)?

        func reconcile(
            modelContext: ModelContext,
            now: Date,
            selectedThemeRaw: String,
            appearanceModeRaw: String,
            premiumThemeUnlocked: Bool
        ) {}

        func reconcileImmediately(
            modelContext: ModelContext,
            now: Date,
            selectedThemeRaw: String,
            appearanceModeRaw: String,
            premiumThemeUnlocked: Bool
        ) async {
            immediateReconcileCount += 1
            onImmediateReconcile?(immediateReconcileCount)
        }

        func endAll() {}
    }

    private final class MutableTimeProvider: TimeProviding {
        private let iso8601Calendar = Calendar(identifier: .iso8601)
        var mockDate: Date

        init(mockDate: Date) {
            self.mockDate = mockDate
        }

        var now: Date { mockDate }

        var today: Date {
            iso8601Calendar.startOfDay(for: mockDate)
        }

        var currentWeekId: String {
            let week = iso8601Calendar.component(.weekOfYear, from: mockDate)
            let year = iso8601Calendar.component(.yearForWeekOfYear, from: mockDate)
            return String(format: "%04d-W%02d", year, week)
        }
    }

    private static func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            WeekModel.self,
            DayModel.self,
            TaskItem.self,
            TaskStep.self,
            TaskAttachment.self,
            ProjectModel.self,
            SuspendedTaskItem.self,
            TaskTypeDefinition.self,
            HabitModel.self,
            HabitDayRecord.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: config)
    }

    @MainActor
    override func setUpWithError() throws {
        try super.setUpWithError()
        container = try Self.makeContainer()
    }

    @MainActor
    override func tearDownWithError() throws {
        container = nil
        try super.tearDownWithError()
    }

    private func makeAppState() -> TestAppState {
        TestAppState()
    }

    private func makeSettings(hour: Int = 23, minute: Int = 45) -> TestSettings {
        TestSettings(defaultKillTimeHour: hour, defaultKillTimeMinute: minute)
    }

    private static func retainTodayViewModelForTestLifetime(_ viewModel: TodayViewModel) {
        retainedTodayViewModels.append(viewModel)
    }

    private static func retainCoordinatorForTestLifetime(_ coordinator: AppHealthCoordinator) {
        retainedCoordinators.append(coordinator)
    }

    private static func retainWeekViewModelForTestLifetime(_ viewModel: WeekViewModel) {
        retainedWeekViewModels.append(viewModel)
    }

    private func makeUserSettings(executionMode: ExecutionMode) -> UserSettings {
        let suiteName = "StateMachineTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let settings = UserSettings(defaults: defaults)
        settings.defaultExecutionMode = executionMode
        // Flexible mode is VIP; these tests exercise the mode itself, so grant access.
        settings.premiumThemeUnlocked = executionMode == .flexible
        settings.vipAccessResolved = executionMode == .flexible
        return settings
    }

    @MainActor
    func test_reconcileExpiresStaleDaysAndInitializesRolloverState() throws {
        // Pick a Wednesday anchor so "yesterday" (Tuesday) is always inside the same ISO week,
        // preventing false failures when tests run on Mondays.
        let iso = Calendar(identifier: .iso8601)
        let wednesday = iso.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 12))!
        let now = wednesday
        let yesterday = iso.date(byAdding: .day, value: -1, to: now)!
        let week = WeekCalculator().makeWeek(for: now, status: .present)
        let yesterdayDay = try XCTUnwrap(week.days.first(where: { $0.dayId == yesterday.dayId }))
        yesterdayDay.status = .execute
        yesterdayDay.tasks.append(TaskItem(title: "unfinished", order: 1, zone: .focus))
        container.mainContext.insert(week)

        let appState = makeAppState()
        let machine = StateMachine(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: .shared,
            appState: appState,
            userSettings: makeSettings()
        )

        let report = machine.reconcile(now: now, force: true)

        XCTAssertEqual(report.staleDaysExpiredCount, 1)
        XCTAssertEqual(yesterdayDay.status, .expired)
        XCTAssertEqual(appState.systemStartDate, now.startOfDay)
        XCTAssertEqual(appState.lastProcessedDate, now.startOfDay)
        XCTAssertNotNil(appState.lastRolloverAt)
    }

    @MainActor
    func test_crossDay_executeToExpired() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let calendar = Calendar(identifier: .iso8601)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date())!

        let week = WeekCalculator().makeWeek(for: yesterday, status: .present)
        context.insert(week)

        let day = week.days.first { $0.dayId == yesterday.dayId }!
        day.status = .execute
        day.tasks.append(TaskItem(title: "A", order: 1, zone: .focus))
        day.tasks.append(TaskItem(title: "B", order: 2, zone: .frozen))
        try context.save()

        let mockTime = MockTimeProvider(mockDate: Date())
        let machine = StateMachine(modelContainer: container, timeProvider: mockTime, notificationService: .shared, appState: appState, userSettings: makeSettings())
        appState.lastProcessedDate = calendar.startOfDay(for: yesterday)

        machine.processStateTransitions()

        XCTAssertEqual(day.status, .expired)
        XCTAssertEqual(day.expiredCount, 2)
    }

    @MainActor
    func test_stateMachineLifecycle_withoutRun() {
        let _ = StateMachine(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: Date()),
            notificationService: .shared,
            appState: makeAppState(),
            userSettings: makeSettings()
        )
        XCTAssertTrue(true)
    }

    @MainActor
    func test_crossDay_draftToExpired() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let calendar = Calendar(identifier: .iso8601)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date())!

        let week = WeekCalculator().makeWeek(for: yesterday, status: .present)
        context.insert(week)

        let day = week.days.first { $0.dayId == yesterday.dayId }!
        day.status = .draft
        try context.save()

        let mockTime = MockTimeProvider(mockDate: Date())
        let machine = StateMachine(modelContainer: container, timeProvider: mockTime, notificationService: .shared, appState: appState, userSettings: makeSettings())
        appState.lastProcessedDate = calendar.startOfDay(for: yesterday)

        machine.processStateTransitions()

        XCTAssertEqual(day.status, .expired)
        XCTAssertEqual(day.expiredCount, 0)
    }

    @MainActor
    func test_crossWeek_presentToPast() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let calendar = Calendar(identifier: .iso8601)
        let lastWeekDate = calendar.date(byAdding: .day, value: -7, to: Date())!

        let week = WeekCalculator().makeWeek(for: lastWeekDate, status: .present)
        context.insert(week)
        try context.save()

        let mockTime = MockTimeProvider(mockDate: Date())
        let machine = StateMachine(modelContainer: container, timeProvider: mockTime, notificationService: .shared, appState: appState, userSettings: makeSettings())

        machine.processStateTransitions()

        XCTAssertEqual(week.status, .past)
    }

    @MainActor
    func test_crossWeek_archivesStalePendingWeek() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let now = DateComponents(
            calendar: Calendar(identifier: .iso8601),
            timeZone: TimeZone(secondsFromGMT: 8 * 60 * 60),
            year: 2026,
            month: 6,
            day: 21,
            hour: 13,
            minute: 14
        ).date!
        let stalePendingWeek = WeekCalculator().makeWeek(for: now.addingDays(-14), status: .pending)
        let currentWeek = WeekCalculator().makeWeek(for: now, status: .present)
        let futurePendingWeek = WeekCalculator().makeWeek(for: now.addingDays(7), status: .pending)
        context.insert(stalePendingWeek)
        context.insert(currentWeek)
        context.insert(futurePendingWeek)
        try context.save()

        let machine = StateMachine(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: .shared,
            appState: appState,
            userSettings: makeSettings()
        )

        let report = machine.reconcile(now: now, force: true)

        XCTAssertEqual(stalePendingWeek.status, .past)
        XCTAssertEqual(currentWeek.status, .present)
        XCTAssertEqual(futurePendingWeek.status, .pending)
        XCTAssertEqual(report.crossWeekAdjustedCount, 1)
    }

    @MainActor
    func test_weekViewModel_refresh_promotesCurrentPendingWeekToPresent() throws {
        let context = container.mainContext
        let now = Date()
        let currentWeekId = now.weekId
        let pendingWeek = WeekCalculator().makeWeek(for: now, status: .pending)
        context.insert(pendingWeek)
        try context.save()

        let viewModel = WeekViewModel(modelContext: context, timeProvider: MockTimeProvider(mockDate: now))
        Self.retainWeekViewModelForTestLifetime(viewModel)
        viewModel.refresh()

        let weeks = try context.fetch(FetchDescriptor<WeekModel>())
        XCTAssertEqual(weeks.filter { $0.weekId == currentWeekId }.count, 1)
        XCTAssertEqual(weeks.first { $0.weekId == currentWeekId }?.status, .present)
    }

    @MainActor
    func test_todayViewModel_refresh_promotesCurrentPendingWeekToPresent() throws {
        let context = container.mainContext
        let now = Date()
        let currentWeekId = now.weekId
        let pendingWeek = WeekCalculator().makeWeek(for: now, status: .pending)
        context.insert(pendingWeek)
        try context.save()

        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: TestNotificationService(),
            appState: makeAppState(),
            userSettings: Self.sharedViewModelSettings
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()

        let weeks = try context.fetch(FetchDescriptor<WeekModel>())
        XCTAssertEqual(weeks.filter { $0.weekId == currentWeekId }.count, 1)
        XCTAssertEqual(weeks.first { $0.weekId == currentWeekId }?.status, .present)
    }

    @MainActor
    func test_crossWeek_prefersCurrentPresentWeekWhenDuplicatePresentWeeksExist() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let calendar = Calendar(identifier: .iso8601)
        let today = calendar.startOfDay(for: Date())
        let lastWeek = calendar.date(byAdding: .weekOfYear, value: -1, to: today)!

        let oldPresentWeek = WeekCalculator().makeWeek(for: lastWeek, status: .present)
        let currentPresentWeek = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(oldPresentWeek)
        context.insert(currentPresentWeek)
        try context.save()

        let mockTime = MockTimeProvider(mockDate: today)
        let machine = StateMachine(modelContainer: container, timeProvider: mockTime, notificationService: .shared, appState: appState, userSettings: makeSettings())

        machine.processStateTransitions()

        XCTAssertEqual(currentPresentWeek.status, .present)
        XCTAssertEqual(oldPresentWeek.status, .past)
    }

    @MainActor
    func test_crossWeek_promotesExistingCurrentPastWeekToPresent() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let today = Date().startOfDay

        let archivedCurrentWeek = WeekCalculator().makeWeek(for: today, status: .past)
        context.insert(archivedCurrentWeek)
        try context.save()

        let mockTime = MockTimeProvider(mockDate: today)
        let machine = StateMachine(modelContainer: container, timeProvider: mockTime, notificationService: .shared, appState: appState, userSettings: makeSettings())

        machine.processStateTransitions()

        XCTAssertEqual(archivedCurrentWeek.status, .present)
        let weeks = (try? context.fetch(FetchDescriptor<WeekModel>())) ?? []
        XCTAssertEqual(weeks.filter { $0.status == .present }.count, 1)
        XCTAssertEqual(weeks.count, 1)
    }

    @MainActor
    func test_killTime_executeToExpired() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let today = Date().startOfDay

        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)

        let day = week.days.first { $0.dayId == today.dayId }!
        day.status = .execute
        day.killTimeHour = 0
        day.killTimeMinute = 0
        day.tasks.append(TaskItem(title: "A", order: 1, zone: .focus))
        try context.save()

        let mockTime = MockTimeProvider(mockDate: Date())
        let machine = StateMachine(modelContainer: container, timeProvider: mockTime, notificationService: .shared, appState: appState, userSettings: makeSettings())
        appState.lastProcessedDate = today

        machine.processStateTransitions()

        XCTAssertEqual(day.status, .expired)
    }

    @MainActor
    func test_killTime_draftToExpiredWithoutStart() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let today = Date().startOfDay

        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)

        let day = week.days.first { $0.dayId == today.dayId }!
        day.status = .draft
        day.killTimeHour = 0
        day.killTimeMinute = 0
        day.tasks.append(TaskItem(title: "A", order: 1, zone: .draft))
        try context.save()

        let mockTime = MockTimeProvider(mockDate: Date())
        let machine = StateMachine(modelContainer: container, timeProvider: mockTime, notificationService: .shared, appState: appState, userSettings: makeSettings())
        appState.lastProcessedDate = today

        machine.processStateTransitions()

        XCTAssertEqual(day.status, .expired)
        XCTAssertEqual(day.expiredCount, 0)
        XCTAssertEqual(day.tasks.map(\.title), ["A"])
        XCTAssertTrue(day.sortedDraftTasks.isEmpty)
    }

    @MainActor
    func test_changeKillTime_commitsNormalSameDayEditWithMatchingSnapshot() throws {
        let now = try makeKillTimeTestDate(year: 2026, month: 10, day: 16, hour: 10, minute: 0)
        let fixture = try makeKillTimeEditFixture(at: now)
        let oldHour = fixture.day.killTimeHour
        let oldMinute = fixture.day.killTimeMinute
        let scheduledBefore = fixture.notifications.scheduledKillTimeSnapshots.count

        let impact = try fixture.viewModel.evaluateKillTimeChangeImpact(
            hour: 22,
            minute: 15,
            expectedDayId: fixture.day.dayId,
            expectedHour: oldHour,
            expectedMinute: oldMinute
        )
        XCTAssertEqual(impact, .normal)

        try fixture.viewModel.changeKillTime(
            hour: 22,
            minute: 15,
            expectedDayId: fixture.day.dayId,
            expectedHour: oldHour,
            expectedMinute: oldMinute,
            allowImmediateExpire: false,
            confirmedExpiredCount: nil
        )

        XCTAssertEqual(fixture.day.killTimeHour, 22)
        XCTAssertEqual(fixture.day.killTimeMinute, 15)
        XCTAssertEqual(fixture.day.status, .execute)
        XCTAssertFalse(fixture.day.followsDefaultKillTime)
        XCTAssertEqual(fixture.notifications.scheduledKillTimeSnapshots.count, scheduledBefore + 1)
    }

    @MainActor
    func test_changeKillTime_commitsImmediateExpiryOnlyAfterExplicitConsent() throws {
        let now = try makeKillTimeTestDate(year: 2026, month: 10, day: 16, hour: 20, minute: 0)
        let fixture = try makeKillTimeEditFixture(at: now)

        let impact = try fixture.viewModel.evaluateKillTimeChangeImpact(
            hour: 19,
            minute: 59,
            expectedDayId: fixture.day.dayId,
            expectedHour: fixture.day.killTimeHour,
            expectedMinute: fixture.day.killTimeMinute
        )
        XCTAssertEqual(impact, .immediateExpire(expiredCount: 2))

        try fixture.viewModel.changeKillTime(
            hour: 19,
            minute: 59,
            expectedDayId: fixture.day.dayId,
            expectedHour: fixture.day.killTimeHour,
            expectedMinute: fixture.day.killTimeMinute,
            allowImmediateExpire: true,
            confirmedExpiredCount: 2
        )

        XCTAssertEqual(fixture.day.killTimeHour, 19)
        XCTAssertEqual(fixture.day.killTimeMinute, 59)
        XCTAssertEqual(fixture.day.status, .expired)
        XCTAssertEqual(fixture.day.expiredCount, 2)
        XCTAssertFalse(fixture.day.followsDefaultKillTime)
        XCTAssertEqual(fixture.notifications.cancelledKillTimeDayIDs, [fixture.day.dayId])
        XCTAssertEqual(fixture.notifications.removedDeliveredKillTimeDayIDs, [fixture.day.dayId])
    }

    @MainActor
    func test_changeKillTimeRequiresNewConfirmationWhenDeadlinePassesAfterNormalAssessment() throws {
        let initialTime = try makeKillTimeTestDate(year: 2026, month: 10, day: 16, hour: 19, minute: 59)
        let fixture = try makeKillTimeEditFixture(at: initialTime, followsDefaultKillTime: true)
        let expectedHour = fixture.day.killTimeHour
        let expectedMinute = fixture.day.killTimeMinute
        let scheduledBefore = fixture.notifications.scheduledKillTimeSnapshots.count
        let cancelledBefore = fixture.notifications.cancelledKillTimeDayIDs
        let deliveredBefore = fixture.notifications.removedDeliveredKillTimeDayIDs

        XCTAssertEqual(
            try fixture.viewModel.evaluateKillTimeChangeImpact(
                hour: 20,
                minute: 0,
                expectedDayId: fixture.day.dayId,
                expectedHour: expectedHour,
                expectedMinute: expectedMinute
            ),
            .normal
        )

        fixture.timeProvider.mockDate = try makeKillTimeTestDate(year: 2026, month: 10, day: 16, hour: 20, minute: 0)
        XCTAssertThrowsError(try fixture.viewModel.changeKillTime(
            hour: 20,
            minute: 0,
            expectedDayId: fixture.day.dayId,
            expectedHour: expectedHour,
            expectedMinute: expectedMinute,
            allowImmediateExpire: false,
            confirmedExpiredCount: nil
        )) { error in
            XCTAssertEqual(error as? WeekyiiError, .killTimeImmediateExpireConfirmationRequired(expiredCount: 2))
        }

        XCTAssertEqual(fixture.day.killTimeHour, expectedHour)
        XCTAssertEqual(fixture.day.killTimeMinute, expectedMinute)
        XCTAssertEqual(fixture.day.status, .execute)
        XCTAssertTrue(fixture.day.followsDefaultKillTime)
        XCTAssertEqual(fixture.notifications.scheduledKillTimeSnapshots.count, scheduledBefore)
        XCTAssertEqual(fixture.notifications.cancelledKillTimeDayIDs, cancelledBefore)
        XCTAssertEqual(fixture.notifications.removedDeliveredKillTimeDayIDs, deliveredBefore)
    }

    @MainActor
    func test_changeKillTimeRejectsWhenSavedCutoffChangesAfterPreview() throws {
        let now = try makeKillTimeTestDate(year: 2026, month: 10, day: 16, hour: 10, minute: 0)
        let fixture = try makeKillTimeEditFixture(at: now, followsDefaultKillTime: true)
        let expectedHour = fixture.day.killTimeHour
        let expectedMinute = fixture.day.killTimeMinute

        _ = try fixture.viewModel.evaluateKillTimeChangeImpact(
            hour: 22,
            minute: 0,
            expectedDayId: fixture.day.dayId,
            expectedHour: expectedHour,
            expectedMinute: expectedMinute
        )
        fixture.day.killTimeMinute = 30
        try container.mainContext.save()
        let scheduledBefore = fixture.notifications.scheduledKillTimeSnapshots.count
        let cancelledBefore = fixture.notifications.cancelledKillTimeDayIDs
        let deliveredBefore = fixture.notifications.removedDeliveredKillTimeDayIDs

        XCTAssertThrowsError(try fixture.viewModel.changeKillTime(
            hour: 22,
            minute: 0,
            expectedDayId: fixture.day.dayId,
            expectedHour: expectedHour,
            expectedMinute: expectedMinute,
            allowImmediateExpire: false,
            confirmedExpiredCount: nil
        )) { error in
            XCTAssertEqual(error as? WeekyiiError, .killTimePreviewOutdated)
        }

        XCTAssertEqual(fixture.day.killTimeHour, expectedHour)
        XCTAssertEqual(fixture.day.killTimeMinute, 30)
        XCTAssertEqual(fixture.day.status, .execute)
        XCTAssertTrue(fixture.day.followsDefaultKillTime)
        XCTAssertEqual(fixture.notifications.scheduledKillTimeSnapshots.count, scheduledBefore)
        XCTAssertEqual(fixture.notifications.cancelledKillTimeDayIDs, cancelledBefore)
        XCTAssertEqual(fixture.notifications.removedDeliveredKillTimeDayIDs, deliveredBefore)
    }

    @MainActor
    func test_resolveTodayReloadsWhenCachedDayDoesNotMatchCurrentDate() throws {
        let initialTime = try makeKillTimeTestDate(year: 2026, month: 10, day: 16, hour: 10, minute: 0)
        let fixture = try makeKillTimeEditFixture(at: initialTime)
        let cachedDay = fixture.day
        let currentDay = try XCTUnwrap(fixture.nextDay)
        currentDay.status = .draft
        currentDay.killTimeHour = 23
        currentDay.killTimeMinute = 45
        currentDay.followsDefaultKillTime = true
        currentDay.tasks.append(TaskItem(title: "Tomorrow", order: 1, zone: .draft))
        try container.mainContext.save()
        fixture.timeProvider.mockDate = try makeKillTimeTestDate(year: 2026, month: 10, day: 17, hour: 10, minute: 0)

        let impact = try fixture.viewModel.evaluateKillTimeChangeImpact(
            hour: 22,
            minute: 30,
            expectedDayId: currentDay.dayId,
            expectedHour: currentDay.killTimeHour,
            expectedMinute: currentDay.killTimeMinute
        )
        XCTAssertEqual(impact, .normal)
        try fixture.viewModel.changeKillTime(
            hour: 22,
            minute: 30,
            expectedDayId: currentDay.dayId,
            expectedHour: 23,
            expectedMinute: 45,
            allowImmediateExpire: false,
            confirmedExpiredCount: nil
        )

        XCTAssertEqual(fixture.viewModel.today?.dayId, currentDay.dayId)
        XCTAssertEqual(cachedDay.killTimeHour, 23)
        XCTAssertEqual(cachedDay.killTimeMinute, 45)
        XCTAssertEqual(currentDay.killTimeHour, 22)
        XCTAssertEqual(currentDay.killTimeMinute, 30)
        XCTAssertFalse(currentDay.followsDefaultKillTime)
    }

    @MainActor
    func test_previousDayPreviewCannotModifyCurrentDayAfterRollover() throws {
        let initialTime = try makeKillTimeTestDate(year: 2026, month: 10, day: 16, hour: 10, minute: 0)
        let fixture = try makeKillTimeEditFixture(at: initialTime, followsDefaultKillTime: true)
        let previousDay = fixture.day
        let currentDay = try XCTUnwrap(fixture.nextDay)
        currentDay.status = .draft
        currentDay.killTimeHour = 18
        currentDay.killTimeMinute = 0
        currentDay.followsDefaultKillTime = true
        currentDay.tasks.append(TaskItem(title: "Tomorrow", order: 1, zone: .draft))
        try container.mainContext.save()
        fixture.timeProvider.mockDate = try makeKillTimeTestDate(year: 2026, month: 10, day: 17, hour: 10, minute: 0)
        let scheduledBefore = fixture.notifications.scheduledKillTimeSnapshots.count
        let cancelledBefore = fixture.notifications.cancelledKillTimeDayIDs
        let deliveredBefore = fixture.notifications.removedDeliveredKillTimeDayIDs

        XCTAssertThrowsError(try fixture.viewModel.changeKillTime(
            hour: 17,
            minute: 0,
            expectedDayId: previousDay.dayId,
            expectedHour: previousDay.killTimeHour,
            expectedMinute: previousDay.killTimeMinute,
            allowImmediateExpire: false,
            confirmedExpiredCount: nil
        )) { error in
            XCTAssertEqual(error as? WeekyiiError, .killTimePreviewOutdated)
        }

        XCTAssertEqual(previousDay.killTimeHour, 23)
        XCTAssertEqual(previousDay.killTimeMinute, 45)
        XCTAssertEqual(currentDay.killTimeHour, 18)
        XCTAssertEqual(currentDay.killTimeMinute, 0)
        XCTAssertEqual(currentDay.status, .draft)
        XCTAssertTrue(currentDay.followsDefaultKillTime)
        XCTAssertEqual(fixture.notifications.scheduledKillTimeSnapshots.count, scheduledBefore)
        XCTAssertEqual(fixture.notifications.cancelledKillTimeDayIDs, cancelledBefore)
        XCTAssertEqual(fixture.notifications.removedDeliveredKillTimeDayIDs, deliveredBefore)
    }

    @MainActor
    func test_changeKillTimeRequiresUpdatedConsentWhenExpiredCountChanges() throws {
        let now = try makeKillTimeTestDate(year: 2026, month: 10, day: 16, hour: 20, minute: 0)
        let fixture = try makeKillTimeEditFixture(at: now, followsDefaultKillTime: true)
        let expectedHour = fixture.day.killTimeHour
        let expectedMinute = fixture.day.killTimeMinute
        let scheduledBefore = fixture.notifications.scheduledKillTimeSnapshots.count
        let cancelledBefore = fixture.notifications.cancelledKillTimeDayIDs
        let deliveredBefore = fixture.notifications.removedDeliveredKillTimeDayIDs

        XCTAssertEqual(
            try fixture.viewModel.evaluateKillTimeChangeImpact(
                hour: 19,
                minute: 59,
                expectedDayId: fixture.day.dayId,
                expectedHour: expectedHour,
                expectedMinute: expectedMinute
            ),
            .immediateExpire(expiredCount: 2)
        )

        fixture.day.tasks.append(TaskItem(title: "Third", order: 3, zone: .frozen))
        try container.mainContext.save()

        XCTAssertThrowsError(try fixture.viewModel.changeKillTime(
            hour: 19,
            minute: 59,
            expectedDayId: fixture.day.dayId,
            expectedHour: expectedHour,
            expectedMinute: expectedMinute,
            allowImmediateExpire: true,
            confirmedExpiredCount: 2
        )) { error in
            XCTAssertEqual(error as? WeekyiiError, .killTimeImmediateExpireImpactChanged(expiredCount: 3))
        }

        XCTAssertEqual(fixture.day.killTimeHour, expectedHour)
        XCTAssertEqual(fixture.day.killTimeMinute, expectedMinute)
        XCTAssertEqual(fixture.day.status, .execute)
        XCTAssertTrue(fixture.day.followsDefaultKillTime)
        XCTAssertEqual(fixture.notifications.scheduledKillTimeSnapshots.count, scheduledBefore)
        XCTAssertEqual(fixture.notifications.cancelledKillTimeDayIDs, cancelledBefore)
        XCTAssertEqual(fixture.notifications.removedDeliveredKillTimeDayIDs, deliveredBefore)

        XCTAssertEqual(
            try fixture.viewModel.evaluateKillTimeChangeImpact(
                hour: 19,
                minute: 59,
                expectedDayId: fixture.day.dayId,
                expectedHour: expectedHour,
                expectedMinute: expectedMinute
            ),
            .immediateExpire(expiredCount: 3)
        )
        try fixture.viewModel.changeKillTime(
            hour: 19,
            minute: 59,
            expectedDayId: fixture.day.dayId,
            expectedHour: expectedHour,
            expectedMinute: expectedMinute,
            allowImmediateExpire: true,
            confirmedExpiredCount: 3
        )
        XCTAssertEqual(fixture.day.status, .expired)
        XCTAssertEqual(fixture.day.expiredCount, 3)
    }

    @MainActor
    func test_staleOpenDayExpirationRefreshesWeekSummaryMetrics() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let calendar = Calendar(identifier: .iso8601)
        let today = calendar.startOfDay(for: Date())
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: today)!

        let week = WeekCalculator().makeWeek(for: twoDaysAgo, status: .past)
        context.insert(week)

        guard let staleDay = week.days.first(where: { $0.dayId == twoDaysAgo.dayId }) else {
            XCTFail("Failed to create stale day")
            return
        }
        staleDay.status = .execute
        staleDay.tasks.append(TaskItem(title: "A", order: 1, zone: .focus))
        staleDay.tasks.append(TaskItem(title: "B", order: 2, zone: .frozen))
        week.expiredTasksCount = 0
        try context.save()

        let mockTime = MockTimeProvider(mockDate: today)
        let machine = StateMachine(modelContainer: container, timeProvider: mockTime, notificationService: .shared, appState: appState, userSettings: makeSettings())

        machine.processStateTransitions()

        XCTAssertEqual(staleDay.status, .expired)
        XCTAssertEqual(staleDay.expiredCount, 2)
        XCTAssertGreaterThanOrEqual(week.expiredTasksCount, 2)
    }

    @MainActor
    func test_todayRefresh_doesNotOverrideKillTimeWithinSameDay() throws {
        let context = container.mainContext
        let today = Date().startOfDay
        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == today.dayId }) else {
            XCTFail("Failed to resolve today day")
            return
        }
        day.status = .draft
        day.killTimeHour = 20
        day.killTimeMinute = 0
        day.followsDefaultKillTime = true
        try context.save()

        let settings = Self.sharedViewModelSettings
        settings.defaultKillTimeHour = 23
        settings.defaultKillTimeMinute = 45

        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: MockTimeProvider(mockDate: today),
            notificationService: TestNotificationService(),
            appState: makeAppState(),
            userSettings: settings
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()

        XCTAssertEqual(day.killTimeHour, 20)
        XCTAssertEqual(day.killTimeMinute, 0)
    }

    @MainActor
    func test_todayRefresh_doesNotOverrideCustomizedKillTime() throws {
        let context = container.mainContext
        let today = Date().startOfDay
        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == today.dayId }) else {
            XCTFail("Failed to resolve today day")
            return
        }
        day.status = .draft
        day.killTimeHour = 21
        day.killTimeMinute = 10
        day.followsDefaultKillTime = false
        try context.save()

        let settings = Self.sharedViewModelSettings
        settings.defaultKillTimeHour = 23
        settings.defaultKillTimeMinute = 45

        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: MockTimeProvider(mockDate: today),
            notificationService: TestNotificationService(),
            appState: makeAppState(),
            userSettings: settings
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()

        XCTAssertEqual(day.killTimeHour, 21)
        XCTAssertEqual(day.killTimeMinute, 10)
    }

    @MainActor
    func test_stateMachine_rolloverSyncsTodayKillTimeFromSettings() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let calendar = Calendar(identifier: .iso8601)
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!

        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == today.dayId }) else {
            XCTFail("Failed to resolve today day")
            return
        }
        day.status = .empty
        day.killTimeHour = 20
        day.killTimeMinute = 0
        day.followsDefaultKillTime = false
        try context.save()

        let settings = makeSettings(hour: 23, minute: 59)
        appState.lastProcessedDate = yesterday

        let machine = StateMachine(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: .shared,
            appState: appState,
            userSettings: settings
        )

        machine.processStateTransitions()

        XCTAssertEqual(day.killTimeHour, 23)
        XCTAssertEqual(day.killTimeMinute, 59)
        XCTAssertTrue(day.followsDefaultKillTime)
    }

    @MainActor
    func test_stateMachine_sameDayDoesNotResetManuallyAdjustedKillTime() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let calendar = Calendar(identifier: .iso8601)
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!

        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == today.dayId }) else {
            XCTFail("Failed to resolve today day")
            return
        }
        day.status = .draft
        day.killTimeHour = 20
        day.killTimeMinute = 0
        day.followsDefaultKillTime = false
        try context.save()

        let settings = makeSettings(hour: 23, minute: 59)
        appState.lastProcessedDate = yesterday

        let machine = StateMachine(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: .shared,
            appState: appState,
            userSettings: settings
        )

        machine.processStateTransitions()

        day.killTimeHour = 23
        day.killTimeMinute = 0
        day.followsDefaultKillTime = false
        try context.save()

        machine.processStateTransitions()

        XCTAssertEqual(day.killTimeHour, 23)
        XCTAssertEqual(day.killTimeMinute, 0)
        XCTAssertFalse(day.followsDefaultKillTime)
    }

    @MainActor
    func test_stateMachine_processTransitionsBumpsTransitionRevision() throws {
        let appState = makeAppState()
        let machine = StateMachine(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: Date()),
            notificationService: .shared,
            appState: appState,
            userSettings: makeSettings()
        )

        XCTAssertEqual(appState.stateTransitionRevision, 0)

        machine.processStateTransitions()

        XCTAssertEqual(appState.stateTransitionRevision, 1)
    }

    @MainActor
    func test_todayViewModel_refreshLoadsNewDayAfterCrossDayStateTransition() throws {
        let context = container.mainContext
        let calendar = Calendar(identifier: .iso8601)
        let today = calendar.startOfDay(for: Date())
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let appState = makeAppState()

        let presentWeek = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(presentWeek)
        guard let todayDay = presentWeek.days.first(where: { $0.dayId == today.dayId }) else {
            XCTFail("Failed to resolve today day")
            return
        }
        todayDay.status = .draft
        try context.save()

        let todayTime = MutableTimeProvider(mockDate: today.addingTimeInterval(10 * 60 * 60))
        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: todayTime,
            notificationService: TestNotificationService(),
            appState: appState,
            userSettings: Self.sharedViewModelSettings
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()
        XCTAssertEqual(viewModel.today?.dayId, today.dayId)

        let transitionMachine = StateMachine(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: tomorrow.addingTimeInterval(9 * 60 * 60)),
            notificationService: .shared,
            appState: appState,
            userSettings: makeSettings()
        )
        appState.lastProcessedDate = today

        transitionMachine.processStateTransitions()

        todayTime.mockDate = tomorrow.addingTimeInterval(9 * 60 * 60)
        viewModel.refresh()

        XCTAssertEqual(viewModel.today?.dayId, tomorrow.dayId)
    }

    @MainActor
    func test_reconcile_isIdempotentWithinSameMinute() throws {
        let context = container.mainContext
        let appState = makeAppState()
        let now = Date().startOfDay.addingTimeInterval(9 * 60 * 60)
        let week = WeekCalculator().makeWeek(for: now, status: .present)
        context.insert(week)
        try context.save()

        let machine = StateMachine(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: .shared,
            appState: appState,
            userSettings: makeSettings()
        )

        let first = machine.reconcile(now: now, force: false)
        let second = machine.reconcile(now: now.addingTimeInterval(20), force: false)

        XCTAssertFalse(first.skipped)
        XCTAssertTrue(second.skipped)
        XCTAssertEqual(appState.stateTransitionRevision, 1)
    }

    @MainActor
    func test_dataInvariantRepair_normalizesMultipleFocus() throws {
        let context = container.mainContext
        let now = Date().startOfDay.addingTimeInterval(11 * 60 * 60)
        let week = WeekCalculator().makeWeek(for: now, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == now.dayId }) else {
            XCTFail("Failed to build today")
            return
        }
        day.status = .execute
        day.tasks.append(TaskItem(title: "A", order: 1, zone: .focus))
        day.tasks.append(TaskItem(title: "B", order: 2, zone: .focus))
        try context.save()

        let report = DataInvariantRepairService(modelContainer: container).repair(referenceDate: now)

        XCTAssertGreaterThanOrEqual(report.repairedFocusCount, 1)
        XCTAssertEqual(day.tasks.filter { $0.zone == .focus }.count, 1)
    }

    @MainActor
    func test_dataInvariantRepair_mergesDuplicateCloudWeeksAndDaysWithoutDroppingTasks() throws {
        let context = container.mainContext
        let today = Date().startOfDay
        let start = today.startOfWeek
        let end = Calendar(identifier: .iso8601).date(byAdding: .day, value: 6, to: start)!

        let firstWeek = WeekModel(weekId: today.weekId, startDate: start, endDate: end, status: .present)
        let firstDay = DayModel(dayId: today.dayId, date: today, status: .draft)
        firstDay.tasks.append(TaskItem(title: "来自 iPhone", order: 1))
        firstWeek.days.append(firstDay)

        let secondWeek = WeekModel(weekId: today.weekId, startDate: start, endDate: end, status: .present)
        let secondDay = DayModel(dayId: today.dayId, date: today, status: .draft)
        secondDay.tasks.append(TaskItem(title: "来自 iPad", order: 1))
        secondWeek.days.append(secondDay)

        context.insert(firstWeek)
        context.insert(secondWeek)
        try context.save()

        let report = DataInvariantRepairService(modelContainer: container).repair(referenceDate: today)
        let matchingWeeks = try context.fetch(FetchDescriptor<WeekModel>())
            .filter { $0.weekId == today.weekId }
        let matchingDays = try context.fetch(FetchDescriptor<DayModel>())
            .filter { $0.dayId == today.dayId }

        XCTAssertGreaterThanOrEqual(report.repairedDuplicateCount, 2)
        XCTAssertEqual(matchingWeeks.count, 1)
        XCTAssertEqual(matchingDays.count, 1)
        XCTAssertEqual(Set(matchingDays[0].tasks.map(\.title)), ["来自 iPhone", "来自 iPad"])
    }

    @MainActor
    func test_dataInvariantRepair_mergesDuplicateBuiltInTaskTypes() throws {
        let context = container.mainContext
        let canonicalCandidate = TaskTypeDefinition(
            idRaw: TaskType.regular.rawValue,
            name: TaskType.regular.displayName,
            iconName: TaskType.regular.iconName,
            colorHex: "#4A90A4",
            baseKind: .regular,
            sortOrder: 0,
            isBuiltIn: true
        )
        let duplicate = TaskTypeDefinition(
            idRaw: TaskType.regular.rawValue,
            name: "重复的普通类型",
            iconName: "questionmark",
            colorHex: "#000000",
            baseKind: .ddl,
            sortOrder: 99,
            isBuiltIn: true,
            isArchived: true
        )
        context.insert(canonicalCandidate)
        context.insert(duplicate)
        try context.save()
        let beforeRepair = try context.fetch(FetchDescriptor<TaskTypeDefinition>())
            .filter { $0.idRaw == TaskType.regular.rawValue }
        XCTAssertEqual(beforeRepair.count, 2)

        let report = DataInvariantRepairService(modelContainer: container).repair(referenceDate: Date())
        let regularDefinitions = try context.fetch(FetchDescriptor<TaskTypeDefinition>())
            .filter { $0.idRaw == TaskType.regular.rawValue }

        XCTAssertGreaterThanOrEqual(report.repairedDuplicateCount, 1)
        let regularDefinition = try XCTUnwrap(regularDefinitions.first)
        XCTAssertEqual(regularDefinitions.count, 1)
        XCTAssertEqual(regularDefinition.name, TaskType.regular.displayName)
        XCTAssertEqual(regularDefinition.baseKind, .regular)
        XCTAssertFalse(regularDefinition.isArchived)
    }

    @MainActor
    func test_taskMutationService_createPreservesPayloadFields() throws {
        let context = container.mainContext
        let today = Date().startOfDay
        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == today.dayId }) else {
            XCTFail("Missing day")
            return
        }

        let service = TaskMutationService(modelContext: context)
        let payload = TaskDraftPayload(
            title: "Task A",
            description: "Desc",
            type: .ddl,
            steps: [TaskStep(title: "S1"), TaskStep(title: "S2")],
            attachments: [TaskAttachment(data: Data([1, 2]), fileName: "a.txt", fileType: "text/plain")]
        )

        let task = try service.createTask(in: day, payload: payload, zone: .draft, project: nil)
        try context.save()

        XCTAssertEqual(task.title, "Task A")
        XCTAssertEqual(task.taskDescription, "Desc")
        XCTAssertEqual(task.taskType, .ddl)
        XCTAssertEqual(task.steps.count, 2)
        XCTAssertEqual(task.attachments.count, 1)
    }

    @MainActor
    func test_todayActivitySnapshotBuilder_mapsExecuteDay() throws {
        let context = container.mainContext
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)

        let week = WeekCalculator().makeWeek(for: now, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == now.dayId }) else {
            XCTFail("Missing today")
            return
        }
        day.status = .execute
        day.killTimeHour = 23
        day.killTimeMinute = 45
        day.tasks.append(TaskItem(title: "Focus A", order: 1, zone: .focus))
        day.tasks.append(TaskItem(title: "Frozen B", order: 2, zone: .frozen))
        day.tasks.append(TaskItem(title: "Done C", order: 3, zone: .complete))
        try context.save()

        let snapshot = TodayActivitySnapshotBuilder.build(
            modelContext: context,
            now: now,
            selectedThemeRaw: WeekTheme.amber.rawValue,
            appearanceModeRaw: AppearanceMode.dark.rawValue,
            premiumThemeUnlocked: false
        )

        XCTAssertNotNil(snapshot)
        XCTAssertEqual(snapshot?.dayId, now.dayId)
        XCTAssertEqual(snapshot?.focusTitle, "Focus A")
        XCTAssertEqual(snapshot?.frozenCount, 1)
        XCTAssertEqual(snapshot?.completedCount, 1)
        XCTAssertEqual(snapshot?.totalCount, 3)
    }

    @MainActor
    func test_todayActivitySnapshotBuilder_returnsNilWhenNotExecuting() throws {
        let context = container.mainContext
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        let week = WeekCalculator().makeWeek(for: now, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == now.dayId }) else {
            XCTFail("Missing today")
            return
        }
        day.status = .draft
        day.tasks.append(TaskItem(title: "Draft", order: 1, zone: .draft))
        try context.save()

        let snapshot = TodayActivitySnapshotBuilder.build(
            modelContext: context,
            now: now,
            selectedThemeRaw: WeekTheme.amber.rawValue,
            appearanceModeRaw: AppearanceMode.system.rawValue,
            premiumThemeUnlocked: false
        )

        XCTAssertNil(snapshot)
    }

    @MainActor
    func test_liveActivityAction_parseURL() {
        let parsed = LiveActivityAction.parse(url: LiveActivityAction.postponeFocus.url(days: 2))
        XCTAssertEqual(parsed?.action, .postponeFocus)
        XCTAssertEqual(parsed?.days, 2)
    }

    @MainActor
    func test_liveActivityActionRouter_doneFocusAdvancesExecutionQueue() throws {
        let context = container.mainContext
        let today = Date().startOfDay
        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == today.dayId }) else {
            XCTFail("Missing day")
            return
        }
        day.status = .execute
        day.tasks.append(TaskItem(title: "Focus", order: 1, zone: .focus))
        day.tasks.append(TaskItem(title: "Frozen", order: 2, zone: .frozen))
        try context.save()

        let appState = AppState()
        let settings = UserSettings()
        LiveActivityActionRouter.handle(
            url: LiveActivityAction.doneFocus.url(),
            modelContext: context,
            appState: appState,
            userSettings: settings,
            notificationService: TestNotificationService(),
            liveActivityService: NoopLiveActivityService(),
            timeProvider: MockTimeProvider(mockDate: today.addingTimeInterval(10 * 60 * 60))
        )

        XCTAssertEqual(day.completedTasks.count, 1)
        XCTAssertEqual(day.focusTask?.title, "Frozen")
    }

    @MainActor
    func test_liveActivityActionRouter_postponeMovesFocusToTargetDay() throws {
        let context = container.mainContext
        let today = Date().startOfDay
        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == today.dayId }) else {
            XCTFail("Missing day")
            return
        }
        day.status = .execute
        day.tasks.append(TaskItem(title: "Focus", order: 1, zone: .focus))
        try context.save()

        let appState = AppState()
        let settings = UserSettings()
        LiveActivityActionRouter.handle(
            url: LiveActivityAction.postponeFocus.url(days: 1),
            modelContext: context,
            appState: appState,
            userSettings: settings,
            notificationService: TestNotificationService(),
            liveActivityService: NoopLiveActivityService(),
            timeProvider: MockTimeProvider(mockDate: today.addingTimeInterval(10 * 60 * 60))
        )

        let tomorrowId = today.addingDays(1).dayId
        let tomorrow = try context.fetch(
            FetchDescriptor<DayModel>(predicate: #Predicate { $0.dayId == tomorrowId })
        ).first

        XCTAssertNotNil(tomorrow)
        XCTAssertEqual(tomorrow?.sortedDraftTasks.first?.title, "Focus")
    }

    @MainActor
    func test_liveActivityActionRouter_postponePerformsCriticalImmediateReconcile() throws {
        let context = container.mainContext
        let today = Date().startOfDay
        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)
        guard let day = week.days.first(where: { $0.dayId == today.dayId }) else {
            XCTFail("Missing day")
            return
        }
        day.status = .execute
        day.tasks.append(TaskItem(title: "Focus", order: 1, zone: .focus))
        try context.save()

        let appState = AppState()
        let settings = UserSettings()
        let service = RecordingLiveActivityService()
        let reconcileExpectation = expectation(description: "immediate reconcile called twice")
        reconcileExpectation.expectedFulfillmentCount = 2
        service.onImmediateReconcile = { _ in
            reconcileExpectation.fulfill()
        }

        LiveActivityActionRouter.handle(
            url: LiveActivityAction.postponeFocus.url(days: 1),
            modelContext: context,
            appState: appState,
            userSettings: settings,
            notificationService: TestNotificationService(),
            liveActivityService: service,
            timeProvider: MockTimeProvider(mockDate: today.addingTimeInterval(10 * 60 * 60))
        )

        wait(for: [reconcileExpectation], timeout: 2.0)
        XCTAssertGreaterThanOrEqual(service.immediateReconcileCount, 2)
    }

    @MainActor
    func test_startDaySnapshotsFlexibleModeAndKeepsQueueLocked() throws {
        let context = container.mainContext
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        let week = WeekCalculator().makeWeek(for: now, status: .present)
        context.insert(week)
        let day = try XCTUnwrap(week.days.first(where: { $0.dayId == now.dayId }))
        day.status = .draft
        day.tasks.append(TaskItem(title: "First", order: 1, zone: .draft))
        day.tasks.append(TaskItem(title: "Second", order: 2, zone: .draft))
        let settings = makeUserSettings(executionMode: .flexible)
        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: TestNotificationService(),
            appState: makeAppState(),
            userSettings: settings
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()

        try viewModel.startDay()
        settings.defaultExecutionMode = .strict

        XCTAssertEqual(day.executionMode, .flexible)
        XCTAssertFalse(day.isDraftZoneUnlocked)
        XCTAssertEqual(day.focusTask?.title, "First")
        XCTAssertEqual(day.frozenTasks.map(\.title), ["Second"])
    }

    @MainActor
    func test_strictModeRejectsUnlockingExecutionQueue() throws {
        let (day, viewModel) = try makeExecutingToday(mode: .strict, frozenTitles: ["Second"])

        XCTAssertThrowsError(try viewModel.setDraftZoneUnlocked(true))
        XCTAssertFalse(day.isDraftZoneUnlocked)
    }

    @MainActor
    func test_flexibleLockedQueueRejectsEditingAndExchange() throws {
        let (day, viewModel) = try makeExecutingToday(mode: .flexible, frozenTitles: ["Second"])

        XCTAssertThrowsError(try viewModel.addExecutionTask(title: "Third", type: .regular))
        XCTAssertThrowsError(try viewModel.exchangeFocusWithFirstDraft())
        XCTAssertEqual(day.frozenTasks.map(\.title), ["Second"])
        XCTAssertFalse(day.isDraftZoneUnlocked)
    }

    @MainActor
    func test_flexibleUnlockedEmptyQueueRejectsExchange() throws {
        let (day, viewModel) = try makeExecutingToday(mode: .flexible, frozenTitles: [])
        let originalFocusID = day.focusTask?.id
        try viewModel.setDraftZoneUnlocked(true)

        XCTAssertThrowsError(try viewModel.exchangeFocusWithFirstDraft()) { error in
            guard let weekyiiError = error as? WeekyiiError,
                  case .executionQueueEmpty = weekyiiError else {
                return XCTFail("Expected executionQueueEmpty, got \(error)")
            }
        }
        XCTAssertEqual(day.focusTask?.id, originalFocusID)
        XCTAssertTrue(day.isDraftZoneUnlocked)
    }

    @MainActor
    func test_flexibleExecutionEditRejectsTaskOutsideTodayQueue() throws {
        let (_, viewModel) = try makeExecutingToday(mode: .flexible, frozenTitles: ["Second"])
        try viewModel.setDraftZoneUnlocked(true)
        let foreignTask = TaskItem(title: "Foreign", order: 2, zone: .frozen)

        XCTAssertThrowsError(try viewModel.updateExecutionTask(
            foreignTask,
            title: "Changed",
            description: "",
            type: .regular,
            steps: [],
            attachments: []
        ))
        XCTAssertEqual(foreignTask.title, "Foreign")
    }

    @MainActor
    func test_flexibleUnlockedQueueSupportsCreateDeleteAndReorder() throws {
        let (day, viewModel) = try makeExecutingToday(mode: .flexible, frozenTitles: ["Second", "Third"])
        try viewModel.setDraftZoneUnlocked(true)

        try viewModel.addExecutionTask(title: "Fourth", type: .regular)
        try viewModel.moveExecutionTasks(from: IndexSet(integer: 2), to: 0)
        try viewModel.deleteExecutionTasks(at: IndexSet(integer: 1))

        XCTAssertTrue(day.isDraftZoneUnlocked)
        XCTAssertEqual(day.frozenTasks.map(\.title), ["Fourth", "Third"])
        XCTAssertEqual(day.frozenTasks.map(\.order), [2, 3])
    }

    @MainActor
    func test_repairKeepsQueueOrderWhenFirstQueuedTaskAlreadyMatches() throws {
        let (day, _) = try makeExecutingToday(mode: .flexible, frozenTitles: ["Second", "Third", "Fourth"])
        // Stale focus order (2) plus a queue numbered from 2 is what a reorder right
        // after completing the focus used to leave behind.
        let focus = try XCTUnwrap(day.focusTask)
        focus.order = 2
        let queue = day.frozenTasks
        queue[0].order = 2
        queue[1].order = 3
        queue[2].order = 5
        try container.mainContext.save()

        _ = DataInvariantRepairService(modelContainer: container).repair(referenceDate: Date())

        XCTAssertEqual(day.focusTask?.order, 1)
        XCTAssertEqual(day.frozenTasks.map(\.title), ["Second", "Third", "Fourth"])
        XCTAssertEqual(day.frozenTasks.map(\.order), [2, 3, 4])
    }

    @MainActor
    func test_reorderAfterDoneFocusSurvivesRepeatedRepair() throws {
        let (day, viewModel) = try makeExecutingToday(mode: .flexible, frozenTitles: ["Second", "Third", "Fourth"])
        try viewModel.setDraftZoneUnlocked(true)

        try viewModel.doneFocus()
        XCTAssertEqual(day.focusTask?.title, "Second")
        XCTAssertEqual(day.focusTask?.order, 1)
        XCTAssertEqual(day.frozenTasks.map(\.order), [2, 3])

        try viewModel.moveExecutionTasks(from: IndexSet(integer: 1), to: 0)
        XCTAssertEqual(day.frozenTasks.map(\.title), ["Fourth", "Third"])

        let repair = DataInvariantRepairService(modelContainer: container)
        _ = repair.repair(referenceDate: Date())
        _ = repair.repair(referenceDate: Date())

        XCTAssertEqual(day.focusTask?.title, "Second")
        XCTAssertEqual(day.focusTask?.order, 1)
        XCTAssertEqual(day.frozenTasks.map(\.title), ["Fourth", "Third"])
        XCTAssertEqual(day.frozenTasks.map(\.order), [2, 3])
    }

    @MainActor
    func test_exchangeFocusWithFirstDraftPreservesFocusStartAndUnlock() throws {
        let now = Date().startOfDay.addingTimeInterval(12 * 60 * 60)
        let timeProvider = MutableTimeProvider(mockDate: now)
        let (day, viewModel) = try makeExecutingToday(
            mode: .flexible,
            frozenTitles: ["Second", "Third"],
            timeProvider: timeProvider
        )
        let originalFocus = try XCTUnwrap(day.focusTask)
        let originalStart = now.addingTimeInterval(-600)
        originalFocus.startedAt = originalStart
        try viewModel.setDraftZoneUnlocked(true)
        timeProvider.mockDate = now.addingTimeInterval(60)

        try viewModel.exchangeFocusWithFirstDraft()

        XCTAssertEqual(day.focusTask?.title, "Second")
        XCTAssertEqual(day.focusTask?.startedAt, timeProvider.now)
        XCTAssertEqual(day.frozenTasks.map(\.title), ["First", "Third"])
        // The task keeps the moment it first became the focus: the swap must not
        // erase the ten minutes already spent on it.
        XCTAssertEqual(originalFocus.startedAt, originalStart)
        XCTAssertEqual(day.focusTask?.order, 1)
        XCTAssertEqual(day.frozenTasks.map(\.order), [2, 3])
        XCTAssertTrue(day.isDraftZoneUnlocked)
    }

    @MainActor
    func test_promotingSwappedTaskBackKeepsItsOriginalStart() throws {
        let now = Date().startOfDay.addingTimeInterval(12 * 60 * 60)
        let timeProvider = MutableTimeProvider(mockDate: now)
        let (day, viewModel) = try makeExecutingToday(
            mode: .flexible,
            frozenTitles: ["Second"],
            timeProvider: timeProvider
        )
        let originalFocus = try XCTUnwrap(day.focusTask)
        let originalStart = now.addingTimeInterval(-600)
        originalFocus.startedAt = originalStart
        try viewModel.setDraftZoneUnlocked(true)

        try viewModel.exchangeFocusWithFirstDraft()
        timeProvider.mockDate = now.addingTimeInterval(300)
        try viewModel.doneFocus()

        XCTAssertEqual(day.focusTask?.title, "First")
        XCTAssertEqual(day.focusTask?.startedAt, originalStart)
    }

    @MainActor
    func test_promoteAnyExecutionTaskToFocusPreservesStartAndSlidesOldFocusToHead() throws {
        let now = Date().startOfDay.addingTimeInterval(12 * 60 * 60)
        let timeProvider = MutableTimeProvider(mockDate: now)
        let (day, viewModel) = try makeExecutingToday(
            mode: .flexible,
            frozenTitles: ["Second", "Third"],
            timeProvider: timeProvider
        )
        let originalFocus = try XCTUnwrap(day.focusTask)
        let originalStart = now.addingTimeInterval(-300)
        originalFocus.startedAt = originalStart
        let third = try XCTUnwrap(day.frozenTasks.last)
        try viewModel.setDraftZoneUnlocked(true)

        try viewModel.promoteExecutionTaskToFocus(third)

        XCTAssertEqual(day.focusTask?.title, "Third")
        XCTAssertEqual(day.focusTask?.order, 1)
        XCTAssertEqual(day.frozenTasks.map(\.title), ["First", "Second"])
        XCTAssertEqual(day.frozenTasks.map(\.order), [2, 3])
        XCTAssertEqual(originalFocus.startedAt, originalStart)
    }

    @MainActor
    func test_addExecutionTaskWithPromoteImmediatelyInterruptsCurrentFocus() throws {
        let now = Date().startOfDay.addingTimeInterval(12 * 60 * 60)
        let timeProvider = MutableTimeProvider(mockDate: now)
        let (day, viewModel) = try makeExecutingToday(
            mode: .flexible,
            frozenTitles: ["Second"],
            timeProvider: timeProvider
        )
        try viewModel.setDraftZoneUnlocked(true)

        try viewModel.addExecutionTask(
            title: "Urgent Interrupt",
            type: .ddl,
            promoteImmediately: true
        )

        XCTAssertEqual(day.focusTask?.title, "Urgent Interrupt")
        XCTAssertEqual(day.frozenTasks.map(\.title), ["First", "Second"])
        XCTAssertEqual(day.frozenTasks.map(\.order), [2, 3])
    }

    @MainActor
    func test_toggleFocusStepInFlexibleMode() throws {
        let (day, viewModel) = try makeExecutingToday(mode: .flexible, frozenTitles: [])
        let focus = try XCTUnwrap(day.focusTask)
        let step = TaskStep(title: "Outline draft", isCompleted: false, sortOrder: 0)
        step.task = focus
        focus.steps = [step]

        try viewModel.toggleFocusStep(step)
        XCTAssertTrue(step.isCompleted)

        try viewModel.toggleFocusStep(step)
        XCTAssertFalse(step.isCompleted)
    }

    @MainActor
    func test_moveTaskToSuspendedBoxEnforcesAdmissionAndPromotesNextFocus() throws {
        let now = Date().startOfDay.addingTimeInterval(12 * 60 * 60)
        let timeProvider = MutableTimeProvider(mockDate: now)
        let (day, viewModel) = try makeExecutingToday(
            mode: .flexible,
            frozenTitles: ["Second"],
            timeProvider: timeProvider
        )
        let focus = try XCTUnwrap(day.focusTask)
        let step = TaskStep(title: "Substep A", isCompleted: true, sortOrder: 0)
        step.task = focus
        focus.steps = [step]

        // Bound project task must be rejected by admission check.
        let context = container.mainContext
        let project = ProjectModel(name: "P1", startDate: now, endDate: now.addingTimeInterval(86400 * 7))
        context.insert(project)
        focus.project = project
        XCTAssertFalse(TodayViewModel.isEligibleForSuspendedBox(focus))
        XCTAssertThrowsError(try viewModel.moveTaskToSuspendedBox(focus, countdownDays: 5))

        // Unbound task succeeds and promotes next focus.
        focus.project = nil
        XCTAssertTrue(TodayViewModel.isEligibleForSuspendedBox(focus))
        try viewModel.moveTaskToSuspendedBox(focus, countdownDays: 7)

        XCTAssertEqual(day.focusTask?.title, "Second")
        let suspended = try context.fetch(FetchDescriptor<SuspendedTaskItem>())
        XCTAssertEqual(suspended.count, 1)
        XCTAssertEqual(suspended.first?.title, "First")
        XCTAssertEqual(suspended.first?.preferredCountdownDays, 7)
        XCTAssertEqual(suspended.first?.steps.map { $0.title }, ["Substep A"])
    }

    @MainActor
    func test_completingFinalFlexibleTaskLocksCompletedDay() throws {
        let (day, viewModel) = try makeExecutingToday(mode: .flexible, frozenTitles: [])
        try viewModel.setDraftZoneUnlocked(true)

        try viewModel.doneFocus()

        XCTAssertEqual(day.status, .completed)
        XCTAssertFalse(day.isDraftZoneUnlocked)
    }

    @MainActor
    func test_doneFocus_reschedulesWithUpdatedUnfinishedCountAndClearsDeliveredNotifications() throws {
        let (day, viewModel, notifications) = try makeRecordingExecutingToday(
            mode: .strict,
            frozenTitles: ["Second", "Third"]
        )
        let initialScheduleCount = notifications.scheduledKillTimeSnapshots.count

        try viewModel.doneFocus()

        XCTAssertEqual(day.completedTasks.map(\.title), ["First"])
        XCTAssertEqual(day.focusTask?.title, "Second")
        XCTAssertEqual(day.status, .execute)
        XCTAssertEqual(notifications.scheduledKillTimeSnapshots.count, initialScheduleCount + 1)
        XCTAssertEqual(notifications.scheduledKillTimeSnapshots.last?.unfinishedCount, 2)
        XCTAssertEqual(notifications.removedDeliveredKillTimeDayIDs, [day.dayId])
    }

    @MainActor
    func test_doneFocus_finalTaskCancelsAndClearsDeliveredWithoutRescheduling() throws {
        let (day, viewModel, notifications) = try makeRecordingExecutingToday(
            mode: .strict,
            frozenTitles: []
        )
        let initialScheduleCount = notifications.scheduledKillTimeSnapshots.count

        try viewModel.doneFocus()

        XCTAssertEqual(day.status, .completed)
        XCTAssertEqual(notifications.scheduledKillTimeSnapshots.count, initialScheduleCount)
        XCTAssertEqual(notifications.cancelledKillTimeDayIDs, [day.dayId])
        XCTAssertEqual(notifications.removedDeliveredKillTimeDayIDs, [day.dayId])
    }

    @MainActor
    func test_doneFocus_finalTaskCompletesDay() throws {
        let (day, viewModel) = try makeExecutingToday(
            mode: .strict,
            frozenTitles: []
        )

        try viewModel.doneFocus()

        XCTAssertEqual(day.status, .completed)
        XCTAssertNotNil(day.closedAt)
        XCTAssertTrue(day.completedTasks.map(\.title) == ["First"])
    }

    @MainActor
    func test_doneFocus_recordsCompletedHabitForFocusTask() throws {
        let (day, viewModel) = try makeExecutingToday(mode: .strict, frozenTitles: [])
        let context = container.mainContext
        let habit = HabitModel(name: "晨跑", startDayId: day.dayId)
        context.insert(habit)
        let focus = try XCTUnwrap(day.focusTask)
        focus.habit = habit
        try context.save()

        try viewModel.doneFocus()

        XCTAssertEqual(day.status, .completed)
        XCTAssertEqual(habit.records.count, 1)
        XCTAssertEqual(habit.records.first?.dayId, day.dayId)
        XCTAssertEqual(habit.records.first?.status, .completed)
        XCTAssertNotNil(habit.records.first?.completedAt)
    }

    @MainActor
    func test_doneFocus_recordsHabitOnlyWhenHabitTaskReachesFocus() throws {
        let (day, viewModel) = try makeExecutingToday(mode: .strict, frozenTitles: ["Second"])
        let context = container.mainContext
        let habit = HabitModel(name: "晨跑", startDayId: day.dayId)
        context.insert(habit)
        let habitTask = try XCTUnwrap(day.frozenTasks.first)
        habitTask.habit = habit
        try context.save()

        try viewModel.doneFocus()
        XCTAssertTrue(habit.records.isEmpty)

        try viewModel.doneFocus()
        XCTAssertEqual(habit.records.count, 1)
        XCTAssertEqual(habit.records.first?.dayId, day.dayId)
        XCTAssertEqual(habit.records.first?.status, .completed)
    }

    @MainActor
    func test_reconcileMaterializesHabitForToday() throws {
        let context = container.mainContext
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        let today = now.startOfDay

        let week = WeekCalculator().makeWeek(for: today, status: .present)
        context.insert(week)

        let habit = HabitModel(
            name: "晨跑",
            scheduleWeekdays: Set(1...7),
            startDayId: today.dayId
        )
        context.insert(habit)
        try context.save()

        let coordinator = AppHealthCoordinator(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: .shared,
            appState: makeAppState(),
            userSettings: makeSettings(),
            liveActivityService: NoopLiveActivityService()
        )
        Self.retainCoordinatorForTestLifetime(coordinator)

        coordinator.reconcile(trigger: .launch, force: true)

        let day = try XCTUnwrap(
            context.fetch(FetchDescriptor<DayModel>()).first { $0.dayId == today.dayId }
        )
        XCTAssertEqual(day.status, .draft)
        XCTAssertEqual(day.tasks.filter { $0.habit?.id == habit.id }.count, 1)
        XCTAssertEqual(habit.records.count, 1)
        XCTAssertEqual(habit.records.first?.dayId, today.dayId)
        XCTAssertEqual(habit.records.first?.status, .pending)

        coordinator.reconcile(trigger: .launch, force: true)

        XCTAssertEqual(day.tasks.filter { $0.habit?.id == habit.id }.count, 1)
        XCTAssertEqual(habit.records.count, 1)
    }

    @MainActor
    func test_appHealthDiagnosticsContainLocalStateOnly() throws {
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        container.mainContext.insert(WeekCalculator().makeWeek(for: now, status: .present))
        try container.mainContext.save()

        let coordinator = AppHealthCoordinator(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: .shared,
            appState: makeAppState(),
            userSettings: makeSettings(),
            liveActivityService: NoopLiveActivityService()
        )
        Self.retainCoordinatorForTestLifetime(coordinator)

        let diagnostics = coordinator.diagnosticsSnapshot()

        XCTAssertTrue(diagnostics.contains("today=\(now.startOfDay.dayId)"))
        XCTAssertTrue(diagnostics.contains("presentWeeks=1"))
        XCTAssertFalse(diagnostics.contains("cloudSync="))
        XCTAssertFalse(diagnostics.contains("coordinator-not-injected"))
    }

    @MainActor
    func test_addTask_savesThenReschedulesWithUpdatedUnfinishedCount() throws {
        let context = container.mainContext
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        let week = WeekCalculator().makeWeek(for: now, status: .present)
        context.insert(week)
        let day = try XCTUnwrap(week.days.first(where: { $0.dayId == now.dayId }))
        day.status = .draft
        day.tasks.append(TaskItem(title: "Existing", order: 1, zone: .draft))
        try context.save()

        let notifications = TestNotificationService()
        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: notifications,
            appState: makeAppState(),
            userSettings: makeUserSettings(executionMode: .strict)
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()
        let initialScheduleCount = notifications.scheduledKillTimeSnapshots.count

        try viewModel.addTask(title: "Added", type: .regular)

        XCTAssertEqual(day.sortedDraftTasks.map(\.title), ["Existing", "Added"])
        XCTAssertEqual(notifications.scheduledKillTimeSnapshots.count, initialScheduleCount + 1)
        XCTAssertEqual(notifications.scheduledKillTimeSnapshots.last?.unfinishedCount, 2)
        XCTAssertEqual(notifications.removedDeliveredKillTimeDayIDs, [day.dayId])
    }

    @MainActor
    func test_todayViewModel_moveDraftTasksReordersTasks() throws {
        let context = container.mainContext
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        let week = WeekCalculator().makeWeek(for: now, status: .present)
        context.insert(week)
        let day = try XCTUnwrap(week.days.first(where: { $0.dayId == now.dayId }))
        day.status = .draft
        day.tasks.append(TaskItem(title: "Today A", order: 1, zone: .draft))
        day.tasks.append(TaskItem(title: "Today B", order: 2, zone: .draft))
        day.tasks.append(TaskItem(title: "Today C", order: 3, zone: .draft))
        try context.save()

        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: TestNotificationService(),
            appState: makeAppState(),
            userSettings: makeUserSettings(executionMode: .strict)
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()

        try viewModel.moveDraftTasks(from: IndexSet(integer: 2), to: 0)

        XCTAssertEqual(day.sortedDraftTasks.map(\.title), ["Today C", "Today A", "Today B"])
        XCTAssertEqual(day.sortedDraftTasks.map(\.order), [1, 2, 3])
    }

    @MainActor
    func test_addExecutionTask_savesThenReschedulesWithUpdatedUnfinishedCount() throws {
        let (day, viewModel, notifications) = try makeRecordingExecutingToday(
            mode: .flexible,
            frozenTitles: ["Second"]
        )
        try viewModel.setDraftZoneUnlocked(true)
        let initialScheduleCount = notifications.scheduledKillTimeSnapshots.count

        try viewModel.addExecutionTask(title: "Third", type: .regular)

        XCTAssertEqual(day.frozenTasks.map(\.title), ["Second", "Third"])
        XCTAssertEqual(notifications.scheduledKillTimeSnapshots.count, initialScheduleCount + 1)
        XCTAssertEqual(notifications.scheduledKillTimeSnapshots.last?.unfinishedCount, 3)
        XCTAssertEqual(notifications.removedDeliveredKillTimeDayIDs, [day.dayId])
    }

    @MainActor
    func test_commitPostpone_doesNotScheduleFutureDayNotifications() throws {
        let context = container.mainContext
        // Keep source and target inside the same ISO week. Using the simulator
        // clock here makes the test fail every Sunday when targetDate rolls
        // into the next week and is therefore absent from this fixture.
        var components = DateComponents()
        components.calendar = Calendar(identifier: .iso8601)
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = 2026
        components.month = 9
        components.day = 19
        components.hour = 10
        let now = try XCTUnwrap(components.date)
        let targetDate = now.addingDays(1)
        let week = WeekCalculator().makeWeek(for: now, status: .present)
        context.insert(week)
        let sourceDay = try XCTUnwrap(week.days.first(where: { $0.dayId == now.dayId }))
        let targetDay = try XCTUnwrap(week.days.first(where: { $0.dayId == targetDate.dayId }))
        sourceDay.status = .draft
        let task = TaskItem(title: "Postpone me", order: 1, zone: .draft)
        sourceDay.tasks.append(task)
        try context.save()

        let notifications = TestNotificationService()
        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: notifications,
            appState: makeAppState(),
            userSettings: makeUserSettings(executionMode: .strict)
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()
        let initialScheduleCount = notifications.scheduledKillTimeSnapshots.count

        let preview = try viewModel.previewPostpone(
            taskID: task.id,
            taskTitle: task.title,
            targetDate: targetDate
        )
        _ = try viewModel.commitPostpone(preview, allowWeekCreation: false)

        XCTAssertEqual(sourceDay.status, .empty)
        XCTAssertEqual(targetDay.status, .draft)
        XCTAssertEqual(targetDay.sortedDraftTasks.map(\.title), ["Postpone me"])
        XCTAssertEqual(notifications.scheduledKillTimeSnapshots.count, initialScheduleCount)
        XCTAssertFalse(notifications.scheduledKillTimeSnapshots.contains { $0.dayID == targetDay.dayId })
        XCTAssertEqual(notifications.cancelledKillTimeDayIDs, [sourceDay.dayId, targetDay.dayId])
        XCTAssertEqual(notifications.removedDeliveredKillTimeDayIDs, [sourceDay.dayId, targetDay.dayId])
    }

    // MARK: - Suspended-task expiry policy (end-to-end through reconcile)

    /// `StateMachine` reads the policy straight from `UserDefaults.standard`, so the
    /// key has to be swapped for the duration of the call and restored afterwards —
    /// a leaked `keepOverdue` would silently disable sweeping everywhere else.
    private func withExpiryPolicy<T>(_ policy: String?, _ body: () throws -> T) rethrows -> T {
        let defaults = UserDefaults.standard
        let key = "suspendedExpiryPolicy"
        let original = defaults.object(forKey: key)
        if let policy {
            defaults.set(policy, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
        defer {
            if let original {
                defaults.set(original, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        return try body()
    }

    @MainActor
    private func makeSuspendedFixture(now: Date) throws -> (expired: SuspendedTaskItem, active: SuspendedTaskItem) {
        let calendar = Calendar(identifier: .iso8601)
        let context = container.mainContext
        let expired = SuspendedTaskItem(
            title: "Expired",
            decisionDeadline: calendar.date(byAdding: .day, value: -1, to: now)!,
            preferredCountdownDays: 10
        )
        let active = SuspendedTaskItem(
            title: "Active",
            decisionDeadline: calendar.date(byAdding: .day, value: 5, to: now)!,
            preferredCountdownDays: 10
        )
        context.insert(expired)
        context.insert(active)
        try context.save()
        return (expired, active)
    }

    @MainActor
    private func makeMachine(now: Date) -> StateMachine {
        StateMachine(
            modelContainer: container,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: .shared,
            appState: makeAppState(),
            userSettings: makeSettings()
        )
    }

    /// No key written yet means "first install" — the default must stay `.autoDelete`
    /// so upgrading users keep the behaviour they already had.
    @MainActor
    func test_reconcile_deletesExpiredSuspendedTasksWhenPolicyIsAbsent() throws {
        let now = Date().startOfDay.addingTimeInterval(12 * 60 * 60)
        let (_, active) = try makeSuspendedFixture(now: now)
        let machine = makeMachine(now: now)

        let report = withExpiryPolicy(nil) { machine.reconcile(now: now, force: true) }

        XCTAssertEqual(report.suspendedAutoDeletedCount, 1)
        let remaining = try container.mainContext.fetch(FetchDescriptor<SuspendedTaskItem>())
        XCTAssertEqual(remaining.map(\.id), [active.id])
    }

    @MainActor
    func test_reconcile_keepsOverdueSuspendedTasksUnderKeepOverduePolicy() throws {
        let now = Date().startOfDay.addingTimeInterval(12 * 60 * 60)
        let (expired, active) = try makeSuspendedFixture(now: now)
        let machine = makeMachine(now: now)

        let report = withExpiryPolicy(SuspendedExpiryPolicy.keepOverdue.rawValue) {
            machine.reconcile(now: now, force: true)
        }

        XCTAssertEqual(report.suspendedAutoDeletedCount, 0)
        let remaining = try container.mainContext.fetch(FetchDescriptor<SuspendedTaskItem>())
        XCTAssertEqual(Set(remaining.map(\.id)), [expired.id, active.id])
        XCTAssertEqual(expired.status, .active)

        // A second reconcile must be a no-op, not a late deletion.
        let second = withExpiryPolicy(SuspendedExpiryPolicy.keepOverdue.rawValue) {
            machine.reconcile(now: now, force: true)
        }
        XCTAssertEqual(second.suspendedAutoDeletedCount, 0)
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<SuspendedTaskItem>()).count, 2)
    }

    /// An unreadable value (sync glitch, future enum case) must fall back to the
    /// safe default rather than stranding records forever.
    @MainActor
    func test_reconcile_fallsBackToAutoDeleteWhenPolicyValueIsUnreadable() throws {
        let now = Date().startOfDay.addingTimeInterval(12 * 60 * 60)
        let (_, active) = try makeSuspendedFixture(now: now)
        let machine = makeMachine(now: now)

        let report = withExpiryPolicy("something-else") { machine.reconcile(now: now, force: true) }

        XCTAssertEqual(report.suspendedAutoDeletedCount, 1)
        let remaining = try container.mainContext.fetch(FetchDescriptor<SuspendedTaskItem>())
        XCTAssertEqual(remaining.map(\.id), [active.id])
    }

    @MainActor
    private func makeKillTimeEditFixture(
        at date: Date,
        followsDefaultKillTime: Bool = false
    ) throws -> (
        day: DayModel,
        nextDay: DayModel?,
        viewModel: TodayViewModel,
        timeProvider: MutableTimeProvider,
        notifications: TestNotificationService
    ) {
        let context = container.mainContext
        let week = WeekCalculator().makeWeek(for: date, status: .present)
        context.insert(week)
        let day = try XCTUnwrap(week.days.first(where: { $0.dayId == date.dayId }))
        day.status = .execute
        day.killTimeHour = 23
        day.killTimeMinute = 45
        day.followsDefaultKillTime = followsDefaultKillTime
        let focus = TaskItem(title: "First", order: 1, zone: .focus)
        focus.startedAt = date
        day.tasks.append(focus)
        day.tasks.append(TaskItem(title: "Second", order: 2, zone: .frozen))

        let nextDate = Calendar(identifier: .iso8601).date(byAdding: .day, value: 1, to: date)
        let nextDay = nextDate.flatMap { nextDate in week.days.first(where: { $0.dayId == nextDate.dayId }) }
        try context.save()

        let timeProvider = MutableTimeProvider(mockDate: date)
        let notifications = TestNotificationService()
        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: timeProvider,
            notificationService: notifications,
            appState: makeAppState(),
            userSettings: makeUserSettings(executionMode: .strict)
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()

        return (day, nextDay, viewModel, timeProvider, notifications)
    }

    private func makeKillTimeTestDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) throws -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return try XCTUnwrap(Calendar(identifier: .iso8601).date(from: components))
    }

    @MainActor
    private func makeExecutingToday(
        mode: ExecutionMode,
        frozenTitles: [String],
        timeProvider: (any TimeProviding)? = nil
    ) throws -> (DayModel, TodayViewModel) {
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        let resolvedTimeProvider = timeProvider ?? MockTimeProvider(mockDate: now)
        let context = container.mainContext
        let week = WeekCalculator().makeWeek(for: resolvedTimeProvider.today, status: .present)
        context.insert(week)
        let day = try XCTUnwrap(week.days.first(where: { $0.dayId == resolvedTimeProvider.today.dayId }))
        day.status = .execute
        day.executionMode = mode
        let focus = TaskItem(title: "First", order: 1, zone: .focus)
        focus.startedAt = resolvedTimeProvider.now.addingTimeInterval(-300)
        day.tasks.append(focus)
        for (index, title) in frozenTitles.enumerated() {
            day.tasks.append(TaskItem(title: title, order: index + 2, zone: .frozen))
        }
        try context.save()

        let settings = makeUserSettings(executionMode: mode)
        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: resolvedTimeProvider,
            notificationService: TestNotificationService(),
            appState: makeAppState(),
            userSettings: settings
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()
        return (day, viewModel)
    }

    @MainActor
    private func makeRecordingExecutingToday(
        mode: ExecutionMode,
        frozenTitles: [String]
    ) throws -> (DayModel, TodayViewModel, TestNotificationService) {
        let now = Date().startOfDay.addingTimeInterval(10 * 60 * 60)
        let context = container.mainContext
        let week = WeekCalculator().makeWeek(for: now, status: .present)
        context.insert(week)
        let day = try XCTUnwrap(week.days.first(where: { $0.dayId == now.dayId }))
        day.status = .execute
        day.executionMode = mode
        let focus = TaskItem(title: "First", order: 1, zone: .focus)
        focus.startedAt = now.addingTimeInterval(-300)
        day.tasks.append(focus)
        for (index, title) in frozenTitles.enumerated() {
            day.tasks.append(TaskItem(title: title, order: index + 2, zone: .frozen))
        }
        try context.save()

        let notifications = TestNotificationService()
        let viewModel = TodayViewModel(
            modelContext: context,
            timeProvider: MockTimeProvider(mockDate: now),
            notificationService: notifications,
            appState: makeAppState(),
            userSettings: makeUserSettings(executionMode: mode)
        )
        Self.retainTodayViewModelForTestLifetime(viewModel)
        viewModel.refresh()
        return (day, viewModel, notifications)
    }

}
