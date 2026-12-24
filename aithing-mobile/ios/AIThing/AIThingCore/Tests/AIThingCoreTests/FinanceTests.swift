import Foundation
import Testing
@testable import AIThingCore

/// Everything here is made up.
struct FinanceTests {
    private let calendar = Calendar.current
    private func day(_ month: Int, _ day: Int) -> Date { calendar.date(from: DateComponents(year: 2027, month: month, day: day))! }

    private func clue(_ id: String, _ from: String?, _ amount: String?, _ thing: ThingID = .mail, kind: ClueKind = .receipt, _ change: (inout Clue) -> Void = { _ in }) -> Clue {
        var clue = Clue(id: id, thing: thing, kind: kind, title: id, items: [.init(source: thing == .mail ? .gmail : .files, account: "a", identifier: id)])
        clue.organization = from
        clue.amount = amount.map { .init(Decimal(string: $0)!, "EUR") }
        change(&clue)
        return clue
    }

    private func bill(_ id: String, _ from: String?, _ amount: String, due: Date, _ thing: ThingID = .mail, code: String? = nil) -> Clue {
        clue(id, from, amount, thing, kind: .document) { $0.needs = .pay; $0.due = due; $0.made = due.addingTimeInterval(-10 * 86_400); $0.codes = code.map { [$0] } ?? [] }
    }

    private func receipt(_ id: String, _ from: String, _ amount: String, _ date: Date, every: String? = nil, code: String? = nil) -> Clue {
        clue(id, from, amount) { $0.made = date; $0.more["every"] = every; $0.codes = code.map { [$0] } ?? [] }
    }

    @Test func theSameBillTwiceIsOne() {
        let ledger = Ledger([
            bill("mail", "City Power", "84.20", due: day(4, 12), code: "INV-204811"), bill("scan", nil, "84.20", due: day(4, 12), .files, code: "inv-204811"),
            bill("photo", nil, "84.20", due: day(4, 12), .photos), bill("water", "Water Works", "31", due: day(4, 12)),
        ], now: day(4, 1))
        #expect(ledger.ahead.map(\.name) == ["City Power", "Water Works"])
        #expect(ledger.ahead.first?.items.count == 3)
        #expect(Ledger.readable("city-power_april") == "City power april" && Ledger.readable("Your bill") == "Your bill")
        #expect(Ledger.total(ledger.due(until: day(5, 1)).map(\.amount)) == [.init(Decimal(string: "115.20")!, "EUR")])
    }

    @Test func aPaidBillIsNotAhead() {
        let open = bill("mail", "City Power", "84.20", due: day(4, 12))
        #expect(Ledger([open, receipt("paid", "City Power", "84.20", day(4, 5))], now: day(4, 6)).ahead.isEmpty)
        // Another amount, another company or the month before.
        #expect(Ledger([open, receipt("paid", "City Power", "80", day(4, 5))], now: day(4, 6)).ahead.count == 1)
        #expect(Ledger([open, receipt("paid", "Water Works", "84.20", day(4, 5))], now: day(4, 6)).ahead.count == 1)
        #expect(Ledger([open, receipt("paid", "City Power", "84.20", day(3, 5))], now: day(4, 6)).ahead.count == 1)
        // Put away by the user, or over.
        #expect(Ledger([open], putAway: ["mail"], now: day(4, 6)).ahead.isEmpty)
        #expect(Ledger([open], now: day(4, 13)).ahead.isEmpty)
    }

    @Test func findsSubscriptions() throws {
        let renews = clue("renews", "Stream Box", "11.99", kind: .document) { $0.needs = .renew; $0.due = day(5, 2); $0.more["every"] = "month" }
        let ledger = Ledger([
            receipt("s1", "Stream Box", "9.99", day(3, 2)), receipt("s2", "Stream Box Inc.", "9.99", day(4, 2)), renews,
            // Three payments a month apart need no words.
            receipt("g1", "Gym", "30", day(2, 1)), receipt("g2", "Gym", "30", day(3, 1)), receipt("g3", "Gym", "30", day(4, 1)),
            // A shop that someone goes to isn't one.
            receipt("m1", "Market", "12.10", day(2, 3)), receipt("m2", "Market", "58", day(3, 3)), receipt("m3", "Market", "7", day(4, 3)),
            clue("domain", "Names", "24", kind: .document) { $0.needs = .renew; $0.due = day(6, 1); $0.more["every"] = "year" },
        ], now: day(4, 10))
        #expect(ledger.subscriptions.map(\.name) == ["Gym", "Stream Box", "Names"])
        let stream = try #require(ledger.subscriptions.first { $0.name == "Stream Box" })
        #expect(stream.before == .init(Decimal(string: "9.99")!, "EUR") && stream.interval == .month && stream.next == day(5, 2))
        #expect(ledger.subscriptions[0].next.map { calendar.isDate($0, inSameDayAs: day(5, 1)) } == true)
        #expect(ledger.perMonth == [.init(Decimal(string: "43.99")!, "EUR")])
        // One that wasn't paid for months has probably ended.
        #expect(Ledger([receipt("g1", "Gym", "30", day(1, 1)), receipt("g2", "Gym", "30", day(2, 1)), receipt("g3", "Gym", "30", day(3, 1))], now: day(6, 1)).subscriptions.isEmpty)
    }

    @Test func addsUpMonthsByCurrency() {
        var dollars = receipt("us", "Shop", "10", day(4, 3))
        dollars.amount = .init(10, "USD")
        let ledger = Ledger([receipt("a", "Cafe", "4.50", day(4, 2)), receipt("b", "Cafe", "4.50", day(4, 2)), dollars, receipt("c", "Books", "20", day(3, 30))], now: day(4, 10))
        #expect(ledger.months.map(\.start) == [day(4, 1), day(3, 1)])
        // Two coffees on one day are two receipts.
        #expect(ledger.months[0].total == [.init(10, "USD"), .init(9, "EUR")])
        #expect(ledger.receipts.count == 4)
    }

    @Test func suggestsInTime() throws {
        let renews = clue("renews", "Stream Box", "11.99", kind: .document) { $0.needs = .renew; $0.due = day(4, 5) }
        let back = clue("back", "Shoe Shop", nil, kind: .document) { $0.needs = .sendBack; $0.due = day(4, 1) }
        let ledger = Ledger([renews, receipt("s", "Stream Box", "9.99", day(3, 5)), back, bill("later", "Tax Office", "300", due: day(5, 20)), bill("soon", "City Power", "84.20", due: day(4, 2))], now: day(4, 1))
        let found = FinanceThing.suggestions(ledger, canAdd: true, now: day(4, 1).addingTimeInterval(9 * 3_600))
        #expect(found.map(\.kind) == [.sendBack, .bill, .renewal])
        #expect(found[0].reason == "It’s today." && found[0].action == nil)
        #expect(found[1].title.hasPrefix("City Power: ") && found[1].reason == "Due tomorrow.")
        #expect(found[1].action?.text("title") == "Pay City Power" && found[1].action?.date("start") == day(4, 2))
        #expect(found[2].reason.contains("before"))
        #expect(FinanceThing.suggestions(ledger, canAdd: false, now: day(4, 1)).allSatisfy { $0.action == nil })
        let offers = FinanceThing().offers(from: found, in: OfferContext(now: day(4, 1)))
        #expect(offers.map(\.feature) == [.returns, .bills, .subscriptions])
        #expect(offers.map(\.opens) == [.thing, .review, .review])
    }

    @Test func oneReminderIsEnough() {
        let file = ResourceReference(source: .files, identifier: "bill.pdf")
        func offer(_ id: String, _ feature: FeatureID, _ start: Date, _ item: ResourceReference) -> Offer {
            Offer(id: id, thing: nil, feature: feature, title: id, detail: "", items: [item], draft: .createEvent(title: id, start: start, end: start, allDay: true))
        }
        let other = ResourceReference(source: .files, identifier: "ticket.pdf")
        let offers = [
            offer("bill", .bills, day(4, 12), file), offer("same", .foundEvents, day(4, 12).addingTimeInterval(9 * 3_600), file),
            offer("other day", .foundEvents, day(4, 13), file), offer("other file", .foundEvents, day(4, 12), other),
        ]
        #expect(offers.withoutRepeats().map(\.id) == ["bill", "other day", "other file"])
    }

    @Test func worksOnlyWithWhatOthersMayRead() async throws {
        let library = try Library(url: nil), finance = FinanceThing()
        try await library.save([bill("mail", "City Power", "84.20", due: day(4, 12))])
        func context(_ things: Set<ThingID>) -> SuggestionContext {
            SuggestionContext(library: library, scope: AccessScope(enabledThings: things, authorizations: [.gmail: .granted]), now: day(4, 1))
        }
        #expect(finance.contract.sources.isEmpty)
        #expect(ThingStatus.derive(for: finance.contract, isEnabled: true, authorizations: [:]) == .ready)
        #expect(try await finance.suggestions(from: context([.finance, .mail])).count == 1)
        #expect(try await finance.suggestions(from: context([.finance])).isEmpty)
    }

    @Test func answersWithSums() async throws {
        let library = try Library(url: nil), finance = FinanceThing()
        try await library.save([bill("a", "City Power", "84.20", due: day(4, 12)), bill("b", "Water Works", "31", due: day(4, 15))])
        let context = SuggestionContext(library: library, scope: AccessScope(enabledThings: [.finance, .mail], authorizations: [.gmail: .granted]), now: day(4, 1))
        let facts = try await finance.facts(for: "What do I have to pay this month?", in: context)
        #expect(facts.count == 1 && facts[0].text.contains(Clue.Money(Decimal(string: "115.20")!, "EUR").formatted))
        #expect(try await finance.facts(for: "Where is my passport?", in: context).isEmpty)
    }

    @Test func readsReceipts() {
        let receipt = ClueDetails("Corner Books\nReceipt no. 448210\nTotal €20.00\nPaid by card")
        #expect(receipt.isReceipt && receipt.every == nil)
        #expect(ClueDetails("Your subscription renews on May 2, 2027 for €11.99 per month").every == "month")
        #expect(!ClueDetails("Invoice 2048115. Amount due €84.20. Payment due by April 12, 2027").isReceipt)
    }

    @Test func decisionsAboutMailGoAfterThirtyDays() async throws {
        let library = try Library(url: nil)
        let scope = AccessScope(enabledThings: [.mail, .files], authorizations: [.gmail: .granted, .files: .granted])
        func suggestion(_ key: String, _ source: SourceKind) -> Suggestion {
            Suggestion(key: key, kind: .bill, title: key, reason: "", confidence: .likely, evidence: [.init(source: source, account: "a", identifier: key)])
        }
        let all = [suggestion("mail", .gmail), suggestion("file", .files)]
        try await library.replacePending(all, of: [.bill])
        for one in all { try await library.decide(one.id, .dismissed) }
        try await library.dropExpiredClues(now: .now.addingTimeInterval(29 * 86_400))
        #expect(try await library.dismissedSuggestions(scope: scope).count == 2)
        try await library.dropExpiredClues(now: .now.addingTimeInterval(31 * 86_400))
        #expect(try await library.dismissedSuggestions(scope: scope).map(\.title) == ["file"])
    }
}
