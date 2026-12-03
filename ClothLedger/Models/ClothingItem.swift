import Foundation
import SwiftData

@Model
final class ClothingItem {
    var id: UUID = UUID()
    var name: String = ""
    var quantityGiven: Int = 0
    var quantityReturned: Int = 0
    /// SwiftData to-many relationships are unordered; this keeps display order stable.
    var sortIndex: Int = 0
    var batch: LaundryBatch?

    init(name: String, quantityGiven: Int, quantityReturned: Int = 0, sortIndex: Int) {
        self.id = UUID()
        self.name = name
        self.quantityGiven = quantityGiven
        self.quantityReturned = quantityReturned
        self.sortIndex = sortIndex
    }

    var missing: Int { max(0, quantityGiven - quantityReturned) }
}
