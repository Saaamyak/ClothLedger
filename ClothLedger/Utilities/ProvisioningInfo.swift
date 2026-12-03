import Foundation

/// Reads when this (free Apple ID) build stops launching, so the app can warn before it expires.
enum ProvisioningInfo {
    enum Expiry: Equatable {
        /// Exact date from the embedded provisioning profile.
        case exact(Date)
        /// Profile unreadable: install date + 7 days.
        case estimated(Date)
        /// Simulator builds never expire.
        case none

        var date: Date? {
            switch self {
            case .exact(let d), .estimated(let d): d
            case .none: nil
            }
        }
    }

    static let freeProfileLifetime: TimeInterval = 7 * 24 * 60 * 60

    static func expiry() -> Expiry {
        #if targetEnvironment(simulator)
        return .none
        #else
        if let date = profileExpirationDate() { return .exact(date) }
        if let installed = installDate() { return .estimated(installed.addingTimeInterval(freeProfileLifetime)) }
        return .none
        #endif
    }

    static func profileExpirationDate() -> Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return parseExpiration(from: data)
    }

    /// Extracts ExpirationDate from the plist embedded in a CMS-signed .mobileprovision.
    static func parseExpiration(from data: Data) -> Date? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex)
        else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }

    /// Each Xcode install rewrites the executable, so its creation date tracks the last re-sign.
    private static func installDate() -> Date? {
        guard let url = Bundle.main.executableURL,
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        else { return nil }
        return (attrs[.creationDate] as? Date) ?? (attrs[.modificationDate] as? Date)
    }

    /// Whole hours left before expiry (nil on simulator).
    static func hoursRemaining(now: Date = .now) -> Double? {
        guard let date = expiry().date else { return nil }
        return date.timeIntervalSince(now) / 3600
    }
}
