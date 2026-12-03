import Foundation
import SwiftData

/// One compressed JPEG per row, stored outside the SQLite file so the ledger stays light.
@Model
final class BatchPhoto {
    var id: UUID = UUID()
    @Attribute(.externalStorage) var data: Data = Data()
    var sortIndex: Int = 0
    var createdAt: Date = Date.now
    var batch: LaundryBatch?

    init(id: UUID = UUID(), data: Data, sortIndex: Int, createdAt: Date = .now) {
        self.id = id
        self.data = data
        self.sortIndex = sortIndex
        self.createdAt = createdAt
    }
}
