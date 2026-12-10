import SwiftUI
import UIKit

struct CreateProjectSheet: View {
    private enum WizardStep: Int, CaseIterable {
        case goal = 0
        case timeline = 1
        case notes = 2
        case appearance = 3

        var shortTag: String {
            switch self {
            case .goal: return String(localized: "project.wizard.tag.goal", defaultValue: "01 · 立项")
            case .timeline: return String(localized: "project.wizard.tag.timeline", defaultValue: "02 · 周期")
            case .notes: return String(localized: "project.wizard.tag.notes", defaultValue: "03 · 备忘")
            case .appearance: return String(localized: "project.wizard.tag.appearance", defaultValue: "04 · 外观")
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.themeSkin) private var skin
    @EnvironmentObject private var settings: UserSettings
    let viewModel: ExtensionsViewModel
    let projectToEdit: ProjectModel?

    @State private var name = ""
    @State private var description = ""
    @State private var outcomeGoal = ""
    @State private var keyNotes = ""
    @State private var selectedColor = CreateProjectSheet.defaultColorHex
    @State private var selectedIcon = "folder.fill"
    @State private var selectedTileSize: ProjectTileSize = .medium
    @State private var startDate = Date()
    @State private var endDate = Date().addingDays(7)
    @State private var wizardStep: WizardStep = .goal
    @State private var errorMessage: String?
    @State private var hasAppliedProjectDefaults = false
    @FocusState private var focusedField: FocusTarget?

    private enum FocusTarget {
        case name, outcome, notes
    }

    private struct NotePrompt: Identifiable {
        let icon: String
        let text: String
        var id: String { text }
    }

    static let colorOptions = [
        "#E39A3F", "#43B07F", "#EE8462", "#A98CF0",
        "#46A9A2", "#4D9DE0", "#E8749F", "#9A8577",
        "#F7D3A8", "#B6E0BE", "#F6C2C6", "#D3C4F2",
        "#A9DAD2", "#A8CBF0", "#F6E3A1", "#E3DAD2"
    ]

    static let defaultColorHex = "#E39A3F"

    static let iconOptions = [
        "folder.fill", "doc.text.fill", "star.fill", "bolt.fill",
        "flag.fill", "book.fill", "hammer.fill", "puzzlepiece.fill",
        "lightbulb.fill", "chart.bar.fill", "graduationcap.fill", "airplane"
    ]

    /// Pure helper combining flexible wizard answers into `ProjectModel.projectDescription`.
    static func composeDescription(outcome: String, notes: String) -> String {
        let trimmedOutcome = outcome.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (trimmedOutcome.isEmpty, trimmedNotes.isEmpty) {
        case (true, true):
            return ""
        case (false, true):
            return trimmedOutcome
        case (true, false):
            return trimmedNotes
        case (false, false):
            return "目标：\(trimmedOutcome)\n\(trimmedNotes)"
        }
    }

    init(viewModel: ExtensionsViewModel, projectToEdit: ProjectModel? = nil) {
        self.viewModel = viewModel
        self.projectToEdit = projectToEdit
        _name = State(initialValue: projectToEdit?.name ?? "")
        _description = State(initialValue: projectToEdit?.projectDescription ?? "")
        _selectedColor = State(initialValue: projectToEdit?.color ?? Self.defaultColorHex)
        _selectedIcon = State(initialValue: projectToEdit?.icon ?? "folder.fill")
        _selectedTileSize = State(initialValue: projectToEdit?.tileSize ?? .medium)
        _startDate = State(initialValue: projectToEdit?.startDate ?? Date())
        _endDate = State(initialValue: projectToEdit?.endDate ?? Date().addingDays(7))
    }

    private var isEditingExisting: Bool { projectToEdit != nil }
    private var accentColor: Color { Color.weekyiiEmphasis(hex: selectedColor) }
    private var swatchColor: Color { Color(hex: selectedColor) }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var spanDays: Int {
        let cal = WeekyiiTimeZone.calendar
        return max((cal.dateComponents([.day], from: cal.startOfDay(for: startDate), to: cal.startOfDay(for: endDate)).day ?? 0) + 1, 1)
    }

    private var approxWeeks: Int {
        max(Int(ceil(Double(spanDays) / 7.0)), 1)
    }

    private var surfaceFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.065)
            : Color.backgroundSecondary.opacity(0.92)
    }

    private var surfaceBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.11)
            : accentColor.opacity(0.16)
    }

    var body: some View {
        Group {
            if isEditingExisting {
                NavigationStack {
                    editExistingForm
                        .background(Color.backgroundPrimary)
                        .navigationTitle("编辑项目")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(String(localized: "action.cancel")) { dismiss() }
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("保存") { saveExistingProject() }
                                    .disabled(trimmedName.isEmpty)
                            }
                        }
                }
            } else {
                fullScreenProjectStudio
            }
        }
        .onAppear {
            guard projectToEdit == nil, !hasAppliedProjectDefaults else { return }
            startDate = Date()
            endDate = Date().addingDays(max(settings.defaultProjectDurationDays, 1))
            selectedTileSize = settings.defaultProjectTileSize
            if Self.colorOptions.contains(settings.defaultProjectColorHex) {
                selectedColor = settings.defaultProjectColorHex
            }
            if Self.iconOptions.contains(settings.defaultProjectIconName) {
                selectedIcon = settings.defaultProjectIconName
            }
            hasAppliedProjectDefaults = true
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

    // MARK: - Full-Screen Ceremonial Project Studio

    private var fullScreenProjectStudio: some View {
        ZStack {
            // Atmospheric color-reactive backdrop
            studioBackdrop

            VStack(spacing: 0) {
                studioTopBar

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        // Living Project Charter Hero Card (always present, grows across steps)
                        livingCharterHeroCard
                            .animation(.spring(response: 0.36, dampingFraction: 0.84), value: selectedColor)
                            .animation(.spring(response: 0.36, dampingFraction: 0.84), value: selectedIcon)
                            .animation(.spring(response: 0.36, dampingFraction: 0.84), value: selectedTileSize)

                        // Active step editorial stage
                        Group {
                            switch wizardStep {
                            case .goal:
                                wizardStep1Goal
                            case .timeline:
                                wizardStep2Timeline
                            case .notes:
                                wizardStep3Notes
                            case .appearance:
                                wizardStep4Appearance
                            }
                        }
                        .id(wizardStep)
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)

                studioBottomDock
            }
        }
    }

    private var studioBackdrop: some View {
        ZStack {
            Color.backgroundPrimary.ignoresSafeArea()

            // Top radial ambient glow reacting to selected project color
            RadialGradient(
                colors: [
                    swatchColor.opacity(colorScheme == .dark ? 0.30 : 0.24),
                    accentColor.opacity(colorScheme == .dark ? 0.12 : 0.08),
                    Color.clear
                ],
                center: .top,
                startRadius: 20,
                endRadius: 460
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.45), value: selectedColor)

            // Secondary lower-right subtle aura
            RadialGradient(
                colors: [
                    accentColor.opacity(colorScheme == .dark ? 0.14 : 0.09),
                    Color.clear
                ],
                center: .bottomTrailing,
                startRadius: 10,
                endRadius: 340
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.45), value: selectedColor)
        }
    }

    private var studioTopBar: some View {
        VStack(spacing: 12) {
            HStack {
                if wizardStep != .goal {
                    Button {
                        focusedField = nil
                        withAnimation(.snappy(duration: 0.28)) {
                            if let prev = WizardStep(rawValue: wizardStep.rawValue - 1) {
                                wizardStep = prev
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.textPrimary)
                            .frame(width: 36, height: 36)
                            .background(surfaceFill, in: Circle())
                            .overlay(Circle().strokeBorder(surfaceBorder, lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 36, height: 36)
                }

                Spacer()

                Text(wizardStep.shortTag)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(accentColor.opacity(colorScheme == .dark ? 0.20 : 0.12), in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(accentColor.opacity(0.24), lineWidth: 0.75)
                    )

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Color.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(surfaceFill, in: Circle())
                        .overlay(Circle().strokeBorder(surfaceBorder, lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "action.cancel"))
            }

            // Sleek 4-segment progress rail
            HStack(spacing: 6) {
                ForEach(WizardStep.allCases, id: \.rawValue) { step in
                    let isActive = step == wizardStep
                    let isPassed = step.rawValue < wizardStep.rawValue
                    Capsule()
                        .fill(
                            isActive || isPassed
                                ? LinearGradient(colors: [swatchColor, accentColor], startPoint: .leading, endPoint: .trailing)
                                : LinearGradient(colors: [Color.textTertiary.opacity(0.18), Color.textTertiary.opacity(0.18)], startPoint: .leading, endPoint: .trailing)
                        )
                        .frame(height: isActive ? 5 : 3.5)
                        .animation(.snappy(duration: 0.26), value: wizardStep)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    // MARK: - Living Project Charter Hero Card

    private var livingCharterHeroCard: some View {
        let composedDesc = Self.composeDescription(outcome: outcomeGoal, notes: keyNotes)
        let isShowcase = wizardStep == .appearance
        let displayedWeeks = min(approxWeeks, 8)

        return ZStack(alignment: .bottomTrailing) {
            // Giant subtle watermark emblem
            Image(systemName: selectedIcon)
                .font(.system(size: isShowcase ? 104 : 84, weight: .bold))
                .foregroundStyle(accentColor.opacity(colorScheme == .dark ? 0.10 : 0.08))
                .offset(x: 16, y: 18)

            VStack(alignment: .leading, spacing: isShowcase ? 16 : 12) {
                HStack(alignment: .center, spacing: 13) {
                    // Glowing tactile emblem
                    ZStack {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [swatchColor, accentColor],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: isShowcase ? 52 : 46, height: isShowcase ? 52 : 46)
                            .shadow(color: accentColor.opacity(0.36), radius: 10, y: 5)

                        Image(systemName: selectedIcon)
                            .font(.system(size: isShowcase ? 23 : 20, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(trimmedName.isEmpty ? String(localized: "project.create.name.placeholder") : trimmedName)
                            .font(.system(size: isShowcase ? 21 : 18.5, weight: .bold, design: .rounded))
                            .foregroundStyle(trimmedName.isEmpty ? Color.textTertiary : Color.textPrimary)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Text("\(startDate.formatted(.dateTime.month().day())) – \(endDate.formatted(.dateTime.month().day()))")
                                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.textSecondary)

                            Text("·")
                                .foregroundStyle(Color.textTertiary)

                            Text("\(spanDays)d")
                                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(accentColor)
                        }
                    }

                    Spacer(minLength: 4)

                    // Live tile size pill
                    Text("\(selectedTileSize.colSpan)×\(selectedTileSize.rowSpan)")
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.13), in: Capsule())
                }

                if !composedDesc.isEmpty {
                    Text(composedDesc)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Week-stage cadence rail preview
                HStack(spacing: 4) {
                    ForEach(0..<displayedWeeks, id: \.self) { idx in
                        Capsule()
                            .fill(idx == 0 ? accentColor : accentColor.opacity(colorScheme == .dark ? 0.26 : 0.20))
                            .frame(height: 4.5)
                    }
                }
            }
            .padding(isShowcase ? 20 : 16)
        }
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [swatchColor.opacity(0.22), Color.backgroundSecondary.opacity(0.95)]
                                : [Color.white.opacity(0.96), swatchColor.opacity(0.14)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            accentColor.opacity(colorScheme == .dark ? 0.55 : 0.42),
                            accentColor.opacity(0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.15
                )
        )
        .shadow(
            color: accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14),
            radius: isShowcase ? 18 : 12,
            y: isShowcase ? 9 : 6
        )
    }

    // MARK: - Step 1: Goal & Identity

    private var wizardStep1Goal: some View {
        VStack(alignment: .leading, spacing: 18) {
            studioStepTitle(
                title: String(localized: "project.wizard.step1.title", defaultValue: "这个项目想达成什么？"),
                subtitle: String(localized: "project.wizard.step1.sub", defaultValue: "先给它起个明确的名字，再写一句完成时的画面。")
            )

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Label(String(localized: "project.create.name"), systemImage: "sparkles")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .foregroundStyle(accentColor)

                    TextField(String(localized: "project.create.name.placeholder"), text: $name)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.textPrimary)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .outcome }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.backgroundPrimary.opacity(colorScheme == .dark ? 0.55 : 0.72))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(
                                    focusedField == .name ? accentColor : Color.textTertiary.opacity(0.16),
                                    lineWidth: focusedField == .name ? 1.5 : 0.85
                                )
                        )
                        .accessibilityIdentifier("projectCreateNameField")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label(
                        String(localized: "project.wizard.outcome.label", defaultValue: "期望成果（选填）"),
                        systemImage: "scope"
                    )
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.textSecondary)

                    TextField(
                        String(localized: "project.wizard.outcome.placeholder", defaultValue: "例如：顺利发布 1.3 版本并完成审核材料"),
                        text: $outcomeGoal,
                        axis: .vertical
                    )
                    .font(.system(size: 15, weight: .medium))
                    .lineLimit(2...4)
                    .focused($focusedField, equals: .outcome)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.backgroundPrimary.opacity(colorScheme == .dark ? 0.55 : 0.72))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                focusedField == .outcome ? accentColor : Color.textTertiary.opacity(0.16),
                                lineWidth: focusedField == .outcome ? 1.5 : 0.85
                            )
                    )
                }
            }
            .padding(18)
            .background(surfaceFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(surfaceBorder, lineWidth: 0.9)
            )
        }
    }

    // MARK: - Step 2: Timeline & Cadence

    private var wizardStep2Timeline: some View {
        VStack(alignment: .leading, spacing: 18) {
            studioStepTitle(
                title: String(localized: "project.wizard.step2.title", defaultValue: "打算用多久完成它？"),
                subtitle: String(localized: "project.wizard.step2.sub", defaultValue: "起止周期会直接生成项目的推进阶段与周期流逝标尺。")
            )

            // Big Expressive Duration Counter
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text("\(spanDays)")
                    .font(.system(size: 46, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(accentColor)
                    .contentTransition(.numericText())

                Text(String(format: String(localized: "project.wizard.span_summary", defaultValue: "共 %1$lld 天 · 约 %2$lld 个推进周"), Int64(spanDays), Int64(approxWeeks)))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.textSecondary)

                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(
                LinearGradient(
                    colors: [accentColor.opacity(colorScheme == .dark ? 0.18 : 0.11), surfaceFill],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(accentColor.opacity(0.22), lineWidth: 0.9)
            )

            // 4-column tactile duration preset cards
            HStack(spacing: 9) {
                durationChip(label: String(localized: "project.wizard.dur.1w", defaultValue: "1 周"), sub: "7d", days: 7)
                durationChip(label: String(localized: "project.wizard.dur.2w", defaultValue: "2 周"), sub: "14d", days: 14)
                durationChip(label: String(localized: "project.wizard.dur.1m", defaultValue: "1 个月"), sub: "30d", days: 30)
                durationChip(label: String(localized: "project.wizard.dur.1q", defaultValue: "1 季度"), sub: "90d", days: 90)
            }

            // Unified date pickers card
            VStack(spacing: 14) {
                DatePicker(String(localized: "project.create.start_date"), selection: $startDate, displayedComponents: .date)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .tint(accentColor)
                    .onChange(of: startDate) { _, newStart in
                        if endDate < newStart {
                            endDate = newStart.addingDays(7)
                        }
                    }

                Divider().overlay(Color.textTertiary.opacity(0.14))

                DatePicker(String(localized: "project.create.end_date"), selection: $endDate, in: startDate..., displayedComponents: .date)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .tint(accentColor)
            }
            .padding(18)
            .background(surfaceFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(surfaceBorder, lineWidth: 0.9)
            )
        }
    }

    private func durationChip(label: String, sub: String, days: Int) -> some View {
        let cal = WeekyiiTimeZone.calendar
        let currentDays = max((cal.dateComponents([.day], from: cal.startOfDay(for: startDate), to: cal.startOfDay(for: endDate)).day ?? 0), 0)
        let isSelected = abs(currentDays - days) <= 1

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.snappy(duration: 0.22)) {
                endDate = startDate.addingDays(days)
            }
        } label: {
            VStack(spacing: 3) {
                Text(label)
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(isSelected ? .white : Color.textPrimary)
                Text(sub)
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(isSelected ? .white.opacity(0.82) : Color.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                isSelected
                    ? LinearGradient(colors: [swatchColor, accentColor], startPoint: .topLeading, endPoint: .bottomTrailing)
                    : LinearGradient(colors: [surfaceFill, surfaceFill], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 15, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(isSelected ? Color.clear : surfaceBorder, lineWidth: 0.9)
            )
            .shadow(color: isSelected ? accentColor.opacity(0.30) : .clear, radius: 8, y: 4)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 3: Notes & Constraints

    private var wizardStep3Notes: some View {
        VStack(alignment: .leading, spacing: 18) {
            studioStepTitle(
                title: String(localized: "project.wizard.step3.title", defaultValue: "还有哪些关键约束或备忘？"),
                subtitle: String(localized: "project.wizard.step3.sub", defaultValue: "这些灵活补充会和你的目标一起整理存入项目说明，随时可修改。")
            )

            HStack(spacing: 0) {
                // Editorial left accent rail
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(LinearGradient(colors: [swatchColor, accentColor.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 4)
                    .padding(.vertical, 16)
                    .padding(.leading, 14)

                VStack(alignment: .leading, spacing: 14) {
                    TextField(
                        String(localized: "project.wizard.notes.placeholder", defaultValue: "例如：验收标准、关键风险、第一周里程碑…"),
                        text: $keyNotes,
                        axis: .vertical
                    )
                    .font(.system(size: 15.5, weight: .medium))
                    .lineLimit(5...9)
                    .focused($focusedField, equals: .notes)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.backgroundPrimary.opacity(colorScheme == .dark ? 0.50 : 0.68))
                    )

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([
                                NotePrompt(icon: "checkmark.seal.fill", text: String(localized: "project.wizard.prompt.criteria", defaultValue: "验收标准：")),
                                NotePrompt(icon: "flag.fill", text: String(localized: "project.wizard.prompt.milestone", defaultValue: "首个里程碑：")),
                                NotePrompt(icon: "exclamationmark.triangle.fill", text: String(localized: "project.wizard.prompt.risk", defaultValue: "注意事项："))
                            ]) { prompt in
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    keyNotes = keyNotes.isEmpty ? prompt.text : "\(keyNotes)\n\(prompt.text)"
                                    focusedField = .notes
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: prompt.icon)
                                            .font(.system(size: 10.5, weight: .bold))
                                        Text(prompt.text.replacingOccurrences(of: "：", with: ""))
                                            .font(.system(size: 12, weight: .bold, design: .rounded))
                                    }
                                    .foregroundStyle(accentColor)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(accentColor.opacity(colorScheme == .dark ? 0.20 : 0.11), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.vertical, 16)
                .padding(.horizontal, 14)
            }
            .background(surfaceFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(surfaceBorder, lineWidth: 0.9)
            )
        }
    }

    // MARK: - Step 4: Appearance & Tile Studio

    private var wizardStep4Appearance: some View {
        VStack(alignment: .leading, spacing: 16) {
            studioStepTitle(
                title: String(localized: "project.wizard.step4.title", defaultValue: "为它挑一套专属外观"),
                subtitle: String(localized: "project.wizard.step4.sub", defaultValue: "颜色、图标与磁贴尺寸都会立刻体现在你的项目看板中。")
            )

            studioColorCard
            studioIconCard
            studioTileSizeCard
        }
    }

    private var studioColorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "project.create.color"))
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color.textSecondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 12) {
                ForEach(Self.colorOptions, id: \.self) { hex in
                    let isSelected = selectedColor == hex
                    ZStack {
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 32, height: 32)
                            .shadow(color: Color(hex: hex).opacity(isSelected ? 0.50 : 0.18), radius: isSelected ? 6 : 2, y: 2)

                        if isSelected {
                            Circle()
                                .strokeBorder(Color.textPrimary, lineWidth: 2.2)
                                .frame(width: 40, height: 40)

                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                        }
                    }
                    .frame(height: 40)
                    .contentShape(Circle())
                    .onTapGesture {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            selectedColor = hex
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(surfaceFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(surfaceBorder, lineWidth: 0.9))
    }

    private var studioIconCard: some View {
        let idleFill = Color.backgroundPrimary.opacity(colorScheme == .dark ? 0.55 : 0.72)
        return VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "project.create.icon"))
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color.textSecondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                ForEach(Self.iconOptions, id: \.self) { icon in
                    let isSelected = selectedIcon == icon
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(
                                isSelected
                                    ? LinearGradient(colors: [swatchColor, accentColor], startPoint: .topLeading, endPoint: .bottomTrailing)
                                    : LinearGradient(colors: [idleFill, idleFill], startPoint: .top, endPoint: .bottom)
                            )
                            .frame(height: 44)
                            .shadow(color: isSelected ? accentColor.opacity(0.32) : .clear, radius: 7, y: 3)

                        Image(systemName: icon)
                            .font(.system(size: 18, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? .white : Color.textSecondary)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .onTapGesture {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.8)) {
                            selectedIcon = icon
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(surfaceFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(surfaceBorder, lineWidth: 0.9))
    }

    private var studioTileSizeCard: some View {
        let idleFill = Color.backgroundPrimary.opacity(colorScheme == .dark ? 0.55 : 0.72)
        return VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "project.wizard.tile_size", defaultValue: "默认磁贴尺寸"))
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color.textSecondary)

            HStack(spacing: 10) {
                ForEach(ProjectTileSize.allCases, id: \.self) { size in
                    let isSelected = selectedTileSize == size
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.22)) { selectedTileSize = size }
                    } label: {
                        VStack(spacing: 7) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(isSelected ? Color.white.opacity(0.92) : accentColor.opacity(0.28))
                                    .frame(
                                        width: CGFloat(size.colSpan) * 10.5,
                                        height: CGFloat(size.rowSpan) * 10.5
                                    )
                            }
                            .frame(height: 24)

                            Text("\(size.colSpan)×\(size.rowSpan)")
                                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(isSelected ? .white : Color.textPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            isSelected
                                ? LinearGradient(colors: [swatchColor, accentColor], startPoint: .topLeading, endPoint: .bottomTrailing)
                                : LinearGradient(colors: [idleFill, idleFill], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                        .shadow(color: isSelected ? accentColor.opacity(0.30) : .clear, radius: 7, y: 3)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(surfaceFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(surfaceBorder, lineWidth: 0.9))
    }

    private func studioStepTitle(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .foregroundStyle(Color.textPrimary)
            Text(subtitle)
                .font(.system(size: 14))
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Floating Studio Bottom Dock

    private var studioBottomDock: some View {
        let isDisabled = wizardStep == .goal && trimmedName.isEmpty
        return HStack(spacing: 12) {
            Button {
                focusedField = nil
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                handleWizardPrimaryAction()
            } label: {
                HStack(spacing: 8) {
                    Text(wizardPrimaryTitle)
                        .font(.system(size: 16.5, weight: .bold, design: .rounded))
                    Image(systemName: wizardStep == .appearance ? "sparkles" : "arrow.right")
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    isDisabled
                        ? LinearGradient(colors: [Color.textTertiary.opacity(0.38), Color.textTertiary.opacity(0.38)], startPoint: .leading, endPoint: .trailing)
                        : LinearGradient(colors: [swatchColor, accentColor], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .shadow(color: isDisabled ? .clear : accentColor.opacity(0.38), radius: 14, y: 6)
            }
            .buttonStyle(ScaleButtonStyle())
            .disabled(isDisabled)
            .accessibilityIdentifier("projectWizardNextButton")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(alignment: .top) {
                    Divider().overlay(surfaceBorder)
                }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private var wizardPrimaryTitle: String {
        switch wizardStep {
        case .goal, .timeline:
            return String(localized: "project.wizard.next", defaultValue: "下一步")
        case .notes:
            return keyNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? String(localized: "project.wizard.skip_notes", defaultValue: "跳过，去选外观")
                : String(localized: "project.wizard.next", defaultValue: "下一步")
        case .appearance:
            return String(localized: "action.create")
        }
    }

    private func handleWizardPrimaryAction() {
        switch wizardStep {
        case .goal:
            withAnimation(.snappy(duration: 0.28)) { wizardStep = .timeline }
        case .timeline:
            withAnimation(.snappy(duration: 0.28)) { wizardStep = .notes }
        case .notes:
            withAnimation(.snappy(duration: 0.28)) { wizardStep = .appearance }
        case .appearance:
            createNewProject()
        }
    }

    // MARK: - Edit Existing Project (Fast Full-Field Form)

    private var editExistingForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                livingCharterHeroCard

                WeekCard(accentColor: accentColor) {
                    VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                        Text(String(localized: "project.create.name"))
                            .font(.bodyMedium)
                            .foregroundColor(.textSecondary)
                        TextField(String(localized: "project.create.name.placeholder"), text: $name)
                            .font(.bodyLarge)
                            .padding(WeekSpacing.md)
                            .background(Color.backgroundTertiary)
                            .cornerRadius(WeekRadius.small)
                    }
                }

                WeekCard {
                    VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                        Text(String(localized: "project.create.description"))
                            .font(.bodyMedium)
                            .foregroundColor(.textSecondary)
                        TextField(String(localized: "project.create.description.placeholder"), text: $description, axis: .vertical)
                            .font(.bodyMedium)
                            .lineLimit(3...8)
                            .padding(WeekSpacing.md)
                            .background(Color.backgroundTertiary)
                            .cornerRadius(WeekRadius.small)
                    }
                }

                editColorPickerCard
                editIconPickerCard

                WeekCard {
                    VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                        Text(String(localized: "project.create.date_range"))
                            .font(.bodyMedium)
                            .foregroundColor(.textSecondary)

                        DatePicker(String(localized: "project.create.start_date"), selection: $startDate, displayedComponents: .date)
                            .font(.bodyMedium)
                        DatePicker(String(localized: "project.create.end_date"), selection: $endDate, in: startDate..., displayedComponents: .date)
                            .font(.bodyMedium)
                    }
                }
            }
            .weekPadding(WeekSpacing.base)
        }
    }

    private var editColorPickerCard: some View {
        WeekCard {
            VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                Text(String(localized: "project.create.color"))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.textSecondary)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: WeekSpacing.sm) {
                    ForEach(Self.colorOptions, id: \.self) { hex in
                        ZStack {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 32, height: 32)
                            if selectedColor == hex {
                                Circle()
                                    .stroke(Color.textPrimary, lineWidth: 2.5)
                                    .scaleEffect(1.25)
                                    .frame(width: 32, height: 32)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.weekyiiTileInk)
                            }
                        }
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.15)) { selectedColor = hex }
                        }
                    }
                }
            }
        }
    }

    private var editIconPickerCard: some View {
        WeekCard {
            VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                Text(String(localized: "project.create.icon"))
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.textSecondary)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: WeekSpacing.sm) {
                    ForEach(Self.iconOptions, id: \.self) { icon in
                        ZStack {
                            RoundedRectangle(cornerRadius: WeekRadius.small, style: .continuous)
                                .fill(selectedIcon == icon ? accentColor.opacity(0.15) : Color.backgroundTertiary)
                                .frame(width: 44, height: 44)
                            Image(systemName: icon)
                                .font(.system(size: 18))
                                .foregroundColor(selectedIcon == icon ? accentColor : .textTertiary)
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: WeekRadius.small, style: .continuous)
                                .stroke(selectedIcon == icon ? accentColor : .clear, lineWidth: 1.5)
                        )
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.15)) { selectedIcon = icon }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Persistence

    private func createNewProject() {
        let finalDescription = Self.composeDescription(outcome: outcomeGoal, notes: keyNotes)
        let project = viewModel.createProject(
            name: name,
            description: finalDescription,
            color: selectedColor,
            icon: selectedIcon,
            startDate: startDate,
            endDate: endDate,
            tileSize: selectedTileSize
        )
        if project != nil {
            dismiss()
        } else {
            errorMessage = viewModel.errorMessage
        }
    }

    private func saveExistingProject() {
        guard let projectToEdit else { return }
        if viewModel.updateProject(
            projectToEdit,
            name: name,
            description: description,
            color: selectedColor,
            icon: selectedIcon,
            startDate: startDate,
            endDate: endDate
        ) {
            dismiss()
        } else {
            errorMessage = viewModel.errorMessage
        }
    }
}
