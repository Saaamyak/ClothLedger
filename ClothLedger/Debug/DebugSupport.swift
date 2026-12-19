#if DEBUG
import SwiftUI
import SwiftData
import UIKit

/// Debug-build-only launch hooks used for self-verification on the simulator.
/// Launch arguments: `-seedDemo YES`, `-selfTest YES`, `-openScreen detail|editor|settings`, `-prefillEditor YES`.
/// Compiled out of Release builds entirely.
@MainActor
enum DebugSupport {
    static var openScreen: String? { UserDefaults.standard.string(forKey: "openScreen") }
    static var prefillEditor: Bool { UserDefaults.standard.bool(forKey: "prefillEditor") }

    static func handleLaunch(context: ModelContext) {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "selfTest") { runSelfTest() }
        if defaults.bool(forKey: "seedDemo") { seedDemo(context: context) }
    }

    static func fill(_ draft: inout BatchDraft) {
        for _ in 0..<4 { draft.add("Shirt") }
        for _ in 0..<3 { draft.add("T-Shirt") }
        for _ in 0..<2 { draft.add("Trousers") }
        draft.add("Jeans")
        for _ in 0..<2 { draft.add("Kurta") }
        for _ in 0..<2 { draft.add("Towel") }
        draft.amountText = "280"
    }

    // MARK: Demo data

    static func seedDemo(context: ModelContext) {
        let existing = (try? context.fetchCount(FetchDescriptor<LaundryBatch>())) ?? 0
        guard existing == 0 else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: today)!.addingTimeInterval(10 * 3600) }

        func make(_ offset: Int, title: String? = nil, amount: Double, paid: Bool,
                  items: [(String, Int, Int)], status: BatchStatus, photos: Int) {
            let date = day(offset)
            let b = LaundryBatch(title: title ?? LaundryBatch.defaultTitle(for: date), dropOffDate: date,
                                 amount: amount, isPaid: paid,
                                 dueDate: LaundryBatch.defaultDueDate(from: date))
            context.insert(b)
            for (i, item) in items.enumerated() {
                b.items.append(ClothingItem(name: item.0, quantityGiven: item.1, quantityReturned: item.2,
                                            sortIndex: GarmentCatalog.sortIndex(for: item.0, customOrder: []) + i * 0))
            }
            for p in 0..<photos {
                if let data = fabricPhoto(seed: offset * 7 + p) {
                    b.photos.append(BatchPhoto(data: data, sortIndex: p))
                }
            }
            b.status = status
            if status != .inWash { b.returnDate = day(offset + 3) }
        }

        make(0, amount: 280, paid: false,
             items: [("Shirt", 4, 0), ("T-Shirt", 3, 0), ("Trousers", 2, 0), ("Jeans", 1, 0), ("Kurta", 2, 0), ("Towel", 2, 0)],
             status: .inWash, photos: 2)
        make(-5, amount: 0, paid: true,
             items: [("Shirt", 3, 0), ("Pyjama", 2, 0), ("Socks (Pair)", 3, 0)],
             status: .inWash, photos: 0)
        make(-9, amount: 340, paid: false,
             items: [("Shirt", 5, 5), ("Trousers", 3, 3), ("Kurta", 2, 2), ("Towel", 3, 3), ("Socks (Pair)", 4, 3)],
             status: .discrepancy, photos: 1)
        make(-16, title: "Bedding wash", amount: 450, paid: true,
             items: [("Bedsheet", 2, 2), ("Pillow Cover", 4, 4)],
             status: .returned, photos: 0)
        make(-21, amount: 310, paid: true,
             items: [("Shirt", 6, 6), ("Jeans", 2, 2), ("Saree", 1, 1), ("Bath Towel", 2, 2), ("Hand Towel", 4, 4)],
             status: .returned, photos: 0)
        try? context.save()
    }

    /// Generates a woven-fabric looking JPEG so demo cards have real photo data.
    static func fabricPhoto(seed: Int) -> Data? {
        let palettes: [(UIColor, UIColor)] = [
            (UIColor(red: 0.29, green: 0.24, blue: 0.20, alpha: 1), UIColor(red: 0.62, green: 0.55, blue: 0.47, alpha: 1)),
            (UIColor(red: 0.18, green: 0.23, blue: 0.27, alpha: 1), UIColor(red: 0.80, green: 0.78, blue: 0.72, alpha: 1)),
            (UIColor(red: 0.35, green: 0.29, blue: 0.23, alpha: 1), UIColor(red: 0.55, green: 0.18, blue: 0.18, alpha: 1)),
        ]
        let (base, thread) = palettes[abs(seed) % palettes.count]
        let size = CGSize(width: 1200, height: 900)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            base.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            thread.withAlphaComponent(0.35).setFill()
            var x: CGFloat = CGFloat(seed % 9)
            while x < size.width { ctx.fill(CGRect(x: x, y: 0, width: 6, height: size.height)); x += 18 }
            thread.withAlphaComponent(0.22).setFill()
            var y: CGFloat = 0
            while y < size.height { ctx.fill(CGRect(x: 0, y: y, width: size.width, height: 5)); y += 15 }
            UIColor.black.withAlphaComponent(0.25).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 760, y: -200, width: 900, height: 900))
        }
        return ImageProcessing.compressedJPEG(from: image)
    }

    // MARK: Self-test

    static func runSelfTest() {
        var pass = 0, fail = 0
        func check(_ name: String, _ ok: Bool) {
            print("SELFTEST \(ok ? "PASS" : "FAIL") \(name)")
            if ok { pass += 1 } else { fail += 1 }
        }

        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        guard let container = try? ModelContainer(for: LaundryBatch.self, ClothingItem.self, BatchPhoto.self,
                                                  configurations: config) else {
            print("SELFTEST FAIL container"); return
        }
        let ctx = ModelContext(container)
        let cal = Calendar.current
        let drop = cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 10))!

        // Defaults
        check("default title", LaundryBatch.defaultTitle(for: drop) == "Ledger — 28 Nov")
        let due = LaundryBatch.defaultDueDate(from: drop)
        let dc = cal.dateComponents([.day, .month, .hour, .minute], from: due)
        check("default due = +3d 09:00", dc.day == 1 && dc.month == 12 && dc.hour == 9 && dc.minute == 0)

        // Draft → new batch
        var d = BatchDraft(date: drop)
        for _ in 0..<4 { d.add("Shirt") }
        d.add("Socks (Pair)"); d.add("Socks (Pair)")
        d.addCustom("  Silk Scarf ")
        d.addCustom("shirt")
        d.add("Jeans"); d.remove("Jeans"); d.remove("Jeans")
        d.amountText = "280.50"
        check("draft total", d.totalPieces == 8)
        check("custom dedupes preset case-insensitively", d.count(for: "Shirt") == 5 && d.customNames == ["Silk Scarf"])
        check("remove floors at zero", d.count(for: "Jeans") == 0)
        let b = LaundryBatch(title: d.title, dropOffDate: d.dropOffDate)
        ctx.insert(b)
        d.apply(to: b, in: ctx)
        try? ctx.save()
        check("zero-count items not saved", b.items.count == 3)
        check("given total", b.totalGiven == 8)
        check("sort: presets then custom", b.sortedItems.map(\.name) == ["Shirt", "Socks (Pair)", "Silk Scarf"])
        check("amount parsed", abs(b.amount - 280.5) < 0.001)
        check("starts in wash", b.status == .inWash && b.returnDate == nil)
        check("due date stored", b.dueDate == due)

        // Reconcile
        let shirt = b.sortedItems[0], socks = b.sortedItems[1], scarf = b.sortedItems[2]
        shirt.quantityReturned = 5
        b.reconcile()
        check("partial return → discrepancy", b.status == .discrepancy)
        check("missing count", b.missingCount == 3)
        check("returnDate set on reconcile", b.returnDate != nil)
        b.markAllReturned()
        check("mark all → returned", b.status == .returned && b.missingCount == 0 && b.totalReturned == 8)
        socks.quantityReturned = 1; b.reconcile()
        check("stepper down → discrepancy", b.status == .discrepancy && b.missingCount == 1)
        socks.quantityReturned = 2; b.reconcile()
        check("all match → back to returned", b.status == .returned)
        scarf.quantityReturned = 9; b.reconcile()
        check("returned clamps to given", scarf.quantityReturned == 1)
        b.undoReturn()
        check("undo all → back in wash", b.status == .inWash && b.returnDate == nil && b.totalReturned == 0)
        shirt.quantityReturned = 1; b.reconcile()
        shirt.quantityReturned = 0; b.reconcile()
        check("tap then undo → in wash, not discrepancy", b.status == .inWash && b.returnDate == nil)
        b.markAllReturned()

        // Edit after return: add towel, lower shirts below returned
        var e = BatchDraft(batch: b)
        e.add("Towel")
        e.remove("Shirt"); e.remove("Shirt")
        check("edit draft keeps custom", e.customNames == ["Silk Scarf"])
        e.apply(to: b, in: ctx)
        try? ctx.save()
        check("edit adds item", b.items.count == 4)
        check("edit clamps returned to new given", b.sortedItems.first { $0.name == "Shirt" }?.quantityReturned == 3)
        check("edit with unreturned item → discrepancy", b.status == .discrepancy && b.missingCount == 1)

        // Reminder plans
        let w = LaundryBatch(title: "W", dropOffDate: drop, amount: 200, dueDate: due)
        ctx.insert(w)
        w.items.append(ClothingItem(name: "Shirt", quantityGiven: 2, sortIndex: 0))
        let ids = { (p: [ReminderScheduler.Plan]) in p.map { String($0.identifier.split(separator: "-").last ?? "") } }
        let inWashPlans = ReminderScheduler.plans(for: w, now: drop)
        check("in wash: due + 3 overdue", inWashPlans.count == 4 && inWashPlans.first?.date == due)
        let late = ReminderScheduler.plans(for: w, now: due.addingTimeInterval(36 * 3600))
        check("past nudges skipped", late.count == 2)
        w.markAllReturned()
        w.returnDate = drop
        let unpaid = ReminderScheduler.plans(for: w, now: drop)
        check("returned unpaid → unpaid only", ids(unpaid) == ["unpaid"])
        let fire = unpaid.first.map { cal.dateComponents([.day, .hour], from: $0.date) }
        check("follow-up next day at batch time", fire?.day == 29 && fire?.hour == 9)
        w.items[0].quantityReturned = 1; w.reconcile()
        check("discrepancy unpaid → missing + unpaid", Set(ids(ReminderScheduler.plans(for: w, now: drop))) == ["missing", "unpaid"])
        w.isPaid = true
        check("paid discrepancy → missing only", ids(ReminderScheduler.plans(for: w, now: drop)) == ["missing"])
        w.reminderEnabled = false
        check("reminders off → none", ReminderScheduler.plans(for: w, now: drop).isEmpty)
        check("identifiers per batch = 6", ReminderScheduler.identifiers(for: w.id).count == 6)

        // Re-sign plans
        let now = Date.now
        check("resign far → 4 plans", ReminderScheduler.resignPlans(expiry: now.addingTimeInterval(5 * 86_400), now: now).count == 4)
        check("resign in 2h → expired notice only",
              ReminderScheduler.resignPlans(expiry: now.addingTimeInterval(2 * 3600), now: now).map(\.identifier) == ["resign-expired"])
        check("no expiry → none", ReminderScheduler.resignPlans(expiry: nil).isEmpty)

        // Overdue label
        let o = LaundryBatch(title: "O", dropOffDate: drop, dueDate: due)
        check("overdue days", o.overdueDays(now: due.addingTimeInterval(2 * 86_400 + 60)) == 2)
        check("not overdue before due", o.overdueDays(now: drop) == nil)

        // Images
        let big = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 3000),
                                          format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
            .image { c in UIColor.brown.setFill(); c.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000)) }
        let jpeg = ImageProcessing.compressedJPEG(from: big)
        let decoded = jpeg.flatMap { UIImage(data: $0) }
        check("camera image downscaled to 2048", decoded.map { max($0.size.width, $0.size.height) == 2048 } ?? false)
        check("output is JPEG", jpeg.map { $0.prefix(2) == Data([0xFF, 0xD8]) } ?? false)
        let fromData = big.pngData().flatMap(ImageProcessing.compressedJPEG(fromImageData:))
        let decoded2 = fromData.flatMap { UIImage(data: $0) }
        check("library image downscaled to 2048", decoded2.map { max($0.size.width, $0.size.height) <= 2048 } ?? false)
        let thumb = jpeg.flatMap { ImageProcessing.image(from: $0, maxPixelSize: 96) }
        check("thumbnail bounded", thumb.map { max($0.size.width, $0.size.height) <= 96 } ?? false)

        // Backup round trip
        if let photo = jpeg { b.photos.append(BatchPhoto(data: photo, sortIndex: 0)) }
        try? ctx.save()
        do {
            let data = try BackupManager.encode(BackupManager.snapshot(of: [b, w]))
            let back = try BackupManager.decode(data)
            let rb = back.batches.first { $0.id == b.id }
            check("backup batches", back.batches.count == 2)
            check("backup items + counts", rb?.items.count == 4 && rb?.items.map(\.returned).reduce(0, +) == b.totalReturned)
            check("backup photo bytes intact", rb?.photos.first?.data == jpeg)
            check("backup status + dates", rb?.status == b.statusRaw && rb?.dueDate == b.dueDate && rb?.returnDate == b.returnDate)
        } catch {
            check("backup encode/decode", false)
        }
        check("garbage rejected", (try? BackupManager.decode(Data("{\"a\":1}".utf8))) == nil)

        // Provisioning profile parsing
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict><key>ExpirationDate</key><date>2026-12-05T13:10:00Z</date></dict></plist>
        """
        var blob = Data([0x30, 0x82, 0x01, 0x00, 0xDE, 0xAD])
        blob.append(Data(plist.utf8))
        blob.append(Data([0xA0, 0x00, 0xBE, 0xEF]))
        let exp = ProvisioningInfo.parseExpiration(from: blob)
        check("mobileprovision expiry parsed", exp == ISO8601DateFormatter().date(from: "2026-12-05T13:10:00Z"))

        // Currency
        check("₹ formatting", LedgerFormat.rupees(1250) == "₹1,250" && LedgerFormat.rupees(0) == "₹0")

        // Cascade delete
        let photoCountBefore = (try? ctx.fetchCount(FetchDescriptor<BatchPhoto>())) ?? -1
        ctx.delete(b)
        try? ctx.save()
        let itemsLeft = (try? ctx.fetchCount(FetchDescriptor<ClothingItem>())) ?? -1
        let photosLeft = (try? ctx.fetchCount(FetchDescriptor<BatchPhoto>())) ?? -1
        check("cascade delete items", itemsLeft == 1)
        check("cascade delete photos", photoCountBefore == 1 && photosLeft == 0)

        print("SELFTEST DONE pass=\(pass) fail=\(fail)")
    }
}
#endif
