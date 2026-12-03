import SwiftUI
import SwiftData

struct LedgerHomeView: View {
    let expiry: ProvisioningInfo.Expiry

    @Environment(\.modelContext) private var context
    @EnvironmentObject private var router: NotificationRouter
    @EnvironmentObject private var backup: BackupManager

    @Query(sort: [SortDescriptor(\LaundryBatch.dropOffDate, order: .reverse),
                  SortDescriptor(\LaundryBatch.createdAt, order: .reverse)])
    private var batches: [LaundryBatch]

    @State private var path: [UUID] = []
    @State private var filter: Filter = .all
    @State private var showNewBatch = false
    @State private var showSettings = false
    @State private var pendingDelete: LaundryBatch?

    enum Filter: String, CaseIterable, Identifiable {
        case all = "All", inWash = "In Wash", returned = "Returned", discrepancy = "Discrepancy"
        var id: String { rawValue }
        var status: BatchStatus? {
            switch self {
            case .all: nil
            case .inWash: .inWash
            case .returned: .returned
            case .discrepancy: .discrepancy
            }
        }
    }

    private var filtered: [LaundryBatch] {
        guard let status = filter.status else { return batches }
        return batches.filter { $0.status == status }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Group {
                    if let date = expiry.date, date.timeIntervalSinceNow < 48 * 3600 {
                        ResignBanner(expiry: expiry, date: date)
                    }

                    SummaryCard(batches: batches)

                    FilterBar(selection: $filter, counts: counts)
                        .padding(.top, 4)
                }
                .ledgerRow(top: 6, bottom: 6)

                if filtered.isEmpty {
                    EmptyLedger(isFiltered: !batches.isEmpty, filter: filter)
                        .ledgerRow(top: 12, bottom: 12)
                } else {
                    ForEach(filtered) { batch in
                        Button { path.append(batch.id) } label: { BatchCard(batch: batch) }
                            .buttonStyle(CardPressStyle())
                            .ledgerRow(top: 5, bottom: 5)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) { pendingDelete = batch } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .tint(Theme.oxblood)
                            }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .background(Theme.background)
            .contentMargins(.bottom, 96, for: .scrollContent)
            .navigationTitle("Ledger")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { showNewBatch = true } label: {
                    Label("Log New Batch", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(BrassButtonStyle())
                .shadow(color: .black.opacity(0.55), radius: 14, y: 8)
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 8)
                .background(alignment: .bottom) {
                    LinearGradient(colors: [Theme.background.opacity(0), Theme.background],
                                   startPoint: .top, endPoint: .center)
                        .frame(height: 110)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
            }
            .navigationDestination(for: UUID.self) { id in
                BatchDetailView(batchID: id)
            }
        }
        .sheet(isPresented: $showNewBatch) {
            BatchEditorView(batch: nil)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(expiry: expiry)
        }
        .confirmationDialog("Delete this batch?",
                            isPresented: Binding(get: { pendingDelete != nil },
                                                 set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible,
                            presenting: pendingDelete) { batch in
            Button("Delete \(batch.title)", role: .destructive) { delete(batch) }
            Button("Cancel", role: .cancel) {}
        } message: { batch in
            Text("\(batch.totalGiven) pieces, photos and reminders will be removed. This can't be undone.")
        }
        .onReceive(router.$openBatchID) { id in
            guard let id else { return }
            showNewBatch = false
            showSettings = false
            if batches.contains(where: { $0.id == id }) { path = [id] }
            router.openBatchID = nil
        }
        #if DEBUG
        .task { await debugOpenScreen() }
        #endif
    }

    #if DEBUG
    private func debugOpenScreen() async {
        guard let screen = DebugSupport.openScreen else { return }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        switch screen {
        case "detail":
            if let b = batches.first(where: { $0.status == .discrepancy }) ?? batches.first { path = [b.id] }
        case "detailWash":
            if let b = batches.first(where: { $0.status == .inWash }) { path = [b.id] }
        case "editor": showNewBatch = true
        case "settings": showSettings = true
        default: break
        }
    }
    #endif

    private var counts: [Filter: Int] {
        var c: [Filter: Int] = [.all: batches.count]
        for b in batches {
            switch b.status {
            case .inWash: c[.inWash, default: 0] += 1
            case .returned: c[.returned, default: 0] += 1
            case .discrepancy: c[.discrepancy, default: 0] += 1
            }
        }
        return c
    }

    private func delete(_ batch: LaundryBatch) {
        ReminderScheduler.cancel(batchID: batch.id)
        withAnimation { context.delete(batch) }
        try? context.save()
        backup.scheduleAutoBackup()
    }
}

// MARK: - Pieces

private extension View {
    func ledgerRow(top: CGFloat, bottom: CGFloat) -> some View {
        self.listRowInsets(EdgeInsets(top: top, leading: Theme.gutter, bottom: bottom, trailing: Theme.gutter))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

private struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct SummaryCard: View {
    let batches: [LaundryBatch]

    private var inWashPieces: Int {
        batches.filter { $0.status == .inWash }.reduce(0) { $0 + $1.totalGiven }
    }
    private var unpaid: Double {
        batches.filter { !$0.isPaid }.reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        HStack(spacing: 0) {
            metric(value: "\(inWashPieces)", label: "pcs in wash", tint: Theme.text)
            divider
            metric(value: LedgerFormat.rupees(unpaid), label: "unpaid",
                   tint: unpaid > 0 ? Theme.oxbloodText : Theme.text)
            divider
            metric(value: "\(batches.count)", label: batches.count == 1 ? "batch" : "batches", tint: Theme.text)
        }
        .padding(.vertical, 16)
        .ledgerCard()
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1).padding(.vertical, 2)
    }

    private func metric(value: String, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(Theme.serif(.title2))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
    }
}

private struct FilterBar: View {
    @Binding var selection: LedgerHomeView.Filter
    let counts: [LedgerHomeView.Filter: Int]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LedgerHomeView.Filter.allCases) { f in
                    let on = f == selection
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { selection = f }
                    } label: {
                        HStack(spacing: 6) {
                            Text(f.rawValue)
                            if let n = counts[f], n > 0, f != .all {
                                Text("\(n)").monospacedDigit().opacity(0.75)
                            }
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
            }
            .padding(.vertical, 4)
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct BatchCard: View {
    let batch: LaundryBatch

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(batch.title)
                    .font(Theme.serif(.headline))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(LedgerFormat.rupees(batch.amount))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
            }
            metaLine
            HStack(spacing: 6) {
                StatusPill(status: batch.status)
                PaidPill(isPaid: batch.isPaid)
                Spacer(minLength: 4)
                let photos = batch.sortedPhotos
                if !photos.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(photos.prefix(3)) { p in
                            PhotoThumbnail(id: p.id, data: p.data, pixelSize: 96, cornerRadius: 6)
                                .frame(width: 30, height: 30)
                        }
                        if photos.count > 3 {
                            Text("+\(photos.count - 3)")
                                .font(.caption2.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ledgerCard()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens batch details")
    }

    private var metaLine: some View {
        var text = Text("Dropped \(LedgerFormat.short(batch.dropOffDate)) · \(batch.totalGiven) pcs")
            .foregroundStyle(Theme.muted)
        if batch.status == .discrepancy {
            text = text + Text(" · \(batch.missingCount) missing").foregroundStyle(Theme.oxbloodText)
        } else if batch.status == .inWash, batch.reminderEnabled || batch.dueDate != nil, let due = batch.dueDate {
            if let days = batch.overdueDays() {
                let label = days == 0 ? "Overdue" : "Overdue \(days)d"
                text = text + Text(" · \(label)").foregroundStyle(Theme.oxbloodText)
            } else {
                text = text + Text(" · Due \(LedgerFormat.short(due))").foregroundStyle(Theme.muted)
            }
        }
        return text.font(.footnote).monospacedDigit()
    }
}

private struct ResignBanner: View {
    let expiry: ProvisioningInfo.Expiry
    let date: Date

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: date > .now ? "clock.badge.exclamationmark" : "exclamationmark.triangle")
                .font(.title3)
                .foregroundStyle(Theme.brass)
            VStack(alignment: .leading, spacing: 3) {
                Text(date > .now ? "Re-sign by \(LedgerFormat.dateTime(date))" : "Signing has expired")
                    .font(Theme.serif(.subheadline))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                Text("Connect your iPhone to the Mac and press Run in Xcode. Your data stays safe.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                if case .estimated = expiry {
                    Text("Estimated from install date.")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .ledgerCard(fill: Theme.activeTile)
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
            .strokeBorder(Theme.brass.opacity(0.6), lineWidth: 1))
    }
}

private struct EmptyLedger: View {
    let isFiltered: Bool
    let filter: LedgerHomeView.Filter

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: isFiltered ? "line.3.horizontal.decrease" : "book.closed")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.brass)
            Text(isFiltered ? "No \(filter.rawValue.lowercased()) batches" : "The ledger is empty")
                .font(Theme.serif(.title3))
                .foregroundStyle(Theme.text)
            Text(isFiltered
                 ? "Batches marked \(filter.rawValue) will be listed here."
                 : "Log your first laundry bag. Tap garments to count them, and it's done in seconds.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
        .ledgerCard()
    }
}
