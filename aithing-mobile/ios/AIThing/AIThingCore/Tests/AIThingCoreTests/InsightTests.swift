import Foundation
import Testing
@testable import AIThingCore

private let start = Date(timeIntervalSince1970: 1_780_000_000)

@Suite struct OrganizerTests {
    @Test func exactDuplicatesKeepTheOldest() throws {
        let suggestion = try #require(Organizer.duplicatePhotos([
            item("copy", .photos, created: start + 100, hash: "h"), item("original", .photos, created: start, hash: "h"),
            item("other", .photos, created: start, hash: "x"), item("unhashed", .photos, created: start),
        ]).first)
        #expect(suggestion.action?.targets.map(\.identifier) == ["copy"])
        #expect(suggestion.confidence == .certain)
    }

    @Test func similarPhotosAreNeverPreselectedForDeletion() {
        let photos = [0.0, 10, 20, 5_000].enumerated().map { item("p\($0.offset)", .photos, created: start + $0.element) }
        let vectors = Dictionary(uniqueKeysWithValues: photos.map { ($0.reference, [Float](arrayLiteral: 1, 0, 0)) })
        let found = Organizer.similarPhotos(photos, vectors: vectors)
        #expect(found.map { $0.evidence.count } == [3])
        #expect(found.allSatisfy { $0.action == nil && $0.confidence < .certain })
    }

    @Test func tripUsesCalendarNameAndIgnoresHome() throws {
        let home = (0..<10).map { item("h\($0)", .photos, created: start - Double($0) * 86_400, at: (40.7, -74)) }
        let away = (0..<9).map { item("t\($0)", .photos, created: start + 86_400 * 3 + Double($0) * 7_200, at: (38.7, -9.1)) }
        let event = item("e", .nativeCalendar, title: "Lisbon", created: start + 86_400 * 2, ends: start + 86_400 * 6)
        let trip = try #require(Organizer.trips(home + away, events: [event]).first)
        #expect(trip.action == .createAlbum(named: "Lisbon", photos: away.map(\.reference)))
        #expect(trip.evidence.contains(event.reference))
        #expect(Organizer.trips(home).isEmpty)
    }

    @Test func namesOnlyUninformativeFiles() {
        let text = "\n  \n2024\nResidential Lease Agreement: 12/B\nmore"
        let suggestion = Organizer.fileName(for: item("a/scan_0012.pdf", title: "scan_0012.pdf"), text: text)
        #expect(suggestion?.action?.call.arguments["name"] == .string("Residential Lease Agreement 12 B.pdf"))
        #expect(Organizer.fileName(for: item("x", title: "Lease 2024.pdf"), text: text) == nil)
        #expect(Organizer.fileName(for: item("x", title: "IMG_1.pdf"), text: "123 456") == nil)
    }

    @Test(arguments: ["../../etc/passwd", ".hidden", "a/b", "   ", "a\u{0}b", String(repeating: "x", count: 500)])
    func fileNamesStayInTheirFolder(name: String) {
        let safe = Organizer.sanitizedFileName(name)
        #expect(!safe.contains("/") && !safe.hasPrefix(".") && !safe.isEmpty && safe.count <= 60)
    }

    @Test func findsFutureDatesNextToCues() {
        let year = Calendar.current.component(.year, from: .now) + 1
        let date = "March 3, \(year) at 4:30 PM"
        let now = Calendar.current.date(from: DateComponents(year: year, month: 1, day: 1))!
        let ticket = item("t", title: "ticket.pdf")
        let found = Organizer.events(in: ticket, text: "Your flight leaves \(date)", existing: [], now: now)
        #expect(found.first?.action?.call.arguments["allDay"] == .boolean(false))
        #expect(Organizer.events(in: ticket, text: "Printed \(date)", existing: [], now: now).isEmpty)
        let day = Calendar.current.date(from: DateComponents(year: year, month: 3, day: 3, hour: 9))!
        let existing = item("e", .nativeCalendar, title: "Flight home", created: day)
        #expect(Organizer.events(in: ticket, text: "Your flight leaves \(date)", existing: [existing], now: now).isEmpty)
    }
}

@Suite struct ScheduleTests {
    private func event(_ id: String, _ from: Double, _ to: Double, title: String? = nil, _ details: [String: String] = [:]) -> Resource {
        item(id, .nativeCalendar, title: title, created: start + from * 3_600, ends: start + to * 3_600, details: details)
    }

    @Test func findsOverlapsButNotNeighbors() {
        let found = Schedule.conflicts([event("a", 0, 2), event("b", 1, 3), event("c", 3, 4), event("d", 0.5, 0.75)])
        #expect(found.map { [$0.first.title, $0.second.title] } == [["a", "d"], ["a", "b"]])
    }

    @Test func ignoresTimeThatIsNotBusy() {
        let busy = event("busy", 0, 5)
        for details in [["allDay": "true"], ["free": "true"], ["declined": "true"], ["canceled": "true"]] {
            #expect(Schedule.conflicts([busy, event("x", 1, 2, details)]).isEmpty)
        }
    }

    @Test func sameMeetingInTwoCalendarsIsNotAConflict() {
        #expect(Schedule.conflicts([
            event("1", 0, 1, title: "Standup", ["externalID": "z"]), event("2", 0, 1, title: "Stand-up", ["externalID": "z"]),
            event("3", 0, 1, title: "standup"),
        ]).isEmpty)
        // Two occurrences of one series are different events.
        #expect(Schedule.deduplicated([event("1", 0, 1, title: "S", ["externalID": "z"]), event("2", 24, 25, title: "S", ["externalID": "z"])]).count == 2)
    }
}

@Suite struct FeedbackTests {
    private func suggestion(_ key: String, _ kind: SuggestionKind) -> Suggestion {
        Suggestion(key: key, kind: kind, title: key, reason: "", confidence: .likely, evidence: [])
    }

    @Test func answersChangeLaterRanking() async throws {
        let library = try Library(url: nil)
        let past = (0..<6).map { suggestion("p\($0)", $0 < 3 ? .album : .fileName) }
        try await library.replacePending(past, of: [.album, .fileName])
        for item in past { try await library.decide(item.id, item.kind == .album ? .accepted : .dismissed) }
        try await library.replacePending([suggestion("file", .fileName), suggestion("album", .album)], of: [.album, .fileName])
        #expect(try await library.pendingSuggestions(scope: fullScope).map(\.key) == ["album", "file"])

        try await library.inferPreferences(things: appThings)
        try await library.inferPreferences(things: appThings)
        #expect(Set(try await library.memories().map(\.text)) == [
            "Usually accepts suggestions for photo albums.", "Usually dismisses suggestions for clearer file names."])

        try await library.resetFeedback()
        #expect(try await library.feedback() == FeedbackProfile())
    }

    @Test func dismissedIdeaDoesNotReturn() async throws {
        let library = try Library(url: nil)
        let idea = suggestion("k", .album)
        try await library.replacePending([idea], of: [.album])
        try await library.decide(idea.id, .dismissed)
        try await library.replacePending([suggestion("k", .album)], of: [.album])
        #expect(try await library.pendingSuggestions(scope: fullScope).isEmpty)
    }

    @Test func outdatedIdeasDisappear() async throws {
        let library = try Library(url: nil)
        try await library.replacePending([suggestion("a", .album), suggestion("b", .conflict)], of: [.album, .conflict])
        try await library.replacePending([], of: [.album])
        #expect(try await library.pendingSuggestions(scope: fullScope).map(\.key) == ["b"])
    }

    @Test func repeatedDismissalsSuppressAKind() {
        var profile = FeedbackProfile()
        profile.dismissedInARow[.blurryPhotos] = 4
        #expect(profile.rank([suggestion("x", .blurryPhotos)]).isEmpty)
    }
}
