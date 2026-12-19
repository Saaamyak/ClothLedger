import SwiftUI
import SwiftData

struct BatchDetailView: View {
    @Query private var results: [LaundryBatch]

    init(batchID: UUID) {
        _results = Query(filter: #Predicate<LaundryBatch> { $0.id == batchID })
    }

    var body: some View {
        if let batch = results.first {
            BatchDetailContent(batch: batch)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "book.closed").font(.largeTitle).foregroundStyle(Theme.brass)
                Text("This batch is no longer in the ledger.")
                    .font(Theme.serif(.headline))
                    .foregroundStyle(Theme.text)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
        }
    }
}

private struct BatchDetailContent: View {
    @Bindable var batch: LaundryBatch

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var backup: BackupManager

    @State private var showEditor = false
    @State private var confirmDelete = false
    @State private var viewerSelection: UUID?
    @State private var markAllTick = 0
    @ScaledMetric(relativeTo: .body) private var givenWidth: CGFloat = 52
    @ScaledMetric(relativeTo: .body) private var stepperWidth: CGFloat = 124

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(batch.title)
                    .font(Theme.serif(.title, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)

                header.padding(.top, 14)
                markAllButton.padding(.top, 14)

                Text("Reconciliation").sectionHeader().padding(.top, 28).padding(.bottom, 10)
                reconciliationTable

                if !batch.photos.isEmpty {
                    Text("Photos").sectionHeader().padding(.top, 28).padding(.bottom, 10)
                    photoGrid
                }

                if !batch.notes.isEmpty {
                    Text("Notes").sectionHeader().padding(.top, 28).padding(.bottom, 10)
                    Text(batch.notes)
                        .font(.body)
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .ledgerCard()
                }

                reminderLine.padding(.top, 20)

                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("Delete Batch", systemImage: "trash")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.oxbloodText)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                            .strokeBorder(Theme.oxblood.opacity(0.7), lineWidth: 1))
                }
                .padding(.top, 28)
                .padding(.bottom, 32)
            }
            .padding(.horizontal, Theme.gutter)
        }
        .background(Theme.background)
        .navigationTitle(LedgerFormat.short(batch.dropOffDate))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { showEditor = true }
            }
        }
        .sheet(isPresented: $showEditor) { BatchEditorView(batch: batch) }
        .fullScreenCover(item: Binding(
            get: { viewerSelection.map { ViewerSelection(id: $0) } },
            set: { viewerSelection = $0?.id })) { selection in
            PhotoViewer(photos: batch.sortedPhotos.map { ViewerPhoto(id: $0.id, data: $0.data) },
                        selection: selection.id)
        }
        .confirmationDialog("Delete \(batch.title)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Batch", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(batch.totalGiven) pieces, photos and reminders will be removed. This can't be undone.")
        }
        .sensoryFeedback(.success, trigger: markAllTick)
    }

    private struct ViewerSelection: Identifiable { let id: UUID }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                StatusPill(status: batch.status)
                    .contentTransition(.identity)
                Spacer()
                Button(action: togglePaid) {
                    HStack(spacing: 6) {
                        PaidPill(isPaid: batch.isPaid)
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(batch.isPaid ? "Paid. Tap to mark unpaid" : "Unpaid. Tap to mark paid")
            }

            Text(LedgerFormat.rupees(batch.amount))
                .font(Theme.serif(.largeTitle))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .padding(.top, 6)

            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.vertical, 14)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) { facts }
                VStack(alignment: .leading, spacing: 12) { facts }
            }
        }
        .padding(16)
        .ledgerCard()
    }

    @ViewBuilder private var facts: some View {
        fact("Dropped", LedgerFormat.long(batch.dropOffDate))
        fact(batch.returnDate == nil ? "Due" : "Returned",
             batch.returnDate.map(LedgerFormat.long) ?? batch.dueDate.map(LedgerFormat.long) ?? "—")
        fact("Pieces", batch.status == .inWash
             ? "\(batch.totalGiven)"
             : "\(batch.totalReturned) / \(batch.totalGiven)")
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .textCase(.uppercase)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            Text(value)
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Mark all

    private var allReturned: Bool {
        !batch.items.isEmpty && batch.items.allSatisfy { $0.quantityReturned == $0.quantityGiven }
    }

    private var isFullyReturned: Bool { allReturned && batch.status == .returned }

    private var markAllButton: some View {
        VStack(spacing: 6) {
            Button(action: markAll) {
                Label(allReturned ? "All Returned" : "Mark All Returned",
                      systemImage: allReturned ? "checkmark.seal.fill" : "checkmark")
            }
            .buttonStyle(BrassButtonStyle(fill: allReturned ? Theme.sage : Theme.brass,
                                          foreground: allReturned ? Theme.text : Theme.background))
            .disabled(isFullyReturned)

            if batch.status != .inWash {
                Button(action: undoReturn) {
                    Label("Undo — back to In Wash", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.brass)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.25), value: allReturned)
        .animation(.snappy(duration: 0.25), value: batch.status)
    }

    // MARK: Reconciliation

    private var reconciliationTable: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("Item").frame(maxWidth: .infinity, alignment: .leading)
                Text("Given").frame(width: givenWidth)
                Text("Returned").frame(width: stepperWidth, alignment: .trailing)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .font(.caption2.weight(.semibold))
            .tracking(0.8)
            .textCase(.uppercase)
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }

            ForEach(Array(batch.sortedItems.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Rectangle().fill(Theme.faintRule).frame(height: 1).padding(.leading, 14) }
                row(item)
            }
        }
        .ledgerCard()
    }

    private func row(_ item: ClothingItem) -> some View {
        let short = item.quantityReturned < item.quantityGiven && batch.status != .inWash
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.body)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                if short {
                    Text("\(item.missing) MISSING")
                        .font(.caption2.weight(.bold))
                        .tracking(0.6)
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.oxblood, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .transition(.scale(scale: 0.8, anchor: .leading).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(item.quantityGiven)")
                .font(.body)
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
                .frame(width: givenWidth)

            QtyStepper(value: item.quantityReturned, range: 0...item.quantityGiven,
                       valueColor: short ? Theme.oxbloodText : Theme.text,
                       label: "\(item.name) returned") { newValue in
                setReturned(item, newValue)
            }
            .frame(width: stepperWidth, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .animation(.snappy(duration: 0.2), value: short)
    }

    // MARK: Photos

    private var photoGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(batch.sortedPhotos) { photo in
                Button { viewerSelection = photo.id } label: {
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .overlay { PhotoThumbnail(id: photo.id, data: photo.data, pixelSize: 360, cornerRadius: 10) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open photo")
            }
        }
    }

    // MARK: Reminder summary

    @ViewBuilder private var reminderLine: some View {
        if batch.reminderEnabled, let due = batch.dueDate {
            Label {
                Text(batch.status == .inWash
                     ? "Reminder \(LedgerFormat.dateTime(due))"
                     : "Follow-ups at \(LedgerFormat.clock(due))")
                    .monospacedDigit()
            } icon: { Image(systemName: "bell") }
            .font(.footnote)
            .foregroundStyle(Theme.muted)
        } else {
            Label("Reminders off", systemImage: "bell.slash")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    // MARK: Actions

    private func persist() {
        try? context.save()
        ReminderScheduler.reschedule(for: batch)
        backup.scheduleAutoBackup()
    }

    private func setReturned(_ item: ClothingItem, _ value: Int) {
        withAnimation(.snappy(duration: 0.2)) {
            item.quantityReturned = value
            batch.reconcile()
        }
        persist()
    }

    private func markAll() {
        withAnimation(.snappy(duration: 0.25)) { batch.markAllReturned() }
        markAllTick += 1
        persist()
    }

    private func undoReturn() {
        withAnimation(.snappy(duration: 0.25)) { batch.undoReturn() }
        persist()
    }

    private func togglePaid() {
        withAnimation(.snappy(duration: 0.2)) { batch.isPaid.toggle() }
        persist()
    }

    /// Pops first, then deletes, so this view never renders a deleted model.
    private func delete() {
        let target = batch
        let context = context
        let backup = backup
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            ReminderScheduler.cancel(batchID: target.id)
            context.delete(target)
            try? context.save()
            backup.scheduleAutoBackup()
        }
    }
}
