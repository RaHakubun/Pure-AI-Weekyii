import SwiftUI
import PhotosUI
import Photos
import SwiftData
import ImageIO
@preconcurrency import UIKit

struct TaskEditorSheet: View {
    let title: String
    let isReadOnly: Bool
    @State var taskTitle: String
    @State var taskDescription: String
    @State var taskType: TaskType
    @State private var taskTypeIdRaw: String
    @State private var taskTypeDefinitions: [TaskTypeDefinition]
    @State private var stepDrafts: [TaskStepDraft]
    @State var attachments: [TaskAttachment]
    
    // Config for save callback: returns necessary data
    var onSave: (String, String, TaskType, [TaskStep], [TaskAttachment]) -> Void
    var onSaveWithTypeId: ((String, String, TaskType, String, [TaskStep], [TaskAttachment]) -> Void)?
    let showsImmediateFocusOption: Bool
    var onSaveWithImmediateFocus: ((String, String, TaskType, String, [TaskStep], [TaskAttachment], Bool) -> Void)?
    @State private var promoteImmediately: Bool = false
    
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    // Step editing state
    @State private var newStepTitle: String = ""
    @FocusState private var isStepInputFocused: Bool
    
    // Photo picker state
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showingStepFullText = false
    @State private var selectedStepFullText = ""
    @State private var imagePreviewItem: ImagePreviewItem?
    
    init(
        title: String,
        isReadOnly: Bool = false,
        initialTitle: String = "",
        initialDescription: String = "",
        initialType: TaskType = .regular,
        initialTypeIdRaw: String? = nil,
        initialSteps: [TaskStep] = [],
        initialAttachments: [TaskAttachment] = [],
        showsImmediateFocusOption: Bool = false,
        onSave: @escaping (String, String, TaskType, [TaskStep], [TaskAttachment]) -> Void,
        onSaveWithTypeId: ((String, String, TaskType, String, [TaskStep], [TaskAttachment]) -> Void)? = nil,
        onSaveWithImmediateFocus: ((String, String, TaskType, String, [TaskStep], [TaskAttachment], Bool) -> Void)? = nil
    ) {
        self.title = title
        self.isReadOnly = isReadOnly
        self.showsImmediateFocusOption = showsImmediateFocusOption
        _taskTitle = State(initialValue: initialTitle)
        _taskDescription = State(initialValue: initialDescription)
        _taskType = State(initialValue: initialType)
        _taskTypeIdRaw = State(initialValue: initialTypeIdRaw ?? initialType.rawValue)
        _taskTypeDefinitions = State(initialValue: TaskTypeDefinition.builtInDefinitions())
        _stepDrafts = State(initialValue: initialSteps
            .sorted {
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.createdAt < $1.createdAt
            }
            .enumerated()
            .map { index, step in
                TaskStepDraft(
                    id: UUID(),
                    title: step.title,
                    isCompleted: step.isCompleted,
                    sortOrder: index,
                    createdAt: step.createdAt
                )
            }
        )
        _attachments = State(initialValue: initialAttachments)
        self.onSave = onSave
        self.onSaveWithTypeId = onSaveWithTypeId
        self.onSaveWithImmediateFocus = onSaveWithImmediateFocus
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: WeekSpacing.lg) {
                    if showsImmediateFocusOption && !isReadOnly {
                        WeekCard {
                            Toggle(isOn: $promoteImmediately) {
                                HStack(spacing: WeekSpacing.sm) {
                                    Image(systemName: "bolt.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Color.weekyiiPrimary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(String(localized: "flexible.interrupt.toggle.title", defaultValue: "立即切到专注（插队）"))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Color.textPrimary)
                                        Text(String(localized: "flexible.interrupt.toggle.subtitle", defaultValue: "当前专注任务将顺延到待执行队首"))
                                            .font(.caption)
                                            .foregroundStyle(Color.textSecondary)
                                    }
                                }
                            }
                            .tint(.weekyiiPrimary)
                            .accessibilityIdentifier("taskEditorImmediateFocusToggle")
                        }
                    }

                    WeekCard(accentColor: selectedTaskTypeDefinition.color) {
                        sectionHeader(
                            titleKey: "task.basic_info",
                            icon: "text.badge.plus",
                            accent: selectedTaskTypeDefinition.color
                        )
                        
                        VStack(alignment: .leading, spacing: WeekSpacing.md) {
                            TextField(String(localized: "task.title.placeholder"), text: $taskTitle)
                                .font(.titleSmall)
                                .padding(WeekSpacing.md)
                                .background(Color.backgroundTertiary)
                                .cornerRadius(WeekRadius.medium)
                                .disabled(isReadOnly)
                                .accessibilityIdentifier("taskEditorTitleField")
                            
                            TextField(String(localized: "task.description.placeholder"), text: $taskDescription, axis: .vertical)
                                .font(.bodyMedium)
                                .lineLimit(3...6)
                                .padding(WeekSpacing.md)
                                .background(Color.backgroundTertiary)
                                .cornerRadius(WeekRadius.medium)
                                .disabled(isReadOnly)
                            
                            VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                                Text(String(localized: "task.type"))
                                    .font(.captionBold)
                                    .foregroundColor(.textSecondary)
                                
                                ScrollView(.horizontal) {
                                    HStack(spacing: WeekSpacing.xs) {
                                        ForEach(availableTaskTypeDefinitions, id: \.idRaw) { definition in
                                            taskTypeChip(for: definition)
                                        }
                                    }
                                }
                                .scrollIndicators(.hidden)
                            }
                        }
                    }

                    WeekCard {
                        sectionHeader(
                            titleKey: "task.steps",
                            icon: "list.bullet",
                            accent: .accentGreen
                        )
                        
                        VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                            if !stepDrafts.isEmpty {
                                VStack(spacing: WeekSpacing.sm) {
                                    ForEach(stepDrafts) { draft in
                                        stepRow(for: draft.id)
                                    }
                                }
                            }
                            
                            Divider()
                                .padding(.vertical, WeekSpacing.xs)
                            if !isReadOnly {
                                HStack(spacing: WeekSpacing.sm) {
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundColor(.accentGreen)
                                    TextField(String(localized: "task.step.add"), text: $newStepTitle)
                                        .focused($isStepInputFocused)
                                        .onSubmit { addNewStep() }
                                    
                                    if !newStepTitle.isEmpty {
                                        Button(String(localized: "action.add")) {
                                            addNewStep()
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.accentGreen)
                                    }
                                }
                            }
                        }
                    }
                    
                    WeekCard {
                        sectionHeader(
                            titleKey: "task.attachments",
                            icon: "paperclip",
                            accent: .accentOrange
                        )
                        
                        let columns = [
                            GridItem(.adaptive(minimum: 92), spacing: WeekSpacing.sm)
                        ]

                        LazyVGrid(columns: columns, spacing: WeekSpacing.sm) {
                            ForEach(attachments, id: \.id) { (attachment: TaskAttachment) in
                                attachmentTile(attachment)
                            }
                            if !isReadOnly {
                                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                                    RoundedRectangle(cornerRadius: WeekRadius.medium)
                                        .fill(Color.accentOrangeLight.opacity(0.22))
                                        .frame(height: 96)
                                        .overlay(
                                            VStack(spacing: 6) {
                                                Image(systemName: "plus.square.fill")
                                                    .font(.title2)
                                                    .foregroundColor(.accentOrange)
                                                Text(String(localized: "action.add"))
                                                    .font(.captionBold)
                                                    .foregroundColor(.accentOrange)
                                            }
                                        )
                                }
                                .onChange(of: selectedPhoto) { _, newItem in
                                    loadPhoto(newItem)
                                }
                            }
                        }
                    }
                }
                .weekPadding(WeekSpacing.base)
            }
            .weekSceneBackground(.meridianDome)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if isReadOnly {
                        Button(String(localized: "action.ok")) {
                            dismiss()
                        }
                    } else {
                        Button(String(localized: "action.save")) {
                            normalizeStepOrder()
                            let normalizedSteps = stepDrafts
                                .sorted { $0.sortOrder < $1.sortOrder }
                                .map { draft in
                                    TaskStep(
                                        title: draft.title,
                                        isCompleted: draft.isCompleted,
                                        sortOrder: draft.sortOrder
                                    )
                                }
                            if let onSaveWithImmediateFocus {
                                onSaveWithImmediateFocus(
                                    taskTitle,
                                    taskDescription,
                                    taskType,
                                    taskTypeIdRaw,
                                    normalizedSteps,
                                    attachments,
                                    promoteImmediately
                                )
                            } else if let onSaveWithTypeId {
                                onSaveWithTypeId(taskTitle, taskDescription, taskType, taskTypeIdRaw, normalizedSteps, attachments)
                            } else {
                                onSave(taskTitle, taskDescription, taskType, normalizedSteps, attachments)
                            }
                        }
                        .disabled(taskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("taskEditorSaveButton")
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "action.cancel")) {
                        dismiss()
                    }
                    .accessibilityIdentifier("taskEditorCancelButton")
                }
            }
    }

        .alert("步骤全文", isPresented: $showingStepFullText) {
            Button(String(localized: "action.ok"), role: .cancel) { }
        } message: {
            Text(selectedStepFullText)
        }
        .fullScreenCover(item: $imagePreviewItem) { item in
            ImageViewerScreen(image: item.image)
        }
        .task {
            loadTaskTypeDefinitions()
        }
    }

    private func sectionHeader(titleKey: LocalizedStringKey, icon: String, accent: Color) -> some View {
        HStack(spacing: WeekSpacing.sm) {
            Image(systemName: icon)
                .foregroundColor(accent)
            Text(titleKey)
                .font(.titleSmall)
                .foregroundColor(.textPrimary)
            Spacer()
        }
    }
    
    private var selectedTaskTypeDefinition: TaskTypeDefinition {
        taskTypeDefinitions.first { $0.idRaw == taskTypeIdRaw }
            ?? taskTypeDefinitions.first { $0.idRaw == taskType.rawValue }
            ?? TaskTypeCatalog.builtInFallback
    }

    private var availableTaskTypeDefinitions: [TaskTypeDefinition] {
        let active = taskTypeDefinitions.filter { !$0.isArchived }
        let merged = active.contains(where: { $0.idRaw == taskTypeIdRaw })
            ? active
            : active + [selectedTaskTypeDefinition]
        return merged.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private func loadTaskTypeDefinitions() {
        do {
            taskTypeDefinitions = try TaskTypeCatalog.load(in: modelContext).definitions
            let selected = selectedTaskTypeDefinition
            taskType = selected.baseKind
            taskTypeIdRaw = selected.idRaw
        } catch {
            taskTypeDefinitions = TaskTypeDefinition.builtInDefinitions()
        }
    }

    private func taskTypeChip(for definition: TaskTypeDefinition) -> some View {
        let isSelected = taskTypeIdRaw == definition.idRaw
        let color = definition.color

        return Button(action: {
            taskTypeIdRaw = definition.idRaw
            taskType = definition.baseKind
        }) {
            HStack(spacing: WeekSpacing.xs) {
                Image(systemName: definition.iconName)
                    .font(.caption)
                Text(definition.name)
                    .font(.captionBold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .foregroundColor(isSelected ? color : .textSecondary)
            .frame(minWidth: 78, minHeight: 36)
            .padding(.horizontal, 8)
            .background(isSelected ? color.opacity(0.15) : Color.backgroundTertiary)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(isSelected ? color : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2), value: isSelected)
    }
    
    @ViewBuilder
    private func stepRow(for stepID: UUID) -> some View {
        if let index = stepDrafts.firstIndex(where: { $0.id == stepID }) {
            let binding = $stepDrafts[index]

            HStack(spacing: WeekSpacing.sm) {
                if isReadOnly {
                    Image(systemName: binding.isCompleted.wrappedValue ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(binding.isCompleted.wrappedValue ? .accentGreen : .textTertiary)
                } else {
                    Button(action: { binding.isCompleted.wrappedValue.toggle() }) {
                        Image(systemName: binding.isCompleted.wrappedValue ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(binding.isCompleted.wrappedValue ? .accentGreen : .textTertiary)
                    }
                    .buttonStyle(.plain)
                }

                if isReadOnly {
                    Text(binding.title.wrappedValue)
                        .font(.bodyMedium)
                        .foregroundColor(.textPrimary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedStepFullText = binding.title.wrappedValue
                            showingStepFullText = true
                        }
                } else {
                    TextField(String(localized: "Step"), text: binding.title, axis: .vertical)
                        .font(.bodyMedium)
                        .lineLimit(1...8)
                        .disabled(isReadOnly)
                }

                Spacer()

                if !isReadOnly {
                    HStack(spacing: WeekSpacing.xs) {
                        Button(action: {
                            guard index > 0 else { return }
                            stepDrafts.swapAt(index, index - 1)
                            normalizeStepOrder()
                        }) {
                            Image(systemName: "arrow.up")
                        }
                        .disabled(index == 0)

                        Button(action: {
                            guard index < stepDrafts.count - 1 else { return }
                            stepDrafts.swapAt(index, index + 1)
                            normalizeStepOrder()
                        }) {
                            Image(systemName: "arrow.down")
                        }
                        .disabled(index == stepDrafts.count - 1)

                        Button(action: {
                            stepDrafts.remove(at: index)
                            normalizeStepOrder()
                        }) {
                            Image(systemName: "trash")
                        }
                        .foregroundColor(.accentOrange)
                    }
                    .font(.caption)
                }
            }
            .padding(WeekSpacing.sm)
            .background(Color.backgroundTertiary)
            .cornerRadius(WeekRadius.medium)
        }
    }
    
    private func addNewStep() {
        guard !newStepTitle.isEmpty else { return }
        let step = TaskStepDraft(
            id: UUID(),
            title: newStepTitle,
            isCompleted: false,
            sortOrder: stepDrafts.count
        )
        stepDrafts.append(step)
        normalizeStepOrder()
        newStepTitle = ""
        isStepInputFocused = true
    }

    private func normalizeStepOrder() {
        for index in stepDrafts.indices {
            stepDrafts[index].sortOrder = index
        }
    }
    
    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item = item else { return }
        item.loadTransferable(type: Data.self) { result in
            switch result {
            case .success(let data):
                if let data = data {
                    let attachment = TaskAttachment(data: data, fileName: "image.jpg", fileType: "image/jpeg")
                    DispatchQueue.main.async {
                        self.attachments.append(attachment)
                    }
                }
            case .failure:
                break
            }
        }
    }
    
    private func deleteAttachment(_ attachment: TaskAttachment) {
        if let index = attachments.firstIndex(where: { $0.id == attachment.id }) {
            attachments.remove(at: index)
        }
    }

    @ViewBuilder
    private func attachmentTile(_ attachment: TaskAttachment) -> some View {
        let fileLabel = attachment.fileName.isEmpty ? "Attachment" : attachment.fileName

        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: WeekRadius.medium)
                .fill(Color.accentOrangeLight.opacity(0.16))
                .frame(height: 96)
                .overlay(alignment: .bottomLeading) {
                    Text(fileLabel)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(2)
                        .foregroundColor(.textPrimary)
                        .padding(8)
                }

            if let data = attachment.data {
                AttachmentThumbnail(data: data)
                    .frame(maxWidth: .infinity)
                    .frame(height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: WeekRadius.medium, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        Rectangle()
                            .fill(.black.opacity(0.32))
                            .frame(height: 26)
                            .overlay(alignment: .leading) {
                                Text(fileLabel)
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(1)
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                            }
                    }
            }

            if !isReadOnly {
                Button(action: {
                    deleteAttachment(attachment)
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.white)
                        .background(Circle().fill(.black.opacity(0.45)))
                }
                .offset(x: 6, y: -6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard let data = attachment.data else { return }
            Task {
                let image = await Task.detached(priority: .userInitiated) {
                    UIImage(data: data)?.preparingForDisplay()
                }.value
                if let image { imagePreviewItem = ImagePreviewItem(image: image) }
            }
        }
    }
}

struct AttachmentThumbnail: View {
    let data: Data
    @State private var image: UIImage?
    @State private var didFail = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipped()
            } else if didFail {
                ZStack {
                    Color.accentOrangeLight.opacity(0.12)
                    Image(systemName: "photo")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.textTertiary)
                }
            } else {
                ZStack {
                    Color.accentOrangeLight.opacity(0.12)
                    ProgressView()
                        .controlSize(.small)
                }
            }
        }
        .task(id: data.count) {
            let decoded = await ImageDataDecoder.thumbnail(from: data, maxPixelSize: 320, priority: .utility)
            image = decoded
            didFail = decoded == nil
        }
    }
}

/// Decodes stored image data off the main thread for display. Only the
/// in-memory image is scaled; the stored data itself is never changed.
enum ImageDataDecoder {
    /// A decoded copy whose longer side is at most `maxPixelSize` pixels,
    /// with EXIF orientation applied.
    static func thumbnail(
        from data: Data,
        maxPixelSize: CGFloat,
        priority: TaskPriority = .userInitiated
    ) async -> UIImage? {
        await Task.detached(priority: priority) {
            decodeThumbnail(from: data, maxPixelSize: maxPixelSize)
        }.value
    }

    /// The full-resolution image, decoded ahead of display (for the full-screen viewer).
    static func fullImage(from data: Data) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            UIImage(data: data)?.preparingForDisplay()
        }.value
    }

    private nonisolated static func decodeThumbnail(from data: Data, maxPixelSize: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

private struct TaskStepDraft: Identifiable {
    let id: UUID
    var title: String
    var isCompleted: Bool
    var sortOrder: Int
    /// Carried across from the persisted step so that saving an untouched step
    /// does not look like a content change to the sync layer.
    var createdAt: Date = Date()
}

struct ImagePreviewItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct ImageViewerScreen: View {
    let image: UIImage

    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var showingSaveAction = false
    @State private var saveAlert: PhotoSaveAlert?
    @State private var imageSaver: ImageSaver?

    private let minScale: CGFloat = 1
    private let maxScale: CGFloat = 4

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            let updated = lastScale * value
                            scale = min(max(updated, minScale), maxScale)
                        }
                        .onEnded { _ in
                            lastScale = scale
                        }
                )
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
                    .background(Circle().fill(.black.opacity(0.5)))
            }
            .padding(WeekSpacing.base)
        }
        .onLongPressGesture(minimumDuration: 0.4) {
            showingSaveAction = true
        }
        .confirmationDialog("保存图片", isPresented: $showingSaveAction) {
            Button("保存到相册") {
                saveToPhotos()
            }
            Button(String(localized: "action.cancel"), role: .cancel) { }
        }
        .alert(item: $saveAlert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text(String(localized: "action.ok")))
            )
        }
    }

    private func saveToPhotos() {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if PhotoLibraryAccess.canSave(status: status) {
            performSave()
            return
        }

        if status == .notDetermined {
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { newStatus in
                DispatchQueue.main.async {
                    if PhotoLibraryAccess.canSave(status: newStatus) {
                        performSave()
                    } else {
                        presentDeniedAlert()
                    }
                }
            }
            return
        }

        presentDeniedAlert()
    }

    private func performSave() {
        let saver = ImageSaver { error in
            if let error {
                saveAlert = PhotoSaveAlert(title: "保存失败", message: error.localizedDescription)
            } else {
                saveAlert = PhotoSaveAlert(title: "已保存", message: "图片已保存到相册")
            }
        }
        imageSaver = saver
        saver.save(image)
    }

    private func presentDeniedAlert() {
        saveAlert = PhotoSaveAlert(title: "无法保存", message: "请在系统设置中允许添加照片。")
    }
}

struct PhotoSaveAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

enum PhotoLibraryAccess {
    static func canSave(status: PHAuthorizationStatus) -> Bool {
        status == .authorized || status == .limited
    }
}

final class ImageSaver: NSObject {
    private let onComplete: (Error?) -> Void

    init(onComplete: @escaping (Error?) -> Void) {
        self.onComplete = onComplete
    }

    func save(_ image: UIImage) {
        UIImageWriteToSavedPhotosAlbum(image, self, #selector(image(_:didFinishSavingWithError:contextInfo:)), nil)
    }

    @objc private func image(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        DispatchQueue.main.async {
            self.onComplete(error)
        }
    }
}
