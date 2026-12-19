import Foundation
import XCTest
@testable import TideCore

final class LedgerTests: XCTestCase {
    func testBankSamplesAndSensitiveInputs() throws {
        let samples = [
            ("HDFC Bank: Rs.2,000.00 debited from a/c XX1234 to Rahul via UPI Ref 123456789012", "Rahul", 200_000),
            ("SBI: A/c XX3456 debited by INR 1.00 to Swiggy on 01/04 via UPI.", "Swiggy", 100),
            ("ICICI Bank Acct XX8101 debited for INR 249.50 on 03-Apr; Zomato via UPI.", "Unknown payee", 24_950),
            ("Axis Bank: INR 450 credited from Ananya via UPI Ref 987654321012", "Ananya", 45_000)
        ]
        for (message, payee, amount) in samples {
            let parsed = try XCTUnwrap(BankMessage.parse(message, source: .shortcut))
            XCTAssertEqual(parsed.payee, payee)
            XCTAssertEqual(parsed.amount, amount)
        }
        XCTAssertNil(BankMessage.parse("OTP 123456 for INR 100 debited payment", source: .shortcut))
        XCTAssertNil(BankMessage.parse("Payment of INR 100 failed and was never debited", source: .shortcut))
        XCTAssertNil(BankMessage.parse("Available balance INR 100", source: .shortcut))
    }

    func testLearnsAndDeduplicatesWithoutMergingDistinctReferences() throws {
        var ledger = Ledger()
        let now = Date()
        let sample = "INR 2,000 debited to Rahul via UPI Ref "
        let first = try XCTUnwrap(BankMessage.parse(sample + "123456789012", source: .shortcut, date: now))
        guard case let .added(pending) = ledger.add(first) else { return XCTFail("Expected new spend") }
        XCTAssertNil(pending.bucket)
        _ = ledger.classify(pending.id, as: .rent)
        let copy = try XCTUnwrap(BankMessage.parse(sample + "123456789012", source: .pasted, date: now))
        guard case .duplicate = ledger.add(copy) else { return XCTFail("Expected duplicate") }
        let second = try XCTUnwrap(BankMessage.parse(sample + "123456789013", source: .shortcut, date: now))
        guard case let .added(learned) = ledger.add(second) else { return XCTFail("Expected distinct payment") }
        XCTAssertNil(learned.bucket)
        ledger.undo(second.id)
        XCTAssertEqual(ledger.entries.count, 1)
    }

    func testContextAndReferences() throws {
        var ledger = Ledger()
        let calendar = Calendar(identifier: .gregorian)
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        for offset in [0, 30] {
            let date = try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: start))
            guard case let .added(entry) = ledger.add(.init(amount: 1_500_000, payee: "Rahul", date: date, source: .shortcut, reference: String(10000000 + offset))) else { return XCTFail() }
            XCTAssertNil(entry.bucket)
            _ = ledger.classify(entry.id, as: .rent)
        }
        let next = try XCTUnwrap(calendar.date(byAdding: .day, value: 60, to: start))
        guard case let .added(recurring) = ledger.add(.init(amount: 1_500_000, payee: "Rahul", date: next, source: .shortcut, reference: "10000060")) else { return XCTFail() }
        XCTAssertEqual(recurring.bucket, .rent)
        guard case let .added(dinner) = ledger.add(.init(amount: 50_000, payee: "Rahul", date: next, source: .shortcut)) else { return XCTFail() }
        XCTAssertNil(dinner.bucket)
        guard case let .added(received) = ledger.add(.init(amount: 120_000, payee: "Rahul", credit: true, date: next, source: .shortcut)) else { return XCTFail() }
        XCTAssertNil(received.bucket)
        XCTAssertNotNil(ledger.classify(received.id, as: .other))
        guard case .added = ledger.add(.init(amount: 50_000, payee: "Rahul", date: next, source: .shortcut)) else { return XCTFail("Unreferenced payments must stay separate") }
        guard case .duplicate = ledger.add(.init(amount: 1_500_000, payee: "Rahul", date: next, source: .pasted, reference: "10000060")) else { return XCTFail("Reference should deduplicate") }
        _ = ledger.classify(recurring.id, as: .food)
        let following = try XCTUnwrap(calendar.date(byAdding: .day, value: 90, to: start))
        guard case let .added(uncertain) = ledger.add(.init(amount: 1_500_000, payee: "Rahul", date: following, source: .shortcut)) else { return XCTFail() }
        XCTAssertNil(uncertain.bucket)
    }

    func testSafeToSpendReservesBillsAndSavings() throws {
        var ledger = Ledger()
        let now = Calendar.current.startOfDay(for: .now)
        let date = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 10, to: now))
        ledger.budget.openingBalance = 1_000_000
        ledger.budget.starts = now
        ledger.budget.until = date
        ledger.budget.savings = 100_000
        ledger.budget.bills = [.init(name: "Rent", amount: 200_000, date: now)]
        _ = ledger.add(.init(amount: 50_000, payee: "Cash payment", date: now, source: .cash))
        XCTAssertEqual(ledger.safeToday(on: now), 65_000)
        XCTAssertNil(ledger.safeToday(on: date))
    }
}
