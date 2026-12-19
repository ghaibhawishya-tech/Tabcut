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
