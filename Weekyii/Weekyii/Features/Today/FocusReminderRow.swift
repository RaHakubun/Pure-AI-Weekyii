import SwiftUI

// MARK: - Row

/// The expandable reminder tray that unfolds inside the focus card in flexible mode.
///
/// It is a nudge, never a record. Nothing here reads or writes `startedAt` /
/// `endedAt`, so the focus-duration statistic is untouched, and nothing here
/// changes a task's zone, so the day's state machine never moves because of it.
/// The one hard limit is the day's deadline: a reminder can never outlive the day.
struct FocusReminderRow: View {
    let taskId: UUID
    let taskTitle: String
    let deadline: Date?
    let engine: FocusReminderEngine
    let theme: WeekTheme
    let onChime: () -> Void
    let onDismiss: () -> Void

    @Environment(\.themeSkin) private var skin
    @Environment(\.scenePhase) private var scenePhase
    @State private var now = Date()
    @State private var needsForegroundStaleCheck = false
    @State private var sliderValue: Double = Double(FocusReminderLadder.fallbackMinutes)
    @State private var isDraggingSlider = false

    private var ink: Color { .weekyiiOnFeature }

    var body: some View {
        Group {
            if engine.isArmed {
                // Armed: the countdown has to move every second.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    content(now: context.date)
                }
            } else {
                // Idle: only the day's remaining room can change, and that moves slowly.
                content(now: now)
                    .task {
                        now = Date()
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .seconds(20))
                            now = Date()
                        }
                    }
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background:
                needsForegroundStaleCheck = true
            case .active:
                let activeNow = Date()
                if needsForegroundStaleCheck {
                    engine.discardIfStale(now: activeNow)
                    needsForegroundStaleCheck = false
                }
                now = activeNow
            case .inactive:
                break
            @unknown default:
                break
            }
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let cap = capMinutes(at: now)
        let remaining = engine.endsAt.map { max(0, $0.timeIntervalSince(now)) } ?? 0
        let isExpired = engine.isArmed && remaining <= 0

        if engine.isArmed {
            erasedArmedRow(remaining: remaining, isExpired: isExpired, now: now)
        } else if cap > 0 {
            erasedIdleRow(cap: cap)
        }
    }

    // Both states are erased so the slider, countdown and per-theme glyph
    // stay out of the parent focus-card stack frame.
    @inline(never)
    private func erasedArmedRow(remaining: TimeInterval, isExpired: Bool, now: Date) -> AnyView {
        AnyView(armedRow(remaining: remaining, isExpired: isExpired, now: now))
    }

    @inline(never)
    private func erasedIdleRow(cap: Int) -> AnyView {
        AnyView(idleRow(cap: cap))
    }

    // MARK: Armed / Expired

    @ViewBuilder
    private func armedRow(remaining: TimeInterval, isExpired: Bool, now: Date) -> some View {
        Group {
            if isExpired {
                expiredTray(now: now)
            } else {
                runningTray(remaining: remaining)
            }
        }
        .onChange(of: isExpired) { _, expired in
            guard scenePhase == .active, !needsForegroundStaleCheck, expired, engine.shouldChime(at: now) else {
                return
            }
            onChime()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("focusReminderCountdown")
    }

    @ViewBuilder
    private func runningTray(remaining: TimeInterval) -> some View {
        HStack(spacing: WeekSpacing.sm) {
            HStack(spacing: 6) {
                FocusReminderGlyph(isArmed: true, tint: ink, theme: theme)
                Text(Self.clockText(remaining))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundColor(ink)
                    .contentTransition(.numericText())
                    .frame(minWidth: 42, alignment: .leading)
            }

            progressBar(remaining: remaining)

            Button {
                engine.disarm()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(ink)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(ink.opacity(0.16))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "focus.reminder.off", defaultValue: "未开启"))
            .accessibilityIdentifier("focusReminderStopButton")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(trayBackground(isExpired: false))
    }

    @ViewBuilder
    private func expiredTray(now: Date) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: WeekSpacing.sm) {
                ZStack {
                    Circle()
                        .fill(ink.opacity(0.22))
                        .frame(width: 30, height: 30)
                    Image(systemName: "bell.and.waves.left.and.right.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(ink)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(String(localized: "focus.reminder.expired", defaultValue: "时间到"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(ink)
                        .lineLimit(1)
                    Text(Self.elapsedMinutesText(engine.minutes))
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(ink.opacity(0.76))
                        .lineLimit(1)
                }

                Spacer(minLength: WeekSpacing.xs)

                Button {
                    restartReminder()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .bold))
                        Text(String(localized: "focus.reminder.restart", defaultValue: "重来"))
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundColor(ink)
                    .padding(.horizontal, 11)
                    .frame(height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(ink.opacity(0.24))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(ink.opacity(0.40), lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("focusReminderRestartButton")

                Button {
                    engine.disarm()
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(ink.opacity(0.9))
                        .frame(width: 30, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(ink.opacity(0.14))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("focusReminderDismissButton")
            }

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [ink.opacity(0.28), ink.opacity(0.88), ink.opacity(0.28)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 3)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(trayBackground(isExpired: true))
    }

    @ViewBuilder
    private func progressBar(remaining: TimeInterval) -> some View {
        let total: TimeInterval = {
            if let startedAt = engine.startedAt, let endsAt = engine.endsAt {
                return max(1, endsAt.timeIntervalSince(startedAt))
            }
            return TimeInterval(max(1, engine.minutes) * 60)
        }()
        let fraction = max(0, min(1, remaining / total))
        GeometryReader { proxy in
            let fillWidth = max(fraction > 0 ? 8 : 0, proxy.size.width * fraction)
            ZStack(alignment: .leading) {
                // Recessed trough for elapsed time so contrast against the remaining
                // fill stays crisp on every theme (dark, warm, and gradient alike).
                Capsule()
                    .fill(Color.black.opacity(0.28))
                    .overlay(
                        Capsule()
                            .strokeBorder(ink.opacity(0.24), lineWidth: 0.75)
                    )
                Capsule()
                    .fill(ink)
                    .frame(width: min(proxy.size.width, fillWidth))
                    .shadow(color: ink.opacity(0.35), radius: 2, x: 0, y: 0)
            }
        }
        .frame(height: 8)
        .animation(.linear(duration: 0.9), value: fraction)
    }

    // MARK: Idle (Stepless Slider)

    @ViewBuilder
    private func idleRow(cap: Int) -> some View {
        let upper = FocusReminderLadder.upperBound(capMinutes: cap)
        let clamped = FocusReminderLadder.clampedMinutes(engine.minutes, capMinutes: cap)
            ?? FocusReminderLadder.minMinutes
        let displayedMinutes = isDraggingSlider
            ? min(max(Int(sliderValue.rounded()), FocusReminderLadder.minMinutes), max(1, upper))
            : clamped

        HStack(spacing: WeekSpacing.sm) {
            HStack(spacing: 6) {
                FocusReminderGlyph(isArmed: false, tint: ink, theme: theme)
                    .opacity(0.82)
                Text(Self.minutesText(displayedMinutes))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundColor(ink)
                    .contentTransition(.numericText())
                    .frame(minWidth: 46, alignment: .leading)
            }

            if upper > FocusReminderLadder.minMinutes {
                Slider(
                    value: Binding(
                        get: {
                            min(max(sliderValue, Double(FocusReminderLadder.minMinutes)), Double(upper))
                        },
                        set: { newValue in
                            sliderValue = newValue
                            let rounded = min(
                                max(Int(newValue.rounded()), FocusReminderLadder.minMinutes),
                                upper
                            )
                            if rounded != engine.minutes {
                                engine.retune(to: rounded, now: Date())
                            }
                        }
                    ),
                    in: Double(FocusReminderLadder.minMinutes)...Double(upper),
                    onEditingChanged: { editing in
                        isDraggingSlider = editing
                        if !editing {
                            let rounded = min(
                                max(Int(sliderValue.rounded()), FocusReminderLadder.minMinutes),
                                upper
                            )
                            sliderValue = Double(rounded)
                            adopt(rounded)
                        }
                    }
                )
                .tint(ink)
                .accessibilityLabel(String(localized: "focus.reminder.dial.label", defaultValue: "专注提醒时长"))
                .accessibilityValue(Self.minutesText(displayedMinutes))
                .accessibilityIdentifier("focusReminderDialControl")
            } else {
                Capsule()
                    .fill(ink.opacity(0.65))
                    .frame(height: 4)
                    .frame(maxWidth: .infinity)
            }

            Button {
                armFromIdle()
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(ink)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(ink.opacity(0.18))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "focus.reminder.on", defaultValue: "已开启"))
            .accessibilityIdentifier("focusReminderStartButton")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(trayBackground(isExpired: false))
        .onAppear {
            sliderValue = Double(clamped)
            adopt(clamped)
        }
        .onChange(of: engine.minutes) { _, newMinutes in
            guard !isDraggingSlider else { return }
            let synced = min(max(newMinutes, FocusReminderLadder.minMinutes), max(1, upper))
            sliderValue = Double(synced)
        }
        .onChange(of: upper) { _, newUpper in
            guard newUpper > 0 else { return }
            let synced = min(max(engine.minutes, FocusReminderLadder.minMinutes), newUpper)
            if !isDraggingSlider {
                sliderValue = Double(synced)
            }
            adopt(synced)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("focusReminderDial")
    }

    // MARK: Actions & Styling

    private func armFromIdle() {
        let startNow = Date()
        let currentCap = capMinutes(at: startNow)
        let targetMinutes = isDraggingSlider ? Int(sliderValue.rounded()) : engine.minutes
        guard let clamped = FocusReminderLadder.clampedMinutes(targetMinutes, capMinutes: currentCap) else {
            return
        }
        engine.retune(to: clamped, now: startNow)
        engine.arm(for: taskId, taskTitle: taskTitle, now: startNow)
    }

    private func restartReminder() {
        let restartNow = Date()
        let currentCap = capMinutes(at: restartNow)
        guard let clamped = FocusReminderLadder.clampedMinutes(engine.minutes, capMinutes: currentCap) else {
            engine.disarm()
            onDismiss()
            return
        }
        engine.retune(to: clamped, now: restartNow)
        engine.arm(for: taskId, taskTitle: taskTitle, now: restartNow)
    }

    @ViewBuilder
    private func trayBackground(isExpired: Bool) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(isExpired ? Color.black.opacity(0.22) : ink.opacity(0.12))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isExpired ? ink.opacity(0.10) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isExpired ? ink.opacity(0.42) : ink.opacity(0.18),
                        lineWidth: isExpired ? 1.2 : 1
                    )
            )
    }

    // MARK: Helpers

    private func adopt(_ minutes: Int) {
        guard minutes != engine.minutes else { return }
        engine.retune(to: minutes, now: Date())
    }

    private func capMinutes(at now: Date) -> Int {
        guard let deadline else { return FocusReminderLadder.fallbackMinutes }
        let remaining = deadline.timeIntervalSince(now) / 60
        guard remaining > 0 else { return 0 }
        return max(1, Int(remaining.rounded(.down)))
    }

    private static func clockText(_ remaining: TimeInterval) -> String {
        let total = Int(remaining.rounded(.up))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private static func minutesText(_ minutes: Int) -> String {
        String(
            format: String(localized: "focus.reminder.minutes", defaultValue: "%lld 分钟"),
            Int64(minutes)
        )
    }

    private static func elapsedMinutesText(_ minutes: Int) -> String {
        String(
            format: String(localized: "focus.reminder.elapsed", defaultValue: "已完成 %lld 分钟专注提醒"),
            Int64(minutes)
        )
    }
}

// MARK: - Glyph

/// The hourglass, drawn in each theme's own hand.
struct FocusReminderGlyph: View {
    let isArmed: Bool
    let tint: Color
    let theme: WeekTheme

    @Environment(\.themeSkin) private var skin

    var body: some View {
        Group {
            if skin.isQuenya {
                quenyaGlyph
            } else if skin.glyphs == .astrolabe {
                astrolabeGlyph
            } else if skin.glyphs == .celadon {
                CeladonGlyphView(glyph: isArmed ? .incenseCenser : .teaCup)
                    .frame(width: 16, height: 16)
                    .foregroundStyle(tint)
            } else if skin.glyphs == .cat {
                catGlyph
            } else if theme == .terminal {
                terminalGlyph
            } else {
                Image(systemName: isArmed ? "hourglass" : "hourglass.bottomhalf.filled")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(tint)
            }
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }

    /// Two hairline triangles with a waist — the tengwar way of drawing a glass.
    private var quenyaGlyph: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            var path = Path()
            path.move(to: CGPoint(x: w * 0.22, y: h * 0.12))
            path.addLine(to: CGPoint(x: w * 0.78, y: h * 0.12))
            path.addLine(to: CGPoint(x: w * 0.5, y: h * 0.5))
            path.closeSubpath()
            path.move(to: CGPoint(x: w * 0.22, y: h * 0.88))
            path.addLine(to: CGPoint(x: w * 0.78, y: h * 0.88))
            path.addLine(to: CGPoint(x: w * 0.5, y: h * 0.5))
            path.closeSubpath()
            context.stroke(path, with: .color(tint), lineWidth: 1.1)
            if isArmed {
                let sand = Path(ellipseIn: CGRect(
                    x: w * 0.38, y: h * 0.6, width: w * 0.24, height: h * 0.2
                ))
                context.fill(sand, with: .color(tint.opacity(0.8)))
            }
        }
    }

    /// Brass rings and a meridian needle, matching the astrolabe's dials.
    private var astrolabeGlyph: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let outer = Path(ellipseIn: CGRect(x: w * 0.12, y: h * 0.12, width: w * 0.76, height: h * 0.76))
            context.stroke(outer, with: .color(tint), lineWidth: 1.1)
            let inner = Path(ellipseIn: CGRect(x: w * 0.3, y: h * 0.3, width: w * 0.4, height: h * 0.4))
            context.stroke(inner, with: .color(tint.opacity(0.65)), lineWidth: 0.8)
            var needle = Path()
            needle.move(to: CGPoint(x: w * 0.5, y: h * 0.12))
            needle.addLine(to: CGPoint(x: w * 0.5, y: h * 0.88))
            context.stroke(needle, with: .color(tint.opacity(isArmed ? 0.95 : 0.5)), lineWidth: 1)
            for tick in [CGPoint(x: w * 0.5, y: h * 0.12), CGPoint(x: w * 0.5, y: h * 0.88)] {
                let dot = Path(ellipseIn: CGRect(x: tick.x - 1.4, y: tick.y - 1.4, width: 2.8, height: 2.8))
                context.fill(dot, with: .color(tint))
            }
        }
    }

    /// The same glass, wearing ears.
    private var catGlyph: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            var glass = Path()
            glass.move(to: CGPoint(x: w * 0.28, y: h * 0.3))
            glass.addLine(to: CGPoint(x: w * 0.72, y: h * 0.3))
            glass.addLine(to: CGPoint(x: w * 0.5, y: h * 0.54))
            glass.closeSubpath()
            glass.move(to: CGPoint(x: w * 0.28, y: h * 0.92))
            glass.addLine(to: CGPoint(x: w * 0.72, y: h * 0.92))
            glass.addLine(to: CGPoint(x: w * 0.5, y: h * 0.54))
            glass.closeSubpath()
            context.stroke(glass, with: .color(tint), lineWidth: 1.2)

            var ears = Path()
            ears.move(to: CGPoint(x: w * 0.26, y: h * 0.28))
            ears.addLine(to: CGPoint(x: w * 0.24, y: h * 0.06))
            ears.addLine(to: CGPoint(x: w * 0.42, y: h * 0.22))
            ears.move(to: CGPoint(x: w * 0.74, y: h * 0.28))
            ears.addLine(to: CGPoint(x: w * 0.76, y: h * 0.06))
            ears.addLine(to: CGPoint(x: w * 0.58, y: h * 0.22))
            context.stroke(ears, with: .color(tint), lineWidth: 1.1)

            if isArmed {
                let sand = Path(ellipseIn: CGRect(
                    x: w * 0.38, y: h * 0.68, width: w * 0.24, height: h * 0.18
                ))
                context.fill(sand, with: .color(tint.opacity(0.8)))
            }
        }
    }

    /// Two blocky triangles, as if printed in a character cell.
    private var terminalGlyph: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            var top = Path()
            top.move(to: CGPoint(x: w * 0.22, y: h * 0.14))
            top.addLine(to: CGPoint(x: w * 0.78, y: h * 0.14))
            top.addLine(to: CGPoint(x: w * 0.5, y: h * 0.48))
            top.closeSubpath()
            context.fill(top, with: .color(tint.opacity(isArmed ? 0.9 : 0.35)))

            var bottom = Path()
            bottom.move(to: CGPoint(x: w * 0.22, y: h * 0.86))
            bottom.addLine(to: CGPoint(x: w * 0.78, y: h * 0.86))
            bottom.addLine(to: CGPoint(x: w * 0.5, y: h * 0.52))
            bottom.closeSubpath()
            context.stroke(bottom, with: .color(tint), lineWidth: 1.1)
        }
    }
}
