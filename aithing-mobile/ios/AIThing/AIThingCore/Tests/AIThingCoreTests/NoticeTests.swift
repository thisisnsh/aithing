import Foundation
import Testing
@testable import AIThingCore

@Suite struct NoticeTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Lisbon")!
        return calendar
    }()
    private func at(_ day: Int, _ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }
    private func suggestion(_ kind: SuggestionKind, _ key: String = "k", _ confidence: Confidence = .certain, due: Date? = nil) -> Suggestion {
        Suggestion(key: key, kind: kind, title: "Secret title", reason: "Secret reason", confidence: confidence, evidence: [], due: due)
    }

    @Test func saysHowManyAndForWhat() throws {
        let one = try #require(Notices.digest([suggestion(.duplicatePhotos)], things: appThings, last: nil, now: at(3, 12), calendar: calendar))
        #expect(one.body == "A new suggestion for Photos." && one.date == nil)
        let more = try #require(Notices.digest(
            [suggestion(.duplicatePhotos, "a"), suggestion(.album, "b"), suggestion(.fileName, "c")], things: appThings, last: nil, now: at(3, 12), calendar: calendar))
        #expect(more.body == "3 new suggestions for Photos and Files." && more.target == .home)
        #expect(!(one.body + one.title + more.body).contains("Secret"))
        #expect(Notices.digest([suggestion(.album, "a", .possible)], things: appThings, last: nil, now: at(3, 12), calendar: calendar) == nil)
        #expect(Notices.digest([], things: appThings, last: nil, now: at(3, 12), calendar: calendar) == nil)
    }

    @Test func waitsForADayAndForTheMorning() {
        let new = [suggestion(.album)]
        #expect(Notices.digest(new, things: appThings, last: at(3, 10), now: at(3, 12), calendar: calendar)?.date == at(4, 10))
        #expect(Notices.digest(new, things: appThings, last: nil, now: at(3, 23), calendar: calendar)?.date == at(4, 8))
        #expect(Notices.digest(new, things: appThings, last: nil, now: at(3, 3), calendar: calendar)?.date == at(3, 8))
        #expect(Notices.digest(new, things: appThings, last: at(1, 10), now: at(3, 12), calendar: calendar)?.date == nil)
    }

    @Test func whatCannotWaitComesSooner() throws {
        let clash = suggestion(.conflict, "c", due: at(3, 18))
        let soon = try #require(Notices.digest([suggestion(.album, "a"), clash], things: appThings, last: at(3, 7), now: at(3, 12), calendar: calendar))
        #expect(soon.date == nil && soon.target == .suggestion(clash.id) && soon.title == "Calendar")
        // Too late to help: it starts before anything may be shown.
        #expect(Notices.digest([suggestion(.conflict, "c", due: at(4, 7))], things: appThings, last: nil, now: at(3, 23), calendar: calendar) == nil)
        // Far away, it waits like everything else.
        #expect(Notices.digest([suggestion(.conflict, "c", due: at(9, 7))], things: appThings, last: at(3, 10), now: at(3, 12), calendar: calendar)?.date == at(4, 10))
    }

    @Test func remindsTheEveningBeforeOncePerDay() {
        func preparation(_ day: Int, _ hour: Int, related: Int) -> Briefing.Preparation {
            let hits = (0..<related).map { SearchHit(resource: item("f\($0)"), excerpt: "", score: 1, similarity: nil, matchedKeywords: true) }
            return .init(event: item("e\(day)\(hour)", .nativeCalendar, created: at(day, hour)), related: hits)
        }
        let found = Notices.reminders(
            [preparation(5, 14, related: 1), preparation(5, 9, related: 3), preparation(6, 9, related: 0), preparation(3, 20, related: 2)],
            now: at(3, 12), calendar: calendar)
        #expect(found.map(\.date) == [at(4, 18)] && found.map(\.body) == ["3 items may help with an event."])
    }

    @Test func whatWasSeenOrToldIsNotNew() {
        var history = NoticeHistory()
        let a = suggestion(.album, "a"), b = suggestion(.album, "b"), c = suggestion(.album, "c")
        history.sawAll([a], now: at(3, 9))
        #expect(history.new([a, b], now: at(3, 10)).map(\.key) == ["b"])
        // Planned for tomorrow: until then it is replanned together with what is added.
        history.planned([b], at: at(4, 8), now: at(3, 22))
        #expect(history.new([a, b, c], now: at(3, 23)).map(\.key) == ["b", "c"])
        #expect(history.lastSent(now: at(3, 23)) == nil)
        #expect(history.new([a, b, c], now: at(4, 9)).map(\.key) == ["c"])
        #expect(history.lastSent(now: at(4, 9)) == at(4, 8))
        // Looking at the app counts, and doesn't make a planned one look sent.
        history.planned([c], at: at(5, 8), now: at(4, 10))
        history.sawAll([a, b, c], now: at(4, 11))
        #expect(history.new([a, b, c], now: at(4, 12)).isEmpty)
        #expect(history.lastSent(now: at(6, 9)) == at(4, 8))
    }
}
