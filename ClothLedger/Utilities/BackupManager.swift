import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Backup format (single JSON file, photos embedded as base64)

struct BackupFile: Codable {
    var format: String = BackupFile.formatID
    var version: Int = 1
    var exportedAt: Date
    var batches: [BatchDTO]

    static let formatID = "clothledger-backup"

    struct BatchDTO: Codable {
        var id: UUID
        var title: String
        var dropOffDate: Date
        var returnDate: Date?
        var status: String
        var amount: Double
        var isPaid: Bool
        var notes: String
        var createdAt: Date
        var reminderEnabled: Bool
        var dueDate: Date?
        var items: [ItemDTO]
        var photos: [PhotoDTO]
    }

    struct ItemDTO: Codable {
        var id: UUID
        var name: String
        var given: Int
        var returned: Int
        var sortIndex: Int
    }

    struct PhotoDTO: Codable {
        var id: UUID
        var sortIndex: Int
        var createdAt: Date
        var data: Data
    }
}

enum BackupError: LocalizedError {
    case notABackup
    case noFolder
    case folderUnavailable

    var errorDescription: String? {
        switch self {
        case .notABackup: "This file isn't a ClothLedger backup."
        case .noFolder: "Choose a backup folder first."
        case .folderUnavailable: "The backup folder can't be reached. Choose it again in Settings."
        }
    }
}

/// FileDocument wrapper for the system export sheet.
struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw BackupError.notABackup }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Manager

@MainActor
final class BackupManager: ObservableObject {
    static let shared = BackupManager()

    @Published private(set) var folderName: String?
    @Published private(set) var lastBackup: Date?
    @Published private(set) var lastError: String?

    private var container: ModelContainer?
    private var pending: Task<Void, Never>?
    private var isDirty = false

    private let bookmarkKey = "backup.folderBookmark"
    private let lastBackupKey = "backup.lastDate"
    nonisolated static let latestFileName = "ClothLedger-Latest.json"
    nonisolated static let weeklyPrefix = "ClothLedger-Week-"
    nonisolated static let weeklyKeep = 4

    private init() {
        lastBackup = UserDefaults.standard.object(forKey: lastBackupKey) as? Date
        folderName = resolveFolder()?.lastPathComponent
    }

    func attach(_ container: ModelContainer) { self.container = container }

    var isAutoBackupOn: Bool { UserDefaults.standard.data(forKey: bookmarkKey) != nil }

    // MARK: Snapshot / encode

    static func snapshot(of batches: [LaundryBatch]) -> BackupFile {
        BackupFile(exportedAt: .now, batches: batches.map { b in
            BackupFile.BatchDTO(
                id: b.id, title: b.title, dropOffDate: b.dropOffDate, returnDate: b.returnDate,
                status: b.statusRaw, amount: b.amount, isPaid: b.isPaid, notes: b.notes,
                createdAt: b.createdAt, reminderEnabled: b.reminderEnabled, dueDate: b.dueDate,
                items: b.sortedItems.map {
                    .init(id: $0.id, name: $0.name, given: $0.quantityGiven,
                          returned: $0.quantityReturned, sortIndex: $0.sortIndex)
                },
                photos: b.sortedPhotos.map {
                    .init(id: $0.id, sortIndex: $0.sortIndex, createdAt: $0.createdAt, data: $0.data)
                })
        })
    }

    static func encode(_ file: BackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(file)
    }

    static func decode(_ data: Data) throws -> BackupFile {
        let decoder = JSONDecoder()
        guard let file = try? decoder.decode(BackupFile.self, from: data),
              file.format == BackupFile.formatID else { throw BackupError.notABackup }
        return file
    }

    private func allBatches() throws -> [LaundryBatch] {
        guard let context = container?.mainContext else { return [] }
        return try context.fetch(FetchDescriptor<LaundryBatch>(sortBy: [SortDescriptor(\.dropOffDate)]))
    }

    func exportData() throws -> Data {
        try Self.encode(Self.snapshot(of: allBatches()))
    }

    static func suggestedFileName(date: Date = .now) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return "ClothLedger-Backup-\(f.string(from: date))"
    }

    // MARK: Restore

    /// Replaces every batch with the backup's contents. Returns the number of batches restored.
    @discardableResult
    func restore(from data: Data) throws -> Int {
        let file = try Self.decode(data)
        guard let context = container?.mainContext else { return 0 }
        for batch in try context.fetch(FetchDescriptor<LaundryBatch>()) {
            ReminderScheduler.cancel(batchID: batch.id)
            context.delete(batch)
        }
        for dto in file.batches {
            let batch = LaundryBatch(title: dto.title, dropOffDate: dto.dropOffDate, amount: dto.amount,
                                     isPaid: dto.isPaid, notes: dto.notes,
                                     reminderEnabled: dto.reminderEnabled, dueDate: dto.dueDate)
            batch.id = dto.id
            batch.returnDate = dto.returnDate
            batch.statusRaw = BatchStatus(rawValue: dto.status)?.rawValue ?? BatchStatus.inWash.rawValue
            batch.createdAt = dto.createdAt
            context.insert(batch)
            for i in dto.items {
                let item = ClothingItem(name: i.name, quantityGiven: i.given,
                                        quantityReturned: min(i.returned, i.given), sortIndex: i.sortIndex)
                item.id = i.id
                batch.items.append(item)
            }
            for p in dto.photos {
                batch.photos.append(BatchPhoto(id: p.id, data: p.data, sortIndex: p.sortIndex, createdAt: p.createdAt))
            }
        }
        try context.save()
        ReminderScheduler.rescheduleAll(try allBatches(), expiry: ProvisioningInfo.expiry().date)
        return file.batches.count
    }

    // MARK: Auto-backup folder

    func setFolder(_ url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
        folderName = url.lastPathComponent
        lastError = nil
    }

    func clearFolder() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        folderName = nil
        pending?.cancel()
    }

    private func resolveFolder() -> URL? {
        guard let bookmark = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: bookmarkKey)
        }
        return url
    }

    /// Call after any data change; writes a few seconds later (debounced).
    func scheduleAutoBackup() {
        guard isAutoBackupOn else { return }
        isDirty = true
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.backupNow()
        }
    }

    /// Writes immediately if there are unsaved changes (app going to background).
    func flushIfNeeded() {
        guard isDirty, isAutoBackupOn else { return }
        pending?.cancel()
        pending = Task { [weak self] in await self?.backupNow() }
    }

    func backupNow() async {
        do {
            guard let folder = resolveFolder() else { throw BackupError.noFolder }
            let data = try exportData()
            let weeklyName = Self.weeklyFileName()
            try await Task.detached(priority: .utility) {
                try Self.write(data: data, folder: folder, weeklyName: weeklyName)
            }.value
            isDirty = false
            lastBackup = .now
            lastError = nil
            UserDefaults.standard.set(lastBackup, forKey: lastBackupKey)
        } catch {
            lastError = error.localizedDescription
        }
    }

    nonisolated private static func weeklyFileName(date: Date = .now) -> String {
        let cal = Calendar(identifier: .iso8601)
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "%@%04d-W%02d.json", weeklyPrefix, c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    nonisolated private static func write(data: Data, folder: URL, weeklyName: String) throws {
        let accessing = folder.startAccessingSecurityScopedResource()
        defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
        guard FileManager.default.fileExists(atPath: folder.path) else { throw BackupError.folderUnavailable }

        try coordinatedWrite(data, to: folder.appendingPathComponent(latestFileName))

        let weekly = folder.appendingPathComponent(weeklyName)
        if !FileManager.default.fileExists(atPath: weekly.path) {
            try coordinatedWrite(data, to: weekly)
        }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let weeklies = names.filter { $0.hasPrefix(weeklyPrefix) && $0.hasSuffix(".json") }.sorted()
        for old in weeklies.dropLast(weeklyKeep) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(old))
        }
    }

    nonisolated private static func coordinatedWrite(_ data: Data, to url: URL) throws {
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { target in
            do { try data.write(to: target, options: .atomic) } catch { writeError = error }
        }
        if let e = coordinationError ?? writeError { throw e }
    }
}
