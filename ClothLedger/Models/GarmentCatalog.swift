import Foundation

struct GarmentCategory: Identifiable, Hashable {
    let name: String
    let items: [String]
    var id: String { name }
}

/// Static preset garments, grouped for fast tapping. Not persisted.
enum GarmentCatalog {
    static let customCategoryName = "Custom"

    static let categories: [GarmentCategory] = [
        GarmentCategory(name: "Everyday", items: [
            "Shirt", "T-Shirt", "Trousers", "Jeans", "Shorts", "Track Pants",
            "Pyjama", "Nightwear", "Innerwear", "Socks (Pair)", "Handkerchief", "Cap"
        ]),
        GarmentCategory(name: "Ethnic", items: [
            "Kurta", "Kurta Pyjama", "Saree", "Blouse", "Salwar Suit",
            "Dupatta", "Lehenga", "Dhoti", "Sherwani", "Nehru Jacket"
        ]),
        GarmentCategory(name: "Home", items: [
            "Bedsheet", "Pillow Cover", "Towel", "Bath Towel", "Hand Towel", "Blanket",
            "Duvet Cover", "Curtain", "Cushion Cover", "Table Cloth", "Bath Mat"
        ]),
        GarmentCategory(name: "Winter & Formal", items: [
            "Jacket", "Sweater", "Hoodie", "Shawl", "Blazer",
            "Suit (2-pc)", "Suit (3-pc)", "Coat", "Tie", "Dress"
        ])
    ]

    /// Flat preset order used for stable item sorting.
    static let presetOrder: [String] = categories.flatMap(\.items)

    static func isPreset(_ name: String) -> Bool { presetOrder.contains(name) }

    static func sortIndex(for name: String, customOrder: [String]) -> Int {
        if let i = presetOrder.firstIndex(of: name) { return i }
        if let j = customOrder.firstIndex(of: name) { return 1000 + j }
        return 2000
    }
}
