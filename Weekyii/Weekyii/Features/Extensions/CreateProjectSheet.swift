import SwiftUI

struct CreateProjectSheet: View {
    private enum WizardStep: Int, CaseIterable {
        case goal = 0
        case timeline = 1
        case notes = 2
        case appearance = 3
    }

    @Environment(\.dismiss) private var dismiss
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
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Group {
                if isEditingExisting {
                    editExistingForm
                } else {
                    guidedCreationWizard
                }
            }
            .background(Color.backgroundPrimary)
            .navigationTitle(isEditingExisting ? "编辑项目" : String(localized: "project.create.title"))
            .navigationBarTitleDisplayMode(.inline)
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "action.cancel")) {
                        dismiss()
                    }
                }
                if isEditingExisting {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") {
                            saveExistingProject()
                        }
                        .disabled(trimmedName.isEmpty)
                    }
                }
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
    }

    // MARK: - 4-Step Guided Creation Wizard

    private var guidedCreationWizard: some View {
        VStack(spacing: 0) {
            // Step indicator rail
            HStack(spacing: 6) {
                ForEach(WizardStep.allCases, id: \.rawValue) { step in
                    Capsule()
                        .fill(step.rawValue <= wizardStep.rawValue ? accentColor : Color.textTertiary.opacity(0.18))
                        .frame(height: 4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .animation(.snappy(duration: 0.25), value: wizardStep)

            ScrollView {
                VStack(alignment: .leading, spacing: WeekSpacing.lg) {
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
                .weekPadding(WeekSpacing.base)
            }
            .scrollIndicators(.hidden)

            // Bottom navigation dock
            HStack(spacing: 10) {
                if wizardStep != .goal {
                    Button {
                        withAnimation(.snappy(duration: 0.24)) {
                            if let prev = WizardStep(rawValue: wizardStep.rawValue - 1) {
                                wizardStep = prev
                            }
                        }
                    } label: {
                        Text(String(localized: "project.wizard.back", defaultValue: "上一步"))
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.textSecondary)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                            .background(Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    handleWizardPrimaryAction()
                } label: {
                    Text(wizardPrimaryTitle)
                        .font(.system(size: 15.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            (wizardStep == .goal && trimmedName.isEmpty) ? Color.textTertiary.opacity(0.4) : accentColor,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .disabled(wizardStep == .goal && trimmedName.isEmpty)
                .accessibilityIdentifier("projectWizardNextButton")
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 16)
            .background(Color.backgroundPrimary)
        }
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
            withAnimation(.snappy(duration: 0.24)) { wizardStep = .timeline }
        case .timeline:
            withAnimation(.snappy(duration: 0.24)) { wizardStep = .notes }
        case .notes:
            withAnimation(.snappy(duration: 0.24)) { wizardStep = .appearance }
        case .appearance:
            createNewProject()
        }
    }

    private var wizardStep1Goal: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            wizardHeader(
                stepLabel: "1 / 4",
                title: String(localized: "project.wizard.step1.title", defaultValue: "这个项目想达成什么？"),
                subtitle: String(localized: "project.wizard.step1.sub", defaultValue: "先给它起个明确的名字，再写一句完成时的画面。")
            )

            WeekCard(accentColor: accentColor) {
                VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                    Text(String(localized: "project.create.name"))
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.textSecondary)
                    TextField(String(localized: "project.create.name.placeholder"), text: $name)
                        .font(.bodyLarge)
                        .padding(WeekSpacing.md)
                        .background(Color.backgroundTertiary)
                        .cornerRadius(WeekRadius.small)
                        .accessibilityIdentifier("projectCreateNameField")
                }
            }

            WeekCard {
                VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                    Text(String(localized: "project.wizard.outcome.label", defaultValue: "期望成果（选填）"))
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.textSecondary)
                    TextField(
                        String(localized: "project.wizard.outcome.placeholder", defaultValue: "例如：顺利发布 1.3 版本并完成审核材料"),
                        text: $outcomeGoal,
                        axis: .vertical
                    )
                    .font(.bodyMedium)
                    .lineLimit(2...4)
                    .padding(WeekSpacing.md)
                    .background(Color.backgroundTertiary)
                    .cornerRadius(WeekRadius.small)
                }
            }
        }
    }

    private var wizardStep2Timeline: some View {
        let cal = WeekyiiTimeZone.calendar
        let spanDays = max((cal.dateComponents([.day], from: cal.startOfDay(for: startDate), to: cal.startOfDay(for: endDate)).day ?? 0) + 1, 1)
        let approxWeeks = max(Int(ceil(Double(spanDays) / 7.0)), 1)

        return VStack(alignment: .leading, spacing: WeekSpacing.md) {
            wizardHeader(
                stepLabel: "2 / 4",
                title: String(localized: "project.wizard.step2.title", defaultValue: "打算用多久完成它？"),
                subtitle: String(localized: "project.wizard.step2.sub", defaultValue: "起止周期会直接生成项目的推进阶段与周期流逝标尺。")
            )

            // Quick duration presets
            HStack(spacing: 8) {
                durationChip(label: String(localized: "project.wizard.dur.1w", defaultValue: "1 周"), days: 7)
                durationChip(label: String(localized: "project.wizard.dur.2w", defaultValue: "2 周"), days: 14)
                durationChip(label: String(localized: "project.wizard.dur.1m", defaultValue: "1 个月"), days: 30)
                durationChip(label: String(localized: "project.wizard.dur.1q", defaultValue: "1 季度"), days: 90)
            }

            WeekCard {
                VStack(alignment: .leading, spacing: WeekSpacing.md) {
                    DatePicker(String(localized: "project.create.start_date"), selection: $startDate, displayedComponents: .date)
                        .font(.bodyMedium)
                        .onChange(of: startDate) { _, newStart in
                            if endDate < newStart {
                                endDate = newStart.addingDays(7)
                            }
                        }
                    Divider()
                    DatePicker(String(localized: "project.create.end_date"), selection: $endDate, in: startDate..., displayedComponents: .date)
                        .font(.bodyMedium)

                    HStack {
                        Image(systemName: "calendar.badge.clock")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accentColor)
                        Text(String(format: String(localized: "project.wizard.span_summary", defaultValue: "共 %1$lld 天 · 约 %2$lld 个推进周"), Int64(spanDays), Int64(approxWeeks)))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.textSecondary)
                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private func durationChip(label: String, days: Int) -> some View {
        let cal = WeekyiiTimeZone.calendar
        let currentDays = max((cal.dateComponents([.day], from: cal.startOfDay(for: startDate), to: cal.startOfDay(for: endDate)).day ?? 0), 0)
        let isSelected = abs(currentDays - days) <= 1

        return Button {
            withAnimation(.snappy(duration: 0.2)) {
                endDate = startDate.addingDays(days)
            }
        } label: {
            Text(label)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(isSelected ? .white : Color.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(isSelected ? accentColor : Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(isSelected ? Color.clear : Color.textTertiary.opacity(0.16), lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
    }

    private var wizardStep3Notes: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            wizardHeader(
                stepLabel: "3 / 4",
                title: String(localized: "project.wizard.step3.title", defaultValue: "还有哪些关键约束或备忘？"),
                subtitle: String(localized: "project.wizard.step3.sub", defaultValue: "这些灵活补充会和你的目标一起整理存入项目说明，随时可修改。")
            )

            WeekCard {
                VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                    TextField(
                        String(localized: "project.wizard.notes.placeholder", defaultValue: "例如：验收标准、关键风险、第一周里程碑…"),
                        text: $keyNotes,
                        axis: .vertical
                    )
                    .font(.bodyMedium)
                    .lineLimit(4...8)
                    .padding(WeekSpacing.md)
                    .background(Color.backgroundTertiary)
                    .cornerRadius(WeekRadius.small)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach([
                                String(localized: "project.wizard.prompt.criteria", defaultValue: "验收标准："),
                                String(localized: "project.wizard.prompt.milestone", defaultValue: "首个里程碑："),
                                String(localized: "project.wizard.prompt.risk", defaultValue: "注意事项：")
                            ], id: \.self) { prompt in
                                Button {
                                    keyNotes = keyNotes.isEmpty ? prompt : "\(keyNotes)\n\(prompt)"
                                } label: {
                                    Text("+ \(prompt.replacingOccurrences(of: "：", with: ""))")
                                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                        .foregroundStyle(accentColor)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(accentColor.opacity(0.11), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private var wizardStep4Appearance: some View {
        VStack(alignment: .leading, spacing: WeekSpacing.md) {
            wizardHeader(
                stepLabel: "4 / 4",
                title: String(localized: "project.wizard.step4.title", defaultValue: "为它挑一套专属外观"),
                subtitle: String(localized: "project.wizard.step4.sub", defaultValue: "颜色、图标与磁贴尺寸都会立刻体现在你的项目看板中。")
            )

            previewCard
            colorPickerCard
            iconPickerCard

            WeekCard {
                VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                    Text(String(localized: "project.wizard.tile_size", defaultValue: "默认磁贴尺寸"))
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.textSecondary)

                    HStack(spacing: 8) {
                        ForEach(ProjectTileSize.allCases, id: \.self) { size in
                            let isSelected = selectedTileSize == size
                            Button {
                                withAnimation(.snappy(duration: 0.2)) { selectedTileSize = size }
                            } label: {
                                Text("\(size.colSpan)×\(size.rowSpan)")
                                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(isSelected ? .white : Color.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(isSelected ? accentColor : Color.backgroundTertiary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func wizardHeader(stepLabel: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(stepLabel)
                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(accentColor)
            Text(title)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(Color.textPrimary)
            Text(subtitle)
                .font(.system(size: 13.5))
                .foregroundStyle(Color.textSecondary)
        }
    }

    // MARK: - Edit Existing Project (Fast Full-Field Form)

    private var editExistingForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                previewCard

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

                colorPickerCard
                iconPickerCard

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

    // MARK: - Shared Cards

    private var colorPickerCard: some View {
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
                            withAnimation(.easeInOut(duration: 0.15)) {
                                selectedColor = hex
                            }
                        }
                    }
                }
            }
        }
    }

    private var iconPickerCard: some View {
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
                            withAnimation(.easeInOut(duration: 0.15)) {
                                selectedIcon = icon
                            }
                        }
                    }
                }
            }
        }
    }

    private var previewCard: some View {
        let previewDescription = isEditingExisting
            ? description
            : Self.composeDescription(outcome: outcomeGoal, notes: keyNotes)

        return VStack(alignment: .leading, spacing: 0) {
            LinearGradient(
                colors: [accentColor, accentColor.opacity(0.6)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 5)

            HStack(spacing: WeekSpacing.sm) {
                ZStack {
                    Circle()
                        .fill(accentColor.opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: selectedIcon)
                        .font(.system(size: 20))
                        .foregroundColor(accentColor)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(trimmedName.isEmpty ? String(localized: "project.create.name.placeholder") : trimmedName)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(trimmedName.isEmpty ? .textTertiary : .textPrimary)
                        .lineLimit(1)

                    if !previewDescription.isEmpty {
                        Text(previewDescription)
                            .font(.caption)
                            .foregroundColor(.textSecondary)
                            .lineLimit(2)
                    } else {
                        Text("\(startDate.formatted(.dateTime.month().day())) – \(endDate.formatted(.dateTime.month().day()))")
                            .font(.caption)
                            .foregroundColor(.textTertiary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(WeekSpacing.md)
        }
        .background(Color.backgroundSecondary, in: RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous)
                .strokeBorder(accentColor.opacity(0.22), lineWidth: 0.75)
        )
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
