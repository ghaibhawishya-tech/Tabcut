import Foundation

public actor Vault {
    public static let main = Vault()
    private var cached: Ledger?
    private let url: URL

    public init(url: URL? = nil) {
        self.url = url ?? URL.applicationSupportDirectory.appending(path: "PaisaTide/ledger.json")
    }

    public func read() throws -> Ledger {
        if let cached { return cached }
        let ledger: Ledger
        do {
            ledger = try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            ledger = Ledger()
        }
        cached = ledger
        return ledger
    }

    public func change<T: Sendable>(_ body: @Sendable (inout Ledger) -> T) throws -> T {
        var ledger = try read()
        let result = body(&ledger)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        try JSONEncoder().encode(ledger).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try JSONEncoder().encode(ledger).write(to: url, options: .atomic)
        #endif
        cached = ledger
        return result
    }
}
