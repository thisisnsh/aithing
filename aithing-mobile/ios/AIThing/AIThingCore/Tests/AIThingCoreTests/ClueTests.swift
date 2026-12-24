import Foundation
import Testing
@testable import AIThingCore

/// Everything here is made up.
struct ClueTests {
    private let calendar = Calendar.current
    private func day(_ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour))!
    }

    private func clue(_ id: String, _ thing: ThingID, _ kind: ClueKind, _ title: String, _ change: (inout Clue) -> Void = { _ in }) -> Clue {
        let source: SourceKind = switch thing {
        case .photos: .photos
        case .files: .files
        case .mail: .gmail
        case .people: .contacts
        default: .nativeCalendar
        }
        var clue = Clue(id: id, thing: thing, kind: kind, title: title, items: [.init(source: source, identifier: id)], found: day(1, 1))
        change(&clue)
        return clue
    }

    // MARK: Reading text

    @Test func readsABooking() {
        let details = ClueDetails("""
            Your flight to Lisbon is confirmed
            Booking reference: K7QX2M
            Departure: March 3, 2027 at 9:40 AM, Terminal 1, Gate 12
            Return flight: March 7, 2027 at 6:15 PM
            Total: €214.60
            """)
        #expect(details.codes == ["K7QX2M"])
        #expect(details.amount == .init(Decimal(string: "214.60")!, "EUR"))
        #expect(details.isTravel)
        #expect(details.period.map { calendar.isDate($0.start, inSameDayAs: day(3, 3)) && calendar.isDate($0.end, inSameDayAs: day(3, 7)) } == true)
        #expect(details.due == nil)
        #expect(!details.isEmpty)
    }

    @Test func theLastDayCounts() throws {
        let stay = try #require(ClueDetails("Hotel reservation. Check-in March 3, 2027. Check-out March 7, 2027.").period)
        #expect(stay.isAllDay && calendar.isDate(stay.last, inSameDayAs: day(3, 7)))
        #expect(stay.days(now: day(2, 1)).hasSuffix("3 to 7"))
        // The end of an all-day event is the midnight after it.
        #expect(calendar.isDate(Clue.Period(day(3, 3), day(3, 7), isAllDay: true).last, inSameDayAs: day(3, 6)))
        #expect(Clue.Period(day(3, 3), isAllDay: true).last == day(3, 3))
    }

    @Test func readsWhatIsDue() {
        let bill = ClueDetails("Electricity invoice number 20481157. Amount due: $1,204.50. Payment due by April 12, 2027.")
        #expect(bill.codes == ["20481157"])
        #expect(bill.amount?.value == Decimal(string: "1204.50"))
        #expect(bill.due.map { calendar.isDate($0, inSameDayAs: day(4, 12)) } == true)
        #expect(bill.needs == .pay)
        #expect(ClueDetails("Your plan renews on May 2, 2027 for £9.99").needs == .renew)
        #expect(ClueDetails("You can return your order until June 5, 2027").needs == .sendBack)
    }

    @Test func ordinaryTextSaysNothing() {
        #expect(ClueDetails("").isEmpty)
        #expect(ClueDetails("Please confirm your booking soon. Order PLEASE today! BOOKING STATUS: DETAIL").codes.isEmpty)
        #expect(ClueDetails("The order was placed on 2027-03-03").codes.isEmpty)
        // The number of a flight says which route, not which trip.
        #expect(ClueDetails("Flight TP1363 to Lisbon").codes.isEmpty)
        #expect(ClueDetails("Airport taxi for flight K7QX2M").codes == ["K7QX2M"])
        // Several prices and no total: any of them could be meant.
        #expect(ClueDetails("Coffee €3.50, cake €4.20").amount == nil)
    }

    @Test(arguments: [("1.234,56", "1234.56"), ("1,234.56", "1234.56"), ("12", "12"), ("1 234", "1234"), ("9.99", "9.99")])
    func readsAmounts(_ text: String, _ value: String) { #expect(ClueDetails.value(text) == Decimal(string: value)) }

    // MARK: Linking

    private func trip() -> [Clue] {
        [
            clue("mail", .mail, .document, "Your flight to Lisbon") {
                $0.period = .init(day(3, 3, 9), day(3, 7, 18))
                $0.codes = ["K7QX2M"]
                $0.isAway = true
                $0.words = ["Lisbon"]
            },
            clue("file", .files, .document, "boarding pass") { $0.codes = ["k7qx2m"] },
            clue("event", .calendar, .event, "Lisbon") {
                $0.period = .init(day(3, 3), day(3, 8), isAllDay: true)
                $0.confidence = .certain
            },
        ]
    }

    @Test func aBookingNumberIsEnough() throws {
        let found = Linker(trip()).link(CluePair("mail", "file")), link = try #require(found)
        #expect(link.isStrong)
        #expect(link.reasons.first == .code("K7QX2M"))
    }

    @Test func aTripComesTogether() throws {
        let groups = Linker(trip()).groups()
        #expect(groups.count == 1)
        let group = try #require(groups.first)
        #expect(Set(group.clues.map(\.id)) == ["mail", "file", "event"])
        #expect(group.isSure)
        #expect(group.plainName == "Lisbon")
        #expect(group.isWorthShowing(now: day(2, 1)))
        #expect(!group.isWorthShowing(now: day(6, 1)))
    }

    @Test func theSameDayIsNotEnough() {
        let clues = [
            clue("a", .calendar, .event, "Dentist") { $0.period = .init(day(3, 3, 9), day(3, 3, 10)) },
            clue("b", .files, .document, "Concert") { $0.period = .init(day(3, 3, 9), day(3, 3, 11)) },
        ]
        #expect(Linker(clues).groups().isEmpty)
    }

    @Test func whatComesUpEveryWeekSaysNothing() {
        // The office is in the address of something every week.
        var clues = (0..<12).map { week in
            clue("w\(week)", .calendar, .event, "Planning \(week)") {
                $0.period = .init(day(1, 4 + week * 7, 9), day(1, 4 + week * 7, 10))
                $0.place = .init(name: "Harbor Tower")
            }
        }
        clues.append(clue("f", .files, .document, "Lunch menu") {
            $0.period = .init(day(1, 4, 12), day(1, 4, 13))
            $0.place = .init(name: "Harbor Tower")
        })
        #expect(Linker(clues).groups().filter(\.isSure).isEmpty)
        // The same place once is another matter.
        #expect(Linker([clues[0], clues[12]]).groups().filter(\.isSure).count == 1)
    }

    @Test func peopleMatchByAddressOnly() {
        func pair(_ first: String?, _ second: String?) -> ClueLink? {
            Linker([
                clue("a", .calendar, .event, "Dinner") { $0.period = .init(day(5, 4, 19)); $0.people = [.init(name: "Mira Stone", email: first)] },
                clue("b", .people, .birthday, "Birthday") { $0.period = .init(day(5, 4), isAllDay: true); $0.people = [.init(name: "Mira Stone", email: second)] },
            ]).link(CluePair("a", "b"))
        }
        #expect(pair("mira@example.com", "Mira@Example.com")?.isStrong == true)
        #expect(pair("mira@example.com", "other@example.com") == nil)
        #expect(pair(nil, nil) == nil)
    }

    @Test func photosJoinATripByDatesAndDistance() {
        let clues = trip() + [clue("photos", .photos, .outing, "42 photos") {
            $0.period = .init(day(3, 4, 10), day(3, 6, 20))
            $0.isAway = true
            $0.place = .init(latitude: 38.7, longitude: -9.1)
        }]
        #expect(Linker(clues).groups().first?.clues.count == 4)
    }

    @Test func theUserDecides() {
        let clues = trip()
        let apart: [CluePair: ClueChoice] = [CluePair("event", "mail"): .init(belongsTogether: false, isByUser: true), CluePair("event", "file"): .init(belongsTogether: false, isByUser: true)]
        let groups = Linker(clues, choices: apart).groups()
        #expect(groups.allSatisfy { !$0.clues.contains { $0.id == "event" } && !$0.guesses.contains { $0.id == "event" } })
        let unrelated = [clue("a", .files, .document, "Poem"), clue("b", .calendar, .event, "Dentist")]
        #expect(Linker(unrelated).groups().isEmpty)
        #expect(Linker(unrelated, choices: [CluePair("a", "b"): .init(belongsTogether: true, isByUser: true)]).groups().first?.isSure == true)
    }

    @Test func theModelSettlesOnlyWhatIsOpen() throws {
        // The dates overlap, and one word is the same in both: close, but not enough.
        let clues = [
            clue("a", .calendar, .event, "Garden show") { $0.period = .init(day(5, 4), day(5, 5)) },
            clue("b", .files, .document, "Orchid fair") { $0.period = .init(day(5, 5, 20), day(5, 6)); $0.words = ["garden"] },
        ]
        let pair = CluePair("a", "b")
        let link = Linker(clues).link(pair), open = try #require(link)
        #expect(!open.isStrong)
        #expect(Linker(clues).groups().first?.isSure == false)
        #expect(Linker(clues, choices: [pair: .init(belongsTogether: true, isByUser: false)]).groups().first?.isSure == true)
        // It can't join what has nothing in common.
        let far = [clue("a", .files, .document, "Poem"), clue("b", .calendar, .event, "Dentist")]
        #expect(Linker(far, choices: [pair: .init(belongsTogether: true, isByUser: false)]).groups().isEmpty)
    }

    @Test func aChainDoesNotSpanTheYear() {
        let clues = (0..<8).map { step in
            clue("c\(step)", .calendar, .event, "Orchard") { $0.period = .init(day(1, 1 + step * 20), day(1, 21 + step * 20)) }
        }
        for group in Linker(clues).groups() { #expect(group.period!.end.timeIntervalSince(group.period!.start) < 50 * 86_400) }
    }

    @Test func aGroupKeepsItsIDWhileItGrows() {
        let first = Linker(Array(trip().prefix(2))).groups()[0]
        let known = Dictionary(uniqueKeysWithValues: first.clues.map { ($0.id, first.id) })
        #expect(Linker(trip()).groups(known: known)[0].id == first.id)
    }

    @Test func periodsReadWell() {
        func text(_ start: Date, _ end: Date, _ isAllDay: Bool = true) -> String { Clue.Period(start, end, isAllDay: isAllDay).days(now: day(1, 1)) }
        #expect(text(day(3, 3), day(3, 8)) == "\(day(3, 3).formatted(.dateTime.month(.wide).day())) to 7")
        #expect(text(day(3, 3), day(3, 4)) == day(3, 3).formatted(.dateTime.month(.wide).day()))
        #expect(text(day(3, 30), day(4, 3)).contains(" to "))
        // Next January needs no year in December, but one far away does.
        let december = day(1, 1).addingTimeInterval(-9 * 86_400)
        #expect(!Clue.Period(day(1, 3)).days(now: december).contains("2027"))
        #expect(Clue.Period(day(1, 3)).days(now: day(12, 20)).contains("2027"))
    }

    /// A few thousand clues have to be compared in the seconds that iOS gives in the background.
    @Test func manyCluesAreQuick() {
        let words = ["amber", "birch", "cedar", "delta", "ember", "fjord", "grove", "heron", "islet", "jetty"]
        let clues = (0..<2_500).map { n in
            clue("n\(n)", [.photos, .files, .calendar][n % 3], .document, "\(words[n % 10]) \(words[(n / 10) % 10]) \(n)") {
                $0.period = .init(day(1, 1 + n % 300, n % 24))
            }
        }
        let start = Date.now
        _ = Linker(clues).groups()
        #expect(Date.now.timeIntervalSince(start) < 12)
    }

    // MARK: Keeping

    private let scope = AccessScope(enabledThings: [.photos, .files, .calendar, .mail, .people], authorizations: Dictionary(uniqueKeysWithValues: SourceKind.allCases.map { ($0, .granted) }))

    @Test func oneLineOnHomeForAGroup() async throws {
        let library = try Library(url: nil)
        try await library.save(trip())
        let groups = try await library.link(scope: scope, now: day(2, 1))
        #expect(groups.count == 1)
        let pending = try await library.pendingSuggestions(scope: scope, now: day(2, 1))
        #expect(pending.map(\.kind) == [.linked])
        let offer = try #require(appThings.offers(from: pending, in: OfferContext()).first)
        #expect(offer.opens == .page && offer.thing == nil)
        #expect(groups[0].matches(offer))
    }

    @Test func whatIsPartOfAGroupLeavesHome() async throws {
        let library = try Library(url: nil), now = day(2, 1)
        try await library.save(trip())
        let groups = try await library.link(scope: scope, now: now)
        func suggestion(_ kind: SuggestionKind, _ item: String) -> Suggestion {
            Suggestion(key: "\(kind.rawValue)|\(item)", kind: kind, title: item, reason: "", confidence: .likely, evidence: [.init(source: .files, identifier: item)])
        }
        // An event found in the ticket is part of the trip. A better name for the file isn't.
        try await library.replacePending([suggestion(.newEvent, "file"), suggestion(.newEvent, "other"), suggestion(.fileName, "file")].map { $0 }, of: [.newEvent, .fileName])
        let offers = appThings.offers(from: try await library.pendingSuggestions(scope: scope, now: now), in: OfferContext())
        let home = offers.withoutJoined(groups, in: appThings)
        #expect(!home.contains { $0.feature == .foundEvents && $0.items.first?.identifier == "file" })
        #expect(home.contains { $0.feature == .foundEvents && $0.items.first?.identifier == "other" })
        #expect(groups[0].joined(offers, in: appThings).map(\.feature) == [.foundEvents])
        // Without the line for the group, nothing goes missing.
        #expect(offers.filter { $0.thing != nil }.withoutJoined(groups, in: appThings).count == offers.count - 1)
    }

    @Test func theWholeTripGivesTheName() throws {
        let taxi = clue("taxi", .calendar, .event, "Airport taxi") { $0.period = .init(day(3, 3, 7), day(3, 3, 8)); $0.codes = ["K7QX2M"]; $0.isAway = true; $0.confidence = .certain }
        // Without names in the texts, so that only the days and the number connect them.
        let trip = trip().map { clue in var clue = clue; clue.words = []; clue.place = nil; clue.isAway = true; if clue.id == "event" { clue.confidence = .certain }; return clue }
        let group = try #require(Linker(trip + [taxi]).groups().first)
        #expect(group.clues.count == 4 && group.plainName == "Lisbon")
    }

    @Test func showsTheReasonThatSaysMost() throws {
        let group = try #require(Linker(trip()).groups().first)
        #expect(group.clues.first { $0.id == "file" }.flatMap(group.reason) == .code("K7QX2M"))
        #expect(group.clues.allSatisfy { group.reason(for: $0).map { $0 != .dates } == true })
    }

    @Test func gettingReadyIsPartOfTheGroup() throws {
        let group = try #require(Linker(trip()).groups().first), event = try #require(group.clues.first { $0.id == "event" }?.items.first)
        func ready(_ items: [ResourceReference]) -> Offer {
            Offer(id: "ready", thing: .calendar, feature: .preparation, title: "Get ready", detail: "", items: items, opens: .page)
        }
        let other = ResourceReference(source: .files, identifier: "packing list")
        #expect(group.joined([ready([event, other])], in: appThings).count == 1)
        #expect(group.joined([ready([other, event])], in: appThings).isEmpty)
    }

    @Test func holidaysLeaveNoClues() async throws {
        let library = try Library(url: nil)
        func event(_ id: String, _ details: [String: String]) -> Resource {
            Resource(reference: .init(source: .nativeCalendar, identifier: id), revision: "1", kind: .event, title: id, created: day(3, 3), ends: day(3, 4), details: details)
        }
        for item in [event("Holiday", ["subscribed": "true", "allDay": "true"]), event("Trip", ["subscribed": "true", "allDay": "true", "location": "Lisbon"]), event("Own", ["allDay": "true"])] {
            try await library.index(item, chunks: [IndexedChunk(text: item.title)], space: nil)
        }
        let clues = try await CalendarThing().clues(from: SuggestionContext(library: library, scope: scope, now: day(2, 1)))
        #expect(Set(clues?.map(\.title) ?? []) == ["Trip", "Own"])
    }

    @Test func decisionsAndPutAwayMailCanBeForgotten() async throws {
        let library = try Library(url: nil), group = try #require(Linker(trip()).groups().first)
        try await library.save(trip())
        let pairs = group.pairs(with: group.clues.first { $0.id == "event" }!)
        #expect(pairs.count == 2)
        try await library.choose(Dictionary(uniqueKeysWithValues: pairs.map { ($0, .init(belongsTogether: false, isByUser: true)) }))
        #expect(try await library.link(scope: scope, now: day(2, 1)).first?.clues.count == 2)
        try await library.forgetChoices(pairs)
        #expect(try await library.link(scope: scope, now: day(2, 1)).first?.clues.count == 3)
        try await library.putAway("mail", now: day(2, 1))
        // It stays for as long as there is something to put away.
        try await library.dropExpiredClues(now: day(3, 5))
        #expect(try await library.putAwayClues() == ["mail"])
        try await library.replaceClues([], of: .mail)
        try await library.dropExpiredClues(now: day(3, 5))
        #expect(try await library.putAwayClues().isEmpty)
    }

    @Test func aThingThatIsOffLeavesNoClues() async throws {
        let library = try Library(url: nil)
        try await library.save(trip())
        let less = AccessScope(enabledThings: [.files, .calendar], authorizations: scope.authorizations)
        #expect(Set(try await library.clues(scope: less, now: day(2, 1)).map(\.id)) == ["file", "event"])
        #expect(try await library.link(scope: less, now: day(2, 1)).filter(\.isSure).isEmpty)
        #expect(try await library.pendingSuggestions(scope: scope, now: day(2, 1)).isEmpty)
    }

    @Test func cluesGoWithTheirItemsAndInTime() async throws {
        let library = try Library(url: nil)
        var clues = trip()
        clues[0].expires = day(2, 1)
        try await library.save(clues)
        try await library.choose([CluePair("mail", "file"): .init(belongsTogether: true, isByUser: true)])
        #expect(try await library.clues(scope: scope, now: day(1, 20)).count == 3)
        #expect(try await library.clues(scope: scope, now: day(2, 2)).count == 2)
        try await library.remove([.init(source: .files, identifier: "file")])
        #expect(try await library.clues(scope: scope, now: day(1, 20)).map(\.id) == ["event", "mail"])
        #expect(try await library.clueChoices().isEmpty)
        try await library.dropExpiredClues(now: day(2, 2))
        #expect(try await library.clues(scope: scope, now: day(1, 20)).map(\.id) == ["event"])
    }

    @Test func nothingOfAnAccountStays() async throws {
        let library = try Library(url: nil)
        var mail = trip()[0]
        mail.items = [.init(source: .gmail, account: "a@example.com", identifier: "1")]
        try await library.save([mail])
        try await library.mark([.init(item: mail.items[0], revision: "1", isByModel: true)])
        try await library.keepClues(only: [(.gmail, "a@example.com")])
        #expect(try await library.readMarks(.gmail, account: "a@example.com").count == 1)
        #expect(try await library.clues(scope: scope, now: day(1, 2)).count == 1)
        try await library.forgetClues(from: [.gmail], account: "a@example.com")
        #expect(try await library.clues(scope: scope, now: day(1, 2)).isEmpty)
        #expect(try await library.readMarks(.gmail, account: "a@example.com").isEmpty)
        try await library.save([mail])
        try await library.keepClues(only: [(.gmail, "b@example.com")])
        #expect(try await library.clues(scope: scope, now: day(1, 2)).isEmpty)
    }

    @Test func aModelNeverOverrulesTheUser() async throws {
        let library = try Library(url: nil), pair = CluePair("a", "b")
        try await library.choose([pair: .init(belongsTogether: false, isByUser: true)])
        try await library.choose([pair: .init(belongsTogether: true, isByUser: false)])
        #expect(try await library.clueChoices()[pair] == .init(belongsTogether: false, isByUser: true))
    }

    @Test func aClueFromAnotherVersionStillLoads() throws {
        let body = #"{"id":"x","thing":"builtin.plants","kind":"watering","title":"Fern","items":[],"found":0,"period":"soon","humidity":3}"#
        let clue = try JSONDecoder().decode(Clue.self, from: Data(body.utf8))
        #expect(clue.kind.rawValue == "watering" && clue.period == nil)
    }

    // MARK: The model on this iPhone

    private final class Judge: LanguageModel, @unchecked Sendable {
        let descriptor: ModelDescriptor
        let reply: String
        var asked = 0
        init(_ reply: String, _ environment: ExecutionEnvironment = .onDevice) {
            self.reply = reply
            descriptor = ModelDescriptor(id: ModelID(rawValue: "m"), name: "Model", environment: environment, capabilities: [.textGeneration], isAvailable: true)
        }
        func stream(_ messages: [PromptMessage], options: GenerationOptions) -> AsyncThrowingStream<String, any Error> { AsyncThrowingStream { $0.finish() } }
        func json(_ messages: [PromptMessage], schema: String, maxTokens: Int) async throws -> Data {
            asked += 1
            return Data(reply.utf8)
        }
    }

    @Test func theModelIsAskedOnceAboutEachPair() async throws {
        let library = try Library(url: nil), engine = Engine(library: library, things: appThings), now = day(5, 1)
        try await library.save([
            clue("a", .calendar, .event, "Garden show") { $0.period = .init(day(5, 4), day(5, 5)) },
            clue("b", .files, .document, "Orchid fair") { $0.period = .init(day(5, 5, 20), day(5, 6)); $0.words = ["garden"] },
        ])
        #expect(try await library.link(scope: scope, now: now).first?.isSure == false)
        #expect(try await library.pendingSuggestions(scope: scope, now: now).isEmpty)
        let judge = Judge(#"{"same":true}"#)
        #expect(try await engine.settleLinks(scope: scope, model: judge, now: now))
        #expect(try await library.link(scope: scope, now: now).first?.isSure == true)
        #expect(try await !engine.settleLinks(scope: scope, model: judge, now: now) && judge.asked == 1)
        await #expect(throws: EngineError.conversationBelongsElsewhere) { try await engine.settleLinks(scope: scope, model: Judge("{}", .cloud), now: now) }
    }

    @Test func aNameUsesOnlyWordsFromTheClues() async throws {
        let library = try Library(url: nil), engine = Engine(library: library, things: appThings), now = day(2, 1)
        try await library.save(trip())
        let group = try #require(try await library.link(scope: scope, now: now).first)
        #expect(Engine.checked("Trip to Lisbon", for: group) == "Trip to Lisbon")
        #expect(Engine.checked("Trip to Paris", for: group) == nil && Engine.checked("Trip", for: group) == nil)
        let judge = Judge(#"{"name":"Lisbon trip"}"#)
        try await engine.nameLink(group, model: judge)
        let named = try #require(try await library.link(scope: scope, now: now).first)
        #expect(named.name == "Lisbon trip" && named.title(now: now).hasPrefix("Lisbon trip, "))
        try await engine.nameLink(named, model: judge)
        #expect(judge.asked == 1)
    }

    @Test func twoOrdersFromOneShopStayApart() {
        let orders = ["11112222", "33334444"].map { code in
            clue(code, .mail, .receipt, "Lamp Shop") { $0.organization = "Lamp Shop"; $0.codes = [code]; $0.made = day(2, 3); $0.words = ["Lamp", "Harbor", "Ceramic"] }
        }
        #expect(Linker(orders).groups().filter(\.isSure).isEmpty)
    }

    // MARK: What Things report

    private func event(_ title: String, _ start: Date, _ end: Date, _ details: [String: String] = [:]) -> (Resource, [IndexedChunk]) {
        (Resource(reference: .init(source: .nativeCalendar, identifier: title), revision: "1", kind: .event, title: title, created: start, ends: end, details: details),
         [IndexedChunk(text: title)])
    }

    @Test func thingsReportAndAddToAGroup() async throws {
        let library = try Library(url: nil), now = day(2, 1)
        let file = Resource(reference: .init(source: .files, account: "f", identifier: "flight.txt"), revision: "1", kind: .document, title: "flight.txt", modified: now)
        try await library.index(file, chunks: [IndexedChunk(text: "Flight to Porto, check-in open. Booking reference K7QX2M. Departure: March 3, 2027 at 9:40 AM")], space: nil)
        let context = SuggestionContext(library: library, scope: scope, now: now)
        let clues = try #require(try await FilesThing().clues(from: context))
        #expect(clues.count == 1 && clues[0].codes == ["K7QX2M"])
        var mail = trip()[0]
        mail.period = .init(day(3, 3, 9), day(3, 7, 18))
        try await library.save(clues + [mail])
        let group = try #require(try await library.link(scope: scope, now: now).first)
        // Nothing of it is on the calendar yet.
        let added = try await CalendarThing().additions(to: group, in: context)
        #expect(added.first?.draft.call.tool == .createEvent)
        #expect(added.first?.draft.date("start") == day(3, 3))
        #expect(try await PhotosThing().additions(to: group, in: context).isEmpty)
        #expect(try await FilesThing().additions(to: group, in: context).isEmpty)
    }

    @Test func seriesAndDeclinedEventsStayInTheBackground() async throws {
        let library = try Library(url: nil), now = day(2, 1)
        for (resource, chunks) in [
            event("Standup", day(2, 2, 9), day(2, 2, 10), ["recurring": "true"]), event("Later standup", day(5, 2, 9), day(5, 2, 10), ["recurring": "true"]),
            event("No", day(2, 3, 9), day(2, 3, 10), ["declined": "true"]), event("Lisbon", day(3, 3), day(3, 8), ["allDay": "true"]),
        ] { try await library.index(resource, chunks: chunks, space: nil) }
        let clues = try #require(try await CalendarThing().clues(from: SuggestionContext(library: library, scope: scope, now: now)))
        #expect(Set(clues.map(\.title)) == ["Standup", "Lisbon"])
        #expect(clues.first { $0.title == "Standup" }?.repeats == true)
        #expect(clues.first { $0.title == "Lisbon" }?.isAway == true)
    }
}
