import ActivityKit
import AppIntents
import Foundation
import SwiftUI
import TideCore

struct SpendActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var category: String?
    }
    var entryID: UUID
    var payee: String
    var amount: Int
    var demo: Bool
    var credit: Bool
}

extension Bucket {
    var tint: Color {
        switch self {
        case .rent: Color(red: 0.70, green: 0.58, blue: 1)
        case .lent: .yellow
        case .split, .travel: .cyan
        case .food: Color(red: 1, green: 0.50, blue: 0.38)
        case .shopping: .pink
        case .income, .refund: .mint
        default: .gray
        }
    }
}

struct CategorizeSpend: LiveActivityIntent {
    static var title: LocalizedStringResource = "Categorize spend"
    @Parameter(title: "Spend ID") var entryID: String
    @Parameter(title: "Category") var category: String
    @Parameter(title: "Demo mode") var demo: Bool

    init() {}
    init(id: UUID, bucket: Bucket, demo: Bool) {
        entryID = id.uuidString
        category = bucket.rawValue
        self.demo = demo
    }

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        if let id = UUID(uuidString: entryID), let bucket = Bucket(rawValue: category) {
            _ = try await SpendFlow.classify(id, as: bucket, demo: demo)
        }
        #endif
        return .result()
    }
}

extension Bucket {
    var ledgerInk: Color {
        switch self {
        case .rent: Color(red: 0.34, green: 0.17, blue: 0.57)
        case .lent: Color(red: 0.42, green: 0.28, blue: 0.06)
        case .split, .travel: Color(red: 0.07, green: 0.32, blue: 0.49)
        case .food: Color(red: 0.55, green: 0.21, blue: 0.12)
        case .shopping: Color(red: 0.53, green: 0.15, blue: 0.36)
        case .income, .refund: Color(red: 0.09, green: 0.37, blue: 0.24)
        default: Color(red: 0.28, green: 0.25, blue: 0.32)
        }
    }
}
