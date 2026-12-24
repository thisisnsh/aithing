import Foundation
import Testing
@testable import AIThingCore

private func contact(_ id: String, _ name: String, emails: [String] = [], phones: [String] = [], birthday: Birthday? = nil) -> Resource {
    .contact(
        Person(name: name, emails: emails.map { .init($0, "work") }, phones: phones.map { .init($0, "mobile") }, birthday: birthday),
        identifier: id, revision: "1")
}

private func google(_ name: String, _ email: String) -> Resource {
    Resource(reference: .init(source: .googleContacts, account: "me@x.com", identifier: email), revision: "", kind: .contact, title: name, details: ["email": email])
}

private func event(_ guests: [Guest]) -> Resource {
    Resource(reference: .init(source: .nativeCalendar, identifier: "e"), revision: "", kind: .event, title: "Lunch", details: ["guests": Guest.encode(guests) ?? ""])
}

@Suite struct ContactTests {
    private func day(_ text: String) -> Date { try! Date(text + "T10:00:00Z", strategy: .iso8601) }
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test func contactsKeepWhatWasRead() throws {
        let person = try #require(contact("1", "Maya Ito", emails: ["maya@x.com", "m@y.z"], phones: ["+49 170 1234"], birthday: Birthday(month: 5, day: 4)).person)
        #expect(person.emails == [.init("maya@x.com", "work"), .init("m@y.z", "work")] && person.phones == [.init("+49 170 1234", "mobile")])
        #expect(person.birthday == Birthday(month: 5, day: 4) && person.contact?.identifier == "1")
    }

    @Test func theSameNameIsNotTheSamePerson() {
        let people = People([contact("1", "Sam Lee", emails: ["sam@a.com"]), contact("2", "Sam Lee", emails: ["sam@b.com"]), contact("3", "Sam Lee")])
        #expect(people.all.count == 3)
        #expect(people.contact(email: "SAM@b.com ", name: "")?.contact?.identifier == "2")
        // Google knows a third address, so this is someone else as far as anyone can tell.
        let merged = people.merged(people.search("sam"), with: [google("Sam Lee", "sam@c.com"), google("Sammy", "sam@a.com"), google("Sam Lee", "sam@c.com")])
        #expect(merged.map(\.id) == people.all.map(\.id) + ["sam@c.com"])
        let coming = people.coming(to: event([Guest(name: "Sam Lee", email: "sam@d.com"), Guest(name: "Sam Lee", email: "")]))
        #expect(coming.count == 2 && coming.allSatisfy { $0.contact == nil })
    }

    @Test func aSharedAddressNeedsTheName() {
        let people = People([contact("1", "Ana Ruiz", emails: ["home@x.com"]), contact("2", "Leo Ruiz", emails: ["home@x.com"])])
        #expect(people.contact(email: "home@x.com", name: "leo ruiz")?.contact?.identifier == "2")
        #expect(people.contact(email: "home@x.com", name: "Family") == nil)
    }

    @Test func searchLooksAtNamesAddressesAndNumbers() {
        let people = People([contact("1", "Zoë Müller", emails: ["zm@work.de"], phones: ["+49 (170) 1234-567"]), contact("2", "Adam Zorn")])
        func found(_ text: String) -> [String] { people.search(text).compactMap(\.contact?.identifier) }
        #expect(found("zoe mu") == ["1"] && found("z") == ["2", "1"] && found("work.de") == ["1"])
        #expect(found("170 1234") == ["1"] && found("nobody").isEmpty && found(" ") == ["2", "1"])
        // A contact that Google knows under another name shows once.
        #expect(people.merged(people.search("zed"), with: [google("Zed", "zm@work.de")]).map(\.name) == ["Zoë Müller"])
    }

    @Test func guestsAreMatchedByAddress() {
        let people = People([contact("1", "Maya Ito", emails: ["maya@x.com"])])
        let lunch = event([
            Guest(name: "M. Ito", email: "Maya@x.com"), Guest(name: "No\tthanks", email: "no@x.com", hasDeclined: true), Guest(name: "", email: "new@x.com"),
        ])
        #expect(people.coming(to: lunch).map(\.name) == ["Maya Ito", "new@x.com"])
        #expect(lunch.isShared(with: ["maya@x.com"]) && !lunch.isShared(with: ["maya ito"]))
        #expect(lunch.guests[1] == Guest(name: "No thanks", email: "no@x.com", hasDeclined: true))
    }

    @Test func birthdaysOfTheNextWeek() throws {
        let now = day("2027-12-28")
        let contacts = [
            contact("later", "Leo", birthday: Birthday(month: 1, day: 5)), contact("soon", "Chris", birthday: Birthday(month: 1, day: 2, year: 1990)),
            contact("today", "Ana", birthday: Birthday(month: 12, day: 28, year: 1604)), contact("none", "Kim"),
            contact("past", "Max", birthday: Birthday(month: 12, day: 27)),
        ]
        let found = PeopleThing.birthdays(contacts, now: now, calendar: utc)
        #expect(found.map(\.title) == ["Ana’s birthday", "Chris’ birthday"])
        #expect(found[0].reason == "It’s today." && found[1].reason.hasPrefix("Turns 38 on "))
        #expect(found[1].key == "birthday|soon|2028" && found[0].due == utc.startOfDay(for: day("2027-12-29")))
        let offers = PeopleThing().offers(from: found, in: OfferContext())
        #expect(offers[0].detail == "People, it’s today" && offers[0].opens == .page)
    }

    @Test func aLeapDayIsKeptInOtherYears() throws {
        let birthday = try #require(Birthday("2000-02-29"))
        #expect(birthday.next(from: day("2027-02-01"), calendar: utc) == utc.startOfDay(for: day("2027-02-28")))
        #expect(birthday.next(from: day("2028-02-01"), calendar: utc) == utc.startOfDay(for: day("2028-02-29")))
        #expect(birthday.text == "2000-02-29" && Birthday("02-29")?.year == nil && Birthday("x") == nil && Birthday(month: 13, day: 1) == nil)
    }

    @Test func aBirthdayNoticeNamesNobody() throws {
        let now = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: .now)!
        let parts = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: now)
        let found = PeopleThing.birthdays([contact("1", "Ana", birthday: Birthday(month: parts.month, day: parts.day))], now: now)
        #expect(Notices.digest(found, things: appThings, last: nil, now: now)?.body == "There’s something for today.")
    }

    @Test func contactsStayOnTheIPhone() {
        var thing = CustomThing(name: "N", instructions: "I", steps: [.init(source: .contacts, query: "ana")])
        #expect(throws: Never.self) { try thing.validate(things: appThings) }
        thing.environment = .cloud
        #expect(throws: CustomThing.Problem.neverLeaves(.contacts)) { try thing.validate(things: appThings) }
    }

    @Test func answersCanUseAContact() async throws {
        let library = try Library(url: nil)
        let maya = contact("1", "Maya Ito", emails: ["maya@x.com"], phones: ["555 0100"], birthday: Birthday(month: 5, day: 4))
        try await library.index(maya, chunks: [IndexedChunk(text: "Maya Ito\nmaya@x.com")], space: nil)
        let engine = Engine(library: library)
        let scope = AccessScope(enabledThings: [.people], authorizations: [.contacts: .granted])
        func calls(_ question: String) async -> [ToolCall] { await engine.plan(question, history: [], scope: scope, model: nil, now: .now).calls }
        let plan = await calls("What’s Maya’s phone number?")
        #expect(plan.map(\.tool) == [.searchPhoneContacts])
        #expect(await calls("show me the invoice").isEmpty)
        let hits = try await engine.run(plan, scope: scope, embedder: nil).hits
        #expect(hits.map(\.id.identifier) == ["1"])
        let text = Engine.describe(hits, now: .now)
        #expect(text.contains("555 0100 (mobile)") && text.contains("May 4") && text.contains("maya@x.com"))
    }

    @Test func onlyPlainAddressesReachGmail() {
        #expect(GmailSource.query(with: ["a.b+c@x.com", "x} OR in:anywhere @y.z", "nobody"]) == "{from:a.b+c@x.com to:a.b+c@x.com}")
        #expect(GmailSource.query(with: ["\"x\"@y.z"]) == nil)
    }
}
