import SwiftUI
import TideCore
import UserNotifications

struct SetupPanel: View {
    @Environment(\.openURL) private var openURL
    @Binding var demo: Bool
    let lastShortcut: Date?
    let tryDemo: () async -> Void
    @State private var cashReminder = false
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                VStack(alignment: .leading, spacing: 9) {
                    Label(lastShortcut == nil ? "Waiting for a bank text" : "SMS catcher active",
                          systemImage: lastShortcut == nil ? "dot.radiowaves.left.and.right" : "checkmark.circle.fill")
                        .font(.headline).foregroundStyle(CutPalette.ink)
                    if let lastShortcut { Text("Last caught \(lastShortcut.formatted(date: .abbreviated, time: .shortened))") }
                    Text("Tabcut reads the text on your iPhone and saves the transaction. The original SMS stays in Messages.")
                        .foregroundStyle(.secondary)
                }.ledgerPanel()
                VStack(alignment: .leading, spacing: 11) {
                    Button("Allow review notifications", systemImage: "bell") {
                        Task {
                            let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
                            message = allowed ? "Review notifications are enabled." : "Enable Tabcut notifications in Settings."
                        }
                    }
                    Button("Open Shortcuts", systemImage: "square.on.square") {
                        if let url = URL(string: "shortcuts://") { openURL(url) }
                    }
                    Divider()
                    Text("In Shortcuts, open Automation, tap +, and choose Message.")
                    Text("Set Message Contains to a word from your bank’s debit SMS, such as “debited”. Choose Run Immediately.")
                    Text("Create a blank automation. Add Tabcut’s Import Bank Message action. Set its Message field to the Shortcut Input’s message text or Content detail.")
                    Button("Copy “debited”", systemImage: "document.on.document") {
                        UIPasteboard.general.string = "debited"
                        message = "Filter copied."
                    }
                    Text("Send a ₹1 UPI payment if you want to test with your bank. Check for a new transaction and confirm the last-caught time above.")
                    Text("If nothing arrives, confirm the bank sent an SMS, match the filter to its wording, and check the action received the message text. Repeat with a separate trigger for credit messages.")
                        .font(.footnote).foregroundStyle(.secondary)
                }.font(.subheadline).ledgerPanel()
                VStack(alignment: .leading, spacing: 12) {
                    Button("Try the Rahul demo", systemImage: "sparkles") { Task { await tryDemo() } }
                    Toggle("Show demo ledger", isOn: $demo)
                    Divider()
                    Toggle("9 PM cash check-in", isOn: $cashReminder)
                        .onChange(of: cashReminder) { _, value in
                            Task {
                                do { try await SpendFlow.cashReminder(value) }
                                catch { message = error.localizedDescription }
                            }
                        }
                }.ledgerPanel()
                if let message { Text(message).font(.footnote).foregroundStyle(CutPalette.ink) }
            }.padding(20)
        }
        .navigationTitle("SMS setup")
        .task {
            let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
            cashReminder = requests.contains { $0.identifier == "nightly-cash" }
        }
    }
}

struct InputPanel: View {
    @Environment(\.dismiss) private var dismiss
    let cash: Bool
    let save: (String) async -> String?
    @State private var input = ""
    @State private var error: String?
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                if cash {
                    TextField("Amount in rupees", text: $input).keyboardType(.decimalPad)
                } else {
                    TextField("Paste the bank message", text: $input, axis: .vertical)
                        .lineLimit(4...8).autocorrectionDisabled()
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(cash ? "Cash expense" : "Paste bank SMS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saving = true
                        Task {
                            error = await save(input)
                            saving = false
                            if error == nil { dismiss() }
                        }
                    }.disabled(saving || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct BudgetPanel: View {
    @Environment(\.dismiss) private var dismiss
    let initial: Budget
    let save: (Budget) async -> Bool
    @State private var balance = ""
    @State private var savingGoal = ""
    @State private var payday = Date.now
    @State private var bills: [Bill] = []
    @State private var billName = ""
    @State private var billAmount = ""
    @State private var billDate = Date.now
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Current balance in rupees", text: $balance).keyboardType(.decimalPad)
                    TextField("Savings to reserve", text: $savingGoal).keyboardType(.decimalPad)
                    DatePicker("Next payday", selection: $payday, displayedComponents: .date)
                } footer: {
                    Text("Your estimate divides the balance left after bills and savings across the days before payday. Enter your current balance again when you want to reset the starting point.")
                }
                Section("Upcoming bills") {
                    ForEach(bills) { bill in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(bill.name)
                                Text(bill.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(rupees(bill.amount))
                        }
                    }.onDelete { bills.remove(atOffsets: $0) }
                    TextField("Bill name", text: $billName)
                    TextField("Bill amount in rupees", text: $billAmount).keyboardType(.decimalPad)
                    DatePicker("Due date", selection: $billDate, displayedComponents: .date)
                    Button("Add bill") {
                        let name = billName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty, let amount = paise(billAmount), amount > 0 else {
                            error = "Enter a bill name and a positive amount."
                            return
                        }
                        bills.append(.init(name: name, amount: amount, date: billDate))
                        billName = ""
                        billAmount = ""
                        error = nil
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Budget").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let reserve = savingGoal.isEmpty ? 0 : paise(savingGoal)
                        guard let opening = paise(balance), let reserve,
                              Calendar.current.startOfDay(for: payday) > Calendar.current.startOfDay(for: .now) else {
                            error = "Enter a balance, a valid savings amount, and a future payday."
                            return
                        }
                        var budget = initial
                        if opening != initial.openingBalance || initial.openingBalance == nil { budget.starts = .now }
                        budget.openingBalance = opening
                        budget.savings = reserve
                        budget.until = payday
                        budget.bills = bills
                        Task { if await save(budget) { dismiss() } }
                    }
                }
            }.onAppear {
                if let opening = initial.openingBalance { balance = decimalString(opening) }
                if initial.savings > 0 { savingGoal = decimalString(initial.savings) }
                payday = initial.until
                bills = initial.bills
            }
        }
    }

    private func decimalString(_ value: Int) -> String {
        NSDecimalNumber(value: value).multiplying(byPowerOf10: -2).stringValue
    }
}
