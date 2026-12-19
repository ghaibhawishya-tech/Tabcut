import Foundation

public enum Bucket: String, Codable, CaseIterable, Sendable {
    case rent = "Rent", lent = "Lent", split = "Split", food = "Food", travel = "Travel"
    case shopping = "Shopping", other = "Other", income = "Income", refund = "Refund", ignore = "Ignore"
    public static let suggestions: [Self] = [.rent, .lent, .split, .food]
    public var icon: String {
        switch self {
        case .rent: "key.fill"
        case .lent: "hand.raised.fill"
        case .split: "circle.lefthalf.filled"
        case .food: "flame.fill"
        case .travel: "location.fill"
        case .shopping: "bag.fill"
        case .income, .refund: "arrow.down.left"
        case .other: "drop.fill"
        case .ignore: "minus.circle"
        }
    }
}

public func rupees(_ paise: Int) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_IN")
    formatter.numberStyle = .currency
    formatter.currencyCode = "INR"
    formatter.minimumFractionDigits = paise.isMultiple(of: 100) ? 0 : 2
    return formatter.string(from: NSNumber(value: Double(paise) / 100)) ?? "₹0"
}

public func paise(_ value: String) -> Int? {
    let cleaned = value.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
    guard cleaned.range(of: #"^[0-9]+(?:\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
          let amount = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")),
          amount <= 100_000_000 else { return nil }
    return NSDecimalNumber(decimal: amount * 100).intValue
}

public struct Entry: Codable, Identifiable, Sendable {
    public enum Source: String, Codable, Sendable {
        case shortcut = "Bank SMS", pasted = "Pasted SMS", cash = "Cash", demo = "Demo"
    }
    public var id = UUID()
    public var amount: Int
    public var payee: String
    public var credit: Bool
    public var date: Date
    public var source: Source
    public var reference: String?
    public var bucket: Bucket?
    public var key: String {
        payee.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }
    public var hasCounterparty: Bool { !payee.hasPrefix("Unknown ") }
    public var delta: Int { bucket == .ignore ? 0 : (credit ? amount : -amount) }
    public init(amount: Int, payee: String, credit: Bool = false, date: Date = .now,
                source: Source, reference: String? = nil, bucket: Bucket? = nil) {
        self.amount = amount
        self.payee = payee
        self.credit = credit
        self.date = date
        self.source = source
        self.reference = reference
        self.bucket = bucket
    }
}

public enum BankMessage {
    static func capture(_ pattern: String, _ text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func candidateAmount(_ message: String) -> Int? {
        guard let value = capture(#"(?:₹|\bINR|\bRs\.?)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)"#, message),
              let amount = paise(value), amount > 0 else { return nil }
        return amount
    }

    public static func eligible(_ message: String) -> Bool {
        message.count <= 1_500 &&
        message.range(of: #"\b(?:OTP|one.time password|failed|declined|requested|due|mandate created)\b"#, options: [.regularExpression, .caseInsensitive]) == nil
    }

    public static func parse(_ message: String, source: Entry.Source, date: Date = .now) -> Entry? {
        guard eligible(message), let amount = candidateAmount(message),
              let direction = capture(#"\b(debited|credited|spent|paid|received|refunded|withdrawn|sent)\b"#, message) else { return nil }
        let credit = ["credited", "received", "refunded"].contains(direction.lowercased())
        let merchant = capture(#"\b(?:to|at|towards|by transfer to|info:|vpa)\s*:?\s*([\p{L}\p{N}@][\p{L}\p{N}.@ &_'/-]{0,59}?)(?=\s+(?:on\b|via\b|ref\b|upi\b|txn\b|avl\b|bal\b|from\b|not\b|call\b|dated\b)|[;,\n]|\.\s|$)"#, message)
        let sender = credit ? capture(#"\bfrom\s+([\p{L}][\p{L}\p{N}@ .&_-]{0,49}?)(?=\s+(?:on\b|via\b|ref\b|upi\b)|[;,\n]|\.\s|$)"#, message) : nil
        let reference = capture(#"\b(?:ref(?:erence)?(?:\s*(?:no|number))?|rrn)\s*[:.#-]?\s*([0-9]{8,22})\b"#, message)
        let payee = credit ? sender : merchant
        let safePayee = validatedPayee(payee)
        return Entry(amount: amount, payee: safePayee ?? (credit ? "Unknown sender" : "Unknown payee"),
                     credit: credit, date: date, source: source, reference: reference,
                     bucket: direction.lowercased() == "refunded" ? .refund : (credit ? .income : nil))
    }

    public static func validatedPayee(_ payee: String?) -> String? {
        guard let payee, payee.count <= 60, payee.contains(where: \.isLetter),
              payee.range(of: #"\b(?:account|a/c|ac no|balance|otp|bank account|xx[0-9]+)\b|[0-9]{7,}"#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        return payee
    }
}

public struct Bill: Codable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    public var amount: Int
    public var date: Date
    public init(name: String, amount: Int, date: Date) { self.name = name; self.amount = amount; self.date = date }
}

public struct Budget: Codable, Sendable {
    public var openingBalance: Int?
    public var starts = Date.now
    public var until = Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now
    public var savings = 0
    public var bills: [Bill] = []
    public init() {}
}

public struct Ledger: Codable, Sendable {
    public var entries: [Entry] = []
    public var budget = Budget()
    public var lastShortcut: Date?
    private var learned: [String: Bucket] = [:]
    private var dismissed: [Entry] = []
    public init() {}

    public enum Import: Sendable { case added(Entry), duplicate }

    public mutating func add(_ input: Entry) -> Import {
        if input.source == .shortcut { lastShortcut = input.date }
        let duplicate = (entries + dismissed).contains { old in
            guard old.credit == input.credit, old.amount == input.amount else { return false }
            if let first = old.reference, let second = input.reference { return first == second }
            guard input.source != .cash, old.source != .cash, input.hasCounterparty else { return false }
            return old.key == input.key && abs(old.date.timeIntervalSince(input.date)) < 90
        }
        guard !duplicate else { return .duplicate }
        var entry = input
        if entry.bucket == nil, entry.hasCounterparty {
            entry.bucket = learned[entry.key] ?? Self.merchantBucket(entry.key)
        }
        entries.insert(entry, at: 0)
        return .added(entry)
    }

    public mutating func classify(_ id: UUID, as bucket: Bucket) -> Entry? {
        guard let index = entries.firstIndex(where: { $0.id == id }), !entries[index].credit else { return nil }
        entries[index].bucket = bucket
        let entry = entries[index]
        if entry.hasCounterparty, entry.source != .cash { learned[entry.key] = bucket }
        return entry
    }

    public mutating func undo(_ id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        let entry = entries.remove(at: index)
        if entry.hasCounterparty, learned[entry.key] == entry.bucket {
            learned[entry.key] = entries.first { $0.key == entry.key && $0.bucket != nil }?.bucket
        }
        if entry.source != .cash { dismissed.insert(entry, at: 0) }
        dismissed = Array(dismissed.prefix(200))
    }

    private static func merchantBucket(_ key: String) -> Bucket? {
        let first = key.split(separator: " ").first.map(String.init) ?? ""
        return ["swiggy": .food, "zomato": .food, "uber": .travel, "ola": .travel,
                "irctc": .travel, "myntra": .shopping, "flipkart": .shopping][first]
    }

    public func reservedBills(on date: Date, calendar: Calendar = .current) -> [Bill] {
        let today = calendar.startOfDay(for: date)
        let payday = calendar.startOfDay(for: budget.until)
        return budget.bills.filter { calendar.startOfDay(for: $0.date) >= today && calendar.startOfDay(for: $0.date) < payday }
    }

    public func safeToday(on date: Date, calendar: Calendar = .current) -> Int? {
        guard let opening = budget.openingBalance else { return nil }
        let today = calendar.startOfDay(for: date)
        let payday = calendar.startOfDay(for: budget.until)
        let days = calendar.dateComponents([.day], from: today, to: payday).day ?? 0
        guard days > 0 else { return nil }
        let balance = entries.filter { $0.date >= budget.starts && $0.date <= date }.reduce(opening) { $0 + $1.delta }
        let bills = reservedBills(on: date, calendar: calendar).reduce(0) { $0 + $1.amount }
        return max(0, balance - bills - budget.savings) / days
    }
}
