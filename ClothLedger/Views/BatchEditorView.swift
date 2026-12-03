import SwiftUI
import SwiftData
import PhotosUI
import UserNotifications

// MARK: - Draft (edits stay here until Save, so Cancel discards cleanly)

struct DraftPhoto: Identifiable, Equatable {
    let id: UUID
    let data: Data
}

struct BatchDraft {
    var title: String
    var titleEdited: Bool
    var dropOffDate: Date
    var counts: [String: Int]
    var customNames: [String]
    var amountText: String
    var isPaid: Bool
    var notes: String
    var reminderEnabled: Bool
    var dueDate: Date
    var dueEdited: Bool
    var photos: [DraftPhoto]

    init(date: Date = .now) {
        title = LaundryBatch.defaultTitle(for: date)
        titleEdited = false
        dropOffDate = date
        counts = [:]
        customNames = []
        amountText = ""
        isPaid = false
        notes = ""
        reminderEnabled = true
        dueDate = LaundryBatch.defaultDueDate(from: date)
        dueEdited = false
        photos = []
    }

    init(batch: LaundryBatch) {
        title = batch.title
        titleEdited = batch.title != LaundryBatch.defaultTitle(for: batch.dropOffDate)
        dropOffDate = batch.dropOffDate
        counts = Dictionary(batch.items.map { ($0.name, $0.quantityGiven) }, uniquingKeysWith: +)
        customNames = batch.sortedItems.map(\.name).filter { !GarmentCatalog.isPreset($0) }
        amountText = BatchDraft.amountString(batch.amount)
        isPaid = batch.isPaid
        notes = batch.notes
        reminderEnabled = batch.reminderEnabled
        dueDate = batch.dueDate ?? LaundryBatch.defaultDueDate(from: batch.dropOffDate)
        dueEdited = true
        photos = batch.sortedPhotos.map { DraftPhoto(id: $0.id, data: $0.data) }
    }

    static func amountString(_ amount: Double) -> String {
        guard amount > 0 else { return "" }
        return amount.rounded() == amount ? String(Int(amount)) : String(format: "%.2f", amount)
    }

    var amount: Double {
        let cleaned = amountText
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "₹", with: "")
            .trimmingCharacters(in: .whitespaces)
        return max(0, Double(cleaned) ?? 0)
    }

    var totalPieces: Int { counts.values.reduce(0, +) }

    /// Active items in display order (presets first, then custom).
    var activeItems: [(name: String, count: Int)] {
        (GarmentCatalog.presetOrder + customNames)
            .compactMap { name in counts[name].flatMap { $0 > 0 ? (name, $0) : nil } }
    }

    func count(for name: String) -> Int { counts[name] ?? 0 }

    mutating func add(_ name: String) { counts[name, default: 0] += 1 }

    mutating func remove(_ name: String) {
        counts[name] = max(0, (counts[name] ?? 0) - 1)
    }

    /// Adds a typed garment; matches an existing preset/custom name case-insensitively.
    mutating func addCustom(_ raw: String) {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let known = GarmentCatalog.presetOrder + customNames
        if let match = known.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            add(match)
        } else {
            customNames.append(name)
            counts[name] = 1
        }
    }

    func apply(to batch: LaundryBatch, in context: ModelContext) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        batch.title = trimmed.isEmpty ? LaundryBatch.defaultTitle(for: dropOffDate) : trimmed
        batch.dropOffDate = dropOffDate
        batch.amount = amount
        batch.isPaid = isPaid
        batch.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        batch.reminderEnabled = reminderEnabled
        batch.dueDate = dueDate

        // Items: update in place (keeps returned counts), add new, drop zeroed.
        var existing = Dictionary(batch.items.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        for (name, count) in counts where count > 0 {
            let index = GarmentCatalog.sortIndex(for: name, customOrder: customNames)
            if let item = existing.removeValue(forKey: name) {
                item.quantityGiven = count
                item.quantityReturned = min(item.quantityReturned, count)
                item.sortIndex = index
            } else {
                batch.items.append(ClothingItem(name: name, quantityGiven: count, sortIndex: index))
            }
        }
        let removedItems = Set(existing.values.map(\.id))
        batch.items.removeAll { removedItems.contains($0.id) }
        existing.values.forEach { context.delete($0) }

        // Photos: keep, add, remove by id; order follows the draft.
        var keptPhotos = Dictionary(batch.photos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for (i, draft) in photos.enumerated() {
            if let photo = keptPhotos.removeValue(forKey: draft.id) {
                photo.sortIndex = i
            } else {
                batch.photos.append(BatchPhoto(id: draft.id, data: draft.data, sortIndex: i))
            }
        }
        let removedPhotos = Set(keptPhotos.keys)
        batch.photos.removeAll { removedPhotos.contains($0.id) }
        keptPhotos.values.forEach { context.delete($0) }

        if batch.status != .inWash { batch.reconcile() }
    }
}

// MARK: - Editor

struct BatchEditorView: View {
    let batch: LaundryBatch?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var backup: BackupManager

    @State private var draft: BatchDraft
    @State private var category: String = GarmentCatalog.categories[0].name
    @State private var customText = ""
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var isImporting = false
    @State private var notificationsDenied = false
    @State private var confirmDiscard = false
    @FocusState private var focus: Field?

    private enum Field { case title, amount, custom, notes }

    private let initialDraft: BatchDraft

    init(batch: LaundryBatch?) {
        self.batch = batch
        let d = batch.map(BatchDraft.init(batch:)) ?? BatchDraft()
        _draft = State(initialValue: d)
        initialDraft = d
    }

    private var isNew: Bool { batch == nil }
    private var tabs: [String] { GarmentCatalog.categories.map(\.name) + [GarmentCatalog.customCategoryName] }
    private var hasChanges: Bool {
        draft.counts.filter { $0.value > 0 } != initialDraft.counts.filter { $0.value > 0 }
            || draft.title != initialDraft.title || draft.amountText != initialDraft.amountText
            || draft.notes != initialDraft.notes || draft.photos != initialDraft.photos
            || draft.isPaid != initialDraft.isPaid || draft.dropOffDate != initialDraft.dropOffDate
            || draft.reminderEnabled != initialDraft.reminderEnabled || draft.dueDate != initialDraft.dueDate
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    titleSection
                    garmentSection
                    paymentSection
                    reminderSection
                    photoSection
                    notesSection
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(isNew ? "New Batch" : "Edit Batch")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges { confirmDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focus = nil }.fontWeight(.semibold)
                }
            }
            .safeAreaInset(edge: .bottom) { saveBar }
            .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in addCameraImage(image) }
                .ignoresSafeArea()
        }
        .onChange(of: pickerItems) { _, items in importPicked(items) }
        .onChange(of: draft.dropOffDate) { _, newDate in
            if !draft.titleEdited { draft.title = LaundryBatch.defaultTitle(for: newDate) }
            if !draft.dueEdited { draft.dueDate = LaundryBatch.defaultDueDate(from: newDate) }
        }
        .task { await refreshNotificationStatus() }
        .tint(Theme.brass)
        #if DEBUG
        .onAppear { if isNew, DebugSupport.prefillEditor { DebugSupport.fill(&draft) } }
        #endif
    }

    // MARK: Sections

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Batch title", text: $draft.title)
                .font(Theme.serif(.title2))
                .foregroundStyle(Theme.text)
                .focused($focus, equals: .title)
                .submitLabel(.done)
                .padding(.vertical, 6)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
                .onChange(of: draft.title) { _, t in
                    draft.titleEdited = t != LaundryBatch.defaultTitle(for: draft.dropOffDate)
                }

            DatePicker(selection: $draft.dropOffDate, in: ...Date.now.addingTimeInterval(86_400 * 30),
                       displayedComponents: .date) {
                Text("Drop-off").foregroundStyle(Theme.muted)
            }
        }
        .padding(.top, 8)
    }

    private var garmentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Tap to count").sectionHeader()
                Spacer()
                if draft.totalPieces > 0 {
                    Button("Clear") { withAnimation(.snappy) { draft.counts = [:] } }
                        .font(.footnote.weight(.semibold))
                }
            }
            .padding(.top, 24)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tabs, id: \.self) { tab in categoryPill(tab) }
                }
                .padding(.vertical, 2)
            }

            if !draft.activeItems.isEmpty {
                bagSummary
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(names(in: category), id: \.self) { name in
                    GarmentTile(name: name, count: draft.count(for: name),
                                onAdd: { draft.add(name) },
                                onRemove: { draft.remove(name) })
                }
            }

            if category == GarmentCatalog.customCategoryName && draft.customNames.isEmpty {
                Text("Items you type below appear here.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }

            customField
        }
    }

    private func names(in tab: String) -> [String] {
        if tab == GarmentCatalog.customCategoryName { return draft.customNames }
        return GarmentCatalog.categories.first { $0.name == tab }?.items ?? []
    }

    private func categoryPill(_ tab: String) -> some View {
        let on = tab == category
        let n = names(in: tab).reduce(0) { $0 + draft.count(for: $1) }
        return Button {
            withAnimation(.snappy(duration: 0.2)) { category = tab }
        } label: {
            HStack(spacing: 6) {
                Text(tab)
                if n > 0 { Text("\(n)").monospacedDigit().opacity(0.8) }
            }
            .font(.subheadline.weight(on ? .semibold : .regular))
            .foregroundStyle(on ? Theme.background : Theme.muted)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(on ? Theme.brass : .clear, in: Capsule())
            .overlay(Capsule().strokeBorder(on ? Theme.brass : Theme.hairline, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var bagSummary: some View {
        let parts = draft.activeItems.map { "\($0.name) \($0.count)" }
        return (Text("In this bag  ").foregroundStyle(Theme.brass)
                + Text(parts.joined(separator: " · ")).foregroundStyle(Theme.muted))
            .font(.footnote)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
    }

    private var customField: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").foregroundStyle(Theme.brass)
            TextField("Add custom item", text: $customText)
                .focused($focus, equals: .custom)
                .submitLabel(.done)
                .onSubmit(addCustom)
            if !customText.trimmingCharacters(in: .whitespaces).isEmpty {
                Button("Add", action: addCustom).fontWeight(.semibold)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
            .strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }

    private func addCustom() {
        let before = draft.customNames.count
        draft.addCustom(customText)
        if draft.customNames.count > before { category = GarmentCatalog.customCategoryName }
        customText = ""
    }

    private var paymentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Payment").sectionHeader().padding(.top, 24)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text("₹").font(.title3).foregroundStyle(Theme.brass)
                    TextField("Amount", text: $draft.amountText)
                        .keyboardType(.decimalPad)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .focused($focus, equals: .amount)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(Theme.input, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))

                Toggle(isOn: $draft.isPaid) { Text("Paid").foregroundStyle(Theme.text) }
                    .fixedSize()
                    .padding(.horizontal, 12)
                    .frame(minHeight: 52)
                    .background(Theme.input, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            }
        }
    }

    private var reminderSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Reminder").sectionHeader().padding(.top, 24)
            VStack(alignment: .leading, spacing: 0) {
                Toggle(isOn: $draft.reminderEnabled.animation(.snappy)) {
                    Text("Remind me").foregroundStyle(Theme.text)
                }
                .frame(minHeight: 50)

                if draft.reminderEnabled {
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                    DatePicker(selection: $draft.dueDate, in: draft.dropOffDate...,
                               displayedComponents: [.date, .hourAndMinute]) {
                        Text("Due back").foregroundStyle(Theme.muted)
                    }
                    .frame(minHeight: 50)
                    .onChange(of: draft.dueDate) { _, d in
                        draft.dueEdited = d != LaundryBatch.defaultDueDate(from: draft.dropOffDate)
                    }
                    Text("Due day, overdue nudges, and unpaid or missing-item follow-ups all use this time.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .padding(.bottom, 12)
                    if notificationsDenied {
                        Button {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            Label("Notifications are off. Open Settings", systemImage: "bell.slash")
                                .font(.footnote.weight(.semibold))
                        }
                        .padding(.bottom, 12)
                    }
                }
            }
            .padding(.horizontal, 14)
            .ledgerCard()
        }
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Photos").sectionHeader().padding(.top, 24)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    Button { showCamera = true } label: {
                        photoAction(icon: "camera", title: "Camera")
                    }
                    .buttonStyle(.plain)
                    .disabled(!CameraPicker.isAvailable)
                    .opacity(CameraPicker.isAvailable ? 1 : 0.4)
                    .accessibilityHint(CameraPicker.isAvailable ? "" : "Camera isn't available on this device")

                    PhotosPicker(selection: $pickerItems, maxSelectionCount: 20,
                                 matching: .images, photoLibrary: .shared()) {
                        photoAction(icon: "photo.on.rectangle", title: "Library")
                    }
                    .buttonStyle(.plain)

                    if isImporting {
                        ProgressView().tint(Theme.brass).frame(width: 76, height: 76)
                    }

                    ForEach(draft.photos) { photo in
                        PhotoThumbnail(id: photo.id, data: photo.data, pixelSize: 228, cornerRadius: Theme.radius)
                            .frame(width: 76, height: 76)
                            .overlay(alignment: .topTrailing) {
                                Button {
                                    withAnimation(.snappy) { draft.photos.removeAll { $0.id == photo.id } }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .heavy))
                                        .foregroundStyle(Theme.text)
                                        .frame(width: 24, height: 24)
                                        .background(Theme.background, in: Circle())
                                        .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
                                        .frame(width: 44, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .offset(x: 14, y: -14)
                                .accessibilityLabel("Remove photo")
                            }
                            .padding(.top, 8)
                            .padding(.trailing, 8)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func photoAction(icon: String, title: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.title3)
            Text(title).font(.caption.weight(.medium))
        }
        .foregroundStyle(Theme.brass)
        .frame(width: 76, height: 76)
        .background(Theme.input, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .padding(.top, 8)
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Notes").sectionHeader().padding(.top, 24)
            TextField("Starch the kurtas, stain on the white shirt cuff…", text: $draft.notes, axis: .vertical)
                .lineLimit(3...8)
                .focused($focus, equals: .notes)
                .padding(14)
                .background(Theme.input, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        }
    }

    private var saveBar: some View {
        Button(action: save) {
            if draft.totalPieces == 0 {
                Text("Tap garments to add them")
            } else {
                HStack(spacing: 6) {
                    Text(isNew ? "Save Batch" : "Save Changes")
                    Text("·")
                    Text("\(draft.totalPieces) pcs").monospacedDigit()
                        .contentTransition(.numericText(value: Double(draft.totalPieces)))
                }
            }
        }
        .buttonStyle(BrassButtonStyle(fill: draft.totalPieces == 0 ? Theme.input : Theme.brass,
                                      foreground: draft.totalPieces == 0 ? Theme.muted : Theme.background))
        .disabled(draft.totalPieces == 0)
        .animation(.snappy(duration: 0.2), value: draft.totalPieces)
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Theme.background.opacity(0.96).ignoresSafeArea())
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    // MARK: Actions

    private func save() {
        focus = nil
        let target: LaundryBatch
        if let batch {
            target = batch
        } else {
            target = LaundryBatch(title: draft.title, dropOffDate: draft.dropOffDate)
            context.insert(target)
        }
        draft.apply(to: target, in: context)
        try? context.save()
        backup.scheduleAutoBackup()
        let wantsReminders = target.reminderEnabled
        Task { @MainActor in
            if wantsReminders { await ReminderScheduler.requestAuthorizationIfNeeded() }
            ReminderScheduler.reschedule(for: target)
        }
        dismiss()
    }

    private func importPicked(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        isImporting = true
        Task {
            for item in items {
                if let raw = try? await item.loadTransferable(type: Data.self) {
                    let jpeg = await Task.detached(priority: .userInitiated) {
                        ImageProcessing.compressedJPEG(fromImageData: raw)
                    }.value
                    if let jpeg {
                        withAnimation(.snappy) { draft.photos.append(DraftPhoto(id: UUID(), data: jpeg)) }
                    }
                }
            }
            pickerItems = []
            isImporting = false
        }
    }

    private func addCameraImage(_ image: UIImage) {
        isImporting = true
        Task {
            let jpeg = await Task.detached(priority: .userInitiated) {
                ImageProcessing.compressedJPEG(from: image)
            }.value
            if let jpeg { withAnimation(.snappy) { draft.photos.append(DraftPhoto(id: UUID(), data: jpeg)) } }
            isImporting = false
        }
    }

    private func refreshNotificationStatus() async {
        notificationsDenied = await ReminderScheduler.authorizationStatus() == .denied
    }
}
