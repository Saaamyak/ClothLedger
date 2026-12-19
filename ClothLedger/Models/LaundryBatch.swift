import Foundation
import SwiftData

@Model
final class LaundryBatch {
    var id: UUID = UUID()
    var title: String = ""
    var dropOffDate: Date = Date.now
    var returnDate: Date?
    var statusRaw: String = BatchStatus.inWash.rawValue
    var amount: Double = 0
    var isPaid: Bool = false
    var notes: String = ""
    var createdAt: Date = Date.now
    var reminderEnabled: Bool = true
    var dueDate: Date?

    @Relationship(deleteRule: .cascade, inverse: \ClothingItem.batch)
    var items: [ClothingItem] = []

    @Relationship(deleteRule: .cascade, inverse: \BatchPhoto.batch)
    var photos: [BatchPhoto] = []

    init(title: String,
         dropOffDate: Date = .now,
         amount: Double = 0,
         isPaid: Bool = false,
         notes: String = "",
         reminderEnabled: Bool = true,
         dueDate: Date? = nil) {
        self.id = UUID()
        self.title = title
        self.dropOffDate = dropOffDate
        self.amount = amount
        self.isPaid = isPaid
        self.notes = notes
        self.createdAt = .now
        self.reminderEnabled = reminderEnabled
        self.dueDate = dueDate
        self.statusRaw = BatchStatus.inWash.rawValue
    }

    // MARK: Derived

    var status: BatchStatus {
        get { BatchStatus(rawValue: statusRaw) ?? .inWash }
        set { statusRaw = newValue.rawValue }
    }

    var sortedItems: [ClothingItem] { items.sorted { $0.sortIndex < $1.sortIndex } }
    var sortedPhotos: [BatchPhoto] { photos.sorted { $0.sortIndex < $1.sortIndex } }
    var totalGiven: Int { items.reduce(0) { $0 + $1.quantityGiven } }
    var totalReturned: Int { items.reduce(0) { $0 + $1.quantityReturned } }
    var missingCount: Int { items.reduce(0) { $0 + $1.missing } }

    /// Days past the due date while still in wash (nil when not overdue).
    func overdueDays(now: Date = .now) -> Int? {
        guard status == .inWash, let dueDate, now > dueDate else { return nil }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: dueDate), to: cal.startOfDay(for: now)).day ?? 0
        return max(days, 0)
    }

    // MARK: Reconciliation rules

    /// Re-derives status after a manual change to returned (or given) counts.
    func reconcile() {
        guard !items.isEmpty else { return }
        for item in items where item.quantityReturned > item.quantityGiven {
            item.quantityReturned = item.quantityGiven
        }
        // Nothing counted back yet (e.g. a tap undone) → still in the wash.
        if totalReturned == 0 {
            undoReturn()
            return
        }
        if returnDate == nil { returnDate = .now }
        status = items.allSatisfy { $0.quantityReturned == $0.quantityGiven } ? .returned : .discrepancy
    }

    func markAllReturned() {
        for item in items { item.quantityReturned = item.quantityGiven }
        returnDate = .now
        status = .returned
    }

    /// Puts the batch back in the wash: clears returned counts and the return date.
    func undoReturn() {
        for item in items { item.quantityReturned = 0 }
        returnDate = nil
        status = .inWash
    }

    // MARK: Defaults

    static func defaultTitle(for date: Date) -> String {
        "Ledger — \(LedgerFormat.short(date))"
    }

    /// Drop-off + 3 days at 9:00 AM.
    static func defaultDueDate(from dropOff: Date) -> Date {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: 3, to: cal.startOfDay(for: dropOff)) ?? dropOff
        return cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
    }
}
