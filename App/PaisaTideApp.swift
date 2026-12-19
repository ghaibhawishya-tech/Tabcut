import SwiftUI
import TideCore
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        SpendFlow.configureNotifications()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if let id = (info["entry"] as? String).flatMap(UUID.init(uuidString:)),
           let bucket = Bucket(rawValue: response.actionIdentifier) {
            _ = try? await SpendFlow.classify(id, as: bucket, demo: info["demo"] as? Bool ?? false)
        }
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            await MainActor.run {
                let route = response.notification.request.identifier == "nightly-cash" ? "cash" : "review"
                NotificationCenter.default.post(name: .openTide, object: route)
            }
        }
    }
}

extension Notification.Name { static let openTide = Notification.Name("openTide") }

@main
struct PaisaTideApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        WindowGroup { TideHome().preferredColorScheme(.light).tint(CutPalette.ink) }
    }
}

struct TideHome: View {
    enum Page: String, CaseIterable {
        case today = "Today", review = "Review", people = "People", month = "Month"
        var icon: String {
            switch self {
            case .today: "drop.fill"
            case .review: "square.stack"
            case .people: "person.2"
            case .month: "calendar"
            }
        }
    }

    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var budgetSize = 67.0
    @AppStorage("demoMode") private var demo = false
    @State private var ledger = Ledger()
    @State private var page: Page = .today
    @State private var sheet: Panel?
    @State private var feedback = 0
    @State private var status: String?
    @State private var selection: Entry?
    @State private var caught: Entry?
    enum Panel: String, Identifiable {
        case setup, budget, cash, paste
        var id: String { rawValue }
    }

    var entries: [Entry] { ledger.entries.sorted { $0.date > $1.date } }
    var pending: [Entry] { entries.filter { $0.bucket == nil } }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if demo {
                        Label("Demo ledger", systemImage: "sparkles").font(.caption.weight(.semibold)).foregroundStyle(CutPalette.ink)
                    }
                    switch page {
                    case .today: today
                    case .review: review
                    case .people: people
                    case .month: month
                    }
                }
                .padding(.horizontal, 23)
                .padding(.top, 12)
                .padding(.bottom, 32)
                .frame(minHeight: proxy.size.height, alignment: .top)
            }
            .scrollIndicators(.hidden)
        }
        .background(CutPalette.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { tabs }
        .task(id: demo) { await reload() }
        .onChange(of: phase) { _, phase in if phase == .active { Task { await reload() } } }
        .overlay(alignment: .top) {
            if let caught {
                HStack(spacing: 12) {
                    Button {
                        page = .review
                        selection = caught
                        self.caught = nil
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "scissors").foregroundStyle(CutPalette.lime)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Payment caught").font(.caption.bold())
                                Text("\(rupees(caught.amount)) · \(caught.payee)").font(.headline)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.right").font(.caption.bold())
                        }.frame(minHeight: 44)
                    }.buttonStyle(.plain)
                    Button { self.caught = nil } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel("Dismiss payment")
                }
                .padding(.leading, 15).padding(.vertical, 6)
                .foregroundStyle(.white)
                .background(CutPalette.ink, in: RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 16).padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.78), value: caught?.id)
        .task(id: caught?.id) {
            guard let id = caught?.id else { return }
            do { try await Task.sleep(for: .seconds(7)) } catch { return }
            if caught?.id == id { caught = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: .paymentCaught)) { notice in
            if phase == .active, notice.userInfo?["demo"] as? Bool == demo,
               let entry = notice.object as? Entry, entry.bucket == nil {
                caught = entry
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .ledgerChanged)) { _ in Task { await reload() } }
        .onReceive(NotificationCenter.default.publisher(for: .openTide)) { note in
            if note.object as? String == "cash" { sheet = .cash } else { page = .review }
        }
        .onOpenURL { _ in page = .review }
        .sensoryFeedback(.selection, trigger: feedback)
        .sheet(item: $sheet) { panel in
            switch panel {
            case .budget:
                BudgetPanel(initial: ledger.budget) { updated in
                    await run { try await SpendFlow.vault(demo).change { $0.budget = updated } }
                }
            case .setup:
                setup
            case .cash:
                InputPanel(cash: true) { value in
                    guard let amount = paise(value), amount > 0 else { return "Enter a positive amount in rupees." }
                    let entry = Entry(amount: amount, payee: "Cash payment", source: .cash)
                    return await run {
                        _ = try await SpendFlow.vault(demo).change { $0.add(entry) }
                    } ? nil : "Couldn’t save the cash payment."
                }
            case .paste:
                InputPanel(cash: false) { value in
                    do {
                        let result = try await SpendFlow.add(value, source: demo ? .demo : .pasted)
                        await reload()
                        return result.hasPrefix("No completed") ? result : nil
                    } catch { return error.localizedDescription }
                }
            }
        }
        .sheet(item: $selection) { entry in
            NavigationStack {
                ScrollView { question(entry, all: true).padding(24) }
                    .background(CutPalette.paper.ignoresSafeArea())
                    .navigationTitle("Transaction").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { selection = nil } } }
            }
        }
        .alert("Tabcut", isPresented: Binding(get: { status != nil }, set: { if !$0 { status = nil } })) {
            Button("OK") { status = nil }
        } message: { Text(status ?? "") }
    }

    private var header: some View {
        HStack {
            Image(systemName: "scissors").font(.headline).foregroundStyle(CutPalette.ink)
                .frame(width: 35, height: 35).background(CutPalette.lime).accessibilityHidden(true)
            Text("Tabcut").font(.system(.title, weight: .black)).tracking(-1.7)
            Spacer()
            Menu {
                Button("Cash expense", systemImage: "banknote") { sheet = .cash }
                Button("Paste bank SMS", systemImage: "text.bubble") { sheet = .paste }
                Button("Budget", systemImage: "calendar") { sheet = .budget }
                Button("SMS setup", systemImage: "slider.horizontal.3") { sheet = .setup }
            } label: {
                Image(systemName: "plus").font(.title3.weight(.medium)).frame(width: 45, height: 45)
                    .background(CutPalette.orchid).overlay(Rectangle().strokeBorder(CutPalette.ink, lineWidth: 1))
            }.accessibilityLabel("Add or set up")
        }
    }

    private var today: some View {
        Group {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let amount = ledger.safeToday(on: context.date)
                Button { sheet = .budget } label: {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Safe to spend today").font(.headline.weight(.heavy))
                        Text(amount.map(rupees) ?? "—")
                            .font(.system(size: budgetSize, weight: .black))
                            .fontWidth(.condensed)
                            .monospacedDigit()
                            .contentTransition(reduceMotion ? .identity : .numericText())
                            .minimumScaleFactor(0.56).lineLimit(1)
                        Text(amount == nil ? "Set your budget ↗" : "Through \(ledger.budget.until.formatted(.dateTime.day().month(.abbreviated)))")
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(CutPalette.ink)
                    .padding(21).padding(.trailing, 22).frame(maxWidth: .infinity, minHeight: 164, alignment: .leading)
                    .background(CutPalette.orchid)
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(CutPalette.lime).frame(width: 12).accessibilityHidden(true)
                    }
                    .overlay(Rectangle().strokeBorder(CutPalette.ink))
                }.buttonStyle(.plain)
                HStack(spacing: 10) {
                    metric("Spent today", rupees(entries.filter { Calendar.current.isDate($0.date, inSameDayAs: context.date) && !$0.credit && $0.bucket != .ignore }.reduce(0) { $0 + $1.amount }), icon: "arrow.up.right")
                    Button { sheet = .budget } label: {
                        metric("Upcoming bills", rupees(ledger.reservedBills(on: context.date).reduce(0) { $0 + $1.amount }), icon: "calendar")
                    }.buttonStyle(.plain)
                }
            }
            if let next = pending.first {
                heading("Needs your touch", hint: "\(pending.count) waiting")
                question(next)
            } else if entries.isEmpty {
                Button { sheet = .setup } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "text.bubble").foregroundStyle(CutPalette.ink)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Catch your first spend").font(.headline)
                            Text("Set up bank SMS or try the Rahul demo.").font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }.ledgerPanel()
                }.buttonStyle(.plain)
            }
            if !entries.isEmpty {
                heading("Recent activity")
                VStack(spacing: 0) { ForEach(entries.prefix(5)) { row($0) } }.ledgerPanel()
            }
        }
    }

    private var review: some View {
        Group {
            heading("Review", hint: "\(pending.count) waiting")
            if let first = pending.first {
                question(first)
                ForEach(pending.dropFirst()) { row($0).ledgerPanel() }
            } else {
                Label("You’re all caught up.", systemImage: "checkmark.circle").ledgerPanel()
            }
        }
    }

    private var people: some View {
        let grouped = Dictionary(grouping: entries.filter { $0.hasCounterparty && $0.source != .cash && $0.bucket != .ignore }, by: \.key)
        return VStack(alignment: .leading, spacing: 13) {
            heading("People")
            if grouped.isEmpty { Text("People appear after your first named payment.").ledgerPanel() }
            ForEach(grouped.keys.sorted(), id: \.self) { key in
                if let history = grouped[key], let first = history.first {
                    DisclosureGroup {
                        ForEach(history) { row($0) }
                    } label: {
                        Label(first.payee, systemImage: "person.crop.circle.fill").font(.headline)
                    }.ledgerPanel()
                }
            }
        }
    }

    private var month: some View {
        let calendar = Calendar.current
        let current = entries.filter { calendar.isDate($0.date, equalTo: .now, toGranularity: .month) && $0.bucket != .ignore }
        let spending = current.filter { !$0.credit }
        let grouped = Dictionary(grouping: spending) { $0.bucket?.rawValue ?? "To review" }
        return VStack(alignment: .leading, spacing: 14) {
            heading(Date.now.formatted(.dateTime.month(.wide)), hint: "This month")
            metric("Total spent", rupees(spending.reduce(0) { $0 + $1.amount }), icon: "waveform.path")
            ForEach(grouped.keys.sorted { lhs, rhs in
                grouped[lhs, default: []].reduce(0) { $0 + $1.amount } >
                grouped[rhs, default: []].reduce(0) { $0 + $1.amount }
            }, id: \.self) { key in
                let items = grouped[key, default: []]
                DisclosureGroup {
                    ForEach(items) { row($0) }
                } label: {
                    HStack {
                        Label(key, systemImage: Bucket(rawValue: key)?.icon ?? "drop")
                        Spacer()
                        Text(rupees(items.reduce(0) { $0 + $1.amount })).monospacedDigit()
                    }
                }.ledgerPanel()
            }
            let credits = current.filter(\.credit)
            if !credits.isEmpty {
                DisclosureGroup("Credits · \(rupees(credits.reduce(0) { $0 + $1.amount }))") {
                    ForEach(credits) { row($0) }
                }.ledgerPanel()
            }
        }
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Page.allCases, id: \.self) { item in
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.87)) { page = item }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: item.icon).font(.system(size: 17, weight: .semibold))
                        Text(item.rawValue).font(.caption2.weight(.medium))
                    }.frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundStyle(page == item ? CutPalette.ink : .secondary)
                        .background(page == item ? CutPalette.lime : .clear)
                }.buttonStyle(.plain).accessibilityAddTraits(page == item ? .isSelected : [])
            }
        }.padding(5).background(CutPalette.paper)
            .overlay(alignment: .top) { Rectangle().fill(CutPalette.ink).frame(height: 1) }
            .padding(.horizontal, 21).padding(.vertical, 6)
    }

    private var setup: some View {
        NavigationStack {
            SetupPanel(demo: $demo, lastShortcut: demo ? nil : ledger.lastShortcut) {
                demo = true
                sheet = nil
                page = .review
                do {
                    try await SpendFlow.demoVault.change { ledger in
                        guard ledger.budget.openingBalance == nil else { return }
                        let calendar = Calendar.current
                        ledger.budget.openingBalance = 1_000_000
                        ledger.budget.starts = .now
                        ledger.budget.until = calendar.date(byAdding: .day, value: 10, to: .now) ?? .now
                        ledger.budget.savings = 50_000
                        ledger.budget.bills = [.init(name: "Bills", amount: 100_000, date: .now)]
                    }
                    let reference = Int.random(in: 100_000_000...999_999_999)
                    _ = try await SpendFlow.add("INR 500 debited from A/c XX1234 to Rahul via UPI Ref \(reference)", source: .demo)
                    await reload()
                } catch { status = error.localizedDescription }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { sheet = nil } } }
        }
    }

    func question(_ entry: Entry, all: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(rupees(entry.amount)).font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text((entry.credit ? "From " : "To ") + entry.payee).font(.headline)
                    Text("\(entry.source.rawValue) · \(entry.date.formatted(date: .omitted, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "scissors").font(.title2).foregroundStyle(CutPalette.ink)
            }
            Group {
                Text(entry.bucket == nil ? "What was this?" : "Change category").font(.subheadline)
                let categories: [Bucket] = entry.credit ? [.income, .refund, .other, .ignore] : (all ? [.rent, .lent, .split, .food, .travel, .shopping, .other, .ignore] : Bucket.suggestions)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 105))], spacing: 9) {
                    ForEach(categories, id: \.self) { bucket in
                        Button {
                            Task {
                                await run { _ = try await SpendFlow.classify(entry.id, as: bucket, demo: demo) }
                                selection = nil
                                feedback += 1
                            }
                        } label: {
                            Label(bucket.rawValue, systemImage: bucket.icon).font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(bucket.ledgerInk)
                                .background(bucket.tint.opacity(0.12))
                                .overlay(Rectangle().strokeBorder(bucket.tint.opacity(0.3)))
                        }.buttonStyle(.plain)
                    }
                }
            }
            HStack {
                if !all { Button("More choices") { selection = entry } }
                Spacer()
                Button("Undo", role: .destructive) {
                    Task {
                        await run { try await SpendFlow.vault(demo).change { $0.undo(entry.id) } }
                        await SpendFlow.close(entry.id)
                        selection = nil
                    }
                }
            }.font(.footnote).padding(.top, 2)
        }.ledgerPanel()
    }

    func row(_ entry: Entry) -> some View {
        Button { selection = entry } label: {
            HStack(spacing: 12) {
                let tint = entry.bucket?.ledgerInk ?? CutPalette.ink
                Image(systemName: entry.bucket?.icon ?? "drop")
                    .foregroundStyle(tint).frame(width: 39, height: 39)
                    .background(tint.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.payee).lineLimit(1)
                    Text(entry.bucket?.rawValue ?? "Needs review").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text((entry.credit ? "+" : "") + rupees(entry.amount)).font(.system(.body, design: .rounded, weight: .semibold))
            }.padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        }.buttonStyle(.plain)
    }

    func metric(_ label: String, _ value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(label, systemImage: icon).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(.title2, weight: .heavy)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.6)
        }.frame(maxWidth: .infinity, alignment: .leading).ledgerPanel()
    }

    func heading(_ title: String, hint: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(.title2, weight: .heavy)).tracking(-0.7)
            Spacer()
            if let hint { Text(hint).font(.caption).foregroundStyle(.secondary) }
        }.accessibilityAddTraits(.isHeader)
    }

    func reload() async {
        let requestedDemo = demo
        do {
            let updated = try await SpendFlow.vault(requestedDemo).read()
            guard requestedDemo == demo else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.85)) { ledger = updated }
        } catch { status = error.localizedDescription }
    }

    @discardableResult
    func run(_ work: () async throws -> Void) async -> Bool {
        do {
            try await work()
            await reload()
            return true
        } catch {
            status = error.localizedDescription
            return false
        }
    }
}

extension View {
    func ledgerPanel() -> some View {
        self.padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CutPalette.sheet)
            .overlay(alignment: .top) {
                Rectangle().fill(CutPalette.ink.opacity(0.35)).frame(height: 1)
            }
    }
}

enum CutPalette {
    static let paper = Color(red: 0.98, green: 0.97, blue: 0.95)
    static let sheet = Color(red: 1, green: 0.995, blue: 0.98)
    static let ink = Color(red: 0.09, green: 0.075, blue: 0.10)
    static let orchid = Color(red: 0.82, green: 0.64, blue: 0.97)
    static let lime = Color(red: 0.82, green: 0.99, blue: 0.24)
}
