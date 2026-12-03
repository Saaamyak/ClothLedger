import Foundation
import UserNotifications

/// Local notification scheduling. Every change funnels through `reschedule(for:)`,
/// which replaces that batch's pending requests with what its current state needs.
enum ReminderScheduler {
    struct Plan: Equatable {
        let identifier: String
        let date: Date
        let title: String
        let body: String
        let batchID: UUID?
    }

    static let overdueNudges = 3
    /// iOS keeps at most 64 pending local notifications per app.
    static let pendingLimit = 60
    static let resignIdentifiers = ["resign-48h", "resign-24h", "resign-3h", "resign-expired"]

    private static var center: UNUserNotificationCenter { .current() }

    // MARK: Permission

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Asks once; returns whether notifications can be delivered.
    @discardableResult
    static func requestAuthorizationIfNeeded() async -> Bool {
        switch await authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        default:
            return false
        }
    }

    // MARK: Batch reminders

    static func identifiers(for batchID: UUID) -> [String] {
        let p = "batch-\(batchID.uuidString)-"
        return [p + "due"] + (1...overdueNudges).map { p + "overdue-\($0)" } + [p + "unpaid", p + "missing"]
    }

    static func plans(for batch: LaundryBatch, now: Date = .now) -> [Plan] {
        guard batch.reminderEnabled, let due = batch.dueDate else { return [] }
        let cal = Calendar.current
        let hm = cal.dateComponents([.hour, .minute], from: due)
        let prefix = "batch-\(batch.id.uuidString)-"
        let pcs = batch.totalGiven
        let pieces = "\(pcs) \(pcs == 1 ? "piece" : "pieces")"
        var out: [Plan] = []

        switch batch.status {
        case .inWash:
            if due > now {
                out.append(Plan(identifier: prefix + "due", date: due, title: batch.title,
                                body: "Due back today · \(pieces). Tap to check it in.", batchID: batch.id))
            }
            for k in 1...overdueNudges {
                guard let date = cal.date(byAdding: .day, value: k, to: due), date > now else { continue }
                out.append(Plan(identifier: prefix + "overdue-\(k)", date: date, title: batch.title,
                                body: "\(k) \(k == 1 ? "day" : "days") overdue · \(pieces) still with the laundry.",
                                batchID: batch.id))
            }
        case .returned, .discrepancy:
            let base = cal.startOfDay(for: batch.returnDate ?? now)
            guard let nextDay = cal.date(byAdding: .day, value: 1, to: base),
                  let fire = cal.date(bySettingHour: hm.hour ?? 9, minute: hm.minute ?? 0, second: 0, of: nextDay),
                  fire > now
            else { break }
            if batch.status == .discrepancy {
                let m = batch.missingCount
                out.append(Plan(identifier: prefix + "missing", date: fire, title: batch.title,
                                body: "\(m) \(m == 1 ? "piece is" : "pieces are") still missing. Ask the laundry about \(m == 1 ? "it" : "them").",
                                batchID: batch.id))
            }
            if !batch.isPaid && batch.amount > 0 {
                out.append(Plan(identifier: prefix + "unpaid", date: fire.addingTimeInterval(60), title: batch.title,
                                body: "\(LedgerFormat.rupees(batch.amount)) is still unpaid.", batchID: batch.id))
            }
        }
        return out
    }

    static func reschedule(for batch: LaundryBatch) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers(for: batch.id))
        add(plans(for: batch))
    }

    static func cancel(batchID: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers(for: batchID))
        center.removeDeliveredNotifications(withIdentifiers: identifiers(for: batchID))
    }

    /// Full re-sync on launch: soonest reminders first, within the system limit.
    static func rescheduleAll(_ batches: [LaundryBatch], expiry: Date?, now: Date = .now) {
        let resign = resignPlans(expiry: expiry, now: now)
        let batchPlans = batches.flatMap { plans(for: $0, now: now) }
            .sorted { $0.date < $1.date }
            .prefix(max(0, pendingLimit - resign.count))
        center.removeAllPendingNotificationRequests()
        add(resign + Array(batchPlans))
    }

    // MARK: Re-sign reminders (free Apple ID, 7-day signing)

    static func resignPlans(expiry: Date?, now: Date = .now) -> [Plan] {
        guard let expiry else { return [] }
        let when = LedgerFormat.dateTime(expiry)
        let steps: [(String, TimeInterval, String)] = [
            ("resign-48h", 48 * 3600, "ClothLedger needs re-signing in 2 days (\(when))."),
            ("resign-24h", 24 * 3600, "ClothLedger stops opening tomorrow, \(when)."),
            ("resign-3h", 3 * 3600, "ClothLedger stops opening in 3 hours."),
        ]
        var out = steps.compactMap { id, offset, lead -> Plan? in
            let date = expiry.addingTimeInterval(-offset)
            guard date > now else { return nil }
            return Plan(identifier: id, date: date, title: "Re-sign ClothLedger",
                        body: "\(lead) Connect your iPhone to the Mac and press Run in Xcode. Your data is safe.",
                        batchID: nil)
        }
        let expiredAt = expiry.addingTimeInterval(60)
        if expiredAt > now {
            out.append(Plan(identifier: "resign-expired", date: expiredAt, title: "ClothLedger signing expired",
                            body: "Press Run in Xcode to re-sign. Nothing is lost; your ledger is waiting.",
                            batchID: nil))
        }
        return out
    }

    static func scheduleResign(expiry: Date?) {
        center.removePendingNotificationRequests(withIdentifiers: resignIdentifiers)
        add(resignPlans(expiry: expiry))
    }

    // MARK: Plumbing

    private static func add(_ plans: [Plan]) {
        let cal = Calendar.current
        for plan in plans {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            if let id = plan.batchID {
                content.userInfo = ["batchID": id.uuidString]
                content.threadIdentifier = id.uuidString
            } else {
                content.threadIdentifier = "resign"
            }
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: plan.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger))
        }
    }

    static func pendingIdentifiers() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }
}
