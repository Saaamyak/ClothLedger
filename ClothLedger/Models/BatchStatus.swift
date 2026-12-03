import SwiftUI

enum BatchStatus: String, Codable, CaseIterable, Identifiable {
    case inWash
    case returned
    case discrepancy

    var id: String { rawValue }

    /// Uppercase ledger label shown in status pills.
    var label: String {
        switch self {
        case .inWash: "IN WASH"
        case .returned: "RETURNED"
        case .discrepancy: "DISCREPANCY"
        }
    }

    /// Title-case name for filters and accessibility.
    var name: String {
        switch self {
        case .inWash: "In Wash"
        case .returned: "Returned"
        case .discrepancy: "Discrepancy"
        }
    }
}
